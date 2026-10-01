import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/media_picker.dart';
import '../../core/utils/audio_selection.dart';
import '../../widgets/rz_media.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../models/reel_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/reels_providers.dart';
import '../../widgets/gradient_button.dart';
import '../../core/router/app_router.dart';

/// Reel editor — trim, filters, text overlay, stickers, voiceover,
/// cover picker, caption with hashtags, collab invite, share.
class ReelEditorScreen extends ConsumerStatefulWidget {
  const ReelEditorScreen({super.key});

  @override
  ConsumerState<ReelEditorScreen> createState() => _ReelEditorScreenState();
}

class _ReelEditorScreenState extends ConsumerState<ReelEditorScreen> {
  final _caption = TextEditingController();
  final _location = TextEditingController();
  int _filter = 0;
  String? _music;
  String? _musicPath; // REAL audio file (uploaded track)
  String? _cover;
  String? _collab;
  String? _collabUserId; // resolved user id behind the _collab username
  MediaPick? _draft; // the REAL captured/picked video or photo
  bool _posting = false;

  // REAL TRIM — the video draft's own preview controller provides the true
  // duration; the RangeSlider picks a ≥1s window; the preview LOOPS inside
  // the window and the published reel enforces the same window.
  VideoPlayerController? _previewCtl;
  bool _previewFailed = false;
  int _durationMs = 0; // real video duration (0 = no video / not loaded)
  int _trimStartMs = 0;
  int _trimEndMs = 0; // full range counts as untrimmed on publish
  bool _previewPlaying = false;
  bool _jumping = false; // guards duplicate window-loop seeks

  bool get _isVideoDraft => _draft?.isVideo == true;
  bool get _canTrim =>
      _isVideoDraft && !_previewFailed && _durationMs > 1000;

  @override
  void initState() {
    super.initState();
    // Inherit music picked on the camera screen + the captured/picked draft.
    final camAudio = ref.read(cameraMusicProvider);
    if (camAudio != null) {
      final sel = PickedAudio.decode(camAudio);
      _music = sel.title;
      _musicPath = sel.path;
    }
    final draft = ref.read(reelDraftProvider);
    _draft = draft;
    if (draft != null && !draft.isVideo) _cover = draft.path;
    // For video drafts the poster stays a demo cover (thumbnails for local
    // videos need frame extraction); the reel itself plays the REAL video.
    _initPreview(); // real video preview + real duration for the trim UI
  }

  static const _filters = [
    'Original', 'Cinematic', 'Vivid', 'Faded', 'Noir', 'Sunset', 'Frost',
  ];
  static const _filterColors = [
    Colors.transparent,
    Color(0x2200BFA5),
    Color(0x33F59E0B),
    Color(0x339CA3AF),
    Color(0x44000000),
    Color(0x33F97316),
    Color(0x2260A5FA),
  ];
  static const _covers = [
    'assets/demo/reels/reel_01.png',
    'assets/demo/reels/reel_02.png',
    'assets/demo/reels/reel_03.png',
    'assets/demo/reels/reel_04.png',
  ];

  @override
  void dispose() {
    _caption.dispose();
    _location.dispose();
    if (_previewCtl != null) {
      _previewCtl!.removeListener(_onPreviewTick);
      _previewCtl!.dispose();
    }
    super.dispose();
  }

  // ── REAL TRIM + video preview ────────────────────────────────────

  /// Build the video draft's own preview controller — the source of truth
  /// for the trim UI's duration. File check first: a vanished recording
  /// fails honestly instead of hanging the editor on a dead init.
  Future<void> _initPreview() async {
    final d = _draft;
    if (d == null || !d.isVideo) return;
    final file = File(d.path);
    if (!file.existsSync()) {
      if (mounted) setState(() => _previewFailed = true);
      return;
    }
    final ctl = VideoPlayerController.file(file);
    _previewCtl = ctl;
    try {
      await ctl.initialize();
    } catch (_) {
      if (mounted) setState(() => _previewFailed = true);
      return;
    }
    if (!mounted || _previewCtl != ctl) {
      await ctl.dispose();
      return;
    }
    ctl.addListener(_onPreviewTick);
    await ctl.setLooping(false); // the trim window does the looping
    setState(() {
      _durationMs = ctl.value.duration.inMilliseconds;
      _trimStartMs = 0;
      _trimEndMs = _durationMs;
    });
    await ctl.play();
    if (mounted) setState(() => _previewPlaying = true);
  }

