import 'dart:async';

import '../../data/demo/demo_data.dart';
import '../../data/services/rz_sync.dart';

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

/// v4.4.0 — real use counts: posts+reels that actually attach the track.
int _realUses(String title) {
  var n = 0;
  for (final p in DemoData.I.posts) {
    if ((p.music ?? '').toLowerCase() == title.toLowerCase()) n++;
  }
  for (final r in DemoData.I.reels) {
    if (r.audio.name.toLowerCase() == title.toLowerCase()) n++;
  }
  return n;
}

/// Music picker — trending sounds + YOUR uploaded tracks. Every trending /
/// discover track ships with REAL bundled audio: tap a tile to hear it and
/// "Use" to attach it to posts, reels and stories (it plays everywhere via
/// the bundled 'asset:' source). Uploading your own audio still works the
/// same — it lands in your library with a real file path. Saved-sound
/// bookmarks are matched back to their bundled track when one exists.
///
/// HONESTY RULE: only selections with a REAL audio source can be attached —
/// bundled tracks (asset:) and uploads (file:) both qualify. A saved-sound
/// name with no matching track stays a bookmark until you find or upload it.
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
  void initState() {
    super.initState();
    // Natural end of ANY preview (bundled track or upload) resets its
    // tile — one subscription instead of one per play (no pile-up).
    _audio.onPlayerComplete.listen((_) {
      if (mounted) {
        _timer?.cancel();
        setState(() {
          playingId = null;
          _beat = 0;
        });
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

  /// REAL playback of a bundled FLAREX KING track. Every demo/trending track
  /// ships inside the APK; AssetSource takes the path WITHOUT the
  /// 'assets/' prefix — exactly what MusicTrack.asset holds.
  Future<void> _playDemo(MusicTrack t) async {
    if (t.asset.isEmpty) {
      if (mounted) rzToast('Could not play "${t.title}"', error: true);
      return;
    }
    try {
      await _audio.stop();
      await _audio.play(AssetSource(t.asset));
      if (!mounted) return;
      setState(() {
        playingId = t.id;
        _beat = 0;
      });
      _startBeat(); // visualizer rides the real audio until it ends
    } catch (_) {
      if (mounted) rzToast('Could not play "${t.title}"', error: true);
    }
  }

  Future<void> _toggleDemo(MusicTrack t) async {
    if (playingId == t.id) {
      await _audio.stop();
      _timer?.cancel();
      setState(() {
        playingId = null;
        _beat = 0;
      });
      return;
    }
    await _playDemo(t);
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

          // Your saved sounds — reels' "Use this audio" saves the NAME here.
          // Names that match a bundled track are REAL again (Use attaches
          // the bundled audio); anything else stays an honest bookmark.
          if (savedSounds.isNotEmpty) ...[
            _SectionTitle('📌 YOUR SAVED SOUNDS'),
            for (final name in savedSounds)
              _SavedSoundRow(
                key: preKey(_isPreselected(name)),
                highlighted: _isPreselected(name),
                name: name,
                match: _matchSavedTrack(name),
                onUse: () {
                  final t = _matchSavedTrack(name);
                  if (t == null) return;
                  _useAudio(PickedAudio(
                      title: '🎵 ${t.title} — ${t.artist}',
                      path: 'asset:${t.asset}'));
                },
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

          // v4.4.0: "TRENDING IN YOUR REGION" claimed region data that
          // does not exist — honest title now.
          _SectionTitle('🔥 FLAREX SOUNDS'),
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
      // v4.4.0 FIX: uploaded tracks stayed device-local file paths —
      // only bundled tracks played on other devices. Uploads now land in
      // the 3GB vault too (vault:// ref travels with every post/reel).
      final vaultRef = await RzSync.I.uploadImageFile(persisted,
          mime: 'audio/mp4');
      await ref.read(uploadedTracksProvider.notifier).add(UploadedTrack(
            id: 'up_${const Uuid().v4().substring(0, 8)}',
            title: name,
            artist: 'You',
            path: vaultRef ?? persisted,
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

  /// Fuzzy-match a saved-sound name back to a bundled MusicTrack. Strips
  /// the '🎵 ' prefix and any ' — artist' suffix, then matches
  /// case-insensitively in EITHER direction (name in title or title in
  /// name). No match = the bookmark stays honest (Use disabled).
  MusicTrack? _matchSavedTrack(String name) {
    var n = name.trim();
    while (n.startsWith('🎵')) {
      n = n.substring(1).trim();
    }
    final dash = n.indexOf('—');
    if (dash > 0) n = n.substring(0, dash).trim();
    if (n.isEmpty) return null;
    final q = n.toLowerCase();
    for (final t in DemoSocial.musicTracks) {
      final title = t.title.toLowerCase();
      if (title.contains(q) || q.contains(title)) return t;
    }
    return null;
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
          // Cover + play — demo tracks now play their REAL bundled audio
          GestureDetector(
            onTap: () => _toggleDemo(t),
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
                // v4.4.0: use counts are REAL (computed from posts that
                // actually attach the track), not invented popularity.
                Text('${t.artist} · ${RzFormatters.compact(_realUses(t.title))} uses · ${t.secs}s',
                    style: const TextStyle(
                        fontSize: 10.5, color: RzColors.textSecondary)),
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
          // REAL Use — bundled tracks carry their audio inside the APK, so
          // they attach to posts/reels/stories just like uploads do.
          GestureDetector(
            onTap: t.asset.isEmpty
                ? null
                : () => _useAudio(PickedAudio(
                    title: '🎵 ${t.title} — ${t.artist}',
                    path: 'asset:${t.asset}')),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                gradient: t.asset.isEmpty ? null : RzColors.brandGradient,
                border: t.asset.isEmpty
                    ? Border.all(color: RzColors.stroke)
                    : null,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text('Use',
                  style: TextStyle(
                      color: t.asset.isEmpty
                          ? RzColors.textTertiary
                          : Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}


/// A saved-sound bookmark row. When the name matches a bundled track the
/// Use pill is REAL (attaches the bundled audio); otherwise it stays a
/// disabled bookmark that says exactly what it is — no fake attachment.
class _SavedSoundRow extends StatelessWidget {
  final String name;
  final MusicTrack? match;
  final VoidCallback onUse;
  final bool highlighted;

  const _SavedSoundRow({
    super.key,
    required this.name,
    required this.match,
    required this.onUse,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = match;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: highlighted ? RzColors.accent : RzColors.stroke),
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
                Text(
                    t != null
                        ? '${t.artist} · ${t.secs}s — tap Use'
                        : 'Sound bookmark — find or upload the track to use it',
                    style: const TextStyle(
                        fontSize: 9.5, color: RzColors.textTertiary)),
              ],
            ),
          ),
          GestureDetector(
            onTap: t == null ? null : onUse,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                gradient: t != null ? RzColors.brandGradient : null,
                border: t == null ? Border.all(color: RzColors.stroke) : null,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text('Use',
                  style: TextStyle(
                      color: t != null
                          ? Colors.white
                          : RzColors.textTertiary,
                      fontSize: 12,
                      fontWeight: FontWeight.w800)),
            ),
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
