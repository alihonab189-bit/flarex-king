import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/audio_selection.dart';
import '../../data/demo/demo_data.dart';
import '../../data/services/rz_sync.dart';
import '../../models/app_notification.dart';
import '../../models/message_model.dart';
import '../../models/story_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/reminders_provider.dart';
import '../../providers/feed_providers.dart';
import '../../providers/music_providers.dart';
import '../../providers/stories_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../widgets/rz_video_player.dart';
import '../../core/router/app_router.dart';

/// Full-screen immersive story viewer with:
/// photo/text cards · progress segments · interactive stickers
/// (poll, quiz, emoji slider, countdown, link, location, mention, Add Yours)
/// reactions & replies · close-friends privacy · archive-safe navigation.
class StoryViewerScreen extends ConsumerStatefulWidget {
  final String userId;

  const StoryViewerScreen({super.key, required this.userId});

  @override
  ConsumerState<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends ConsumerState<StoryViewerScreen> {
  int _index = 0;
  Timer? _timer;
  bool _paused = false;
  final _progressCtl = StreamController<double>.broadcast();
  AudioPlayer? _musicPlayer; // reused — never leaks a player per tap
  String? _currentMusicKey;
  // TRUE when the attached track failed to play — a VIDEO story then
  // un-mutes its own clip so the story is never silent (and never shows
  // a black screen with only music).
  bool _storyMusicFailed = false;
  double _p = 0;
  double _sliderVal = 0.5;
  int? _votedIndex;
  final _reply = TextEditingController();

  StoryGroup? _group;
  Duration get _duration => const Duration(seconds: 6);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    final g = ref.read(storiesRepoProvider).groupOf(widget.userId);
    if (g == null || g.items.isEmpty) {
      if (mounted) context.pop();
      return;
    }
    // jump to first unseen
    final firstUnseen = g.items.indexWhere((s) => !s.seen);
    // CRITICAL: this runs in a post-frame callback AFTER the first build
    // (which rendered the loading scaffold because _group was still null).
    // Without setState the screen NEVER rebuilt — the user saw a black
    // screen while the timer + music ran ("story screen doesn't come,
    // only the song plays").
    setState(() {
      _group = g;
      _index = firstUnseen >= 0 ? firstUnseen : 0;
    });
    ref.read(storiesRepoProvider).markSeen(widget.userId, g.items[_index].id);
    ref.read(storyTrayProvider.notifier).markSeen(widget.userId, g.items[_index].id);
    _runProgress();
  }

  /// Re-read the group after a story was deleted/archived — fixes the
  /// stale-viewer bug (deleted story kept playing). Pops when empty.
  void _afterStoryRemoved() {
    _group = ref.read(storiesRepoProvider).groupOf(widget.userId);
    ref.read(storyTrayProvider.notifier).refresh();
    if (_group == null || _group!.items.isEmpty) {
      if (mounted) context.pop();
      return;
    }
    if (_index >= _group!.items.length) {
      _index = _group!.items.length - 1;
    }
    if (mounted) setState(() {});
  }

  void _runProgress() {
    _timer?.cancel();
    _p = 0;
    const step = Duration(milliseconds: 50);
    var elapsed = Duration.zero;
    // Video stories advance when the REAL video finishes (onCompleted);
    // the timer is only a safety net, so give videos a long window.
    final isVideo = _group?.items[_index].type == StoryType.video;
    final story = _group?.items[_index];
    if (story != null && mounted) {
      setState(() => _storyMusicFailed = false); // fresh attempt per story
      _autoStoryMusic(story);
    }
    final dur = isVideo ? const Duration(seconds: 120) : _duration;
    _timer = Timer.periodic(step, (t) {
      if (_paused) return; // hold-to-pause
      elapsed += step;
      final v = elapsed.inMilliseconds / dur.inMilliseconds;
      if (v >= 1.0) {
        _next();
      } else {
        _p = v;
        _progressCtl.add(_p);
      }
    });
  }

  void _next() {
    final g = _group;
    if (g == null) return;
    if (_index < g.items.length - 1) {
      setState(() {
        _index++;
        _sliderVal = 0.5;
        _votedIndex = _restoreVote(g.items[_index].id);
      });
      ref
          .read(storiesRepoProvider)
          .markSeen(widget.userId, g.items[_index].id);
      ref
          .read(storyTrayProvider.notifier)
          .markSeen(widget.userId, g.items[_index].id);
      _runProgress();
    } else {
      context.pop();
    }
  }

  void _prev() {
    if (_index > 0) {
      setState(() {
        _index--;
        _sliderVal = 0.5;
        _votedIndex = _restoreVote(_group!.items[_index].id);
      });
      _runProgress();
    }
  }