  /// Position listener — the preview loops INSIDE the trim window: the
  /// moment playback crosses trimEnd it jumps back to trimStart and keeps
  /// rolling (exactly what the published reel will do in the feed).
  void _onPreviewTick() {
    final ctl = _previewCtl;
    if (ctl == null || !mounted || !ctl.value.isInitialized || _jumping) {
      return;
    }
    if (ctl.value.position.inMilliseconds >= _trimEndMs &&
        _trimEndMs > _trimStartMs) {
      _jumpToWindowStart(resume: _previewPlaying);
    }
  }

  Future<void> _jumpToWindowStart({required bool resume}) async {
    final ctl = _previewCtl;
    if (ctl == null || _jumping) return;
    _jumping = true;
    await ctl.seekTo(Duration(milliseconds: _trimStartMs));
    if (resume) {
      await ctl.play();
      if (mounted) setState(() => _previewPlaying = true);
    }
    _jumping = false;
  }

  /// 'Preview trim' — plays from trimStart, loops within the window.
  Future<void> _togglePreviewTrim() async {
    final ctl = _previewCtl;
    if (ctl == null || !ctl.value.isInitialized) return;
    if (_previewPlaying) {
      await ctl.pause();
      if (mounted) setState(() => _previewPlaying = false);
      return;
    }
    // Start INSIDE the window when the playhead sits outside it.
    final pos = ctl.value.position.inMilliseconds;
    if (pos < _trimStartMs || pos >= _trimEndMs) {
      await _jumpToWindowStart(resume: false);
    }
    await ctl.play();
    if (mounted) setState(() => _previewPlaying = true);
  }

  /// RangeSlider change — enforces a 1-second minimum window and drags the
  /// preview playhead back inside the window while it's rolling.
  void _onTrimChanged(RangeValues v) {
    if (_durationMs <= 0) return;
    const minWindow = 1000;
    var s = v.start.round().clamp(0, _durationMs);
    var e = v.end.round().clamp(0, _durationMs);
    if (e - s < minWindow) {
      if (s != _trimStartMs) {
        s = (e - minWindow).clamp(0, _durationMs); // start moved — pin end
      } else {
        e = (s + minWindow).clamp(0, _durationMs); // end moved — pin start
      }
    }
    setState(() {
      _trimStartMs = s;
      _trimEndMs = e;
    });
    final ctl = _previewCtl;
    if (ctl != null && ctl.value.isInitialized && _previewPlaying) {
      final pos = ctl.value.position.inMilliseconds;
      if (pos < s || pos >= e) _jumpToWindowStart(resume: true);
    }
  }

