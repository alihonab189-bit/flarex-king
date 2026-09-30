import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/rz_permissions.dart';
import '../../core/utils/rz_toast.dart';
import '../../data/demo/demo_social.dart';
import '../../providers/music_providers.dart';
import '../../core/router/app_router.dart';
import 'package:uuid/uuid.dart';
import '../../core/utils/media_picker.dart';
import '../../core/utils/audio_selection.dart';

/// Music picker — trending sounds + YOUR uploaded tracks. Upload any audio
/// file from the device; it lands in your library and can be attached to
/// posts, reels and stories.
///
/// HONESTY RULE: only tracks with a REAL audio file path can be attached —
/// demo/trending tracks and saved sound names are preview-only.
/// [trackName] (optional) pre-highlights + scrolls to a matching track.
class MusicPickerScreen extends ConsumerStatefulWidget {
  final String? trackName;

  const MusicPickerScreen({super.key, this.trackName});

  @override
  ConsumerState<MusicPickerScreen> createState() => _MusicPickerScreenState();
}

class _MusicPickerScreenState extends ConsumerState<MusicPickerScreen> {
  String? playingId;
  Timer? _timer;
  int _beat = 0;
  // REAL local search across trending + uploaded tracks.
  final _search = TextEditingController();
  String _query = '';
  // REAL audio playback for uploaded tracks (audioplayers).
  final AudioPlayer _audio = AudioPlayer();
  // Optional preselect ([MusicPickerScreen.trackName]): highlight + scroll.
  final GlobalKey _preselectKey = GlobalKey();
  bool _scrolledToPreselect = false;
  int _preselectTries = 0;

  List<UploadedTrack> get uploads {
    ref.watch(uploadedTracksProvider);
    return ref.read(uploadedTracksProvider);
  }