  /// Restore my previously cast vote for this story (poll/quiz index).
  int? _restoreVote(String storyId) {
    final v = ref.read(storyVotesProvider)[storyId];
    return v == null ? null : int.tryParse(v);
  }

  /// REAL vote — persists into the sticker's votes map (survives restarts).
  void _castVote(StoryItem story, int stickerIndex, int optionIndex) {
    if (_votedIndex != null) return; // one vote per viewer
    final opts = story.stickers[stickerIndex].options;
    if (optionIndex < 0 || optionIndex >= opts.length) return;
    ref
        .read(storiesRepoProvider)
        .votePoll(story.id, stickerIndex, opts[optionIndex]);
    // v4.4.0: the vote ROUTES to the story owner — poll results were
    // device-local, so the owner never saw anyone else's votes.
    if (RzSync.I.attached) {
      RzSync.I.sendStoryVote(
        ownerId: widget.userId,
        storyId: story.id,
        stickerIdx: stickerIndex,
        choice: optionIndex,
      );
    }
    final votes = ref.read(storyVotesProvider);
    ref.read(storyVotesProvider.notifier).state = {
      ...votes,
      story.id: '$optionIndex',
    };
    setState(() => _votedIndex = optionIndex);
  }

  /// Countdown Remind — creates a REAL in-app notification.
  void _remindCountdown(String storyId) {
    final title = _group?.items[_index].text ?? 'Countdown';
    // v4.4.0 FIX: "remind me" used to insert a notification CLAIMING a
    // ping would come — nothing was ever scheduled. It now sets a real
    // reminder that fires when the countdown sticker ends.
    final item = _group?.items[_index];
    final ends = item?.stickers
        .map((s) => s.countdownEnds)
        .whereType<DateTime>()
        .toList();
    final delay = (ends != null && ends.isNotEmpty)
        ? ends.first.difference(DateTime.now()).inMilliseconds
        : 0;
    ref.read(remindersProvider.notifier).schedule(
          id: 'story_cd_$storyId',
          delayMs: delay > 0 ? delay : 60000,
          title: 'Countdown ended',
          body: '"$title" just ended — take a look',
        );
    snackbar(context, 'Reminder set for "$title" ⏰');
  }

  /// Question sticker — the answer is REALLY sent to the author as a DM.
  void _answerQuestion(String storyId, String answer) {
    if (answer.trim().isEmpty) return;
    final convId =
        ref.read(chatRepoProvider).ensureDirectConversation(widget.userId);
    ref
        .read(chatRepoProvider)
        .sendMessage(convId,
          Message(
            id: 'm_${DateTime.now().microsecondsSinceEpoch}',
            senderId: ref.read(meProvider).id,
            type: MessageType.text,
            text: '❓ Story Q&A: ${answer.trim()}',
            minutesAgo: 0,
            status: MessageStatus.sent,
          ),
          DisappearAfter.off);
    snackbar(context, 'Answer sent to @${ref.read(userByIdProvider(widget.userId)).username} 💬');
  }