  String _fmtMs(int ms) {
    final s = (ms / 1000).round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// The video draft plays for real; photos (and unloaded/failed videos)
  /// keep the poster view.
  Widget _videoPreview() {
    final ctl = _previewCtl;
    if (!_isVideoDraft ||
        _previewFailed ||
        ctl == null ||
        !ctl.value.isInitialized) {
      return RzMediaImage(src: _cover ?? _covers.first,
          fit: BoxFit.contain, showVideoBadge: true);
    }
    return ClipRect(
      child: Center(
        child: AspectRatio(
          aspectRatio: ctl.value.aspectRatio,
          child: VideoPlayer(ctl),
        ),
      ),
    );
  }

  /// REAL collab invite — type an existing username, resolve it to a user
  /// id. Tapping the button again cancels the pending invite.
  Future<void> _inviteCollab() async {
    if (_collab != null) {
      setState(() {
        _collab = null;
        _collabUserId = null;
      });
      return;
    }
    final ctl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: RzColors.backgroundElev,
        title: const Text('Invite a collaborator',
            style: TextStyle(
                color: RzColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          style: const TextStyle(color: RzColors.textPrimary),
          decoration: const InputDecoration(
            hintText: '@username',
            hintStyle: TextStyle(color: RzColors.textTertiary),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: const Text('Invite',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    final uname = name.replaceAll('@', '').trim();
    String? matchId;
    String? matchName;
    for (final u in DemoData.I.users) {
      if (u.username.toLowerCase() == uname.toLowerCase()) {
        matchId = u.id;
        matchName = u.username;
        break;
      }
    }
    if (!mounted) return;
    if (matchId == null) {
      snackbar(context, 'No FLAREX KING user named "@$uname"', error: true);
      return;
    }
    setState(() {
      _collab = matchName;
      _collabUserId = matchId;
    });
  }

  Future<void> _post() async {
    setState(() => _posting = true);
    // Parse #hashtags from the caption.
    final hashtags = RegExp(r'#\w+')
        .allMatches(_caption.text)
        .map((m) => m.group(0)!.substring(1))
        .toList();
    // REAL remix credit — resolve the original post (or reel), tag its
    // author in the caption and publish flagged as a remix.
    final remixOf = ref.read(remixOfProvider);
    var caption = _caption.text.trim().isEmpty
        ? '✨ New reel'
        : _caption.text.trim();
    if (remixOf != null) {
      String? authorId;
      for (final p in DemoData.I.posts) {
        if (p.id == remixOf) {
          authorId = p.userId;
          break;
        }
      }
      if (authorId == null) {
        for (final r in DemoData.I.reels) {
          if (r.id == remixOf) {
            authorId = r.userId;
            break;
          }
        }
      }
      if (authorId != null) {
        caption +=
            '\n\n⟳ Remix of @${DemoData.I.userById(authorId).username}';
      }
    }
    // Create through the repository so the reel lands in DemoData →
    // profile grid, feeds and RzStore autosave all pick it up.
    final created = ref.read(contentRepoProvider).createReel(
          caption: caption,
          cover: _cover ?? _covers.first,
          videoUrl: _draft?.isVideo == true ? _draft!.path : null,
          location: _location.text.trim(),
          music: _music,
          audioPath: _musicPath,
          hashtags: hashtags,
          collabUserId: _collabUserId,
          isRemix: remixOf != null,
        );
    // REAL TRIM: stamp the window onto the created reel (the repo has no
    // trim params). A full-range / zero selection publishes 0/0 = untrimmed.
    Reel reel = created;
    final untrimmed = !_canTrim ||
        (_trimStartMs <= 0 && _trimEndMs >= _durationMs) ||
        _trimEndMs - _trimStartMs < 1000;
    if (!untrimmed) {
      reel = created.copyWith(
          trimStartMs: _trimStartMs, trimEndMs: _trimEndMs);
      // The repo inserted the untrimmed instance — swap in the stamped one
      // so DemoData (and every feed/refresh) carries the trim window.
      final idx =
          DemoData.I.reels.indexWhere((x) => x.id == created.id);
      if (idx >= 0) DemoData.I.reels[idx] = reel;
    }
    await Future.delayed(const Duration(milliseconds: 900));
    // ORDER MATTERS: refresh first (re-sorts by fresh-first), then pin the
    // new reel at index 0, then open the Reels tab ON it — the reel starts
    // playing the moment you land (it used to be sorted to the bottom and
    // look like "upload worked but nothing plays").
    ref.read(reelsProvider.notifier).refresh();
    ref.read(reelsProvider.notifier).addReel(reel);
    ref.read(activeReelIndexProvider.notifier).state = 0;
    ref.read(cameraMusicProvider.notifier).state = null;
    ref.read(reelDraftProvider.notifier).state = null;
    ref.read(remixOfProvider.notifier).state = null; // remix consumed
    if (mounted) {
      context.go('/reels');
      snackbar(context, 'Reel shared — now playing 🎬');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: Colors.white, size: 26),
                    onPressed: () => context.pop(),
                  ),
                  const Text('New reel',
                      style: TextStyle(
                          color: Colors.white,
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.group_add_rounded,
                        color: Colors.white),
                    onPressed: _inviteCollab,
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded,
                        color: Colors.white),
                    onSelected: (v) {
                      if (v == 'save') {
                        if (_draft == null) {
                          snackbar(context,
                              'Nothing to save yet — capture something first');
                          return;
                        }
                        // REAL draft: a persisted blob (RzStore autosave)
                        // that the Scheduled & drafts screen can publish
                        // or delete — not just an in-memory pointer.
                        DemoData.I.reelDrafts.insert(0, {
                          'media': _draft!.path,
                          'cover': _cover ?? _covers.first,
                          'caption': _caption.text.trim(),
                          'music': _music,
                          'audioPath': _musicPath,
                          'minutesAgo': 0,
                          'savedAtMs': DateTime.now().millisecondsSinceEpoch,
                        });
                        ref.read(reelDraftProvider.notifier).state = _draft;
                        snackbar(context,
                            'Draft saved — Creator ▸ Scheduled & drafts');
                      } else if (v == 'discard') {
                        ref.read(reelDraftProvider.notifier).state = null;
                        context.pop();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'save', child: Text('Save draft')),
                      PopupMenuItem(
                          value: 'discard', child: Text('Discard draft')),
                    ],
                  ),
                ],
              ),
            ),
            if (_collab != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: RzColors.brandViolet.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: RzColors.brandViolet.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.group_add_rounded,
                        size: 15, color: RzColors.accent),
                    const SizedBox(width: 8),
                    Text('Collab with @$_collab — invite pending',
                        style: const TextStyle(
                            color: RzColors.accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),

            // Preview — a video draft PLAYS for real (and the trim window
            // loops live); photos keep the poster view.
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColorFiltered(
                    colorFilter: ColorFilter.mode(
                        _filterColors[_filter], BlendMode.overlay),
                    child: _videoPreview(),
                  ),
                ],
              ),
            ),

            // Tools
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Filters
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _filters.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => GestureDetector(
                        onTap: () => setState(() => _filter = i),
                        child: AnimatedContainer(
                          duration: RzTheme.fast,
                          padding:
                              const EdgeInsets.symmetric(horizontal: 13),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _filter == i
                                ? Colors.white
                                : Colors.white10,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(_filters[i],
                              style: TextStyle(
                                  color: _filter == i
                                      ? Colors.black
                                      : Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Trim timeline — REAL: a ≥1s RangeSlider over the
                  // video's true duration (from the preview controller).
                  // The preview loops inside the window; the published
                  // reel enforces the same window during playback.
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text('Trim',
                              style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700)),
                          const Spacer(),
                          if (_canTrim) ...[
                            Text(
                                '${_fmtMs(_trimStartMs)} – ${_fmtMs(_trimEndMs)} · ${_fmtMs(_durationMs)}',
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 10)),
                            const SizedBox(width: 10),
                            GestureDetector(
                              onTap: _togglePreviewTrim,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: _previewPlaying
                                      ? Colors.white24
                                      : Colors.white10,
                                  borderRadius:
                                      BorderRadius.circular(100),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                        _previewPlaying
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded,
                                        size: 13,
                                        color: Colors.white),
                                    const SizedBox(width: 4),
                                    Text(
                                        _previewPlaying
                                            ? 'Pause'
                                            : 'Preview trim',
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight:
                                                FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 30,
                        child: Stack(
                          children: [
                            // filmstrip
                            Row(
                              children: [
                                for (final c in _covers)
                                  Expanded(
                                    child: Image.asset(c, fit: BoxFit.cover),
                                  ),
                              ],
                            ),
                            if (_canTrim)
                              ColorFiltered(
                                colorFilter: const ColorFilter.mode(
                                    Color(0x99000000), BlendMode.srcATop),
                                child: Row(
                                  children: [
                                    if (_trimStartMs > 0)
                                      Expanded(
                                        flex: _trimStartMs,
                                        child:
                                            Container(color: Colors.black),
                                      ),
                                    Expanded(
                                      flex: (_trimEndMs - _trimStartMs)
                                          .clamp(1, _durationMs),
                                      child: Container(),
                                    ),
                                    if (_durationMs - _trimEndMs > 0)
                                      Expanded(
                                        flex: _durationMs - _trimEndMs,
                                        child:
                                            Container(color: Colors.black),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_canTrim)
                        RangeSlider(
                          values: RangeValues(_trimStartMs.toDouble(),
                              _trimEndMs.toDouble()),
                          min: 0,
                          max: _durationMs.toDouble(),
                          divisions: _durationMs,
                          activeColor: RzColors.brandPink,
                          onChanged: _onTrimChanged,
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 6),
                          child: Text(
                            _previewFailed
                                ? 'Video preview unavailable — the file may be gone'
                                : _isVideoDraft
                                    ? 'Reading video…'
                                    : 'Trim works on video reels — capture or pick a video first.',
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 10),
                          ),
                        ),
                    ],
                  ),

                  // Tools row — only tools that REALLY do something.
                  // (Voiceover / Text / Stickers were toast-only and have
                  // been removed: honest UI > dead buttons.)
                  Row(
                    children: [
                      _Tool(
                        icon: Icons.music_note_rounded,
                        label: _music == null ? 'Music' : 'Audio ✓',
                        active: _music != null,
                        onTap: () async {
                          final raw =
                              await context.push<String>('/music-picker');
                          if (!mounted) return;
                          if (raw == null) return;
                          final sel = PickedAudio.decode(raw);
                          setState(() {
                            _music = sel.title;
                            _musicPath = sel.path;
                          });
                        },
                      ),
                      _Tool(
                        icon: Icons.image_outlined,
                        label: 'Cover',
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            backgroundColor: RzColors.backgroundElev,
                            builder: (_) => SafeArea(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Choose cover',
                                        style: TextStyle(
                                            fontFamily:
                                                ReelzoTheme.fontFamily,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: RzColors.textPrimary)),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        GestureDetector(
                                          onTap: () async {
                                            final pick = await RzMediaPicker
                                                .pickWithSheet(context,
                                                    recordVideo: true);
                                            if (pick != null && mounted) {
                                              setState(
                                                  () => _cover = pick.path);
                                              Navigator.pop(context);
                                            }
                                          },
                                          child: Container(
                                            margin: const EdgeInsets.only(
                                                right: 10),
                                            width: 62,
                                            height: 96,
                                            decoration: BoxDecoration(
                                              color: RzColors.surface,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                  color: RzColors.accent),
                                            ),
                                            child: const Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(Icons.add_photo_alternate_outlined,
                                                    color: RzColors.accent,
                                                    size: 20),
                                                SizedBox(height: 4),
                                                Text('Gallery',
                                                    style: TextStyle(
                                                        color: RzColors
                                                            .textSecondary,
                                                        fontSize: 9)),
                                              ],
                                            ),
                                          ),
                                        ),
                                        for (var i = 0; i < _covers.length; i++)
                                          GestureDetector(
                                            onTap: () {
                                              setState(() =>
                                                  _cover = _covers[i]);
                                              Navigator.pop(context);
                                            },
                                            child: Container(
                                              margin: const EdgeInsets.only(
                                                  right: 10),
                                              width: 62,
                                              height: 96,
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: _cover ==
                                                        _covers[i]
                                                    ? Border.all(
                                                        color: RzColors
                                                            .brandPink,
                                                        width: 2.5)
                                                    : null,
                                              ),
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: Image.asset(
                                                    _covers[i],
                                                    fit: BoxFit.cover),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Caption + location
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _caption,
                          maxLines: 1,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13),
                          decoration: const InputDecoration(
                            hintText: 'Caption · #hashtags',
                            hintStyle: TextStyle(color: Colors.white38),
                            filled: true,
                            fillColor: Colors.white10,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _location,
                          maxLines: 1,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13),
                          decoration: const InputDecoration(
                            hintText: '📍 Location',
                            hintStyle: TextStyle(color: Colors.white38),
                            filled: true,
                            fillColor: Colors.white10,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  GradientButton(
                    label: 'Share reel',
                    height: 48,
                    loading: _posting,
                    onPressed: _posting ? null : _post,
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _Tool({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: active ? RzColors.brandGradient : null,
                color: active ? null : Colors.white10,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon,
                  color: active ? Colors.white : Colors.white70, size: 20),
            ),
            const SizedBox(height: 4),
            Text(label,
                maxLines: 1,
                style: TextStyle(
                    color: active ? Colors.white : Colors.white60,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