  bool _hits(String title, String artist) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        artist.toLowerCase().contains(q);
  }

  /// Does this track match the optional [MusicPickerScreen.trackName]
  /// preselect (e.g. opened for a specific sound from an audio page)?
  bool get _hasPreselect => (widget.trackName ?? '').trim().isNotEmpty;

  bool _isPreselected(String title) {
    final q = widget.trackName?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return false;
    return title.toLowerCase().contains(q);
  }

  /// One-shot scroll to the preselected track once its tile is on screen.
  /// Lazy list children only exist once built, so retry a few times.
  void _scrollToPreselect() {
    if (_scrolledToPreselect || !_hasPreselect || _preselectTries > 20) return;
    _preselectTries++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _scrolledToPreselect) return;
      final c = _preselectKey.currentContext;
      if (c != null) {
        Scrollable.ensureVisible(c,
            duration: const Duration(milliseconds: 350), alignment: 0.25);
        _scrolledToPreselect = true;
      } else {
        setState(() {}); // retry next frame (bounded by _preselectTries)
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    _audio.dispose();
    super.dispose();
  }

  void _startBeat() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 180), (t) {
      if (!mounted) return t.cancel();
      setState(() => _beat = (_beat + 1) % 16);
    });
  }

  /// REAL playback of a user-uploaded audio file.
  Future<void> _playUpload(UploadedTrack t) async {
    try {
      await _audio.stop();
      await _audio.play(DeviceFileSource(t.path));
      setState(() {
        playingId = t.id;
        _beat = 0;
      });
      _startBeat();
      _audio.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            playingId = null;
            _beat = 0;
          });
        }
      });
    } catch (_) {
      if (mounted) {
        rzToast('Could not play "${t.title}"', error: true);
      }
    }
  }

  Future<void> _toggleUpload(UploadedTrack t) async {
    if (playingId == t.id) {
      await _audio.stop();
      _timer?.cancel();
      setState(() {
        playingId = null;
        _beat = 0;
      });
      return;
    }
    await _playUpload(t);
  }

  void _toggleDemo(String id) {
    _timer?.cancel();
    if (playingId == id) {
      setState(() {
        playingId = null;
        _beat = 0;
      });
      return;
    }
    setState(() => playingId = id);
    _startBeat();
  }

  @override
  Widget build(BuildContext context) {
    final tracks = DemoSocial.musicTracks;
    final trending = tracks
        .where((t) => t.trending && _hits(t.title, t.artist))
        .toList();
    final rest = tracks
        .where((t) => !t.trending && _hits(t.title, t.artist))
        .toList();
    final visibleUploads =
        uploads.where((t) => _hits(t.title, t.artist)).toList();
    final savedSounds = ref.watch(savedSoundsProvider);

    // Preselect highlight goes to the FIRST matching tile (uploads →
    // saved sounds → trending → discover), matching the list order.
    var preAssigned = false;
    GlobalKey? preKey(bool matches) {
      if (preAssigned || !matches) return null;
      preAssigned = true;
      return _preselectKey;
    }

    _scrollToPreselect();

    return Scaffold(
      appBar: AppBar(title: const Text('Add music')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // Upload from device — the answer to "music comes from where?"
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: GestureDetector(
              onTap: _uploadAudio,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: RzColors.brandTint(0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: RzColors.brandViolet.withValues(alpha: 0.4)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.upload_file_rounded,
                        color: RzColors.accent, size: 26),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Upload music from your device',
                              style: TextStyle(
                                  color: RzColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900)),
                          SizedBox(height: 2),
                          Text('MP3 · M4A · WAV — saved to your library',
                              style: TextStyle(
                                  color: RzColors.textTertiary,
                                  fontSize: 10.5)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded,
                        color: RzColors.textTertiary),
                  ],
                ),
              ),
            ),
          ),
          // Your uploads — tap the tile to PREVIEW the real audio file.
          if (visibleUploads.isNotEmpty) ...[
            _SectionTitle('🎧 YOUR UPLOADS — TAP TO PLAY'),
            for (final t in visibleUploads)
              _UploadTile(
                key: preKey(_isPreselected(t.title)),
                highlighted: _isPreselected(t.title),
                title: t.title,
                isPlaying: playingId == t.id,
                beat: _beat,
                onPlay: () => _toggleUpload(t),
                onUse: () => _useAudio(PickedAudio(title: '🎵 ${t.title} (your upload)', path: t.path)),
                onDelete: () {
                  if (playingId == t.id) {
                    _audio.stop();
                    _timer?.cancel();
                    playingId = null;
                  }
                  ref.read(uploadedTracksProvider.notifier).remove(t.id);
                },
              ),
          ],

          // Your saved sounds — reels' "Use this audio" saves here.
          // HONEST: these are NAME bookmarks without a real audio file, so
          // Use is disabled — upload your own track to attach real audio.
          if (savedSounds.isNotEmpty) ...[
            _SectionTitle('📌 YOUR SAVED SOUNDS'),
            for (final name in savedSounds)
              Container(
                key: preKey(_isPreselected(name)),
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: RzColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: _isPreselected(name)
                          ? RzColors.accent
                          : RzColors.stroke),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.bookmark_rounded,
                        size: 20, color: RzColors.brandPink),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: RzColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          const Text(
                              'Preview only — upload your own to use it',
                              style: TextStyle(
                                  fontSize: 9.5,
                                  color: RzColors.textTertiary)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        border: Border.all(color: RzColors.stroke),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text('Use',
                          style: TextStyle(
                              color: RzColors.textTertiary,
                              fontSize: 12,
                              fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
          ],

          // REAL search — filters trending + uploads as you type.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: RzColors.stroke),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded,
                      size: 19, color: RzColors.textTertiary),
                  const SizedBox(width: 9),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (v) => setState(() => _query = v),
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13,
                          color: RzColors.textPrimary),
                      decoration: const InputDecoration(
                        hintText: 'Search songs, artists, sounds',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_query.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                      child: const Icon(Icons.close_rounded,
                          size: 17, color: RzColors.textTertiary),
                    ),
                ],
              ),
            ),
          ),

          _SectionTitle('🔥 TRENDING IN YOUR REGION'),
          for (final t in trending)
            _Track(t, preKey: preKey(_isPreselected(t.title))),
          _SectionTitle('DISCOVER MORE'),
          for (final t in rest)
            _Track(t, preKey: preKey(_isPreselected(t.title))),
          if (_query.trim().isNotEmpty &&
              trending.isEmpty &&
              rest.isEmpty &&
              visibleUploads.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: Text('No results for "${_query.trim()}"',
                  style: const TextStyle(
                      fontSize: 12.5, color: RzColors.textSecondary)),
            ),
        ],
      ),
    );
  }

  Future<void> _uploadAudio() async {
    // Storage gate for Android ≤ 12 (system file picker on 13+).
    if (!await RzPermissions.ensurePhotos()) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac'],
      );
      final file = result?.files.single;
      if (file == null || file.path == null) return;
      final name = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      final persisted = await RzMediaPicker.saveAudio(file.path!);
      await ref.read(uploadedTracksProvider.notifier).add(UploadedTrack(
            id: 'up_${const Uuid().v4().substring(0, 8)}',
            title: name,
            artist: 'You',
            path: persisted,
            addedAtMs: DateTime.now().millisecondsSinceEpoch,
          ));
      if (mounted) {
        snackbar(context, '"$name" added to your library 🎵');
      }
    } catch (_) {
      if (mounted) {
        snackbar(context, 'Could not import that audio file', error: true);
      }
    }
  }

  void _useAudio(PickedAudio sel) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(content: Text('${sel.title} added')));
    context.pop(sel.encode());
  }

  Widget _SectionTitle(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Text(s,
            style: const TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: RzColors.textTertiary)),
      );

  Widget _Track(MusicTrack t, {GlobalKey? preKey}) {
    final isPlaying = playingId == t.id;
    final pre = _isPreselected(t.title);
    return Container(
      key: preKey,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isPlaying
            ? RzColors.brandViolet.withValues(alpha: 0.10)
            : RzColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: pre
                ? RzColors.accent
                : isPlaying
                    ? RzColors.brandViolet.withValues(alpha: 0.4)
                    : RzColors.stroke),
      ),
      child: Row(
        children: [
          // Cover + play (demo tracks animate the visualizer)
          GestureDetector(
            onTap: () => _toggleDemo(t.id),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: RzColors.brandTriGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(t.title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                    ),
                    if (t.trending) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.trending_up_rounded,
                          size: 13, color: RzColors.brandPink),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text('${t.artist} · ${RzFormatters.compact(t.uses)} reels · ${t.secs}s',
                    style: const TextStyle(
                        fontSize: 10.5, color: RzColors.textSecondary)),
                // HONEST: demo/trending tracks have no real audio file.
                const SizedBox(height: 2),
                const Text('Preview only — upload your own to use it',
                    style: TextStyle(
                        fontSize: 9.5, color: RzColors.textTertiary)),
                const SizedBox(height: 8),
                // Waveform
                SizedBox(
                  height: 22,
                  child: Row(
                    children: List.generate(t.waves.length, (i) {
                      final active = isPlaying && i <= _beat;
                      final h = 6.0 + t.waves[i] * 16.0;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        width: 3,
                        margin: const EdgeInsets.only(right: 3),
                        height: active ? h * 1.25 : h,
                        decoration: BoxDecoration(
                          color: active
                              ? RzColors.accent
                              : RzColors.textTertiary.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Disabled Use — demo tracks carry no REAL audio file, so they
          // can't be attached to posts/reels/stories (upload instead).
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              border: Border.all(color: RzColors.stroke),
              borderRadius: BorderRadius.circular(100),
            ),
            child: const Text('Use',
                style: TextStyle(
                    color: RzColors.textTertiary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}


class _UploadTile extends StatelessWidget {
  final String title;
  final bool isPlaying;
  final int beat;
  final bool highlighted;
  final VoidCallback onPlay;
  final VoidCallback onUse;
  final VoidCallback onDelete;

  const _UploadTile({
    super.key,
    required this.title,
    required this.isPlaying,
    required this.beat,
    required this.onPlay,
    required this.onUse,
    required this.onDelete,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RzColors.brandViolet.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: highlighted
                ? RzColors.accent
                : RzColors.brandViolet.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          // REAL play/pause of the uploaded audio file.
          GestureDetector(
            onTap: onPlay,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: RzColors.brandTriGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: RzColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800)),
          ),
          GestureDetector(
            onTap: onDelete,
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(Icons.delete_outline_rounded,
                  size: 19, color: RzColors.textTertiary),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onUse,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                gradient: RzColors.brandGradient,
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Text('Use',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}