  /// Story music — plays the REAL attached audio file; falls back to a
  /// title-match inside the user's uploaded library. Focus-free: the
  /// player never competes with the story clip's own ExoPlayer audio.
  ///
  /// HARDENED: missing files fail FAST (no 10s prepare-timeout silence),
  /// playback is verified after start, and any failure flips
  /// [_storyMusicFailed] so a VIDEO story unmutes its own clip — the
  /// story is never left as "black screen, only music" or total silence.
  Future<void> _playStoryMusic(String music, {String? audioPath}) async {
    String? path = (audioPath ?? '').isNotEmpty ? audioPath : null;
    if (path == null) {
      final tracks = ref.read(uploadedTracksProvider);
      final match = tracks.where((t) => music.contains(t.title)).firstOrNull;
      path = match?.path;
    }
    // v4.7.0 VAULT-AWARE RESOLVE — bundled tracks are instant; vault://
    // tracks ask the mesh for missing chunks and wait; device paths fail
    // only when the file is REALLY gone (the old instant fail-fast broke
    // stories whose audio chunks were still travelling the mesh).
    if (path != null) {
      path = await resolveAudioToDevicePath(path);
    }
    if (path == null) {
      _storyMusicFail();
      snackbar(context, 'Add this sound from the Music picker to hear it');
      return;
    }
    try {
      _musicPlayer ??= AudioPlayer();
      // NEVER fight the story video's audio for focus — coexist instead.
      await _musicPlayer!.setAudioContext(
          AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
      await _musicPlayer!.play(rzAudioSource(path));
      // VERIFY it really started — some failures surface only async.
      await Future.delayed(const Duration(milliseconds: 700));
      if (_musicPlayer?.state != PlayerState.playing) {
        _storyMusicFail();
      }
    } catch (_) {
      _storyMusicFail();
    }
  }

  /// Track failed → video stories play their OWN sound instead.
  void _storyMusicFail() {
    if (!mounted) return;
    final story = _group?.items[_index];
    final needsUnmute = story != null &&
        story.type == StoryType.video &&
        (story.audioPath ?? '').isNotEmpty;
    if (needsUnmute && !_storyMusicFailed) {
      setState(() => _storyMusicFailed = true);
    }
  }

  /// Auto-start the attached track whenever a story WITH music is shown.
  /// Video stories WITHOUT a real attached file keep their OWN sound —
  /// layering a library guess over the clip's audio caused the
  /// "story plays but audio dies" focus war.
  void _autoStoryMusic(StoryItem story) {
    final key = story.music ?? '';
    if (key.isEmpty) return;
    final hasRealTrack = (story.audioPath ?? '').isNotEmpty;
    if (story.type == StoryType.video && !hasRealTrack) return;
    if (_currentMusicKey == key) return; // same track — keep playing
    _currentMusicKey = key;
    _playStoryMusic(story.music!, audioPath: story.audioPath);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _musicPlayer?.dispose();
    _progressCtl.close();
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = _group;
    if (g == null) {
      return const Scaffold(
          backgroundColor: Colors.black,
          body: Center(child: CircularProgressIndicator(color: RzColors.brandPink)));
    }
    final user = ref.watch(userByIdProvider(widget.userId));
    final story = g.items[_index];
    final me = ref.watch(meProvider);
    final isMine = widget.userId == me.id;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTapDown: (d) {
          if (d.localPosition.dx < MediaQuery.of(context).size.width * 0.28) {
            _prev();
          } else if (d.localPosition.dx >
              MediaQuery.of(context).size.width * 0.72) {
            _next();
          }
        },
        // HOLD to pause the story timer (Instagram-style).
        onLongPressStart: (_) => setState(() => _paused = true),
        onLongPressEnd: (_) => setState(() => _paused = false),
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 250) context.pop();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Backdrop
            if (story.type == StoryType.video && story.media != null)
              // REAL video story — plays with sound, advances on completion.
              // When a HEALTHY track is attached the music IS the sound → the
              // clip renders muted (focus-free track player, no audio war).
              // If the track failed, the clip UNMUTES so the story is never
              // silent. The author's pinch-zoom framing is preserved.
              _framed(
                story,
                RzVideoPlayer(
                  key: ValueKey(story.media!),
                  src: story.media!,
                  active: true,
                  loop: false,
                  muted: (story.audioPath ?? '').isNotEmpty &&
                      !_storyMusicFailed,
                  onCompleted: _next,
                  cover: _TextStoryBackdrop(token: story.color, text: ''),
                ),
              )
            else if (story.type == StoryType.photo && story.media != null)
              _framed(
                story,
                RzMediaImage(src: story.media!, fit: BoxFit.cover),
              )
            else
              _TextStoryBackdrop(token: story.color, text: story.text ?? ''),

            // Gradient scrims
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 130,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black54, Colors.transparent],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 150,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black54, Colors.transparent],
                  ),
                ),
              ),
            ),

            // Caption overlay — typed text on PHOTO & VIDEO stories renders
            // here with the text-story typography (text stories draw their
            // text inside the backdrop itself). IgnorePointer keeps the
            // tap-to-advance / hold-to-pause gestures alive underneath.
            if (story.type != StoryType.text && (story.text ?? '').isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 44),
                    child: Center(
                      child: Text(
                        story.text!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.4,
                          letterSpacing: -0.4,
                          shadows: [
                            Shadow(blurRadius: 16, color: Colors.black45)
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Progress bars + header
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                    child: Row(
                      children: [
                        for (var i = 0; i < g.items.length; i++)
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              height: 2.6,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(100),
                                child: LinearProgressIndicator(
                                  value: i < _index
                                      ? 1
                                      : i == _index
                                          ? _p
                                          : 0,
                                  backgroundColor: Colors.white24,
                                  valueColor:
                                      const AlwaysStoppedAnimation(Colors.white),
                                  minHeight: 2.6,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        AppAvatar(src: user.avatar, size: 36, ring: false),
                        const SizedBox(width: 9),
                        Text(user.username,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 14)),
                        if (g.closeFriendsOnly) ...[
                          const SizedBox(width: 7),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: RzColors.success.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(
                                  color: RzColors.success.withValues(alpha: 0.6)),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.all_inclusive_rounded,
                                    size: 11, color: RzColors.success),
                                SizedBox(width: 3),
                                Text('Close friends',
                                    style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: RzColors.success)),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(width: 8),
                        Text(_ago(story.minutesAgo),
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12)),
                        if (isMine) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black38,
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.visibility_rounded,
                                    size: 12, color: Colors.white70),
                                const SizedBox(width: 4),
                                Text('${story.views}',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        ],
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.more_horiz_rounded,
                              color: Colors.white),
                          onPressed: () => _storyOptions(context),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded,
                              color: Colors.white),
                          onPressed: () => context.pop(),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),

                  // Stickers overlay (top-of-bottom zone)
                  if (story.stickers.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          for (var si = 0; si < story.stickers.length; si++)
                            _StickerView(
                              sticker: story.stickers[si],
                              sliderVal: _sliderVal,
                              votedIndex: _votedIndex,
                              onSlider: (v) {
                                setState(() => _sliderVal = v);
                                // v4.4.0: slider answers reach the owner
                                // (debounced by drag; the last value wins).
                                if (RzSync.I.attached) {
                                  RzSync.I.sendStoryVote(
                                    ownerId: widget.userId,
                                    storyId: story.id,
                                    stickerIdx: si,
                                    slider: (v * 100).round(),
                                  );
                                }
                              },
                              onVote: (i) => _castVote(story, si, i),
                              onRemind: () => _remindCountdown(story.id),
                              onAsk: (text) => _answerQuestion(story.id, text),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),

                  // Reply + reactions
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 44,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color: Colors.black38,
                              borderRadius: BorderRadius.circular(100),
                              border:
                                  Border.all(color: Colors.white30, width: 1),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _reply,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 13.5),
                                    decoration: const InputDecoration(
                                      hintText: 'Reply to story…',
                                      hintStyle:
                                          TextStyle(color: Colors.white54),
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.send_rounded,
                                      size: 18, color: Colors.white),
                                  onPressed: _replyToStory,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        _ReactBtn(emoji: '🔥', onTap: () => _react('🔥')),
                        _ReactBtn(emoji: '😍', onTap: () => _react('😍')),
                        _ReactBtn(emoji: '😂', onTap: () => _react('😂')),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Music badge — plays REAL uploaded audio when it matches
            if (story.music != null)
              Positioned(
                right: 14,
                top: MediaQuery.of(context).padding.top + 52,
                child: GestureDetector(
                  onTap: () => _playStoryMusic(story.music!, audioPath: story.audioPath),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.black38,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.music_note_rounded,
                            size: 13, color: Colors.white),
                        const SizedBox(width: 5),
                        Text(story.music!,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _ago(int mins) {
    if (mins < 60) return '${mins}m';
    return '${mins ~/ 60}h';
  }

  /// Apply the framing the author captured in the composer (pinch zoom
  /// + drag). No-op for unframed media.
  Widget _framed(StoryItem story, Widget child) {
    if (story.mediaScale == 1.0 && story.mediaDx == 0 && story.mediaDy == 0) {
      return child;
    }
    return ClipRect(
      child: Transform.translate(
        offset: Offset(story.mediaDx, story.mediaDy),
        child: Transform.scale(scale: story.mediaScale, child: child),
      ),
    );
  }

  void _replyToStory() async {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    _reply.clear();
    final story = _group!.items[_index];
    // Reuse the existing thread with this user (never duplicate).
    final convId =
        ref.read(chatRepoProvider).ensureDirectConversation(widget.userId);
    final msg = Message(
      id: 'm_${DateTime.now().microsecondsSinceEpoch}',
      senderId: ref.read(meProvider).id,
      // Share-type reply QUOTES the story (media attached) instead of
      // sending a bare text line that lost its context.
      type: MessageType.share,
      text: '↩️ Replied to your story\n"$text"',
      media: story.media,
      minutesAgo: 0,
      status: MessageStatus.sent,
    );
    await ref.read(chatRepoProvider).sendMessage(convId, msg, DisappearAfter.off);
    if (mounted) snackbar(context, 'Reply sent to ${ref.read(userByIdProvider(widget.userId)).username} 💬');
  }

  void _react(String emoji) async {
    final story = _group!.items[_index];
    // Reuse the existing thread with this user (never duplicate).
    final convId =
        ref.read(chatRepoProvider).ensureDirectConversation(widget.userId);
    final msg = Message(
      id: 'm_${DateTime.now().microsecondsSinceEpoch}',
      senderId: ref.read(meProvider).id,
      // Reaction also quotes the story it belongs to.
      type: MessageType.share,
      text: '$emoji ↩️ Replied to your story',
      media: story.media,
      minutesAgo: 0,
      status: MessageStatus.sent,
    );
    await ref.read(chatRepoProvider).sendMessage(convId, msg, DisappearAfter.off);
    if (mounted) snackbar(context, 'You reacted $emoji — sent as DM 💬');
  }

  void _storyOptions(BuildContext context) {
    final isMine = widget.userId == ref.read(meProvider).id;
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isMine) ...[
              ListTile(
                leading: const Icon(Icons.visibility_outlined),
                title: Text('Seen by ${_seenCount()} people',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.textPrimary)),
                subtitle: Text(_seenSubtitle(),
                    style: const TextStyle(
                        fontSize: 11, color: RzColors.textTertiary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _seenBySheet(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.all_inclusive_rounded,
                    color: RzColors.success),
                title: Text(
                    _group!.closeFriendsOnly
                        ? 'Share to Everyone'
                        : 'Share to Close Friends',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.textPrimary)),
                subtitle: Text(
                    _group!.closeFriendsOnly
                        ? 'Your story is currently Close-Friends only'
                        : 'Only people in your Close Friends list will see it',
                    style: const TextStyle(
                        fontSize: 11, color: RzColors.textTertiary)),
                onTap: () {
                  // REAL privacy flip on MY OWN story group — persists on
                  // the group so the tray filters accordingly.
                  final toClose = !_group!.closeFriendsOnly;
                  ref
                      .read(storiesRepoProvider)
                      .setGroupCloseFriends(widget.userId, toClose);
                  _group =
                      ref.read(storiesRepoProvider).groupOf(widget.userId);
                  ref.read(storyTrayProvider.notifier).refresh();
                  if (mounted) setState(() {});
                  Navigator.pop(ctx);
                  snackbar(
                      context,
                      toClose
                          ? 'Story visible to Close Friends only ✅'
                          : 'Story is now public 🌍');
                },
              ),
              ListTile(
                leading: const Icon(Icons.bookmark_border_rounded,
                    color: RzColors.textPrimary),
                title: Text('Save to highlights',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.textPrimary)),
                onTap: () {
                  Navigator.pop(ctx);
                  _saveHighlight(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined,
                    color: RzColors.textPrimary),
                title: Text('Archive story',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.textPrimary)),
                onTap: () {
                  final story = _group!.items[_index];
                  ref.read(storiesRepoProvider).archiveStory(story.id);
                  _afterStoryRemoved();
                  Navigator.pop(ctx);
                  snackbar(context, 'Story archived 📦 — see Archive screen');
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: RzColors.danger),
                title: Text('Delete story',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.danger)),
                onTap: () {
                  final story = _group!.items[_index];
                  ref.read(storiesRepoProvider).deleteStory(story.id);
                  _afterStoryRemoved();
                  Navigator.pop(ctx);
                  snackbar(context, 'Story deleted');
                },
              ),
            ] else ...[
              ListTile(
                leading: const Icon(Icons.all_inclusive_rounded,
                    color: RzColors.success),
                title: Text('Add to Close Friends',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.textPrimary)),
                onTap: () async {
                  await ref
                      .read(socialRepoProvider)
                      .setCloseFriend(widget.userId, true);
                  if (ctx.mounted) Navigator.pop(ctx);
                  snackbar(context, 'Added to Close Friends ✨');
                },
              ),
              ListTile(
                leading: Icon(
                    ref.read(mutedStoryUsersProvider).contains(widget.userId)
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    color: RzColors.textPrimary),
                title: Text(
                    ref.read(mutedStoryUsersProvider).contains(widget.userId)
                        ? 'Unmute story'
                        : 'Mute story',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.textPrimary)),
                subtitle: Text(
                    ref.read(mutedStoryUsersProvider).contains(widget.userId)
                        ? 'Their stories will show in your tray again'
                        : 'Hide their stories from your story tray',
                    style: const TextStyle(
                        fontSize: 11, color: RzColors.textTertiary)),
                onTap: () {
                  _toggleStoryMute(widget.userId);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(Icons.link_rounded),
                title: Text('Copy story link',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.textPrimary)),
                onTap: () {
                  Clipboard.setData(ClipboardData(
                      text: 'Open FLAREX KING → Stories → ${widget.userId}'));
                  Navigator.pop(ctx);
                  snackbar(context, 'Link copied 🔗');
                },
              ),
              ListTile(
                leading: const Icon(Icons.flag_outlined,
                    color: RzColors.danger),
                title: Text('Report',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14,
                        color: RzColors.danger)),
                onTap: () {
                  ref
                      .read(socialRepoProvider)
                      .report(widget.userId, 'Inappropriate story');
                  Navigator.pop(ctx);
                  snackbar(context, 'Report saved 🛡️ — mute/block available on their profile');
                },
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Honest seen-count: prefer recorded viewer names; fall back to the raw
  /// view counter (which also includes untracked views).
  int _seenCount() {
    final s = _group!.items[_index];
    return s.viewers.isNotEmpty ? s.viewers.length : s.views;
  }

  String _seenSubtitle() {
    final s = _group!.items[_index];
    if (s.viewers.isNotEmpty) {
      return s.views > s.viewers.length
          ? '${s.viewers.length} viewers · +${s.views - s.viewers.length} untracked views'
          : '${s.viewers.length} viewers';
    }
    return '${s.views} views · viewer names not recorded yet';
  }

  /// Mute / unmute another user's stories — REAL persisted state; the tray
  /// already filters muted users out.
  void _toggleStoryMute(String userId) {
    final muted = {...ref.read(mutedStoryUsersProvider)};
    final wasMuted = muted.contains(userId);
    if (wasMuted) {
      muted.remove(userId);
    } else {
      muted.add(userId);
    }
    ref.read(mutedStoryUsersProvider.notifier).state = muted;
    persistStringSet('rz_muted_stories', muted);
    ref.read(storyTrayProvider.notifier).refresh();
    final name =
        ref.read(userByIdProvider(userId)).username;
    snackbar(context,
        wasMuted ? 'Unmuted @$name — stories back in your tray' : 'Muted @$name — their stories are hidden from your tray 🙈');
  }

  /// Resolve a recorded viewer id to a REAL user (null → skip the row;
  /// we never render a placeholder identity).
  RzUser? _viewerUser(String id) {
    for (final u in DemoData.I.users) {
      if (u.id == id) return u;
    }
    return null;
  }

  /// REAL viewer list — the recorded StoryItem.viewers resolved to users
  /// (own views show as "You").
  void _seenBySheet(BuildContext context) {
    final story = _group!.items[_index];
    final meId = ref.read(meProvider).id;
    final viewers = story.viewers;
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Row(
                children: [
                  Text('Seen by ${_seenCount()}',
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary)),
                  const Spacer(),
                  Text('${story.views} views',
                      style: const TextStyle(
                          fontSize: 11.5, color: RzColors.textTertiary)),
                ],
              ),
            ),
            const Divider(height: 1, color: RzColors.stroke),
            if (viewers.isEmpty)
              Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  'No viewer names recorded yet —\nonly the view count is tracked so far.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 12.5,
                      height: 1.5),
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: [
                    for (final id in viewers)
                      if (_viewerUser(id) case final RzUser viewer)
                        ListTile(
                          leading: ClipOval(
                            child: SizedBox(
                              width: 38,
                              height: 38,
                              child: RzMediaImage(
                                  src: viewer.avatar, fit: BoxFit.cover),
                            ),
                          ),
                          title: Text(
                            viewer.id == meId ? 'You' : viewer.username,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: RzColors.textPrimary),
                          ),
                          trailing: viewer.id == meId
                              ? null
                              : const Icon(Icons.chevron_right_rounded,
                                  size: 18, color: RzColors.textTertiary),
                          onTap: viewer.id == meId
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  context.push('/user/${viewer.id}');
                                },
                        ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// REAL highlight: names it, snapshots your current live stories into it.
  void _saveHighlight(BuildContext sheetCtx) {
    final ctl = TextEditingController(text: 'My story');
    showDialog<bool>(
      context: sheetCtx,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1D1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('New highlight',
            style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
              hintText: 'Highlight name',
              hintStyle: TextStyle(color: Colors.white38)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: const Text('Save')),
        ],
      ),
    ).then((ok) {
      if (ok != true) return;
      final created =
          ref.read(storiesRepoProvider).createHighlight(ctl.text.trim());
      ref.read(usersVersionProvider.notifier).state++;
      snackbar(sheetCtx,
          created ? 'Saved to highlights ⭐' : 'No live stories to highlight',
          error: !created);
    });
  }
}

