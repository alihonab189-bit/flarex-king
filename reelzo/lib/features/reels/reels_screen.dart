import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:video_player/video_player.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/audio_selection.dart';
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_data.dart';
import '../../models/reel_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/music_providers.dart';
import '../../providers/reels_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/ken_burns.dart';
import '../../widgets/rz_media.dart';
import '../../widgets/rz_video_player.dart';
import '../social/audio_detail_screen.dart';
import '../social/share_sheet.dart';
import 'reel_ads.dart';
import '../../core/router/app_router.dart';

/// Full-screen vertical reels feed — snap paging, gesture like,
/// spinning audio disc, engagement rail, follow button, mute.
class ReelsScreen extends ConsumerStatefulWidget {
  const ReelsScreen({super.key});

  @override
  ConsumerState<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends ConsumerState<ReelsScreen> {
  // Deep-link aware: opens on the reel requested via [activeReelIndexProvider]
  // (set by e.g. the audio-detail grid) — otherwise reel #0.
  late final _pc = PageController(initialPage: _startIndex());
  bool _showHeart = false;
  late int _active = _startIndex();
  // REAL view counting — each reel is counted at most once per session.
  final _counted = <String>{};

  int _startIndex() {
    final reels = ref.read(reelsProvider);
    final t = ref.read(activeReelIndexProvider);
    if (reels.isNotEmpty && t > 0 && t < reels.length) return t;
    return 0;
  }

  @override
  void initState() {
    super.initState();
    // Count the reel that is visible on arrival.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _countView(_active);
    });
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _countView(int i) {
    final reels = ref.read(reelsProvider);
    if (i < 0 || i >= reels.length) return;
    final r = reels[i];
    // Sponsored placements are not stored in the content repo — counting
    // them would crash the mutation. Views for ads are ad-metrics only.
    if (r.isSponsored) return;
    if (_counted.add(r.id)) {
      ref.read(reelsProvider.notifier).watch(r.id);
    }
  }

  void _onPageChanged(int i) {
    setState(() => _active = i);
    ref.read(activeReelIndexProvider.notifier).state = i;
    _countView(i);
  }