// ── Text story backdrop ──────────────────────────────────────────────
class _TextStoryBackdrop extends StatelessWidget {
  final ColorToken token;
  final String text;

  const _TextStoryBackdrop({required this.token, required this.text});

  static const _map = {
    ColorToken.violet: [Color(0xFF7C3AED), Color(0xFF2E1065)],
    ColorToken.pink: [Color(0xFFEC4899), Color(0xFF500724)],
    ColorToken.amber: [Color(0xFFF59E0B), Color(0xFF451A03)],
    ColorToken.ocean: [Color(0xFF0EA5E9), Color(0xFF082F49)],
    ColorToken.forest: [Color(0xFF10B981), Color(0xFF022C22)],
    ColorToken.midnight: [Color(0xFF334155), Color(0xFF020617)],
  };

  @override
  Widget build(BuildContext context) {
    final colors = _map[token]!;
    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.3),
          radius: 1.4,
          colors: colors,
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(44),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: ReelzoTheme.fontFamily,
          fontSize: 30,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          height: 1.4,
          letterSpacing: -0.4,
        ),
      ),
    );
  }
}

// ── Interactive stickers ─────────────────────────────────────────────

/// Resolve a mention sticker's username to a REAL FLAREX KING user and open
/// their profile; unknown names get an honest snackbar, never a dead tap.
void _openMention(BuildContext context, String mention) {
  final uname = mention.replaceAll('@', '').trim().toLowerCase();
  for (final u in DemoData.I.users) {
    if (u.username.toLowerCase() == uname) {
      context.push('/user/${u.id}');
      return;
    }
  }
  snackbar(context, 'No FLAREX KING user named "@${mention.replaceAll('@', '')}"');
}