  void _like(Reel r, {bool burst = false}) {
    // Double-tap behaves like the post card: if not liked, like + burst;
    // if already liked, just the burst animation (never un-likes).
    if (!(burst && r.liked)) {
      ref.read(reelsProvider.notifier).toggleLike(r.id);
    }
    if (burst && !_showHeart) {
      setState(() => _showHeart = true);
      Future.delayed(const Duration(milliseconds: 650), () {
        if (mounted) setState(() => _showHeart = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reels = ref.watch(reelsProvider);
    final muted = ref.watch(reelMutedProvider);

    // An external deep-link (audio-detail grid) moved the target index —
    // follow it. Our own onPageChanged writes the same value back, so the
    // guard keeps swiping smooth.
    ref.listen(activeReelIndexProvider, (prev, next) {
      if (next != _active && next >= 0 && next < reels.length && _pc.hasClients) {
        _pc.jumpToPage(next);
      }
    });

    return Scaffold(
      backgroundColor: Colors.black,
      extendBody: true,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pc,
            scrollDirection: Axis.vertical,
            // Pre-build the neighbor page (cover only — its player stays
            // lazy) so the next reel appears INSTANTLY on swipe.
            allowImplicitScrolling: true,
            itemCount: reels.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, i) => reels[i].isSponsored
                ? SponsoredReelPage(
                    key: ValueKey(reels[i].id),
                    reel: reels[i],
                    isActive: i == _active,
                  )
                : _ReelPage(
                    reel: reels[i],
                    isActive: i == _active,
                    muted: muted,
                    onLike: (burst) => _like(reels[i], burst: burst),
                    onOpenComments: () => _openComments(context, reels[i]),
                  ),
          ),
          // Heart burst
          IgnorePointer(
            child: Center(
              child: AnimatedOpacity(
                opacity: _showHeart ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: AnimatedScale(
                  scale: _showHeart ? 1 : 0.4,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.elasticOut,
                  child: const Icon(Icons.favorite_rounded,
                      size: 110, color: Colors.white70),
                ),
              ),
            ),
          ),
          // Top bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  ShaderMask(
                    shaderCallback: (b) =>
                        RzColors.brandTriGradient.createShader(b),
                    child: const Text('Reels',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: -0.6)),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded,
                      color: Colors.white70),
                  const Spacer(),
                  IconButton(
                    onPressed: () {
                      ref.read(reelMutedProvider.notifier).state = !muted;
                    },
                    icon: Icon(
                      muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  IconButton(
                    onPressed: () => context.push('/camera'),
                    icon: const Icon(Icons.photo_camera_outlined,
                        color: Colors.white, size: 25),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openComments(BuildContext context, Reel r) {
    // Full-screen comments page — keyed by reel id ('reel_<id>').
    context.push('/comments/reel_${r.id}');
  }
}

class _ReelPage extends ConsumerStatefulWidget {
  final Reel reel;
  final bool isActive;
  final bool muted;
  final ValueChanged<bool> onLike;
  final VoidCallback onOpenComments;

  const _ReelPage({
    required this.reel,
    required this.isActive,
    required this.muted,
    required this.onLike,
    required this.onOpenComments,
  });

  @override
  ConsumerState<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends ConsumerState<_ReelPage> {
  AudioPlayer? _musicPlayer;
  bool _musicPlaying = false;
  // TRUE when the attached track failed to play — the clip then plays its
  // OWN sound instead of staying silent (fixes reel✅+audio❌).
  bool _musicFailed = false;
  // One play ATTEMPT per activation — without this the build→retry loop
  // re-failed forever on a broken track (and never retried on return).
  bool _triedMusic = false;
  // Caption link spans (#tag / @name) — recognizers are rebuilt only when
  // the caption changes and disposed with the state (no leaks).
  final _tapGestures = <TapGestureRecognizer>[];
  String? _captionBuilt;
  List<InlineSpan>? _captionSpans;

  Reel get reel => widget.reel;
  bool get isActive => widget.isActive;
  bool get muted => widget.muted;
  ValueChanged<bool> get onLike => widget.onLike;
  VoidCallback get onOpenComments => widget.onOpenComments;

  @override
  void dispose() {
    _musicPlayer?.dispose();
    for (final g in _tapGestures) {
      g.dispose();
    }
    super.dispose();
  }

  /// REAL attached-audio playback: an uploaded track plays INSTEAD of the
  /// clip's own sound while this page is the active reel.
  ///
  /// FIX (reel✅+audio❌ / audio✅+reel❌): the track player NO LONGER
  /// requests Android audio focus. Before, the music player and the clip's
  /// ExoPlayer both grabbed focus on the same page — whoever lost went
  /// silent/paused at random (the "sometimes no audio, sometimes no reel"
  /// race). With focus:none the two outputs simply coexist; only the
  /// audible one (the track) is heard, and if the track file fails the
  /// clip UNMUTES and carries the sound itself.
  Future<void> _syncMusic() async {
    final hasTrack = (reel.audioPath ?? '').isNotEmpty;
    if (!hasTrack || !isActive) {
      await _musicPlayer?.stop();
      if (mounted) setState(() => _musicPlaying = false);
      return;
    }
    if (_triedMusic) return; // one attempt per activation — no hot loop
    _triedMusic = true;
    final path = reel.audioPath!;
    // v4.7.0 VAULT-AWARE RESOLVE — bundled tracks are instant; vault://
    // tracks ask the mesh for missing chunks and wait up to 8s; device
    // paths fail only when the file is REALLY gone. The old instant
    // fail-fast showed "audio missing" for chunks that were seconds away.
    final resolved = await resolveAudioToDevicePath(path);
    if (resolved == null) {
      _failMusic();
      return;
    }
    try {
      _musicPlayer ??= AudioPlayer();
      // Focus-free playback — NEVER fight the video's ExoPlayer again.
      await _musicPlayer!.setAudioContext(
          AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
      await _musicPlayer!.play(rzAudioSource(resolved),
          volume: muted ? 0.0 : 1.0);
      // VERIFY playback really started — some failures surface only async.
      await Future.delayed(const Duration(milliseconds: 700));
      if (_musicPlayer?.state != PlayerState.playing) {
        _failMusic();
        return;
      }
      if (mounted) {
        setState(() {
          _musicPlaying = true;
          _musicFailed = false;
        });
      }
    } catch (_) {
      // Track missing/broken → let the clip's own audio take over.
      _failMusic();
    }
  }

  void _failMusic() {
    if (!mounted) return;
    setState(() {
      _musicPlaying = false;
      _musicFailed = true; // the clip UNMUTES — reel is never silent
    });
  }

  @override
  void didUpdateWidget(covariant _ReelPage old) {
    super.didUpdateWidget(old);
    if (old.isActive != widget.isActive) {
      // Re-arm the single attempt when the page goes away, so coming back
      // to this reel gives the track one fresh try.
      if (!widget.isActive) _triedMusic = false;
      _syncMusic();
    } else if (old.muted != widget.muted && _musicPlaying) {
      // Mute toggle must also affect the attached track, not just the clip.
      _musicPlayer?.setVolume(widget.muted ? 0.0 : 1.0);
    }
  }

  /// Caption with REAL tappable '#hashtag' and '@mention' spans —
  /// hashtags open the tag screen, mentions resolve to a FLAREX KING user and
  /// open their profile.
  Widget _captionView() {
    if (reel.caption.isEmpty) return const SizedBox.shrink();
    _buildCaption();
    return RichText(
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4),
        children: _captionSpans,
      ),
    );
  }

  void _buildCaption() {
    if (_captionBuilt == reel.caption && _captionSpans != null) return;
    for (final g in _tapGestures) {
      g.dispose();
    }
    _tapGestures.clear();
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'#[\w]+|@[\w]+');
    var start = 0;
    for (final m in pattern.allMatches(reel.caption)) {
      if (m.start > start) {
        spans.add(
            TextSpan(text: reel.caption.substring(start, m.start)));
      }
      final token = m.group(0)!;
      final recognizer = TapGestureRecognizer();
      recognizer.onTap = () => _openToken(token);
      _tapGestures.add(recognizer);
      spans.add(TextSpan(
        text: token,
        style: const TextStyle(
            color: RzColors.accent,
            fontSize: 13,
            height: 1.4,
            fontWeight: FontWeight.w800),
        recognizer: recognizer,
      ));
      start = m.end;
    }
    if (start < reel.caption.length) {
      spans.add(TextSpan(text: reel.caption.substring(start)));
    }
    _captionBuilt = reel.caption;
    _captionSpans = spans;
  }

  void _openToken(String token) {
    if (token.startsWith('#')) {
      context.push('/hashtag/${token.substring(1)}');
      return;
    }
    final uname = token.substring(1).toLowerCase();
    for (final u in DemoData.I.users) {
      if (u.username.toLowerCase() == uname) {
        context.push('/user/${u.id}');
        return;
      }
    }
    snackbar(context, 'No FLAREX KING user named "$token"');
  }

  /// The reel's video/cover with the SAME color-filter presets the editor
  /// preview applies (reel.filter persists with the reel; 0 = none).
  static const _filterColors = [
    Colors.transparent,
    Color(0x2200BFA5),
    Color(0x33F59E0B),
    Color(0x339CA3AF),
    Color(0x44000000),
    Color(0x33F97316),
    Color(0x2260A5FA),
  ];

  Widget _media() {
    final hasTrack = (reel.audioPath ?? '').isNotEmpty;
    final cover = RzMediaImage(src: reel.cover, fit: BoxFit.cover);
    final base = reel.videoUrl != null && reel.videoUrl!.isNotEmpty
        ? (reel.trimEndMs > 0
            // TRIMMED reel — the playback window [trimStartMs, trimEndMs]
            // is enforced by a player that owns its controller.
            ? _TrimmedReelVideo(
                src: reel.videoUrl!,
                active: isActive,
                muted: !_musicFailed && (muted || hasTrack),
                trimStartMs: reel.trimStartMs,
                trimEndMs: reel.trimEndMs,
                cover: cover,
              )
            : RzVideoPlayer(
                src: reel.videoUrl!,
                active: isActive,
                // With a HEALTHY attached track the music IS the sound — keep
                // the clip silent (they coexist via focus:none, no fighting).
                // If the track failed, the clip unmutes and plays its own audio.
                muted: !_musicFailed && (muted || hasTrack),
                cover: cover,
              ))
        // Photo reel: slow Ken Burns zoom so it feels alive, not a poster.
        : KenBurnsCover(
            active: isActive,
            child: cover,
          );
    final i = reel.filter;
    if (i <= 0 || i >= _filterColors.length) return base;
    return ColorFiltered(
      colorFilter: ColorFilter.mode(_filterColors[i], BlendMode.overlay),
      child: base,
    );
  }

  /// The spinning disc + audio name now open the REAL audio-detail screen
  /// for this sound (the old add-to-story shortcut lived here and was a
  /// wrong affordance for an audio control).
  void _openAudioDetail() {
    openAudioDetailScreen(context, reel: reel);
  }

  @override
  Widget build(BuildContext context) {
    // Kick the track on first activation (active page on arrival).
    if ((reel.audioPath ?? '').isNotEmpty && isActive && !_musicPlaying) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncMusic();
      });
    }
    final user = ref.watch(userByIdProvider(reel.userId));
    final collab = reel.collabUserId != null
        ? ref.watch(userByIdProvider(reel.collabUserId!))
        : null;
    final spinning = _SpinningDisc();

    return GestureDetector(
      onDoubleTap: () => widget.onLike(true),
            child: Stack(
        fit: StackFit.expand,
        children: [
          // ── REAL video playback ──
          // User-recorded reels (file paths) AND network videos play for
          // real with sound; the active page plays, others stay paused.
          // Demo reels (no videoUrl) keep their cover art. The reel's saved
          // color filter (editor presets) overlays the playing video.
          _media(),

          // Scrim
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.12, 0.55, 1],
                colors: [
                  Colors.black38,
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black87,
                ],
              ),
            ),
          ),

          // Remix + collab badges
          if (reel.isRemix || collab != null)
            Positioned(
              top: 60,
              left: 14,
              child: Row(
                children: [
                  if (reel.isRemix) _Badge(icon: Icons.repeat_rounded, label: 'Remix'),
                  if (collab != null) ...[
                    const SizedBox(width: 6),
                    _Badge(icon: Icons.group_add_rounded, label: 'Collab'),
                  ],
                ],
              ),
            ),

          // ── Right rail ──
          Positioned(
            right: 10,
            bottom: 96,
            child: Column(
              children: [
                _RailBtn(
                  icon: reel.liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: reel.liked ? RzColors.brandPink : Colors.white,
                  label: RzFormatters.compact(reel.likes),
                  onTap: () => onLike(false),
                ),
                _RailBtn(
                  icon: Icons.chat_bubble_rounded,
                  color: Colors.white,
                  label: RzFormatters.compact(reel.comments),
                  onTap: onOpenComments,
                ),
                _RailBtn(
                  icon: Icons.repeat_rounded,
                  color: Colors.white,
                  label: RzFormatters.compact(reel.shares),
                  onTap: () {
                    ref.read(contentRepoProvider).shareReel(reel.id);
                    openShareSheet(
                      context,
                      SharedItem(
                        kind: 'reel',
                        id: reel.id,
                        caption: reel.caption,
                        media: reel.cover,
                      ),
                    );
                  },
                ),
                _RailBtn(
                  icon: reel.saved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: reel.saved ? RzColors.brandAmber : Colors.white,
                  label: RzFormatters.compact(reel.saves),
                  onTap: () =>
                      ref.read(reelsProvider.notifier).toggleSave(reel.id),
                ),
                _RailBtn(
                  icon: Icons.more_vert_rounded,
                  color: Colors.white,
                  label: '',
                  onTap: () => _reelOptions(context, ref),
                ),
                GestureDetector(
                  // The disc IS the sound — tapping it opens the audio
                  // detail page (reels using this sound + how to use it).
                  onTap: _openAudioDetail,
                  child: spinning,
                ),
              ],
            ),
          ),

          // ── Bottom info ──
          Positioned(
            left: 14,
            right: 74,
            bottom: 92,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppAvatar(
                        src: user.avatar,
                        size: 34,
                        ring: true,
                        onTap: () => context.push('/user/${user.id}')),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(user.username,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14)),
                    ),
                    if (user.verified) ...[
                      const SizedBox(width: 5),
                      const VerifiedBadge(size: 14),
                    ],
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () => ref
                          .read(socialRepoProvider)
                          .toggleFollow(user.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(100),
                          color: user.isFollowing
                              ? Colors.white24
                              : Colors.transparent,
                          border: Border.all(
                              color: Colors.white, width: 1.3),
                        ),
                        child: Text(
                            user.isFollowing ? 'Following' : 'Follow',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _captionView(),
                if (reel.location.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on_outlined,
                            size: 13, color: Colors.white70),
                        const SizedBox(width: 4),
                        Text(reel.location,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    // Audio name — same affordance as the disc: opens the
                    // audio detail page for this sound.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _openAudioDetail,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            const Icon(Icons.music_note_rounded,
                                size: 14, color: Colors.white),
                            const SizedBox(width: 5),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                  maxWidth: MediaQuery.of(context).size.width *
                                      0.42),
                              child: Text(
                                '${reel.audio.name} · ${reel.audio.artist}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // TRIMMED marker — only when the reel carries a real
                    // trim window (0/0 = untrimmed, chip hidden).
                    if (reel.trimEndMs > 0) ...[
                      const _Badge(
                          icon: Icons.content_cut_rounded, label: 'Trimmed'),
                      const SizedBox(width: 10),
                    ],
                    Text('${RzFormatters.compact(reel.views)} views',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _reelOptions(BuildContext context, WidgetRef ref) {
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
            ListTile(
              leading: const Icon(Icons.save_alt_rounded,
                  color: RzColors.textPrimary),
              title: const Text('Save reel'),
              onTap: () {
                ref.read(reelsProvider.notifier).toggleSave(reel.id);
                Navigator.pop(ctx);
                snackbar(context, 'Reel saved');
              },
            ),
            ListTile(
              leading: const Icon(Icons.repeat_rounded,
                  color: RzColors.textPrimary),
              title: const Text('Remix this reel'),
              onTap: () {
                Navigator.pop(ctx);
                // REAL: the editor credits this reel on publish.
                ref.read(remixOfProvider.notifier).state = reel.id;
                context.push('/camera');
              },
            ),
            ListTile(
              leading: const Icon(Icons.gif_box_outlined,
                  color: RzColors.textPrimary),
              title: const Text('Use this audio'),
              onTap: () {
                Navigator.pop(ctx);
                ref.read(savedSoundsProvider.notifier).save(reel.audio.name);
                snackbar(context, 'Saved to your sounds 🎵');
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.flag_outlined, color: RzColors.danger),
              title: const Text('Report',
                  style: TextStyle(color: RzColors.danger)),
              onTap: () {
                Navigator.pop(ctx);
                ref
                    .read(socialRepoProvider)
                    .report(reel.userId, 'Inappropriate reel');
                snackbar(context, 'Report saved 🛡️');
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _Badge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black38,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _RailBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _RailBtn({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          children: [
            Icon(icon, size: 27, color: color),
            if (label.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(label,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800)),
              ),
          ],
        ),
      ),
    );
  }
}

class _SpinningDisc extends StatefulWidget {
  @override
  State<_SpinningDisc> createState() => _SpinningDiscState();
}

class _SpinningDiscState extends State<_SpinningDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _c,
      child: Container(
        width: 40,
        height: 40,
        margin: const EdgeInsets.only(top: 12),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RzColors.brandTriGradient,
          border: Border.all(color: Colors.white30, width: 2),
        ),
        child: const Icon(Icons.music_note_rounded,
            color: Colors.white, size: 18),
      ),
    );
  }
}

/// TRIM ENFORCEMENT — the shared RzVideoPlayer loops internally at the
/// clip's real end, so it cannot loop INSIDE a trim window. Trimmed reels
/// (trimEndMs > 0) play through this variant instead: it owns the
/// controller, jumps into the window on activation, and the moment
/// playback crosses trimEndMs it seeks back to trimStartMs — a seamless
/// loop that never leaves the trimmed range. Mirrors RzVideoPlayer's
/// hardened semantics (lazy create, immediate mute, honest retry).
class _TrimmedReelVideo extends StatefulWidget {
  final String src; // absolute file path or network url
  final bool active;
  final bool muted;
  final int trimStartMs;
  final int trimEndMs;
  final Widget? cover; // shown while loading / on error

  const _TrimmedReelVideo({
    required this.src,
    required this.active,
    required this.muted,
    required this.trimStartMs,
    required this.trimEndMs,
    this.cover,
  });

  @override
  State<_TrimmedReelVideo> createState() => _TrimmedReelVideoState();
}

class _TrimmedReelVideoState extends State<_TrimmedReelVideo>
    with WidgetsBindingObserver {
  VideoPlayerController? _ctl;
  bool _ready = false;
  bool _failed = false;
  bool _jumping = false; // guards duplicate window-loop seeks
  void Function()? _listener;

  bool get _isFile =>
      widget.src.startsWith('/') || widget.src.startsWith('file://');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _create();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Autoplay survives backgrounding, like the untrimmed player.
    if (state == AppLifecycleState.resumed &&
        widget.active &&
        _ready &&
        _ctl != null) {
      _ctl!.play();
    }
  }

  void _create() {
    setState(() {
      _failed = false;
      _ready = false;
    });
    if (_isFile) {
      final p = widget.src.startsWith('file://')
          ? Uri.parse(widget.src).toFilePath()
          : widget.src;
      // Honest fail-fast when the recording vanished (storage clean etc.).
      if (!File(p).existsSync()) {
        setState(() => _failed = true);
        return;
      }
      _ctl?.dispose();
      _ctl = VideoPlayerController.file(File(p));
    } else {
      _ctl?.dispose();
      _ctl = VideoPlayerController.networkUrl(Uri.parse(widget.src));
    }
    final ctl = _ctl!;
    // The trim window does the looping — no internal full-clip wrap.
    ctl.setLooping(false);
    // Apply mute IMMEDIATELY (even pre-init) — same rule as RzVideoPlayer.
    ctl.setVolume(widget.muted ? 0 : 1);
    _listener = () {
      if (!mounted || _ctl != ctl || !ctl.value.isInitialized || _jumping) {
        return;
      }
      final posMs = ctl.value.position.inMilliseconds;
      if (posMs < widget.trimEndMs) return;
      // Past the window end: mid-playback → loop back seamlessly;
      // completed at/past the end → restart the loop.
      _jumpToWindowStart(ctl, resume: true);
    };
    ctl.addListener(_listener!);
    ctl.initialize().then((_) async {
      if (!mounted || _ctl != ctl) return;
      if (ctl.value.hasError) {
        setState(() => _failed = true);
        return;
      }
      setState(() => _ready = true);
      // Re-assert the CURRENT mute state at the moment of readiness.
      await ctl.setVolume(widget.muted ? 0 : 1);
      if (widget.active) {
        // FIRST play always starts INSIDE the trimmed window.
        await _jumpToWindowStart(ctl, resume: false);
        await ctl.play();
      }
    }).catchError((e) {
      if (mounted && _ctl == ctl) setState(() => _failed = true);
    });
  }

  Future<void> _jumpToWindowStart(
    VideoPlayerController ctl, {
    required bool resume,
  }) async {
    if (_jumping) return;
    _jumping = true;
    final start = widget.trimStartMs.clamp(0, widget.trimEndMs);
    await ctl.seekTo(Duration(milliseconds: start));
    if (resume) await ctl.play();
    _jumping = false;
  }

  @override
  void didUpdateWidget(covariant _TrimmedReelVideo old) {
    super.didUpdateWidget(old);
    if (old.src != widget.src) {
      _create();
      return;
    }
    // Mute toggle applies immediately, even mid-init.
    if (old.muted != widget.muted) {
      _ctl?.setVolume(widget.muted ? 0 : 1);
    }
    if (old.active != widget.active) {
      if (widget.active) {
        if (_ctl == null || _failed) {
          _create();
        } else if (_ready) {
          final ctl = _ctl!;
          // (Re)activation: never resume outside the trimmed window.
          final posMs = ctl.value.position.inMilliseconds;
          if (posMs < widget.trimStartMs || posMs >= widget.trimEndMs) {
            _jumpToWindowStart(ctl, resume: false);
          }
          ctl.play();
        }
      } else {
        _ctl?.pause();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_listener != null) _ctl?.removeListener(_listener!);
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return GestureDetector(
        onTap: _create,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.cover != null) widget.cover! else Container(color: Colors.black),
            Container(
              color: Colors.black45,
              alignment: Alignment.center,
              child: const Text('Can\u2019t play — tap to retry',
                  style: TextStyle(color: Colors.white70, fontSize: 11.5)),
            ),
          ],
        ),
      );
    }
    final ctl = _ctl;
    if (!_ready || ctl == null || !ctl.value.isInitialized) {
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.cover ?? Container(color: Colors.black),
          const Center(
            child: CircularProgressIndicator(
                color: RzColors.accent, strokeWidth: 2.4),
          ),
        ],
      );
    }
    // Same cover-fill scaling as RzVideoPlayer.
    final size = ctl.value.size;
    return ClipRect(
      child: Center(
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: VideoPlayer(ctl),
            ),
          ),
        ),
      ),
    );
  }
}