class _StickerView extends StatelessWidget {
  final StorySticker sticker;
  final double sliderVal;
  final int? votedIndex;
  final ValueChanged<double> onSlider;
  final ValueChanged<int> onVote;
  final VoidCallback onRemind;
  final ValueChanged<String> onAsk;

  const _StickerView({
    required this.sticker,
    required this.sliderVal,
    required this.votedIndex,
    required this.onSlider,
    required this.onVote,
    required this.onRemind,
    required this.onAsk,
  });

  @override
  Widget build(BuildContext context) {
    switch (sticker.type) {
      case StoryStickerType.poll:
        return _PollCard(
          question: sticker.question,
          options: sticker.options,
          votes: sticker.votes,
          votedIndex: votedIndex,
          onVote: onVote,
        );
      case StoryStickerType.quiz:
        return _QuizCard(
          question: sticker.question,
          options: sticker.options,
          votes: sticker.votes,
          votedIndex: votedIndex,
          onVote: onVote,
        );
      case StoryStickerType.emojiSlider:
        return _SliderCard(
          question: sticker.question,
          emoji: sticker.emoji,
          value: sliderVal,
          onSlider: onSlider,
        );
      case StoryStickerType.countdown:
        return _CountdownCard(
            question: sticker.question,
            ends: sticker.countdownEnds,
            onRemind: onRemind);
      case StoryStickerType.link:
        return _LinkChip(link: sticker.link);
      case StoryStickerType.location:
        return _InfoChip(
            icon: Icons.location_on_rounded, label: sticker.location);
      case StoryStickerType.mention:
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _openMention(context, sticker.mention),
          child: _InfoChip(
              icon: Icons.alternate_email_rounded, label: '@${sticker.mention}'),
        );
      case StoryStickerType.question:
        return _QuestionBox(question: sticker.question, onSend: onAsk);
      case StoryStickerType.addYours:
        return _AddYoursCard(question: sticker.question);
      case StoryStickerType.gif:
        return _GifChip(text: sticker.question);
    }
  }
}

class _PollCard extends StatelessWidget {
  final String question;
  final List<String> options;
  final Map<String, int> votes;
  final int? votedIndex;
  final ValueChanged<int> onVote;

  const _PollCard({
    required this.question,
    required this.options,
    required this.votes,
    required this.votedIndex,
    required this.onVote,
  });

  @override
  Widget build(BuildContext context) {
    final total =
        votes.values.fold<int>(0, (a, b) => a + b) + (votedIndex != null ? 1 : 0);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black45,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(question,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5)),
          const SizedBox(height: 10),
          for (var i = 0; i < options.length; i++)
            GestureDetector(
              onTap: () => onVote(i),
              child: Container(
                margin: const EdgeInsets.only(bottom: 7),
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: votedIndex == i ? RzColors.brandGradient : null,
                  color: votedIndex == i ? null : Colors.white12,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Stack(
                  children: [
                    if (votedIndex != null && total > 0)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor:
                              ((votes[options[i]] ?? 0) + (votedIndex == i ? 1 : 0)) /
                                  total,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white12,
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    Center(
                      child: Text(
                        votedIndex == null
                            ? options[i]
                            : '${options[i]}  ·  ${(((votes[options[i]] ?? 0) + (votedIndex == i ? 1 : 0)) * 100 / total).round()}%',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (votedIndex != null)
            Text('$total votes',
                style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
        ],
      ),
    );
  }
}

class _QuizCard extends StatelessWidget {
  final String question;
  final List<String> options;
  final Map<String, int> votes;
  final int? votedIndex;
  final ValueChanged<int> onVote;

  const _QuizCard({
    required this.question,
    required this.options,
    required this.votes,
    required this.votedIndex,
    required this.onVote,
  });

  @override
  Widget build(BuildContext context) {
    final answered = votedIndex != null;
    final total = votes.values.fold<int>(0, (a, b) => a + b);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black45,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        children: [
          Text('quiz · $question',
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < options.length; i++)
                GestureDetector(
                  onTap: answered ? null : () => onVote(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      gradient: votedIndex == i ? RzColors.brandGradient : null,
                      color: (votedIndex == i) ? null : Colors.white12,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      answered
                          ? '${options[i]} · ${total == 0 ? (votedIndex == i ? 100 : 0) : (((votes[options[i]] ?? 0) * 100) / total).round()}%'
                          : options[i],
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12),
                    ),
                  ),
                ),
            ],
          ),
          if (answered) ...[
            const SizedBox(height: 8),
            Text(
              'Your pick is locked in — $total vote${total == 1 ? '' : 's'} so far',
              style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w700,
                  fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _SliderCard extends StatelessWidget {
  final String question;
  final String emoji;
  final double value;
  final ValueChanged<double> onSlider;

  const _SliderCard({
    required this.question,
    required this.emoji,
    required this.value,
    required this.onSlider,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black45,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        children: [
          Text(question,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5)),
          Slider(
            value: value,
            onChanged: onSlider,
            activeColor: RzColors.brandPink,
          ),
          Text(
            emoji + ('🔥' * (1 + (value * 3).round())),
            style: const TextStyle(fontSize: 22),
          ),
        ],
      ),
    );
  }
}

class _CountdownCard extends StatefulWidget {
  final String question;
  final DateTime? ends;
  final VoidCallback onRemind;

  const _CountdownCard(
      {required this.question, required this.ends, required this.onRemind});

  @override
  State<_CountdownCard> createState() => _CountdownCardState();
}

class _CountdownCardState extends State<_CountdownCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String get _remaining {
    final end = widget.ends;
    if (end == null) return '-- : -- : -- : --';
    var d = end.difference(DateTime.now());
    if (d.isNegative) d = Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inDays)} : ${two(d.inHours % 24)} : '
        '${two(d.inMinutes % 60)} : ${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final over =
        widget.ends != null && widget.ends!.isBefore(DateTime.now());
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: RzColors.brandGradient,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.timer_outlined, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.question,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5)),
              const SizedBox(height: 2),
              Text(over ? 'ENDED 🎉' : _remaining,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      letterSpacing: 1.4)),
            ],
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: widget.onRemind,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Text('Remind me',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkChip extends StatelessWidget {
  final String link;

  const _LinkChip({required this.link});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        try {
          final ok = await launchUrl(Uri.parse(link),
              mode: LaunchMode.externalApplication);
          if (!ok) snackbar(context, 'Could not open link', error: true);
        } catch (_) {
          snackbar(context, 'Could not open link', error: true);
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black45,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.link_rounded, size: 15, color: Colors.white),
            const SizedBox(width: 8),
            Text(link,
                style: const TextStyle(
                    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(width: 6),
            const Icon(Icons.open_in_new_rounded, size: 13, color: Colors.white54),
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.black45,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 7),
          Text(label,
              style: const TextStyle(
                  color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _QuestionBox extends StatefulWidget {
  final String question;
  final ValueChanged<String> onSend;

  const _QuestionBox({required this.question, required this.onSend});

  @override
  State<_QuestionBox> createState() => _QuestionBoxState();
}

class _QuestionBoxState extends State<_QuestionBox> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black45,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.question,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white12,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctl,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: const InputDecoration(
                      hintText: 'Type your answer…',
                      hintStyle:
                          TextStyle(color: Colors.white54, fontSize: 12),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.send_rounded,
                      size: 15, color: Colors.white),
                  onPressed: () {
                    if (_ctl.text.trim().isEmpty) return;
                    widget.onSend(_ctl.text.trim());
                    _ctl.clear();
                    snackbar(context, 'Sent 💬');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddYoursCard extends StatelessWidget {
  final String question;

  const _AddYoursCard({required this.question});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/story-create'),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.black45,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          children: [
            Text(question,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5)),
            const SizedBox(height: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                gradient: RzColors.brandGradient,
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Text('Add yours ✨',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }
}

class _GifChip extends StatelessWidget {
  final String text;

  const _GifChip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white12,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.gif_box_rounded, size: 22, color: Colors.white),
          const SizedBox(width: 8),
          Text(text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _ReactBtn extends StatelessWidget {
  final String emoji;
  final VoidCallback onTap;

  const _ReactBtn({required this.emoji, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        margin: const EdgeInsets.only(left: 6),
        decoration: BoxDecoration(
          color: Colors.black38,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white24),
        ),
        alignment: Alignment.center,
        child: Text(emoji, style: const TextStyle(fontSize: 19)),
      ),
    );
  }
}
