import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/media_picker.dart';
import '../../core/utils/audio_selection.dart';
import '../../models/story_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/stories_providers.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/rz_media.dart';
import '../../widgets/rz_video_player.dart';
import '../../core/router/app_router.dart';

/// Story composer — text story with color themes, music, close-friends
/// privacy, poll/countdown stickers quick-add.
class StoryCreateScreen extends ConsumerStatefulWidget {
  const StoryCreateScreen({super.key});

  @override
  ConsumerState<StoryCreateScreen> createState() => _StoryCreateScreenState();
}

class _StoryCreateScreenState extends ConsumerState<StoryCreateScreen> {
  final _text = TextEditingController();
  ColorToken _color = ColorToken.violet;
  String? _music;
  String? _musicPath; // REAL audio file (uploaded track)
  bool _closeFriendsOnly = false;
  bool _posting = false;
  MediaPick? _photo; // real gallery/camera photo OR video → story
  final List<StorySticker> _stickers = [];

  // ── Media framing (Instagram-style): pinch to make the photo/video
  // bigger or smaller, drag to reposition, double-tap to reset. Saved
  // with the story so the viewer shows the exact same framing.
  double _mScale = 1.0;
  Offset _mOffset = Offset.zero;
  double? _startScale;
  Offset? _startFocal;
  Offset? _startOff;

  void _resetFraming() {
    _mScale = 1.0;
    _mOffset = Offset.zero;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    if (_text.text.trim().isEmpty && _photo == null) {
      snackbar(context, 'Add a photo, video or some text first ✨',
          error: true);
      return;
    }
    setState(() => _posting = true);
    final isVideo = _photo?.isVideo == true;
    final item = StoryItem(
      id: 'st_${DateTime.now().millisecondsSinceEpoch}',
      type: isVideo
          ? StoryType.video
          : _photo != null
              ? StoryType.photo
              : StoryType.text,
      media: _photo?.path,
      text: _photo != null ? (_text.text.trim().isEmpty ? null : _text.text.trim()) : _text.text.trim(),
      color: _color,
      music: _music,
      audioPath: _musicPath,
      minutesAgo: 0,
      stickers: List.of(_stickers), // REAL interactive stickers
      mediaScale: _photo != null ? _mScale : 1.0,
      mediaDx: _photo != null ? _mOffset.dx : 0,
      mediaDy: _photo != null ? _mOffset.dy : 0,
    );
    try {
      // REAL privacy: the close-friends flag persists on the story group,
      // so the tray only shows it to close friends (or the owner).
      await ref
          .read(storiesRepoProvider)
          .addStory(item, closeFriendsOnly: _closeFriendsOnly);
      ref.read(storyTrayProvider.notifier).refresh();
      if (mounted) {
        context.pop();
        snackbar(context, 'Story posted — disappears in 24h ✨');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _posting = false);
        snackbar(context, 'Could not post the story — try again',
            error: true);
      }
    }
  }

  // ── REAL sticker builders ────────────────────────────────────────────
  Future<void> _addPollSticker() async {
    final q = TextEditingController(text: 'Poll time?');
    final o1 = TextEditingController(text: 'Yes 🔥');
    final o2 = TextEditingController(text: 'No 💤');
    final ok = await _stickerDialog(
      title: 'Poll sticker',
      fields: {'Question': q, 'Option 1': o1, 'Option 2': o2},
    );
    if (ok != true) return;
    if (o1.text.trim().isEmpty || o2.text.trim().isEmpty) return;
    setState(() => _stickers.add(StorySticker(
          type: StoryStickerType.poll,
          question: q.text.trim(),
          options: [o1.text.trim(), o2.text.trim()],
          votes: {o1.text.trim(): 0, o2.text.trim(): 0},
        )));
  }

  Future<void> _addQuizSticker() async {
    final q = TextEditingController(text: 'Best phone brand?');
    final o1 = TextEditingController(text: 'Apple');
    final o2 = TextEditingController(text: 'Android');
    final ok = await _stickerDialog(
      title: 'Quiz sticker',
      fields: {'Question': q, 'Option 1': o1, 'Option 2': o2},
    );
    if (ok != true) return;
    if (o1.text.trim().isEmpty || o2.text.trim().isEmpty) return;
    setState(() => _stickers.add(StorySticker(
          type: StoryStickerType.quiz,
          question: q.text.trim(),
          options: [o1.text.trim(), o2.text.trim()],
          votes: const {},
        )));
  }

  Future<void> _addCountdownSticker() async {
    final t = TextEditingController(text: 'Launching soon');
    final h = TextEditingController(text: '24');
    final ok = await _stickerDialog(
      title: 'Countdown sticker',
      fields: {'Title': t, 'Ends in (hours)': h},
    );
    if (ok != true) return;
    final hours = int.tryParse(h.text.trim()) ?? 24;
    setState(() => _stickers.add(StorySticker(
          type: StoryStickerType.countdown,
          question: t.text.trim(),
          countdownEnds: DateTime.now().add(Duration(hours: hours)),
        )));
  }

  Future<void> _addQuestionSticker() async {
    final t = TextEditingController(text: 'Ask me anything!');
    final ok = await _stickerDialog(title: 'Question box', fields: {'Prompt': t});
    if (ok != true) return;
    setState(() => _stickers.add(StorySticker(
          type: StoryStickerType.question,
          question: t.text.trim(),
        )));
  }

  Future<void> _addLinkSticker() async {
    final t = TextEditingController();
    final ok = await _stickerDialog(
        title: 'Link sticker',
        fields: {'URL (https://…)': t});
    if (ok != true) return;
    final url = t.text.trim();
    if (url.isEmpty || !url.startsWith('http')) {
      snackbar(context, 'Enter a valid https link', error: true);
      return;
    }
    setState(() => _stickers.add(StorySticker(
          type: StoryStickerType.link,
          link: url,
          question: url.replaceFirst(RegExp(r'https?://(www\.)?'), ''),
        )));
  }

  /// Shared dialog with text fields (dark themed, keyboard-safe).
  Future<bool?> _stickerDialog({
    required String title,
    required Map<String, TextEditingController> fields,
    Widget? extra,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1D1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in fields.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: e.value,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                  decoration: InputDecoration(
                    labelText: e.key,
                    labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.white24)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF8B5CF6))),
                  ),
                ),
              ),
            if (extra != null) extra,
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add sticker')),
        ],
      ),
    );
  }

  /// Music from the REAL library (uploads carry the real audio file).
  Future<void> _pickMusic() async {
    final raw = await context.push<String>('/music-picker');
    if (raw != null && raw.isNotEmpty) {
      final sel = PickedAudio.decode(raw);
      setState(() {
        _music = sel.title;
        _musicPath = sel.path;
      });
    }
  }

  Future<void> _pickPhoto({required bool camera}) async {
    final pick = await RzMediaPicker.photo(
        source: camera ? ImageSource.camera : ImageSource.gallery);
    if (pick != null) {
      setState(() {
        _photo = pick;
        _resetFraming();
      });
    }
  }

  /// Video story — from gallery or camera recording (REAL files).
  Future<void> _pickVideo({required bool camera}) async {
    final pick = await RzMediaPicker.video(
        source: camera ? ImageSource.camera : ImageSource.gallery);
    if (pick != null) {
      setState(() {
        _photo = pick;
        _resetFraming();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Media layer: pinch-to-zoom + drag-to-move (small ↔ big) ──
          if (_photo != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (d) {
                _startScale = _mScale;
                _startFocal = d.focalPoint;
                _startOff = _mOffset;
              },
              onScaleUpdate: (d) {
                setState(() {
                  _mScale = ((_startScale ?? 1.0) * d.scale)
                      .clamp(0.5, 5.0);
                  if (_startFocal != null && d.pointerCount > 1 ||
                      (_startFocal != null && d.scale == 1.0)) {
                    _mOffset = (_startOff ?? Offset.zero) +
                        (d.focalPoint - _startFocal!);
                  }
                });
              },
              onDoubleTapDown: (d) {},
              onDoubleTap: () =>
                  setState(() => _resetFraming()),
              child: ClipRect(
                child: Transform.translate(
                  offset: _mOffset,
                  child: Transform.scale(
                    scale: _mScale,
                    child: SizedBox.expand(
                      child: _photo!.isVideo
                          ? RzVideoPlayer(
                              src: _photo!.path,
                              active: true,
                              cover: const _Backdrop(
                                  token: ColorToken.midnight),
                            )
                          : RzMediaImage(
                              src: _photo!.path, fit: BoxFit.cover),
                    ),
                  ),
                ),
              ),
            )
          else
            _Backdrop(token: _color),
          SafeArea(
            child: Column(
              children: [
                // Top bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white),
                        onPressed: () => context.pop(),
                      ),
                      const Spacer(),
                      // Privacy selector
                      GestureDetector(
                        onTap: () =>
                            setState(() => _closeFriendsOnly = !_closeFriendsOnly),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: _closeFriendsOnly
                                ? RzColors.success.withValues(alpha: 0.25)
                                : Colors.black38,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                                color: _closeFriendsOnly
                                    ? RzColors.success
                                    : Colors.white30),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _closeFriendsOnly
                                    ? Icons.all_inclusive_rounded
                                    : Icons.public_rounded,
                                size: 15,
                                color: _closeFriendsOnly
                                    ? RzColors.success
                                    : Colors.white,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _closeFriendsOnly ? 'Close friends' : 'Public',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _post,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: RzColors.brandGradient,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: _posting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white))
                              : const Text('Share',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5)),
                        ),
                      ),
                    ],
                  ),
                ),

                // Text area
                Expanded(
                  child: Stack(
                    children: [
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 36),
                          child: TextField(
                            controller: _text,
                            maxLines: null,
                            textAlign: TextAlign.center,
                            autofocus: _photo == null,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 27,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.4,
                                letterSpacing: -0.4),
                            decoration: const InputDecoration(
                              hintText: 'Type something…',
                              hintStyle: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                      ),
                      // Framing hint — how to make the media small/big.
                      if (_photo != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 12,
                          child: IgnorePointer(
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black38,
                                  borderRadius: BorderRadius.circular(100),
                                  border:
                                      Border.all(color: Colors.white24),
                                ),
                                child: const Text(
                                  'Pinch to resize · Drag to move · Double-tap reset',
                                  style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Bottom tools
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  decoration: const BoxDecoration(
                    color: Colors.black38,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Column(
                    children: [
                      // Media source row — REAL gallery & camera (photo+video)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _ToolChip(
                            icon: Icons.photo_library_outlined,
                            label: 'Photo',
                            onTap: () => _pickPhoto(camera: false),
                          ),
                          const SizedBox(width: 10),
                          _ToolChip(
                            icon: Icons.movie_creation_outlined,
                            label: 'Video',
                            onTap: () => _pickVideo(camera: false),
                          ),
                          const SizedBox(width: 10),
                          _ToolChip(
                            icon: Icons.photo_camera_outlined,
                            label: _photo?.isVideo == true
                                ? 'Record'
                                : 'Camera',
                            onTap: () => _photo?.isVideo == true
                                ? _pickVideo(camera: true)
                                : _pickPhoto(camera: true),
                          ),
                          if (_photo != null) ...[
                            const SizedBox(width: 10),
                            _ToolChip(
                              icon: Icons.close_rounded,
                              label: 'Remove',
                              onTap: () => setState(() => _photo = null),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Color themes
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final t in ColorToken.values)
                            GestureDetector(
                              onTap: () => setState(() => _color = t),
                              child: AnimatedContainer(
                                duration: RzTheme.fast,
                                width: _color == t ? 30 : 24,
                                height: 24,
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(
                                  gradient: _tokenGradient(t),
                                  borderRadius: BorderRadius.circular(100),
                                  border: _color == t
                                      ? Border.all(
                                          color: Colors.white, width: 2)
                                      : null,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _Tool(
                            icon: Icons.music_note_rounded,
                            label: _music == null ? 'Music' : '♪ Attached',
                            onTap: _pickMusic,
                          ),
                          _Tool(
                            icon: Icons.poll_outlined,
                            label: 'Poll',
                            onTap: _addPollSticker,
                          ),
                          _Tool(
                            icon: Icons.quiz_outlined,
                            label: 'Quiz',
                            onTap: _addQuizSticker,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _Tool(
                            icon: Icons.timer_outlined,
                            label: 'Countdown',
                            onTap: _addCountdownSticker,
                          ),
                          _Tool(
                            icon: Icons.question_answer_outlined,
                            label: 'Question',
                            onTap: _addQuestionSticker,
                          ),
                          _Tool(
                            icon: Icons.link_rounded,
                            label: 'Link',
                            onTap: _addLinkSticker,
                          ),
                        ],
                      ),
                      if (_stickers.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: [
                            for (var i = 0; i < _stickers.length; i++)
                              GestureDetector(
                                onTap: () =>
                                    setState(() => _stickers.removeAt(i)),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: Colors.white12,
                                    borderRadius: BorderRadius.circular(100),
                                    border: Border.all(color: Colors.white30),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        switch (_stickers[i].type) {
                                          StoryStickerType.poll =>
                                            '📊 ${_stickers[i].question}',
                                          StoryStickerType.quiz =>
                                            '🧠 ${_stickers[i].question}',
                                          StoryStickerType.countdown =>
                                            '⏰ ${_stickers[i].question}',
                                          StoryStickerType.question =>
                                            '❓ ${_stickers[i].question}',
                                          StoryStickerType.link =>
                                            '🔗 ${_stickers[i].question}',
                                          _ => 'Sticker',
                                        },
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5),
                                      ),
                                      const SizedBox(width: 5),
                                      const Icon(Icons.close_rounded,
                                          size: 11, color: Colors.white60),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      GradientButton(
                        label: 'Share to story',
                        height: 46,
                        fontSize: 13.5,
                        loading: _posting,
                        onPressed: _post,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  LinearGradient _tokenGradient(ColorToken t) {
    const map = {
      ColorToken.violet: [Color(0xFF7C3AED), Color(0xFF2E1065)],
      ColorToken.pink: [Color(0xFFEC4899), Color(0xFF500724)],
      ColorToken.amber: [Color(0xFFF59E0B), Color(0xFF451A03)],
      ColorToken.ocean: [Color(0xFF0EA5E9), Color(0xFF082F49)],
      ColorToken.forest: [Color(0xFF10B981), Color(0xFF022C22)],
      ColorToken.midnight: [Color(0xFF334155), Color(0xFF020617)],
    };
    final c = map[t]!;
    return LinearGradient(colors: c, begin: Alignment.topLeft, end: Alignment.bottomRight);
  }
}

class _Backdrop extends StatelessWidget {
  final ColorToken token;

  const _Backdrop({required this.token});

  @override
  Widget build(BuildContext context) {
    const map = {
      ColorToken.violet: [Color(0xFF7C3AED), Color(0xFF2E1065)],
      ColorToken.pink: [Color(0xFFEC4899), Color(0xFF500724)],
      ColorToken.amber: [Color(0xFFF59E0B), Color(0xFF451A03)],
      ColorToken.ocean: [Color(0xFF0EA5E9), Color(0xFF082F49)],
      ColorToken.forest: [Color(0xFF10B981), Color(0xFF022C22)],
      ColorToken.midnight: [Color(0xFF334155), Color(0xFF020617)],
    };
    final colors = map[token]!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.3),
          radius: 1.4,
          colors: colors,
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _Tool(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white24),
              ),
              child: Icon(icon, size: 20, color: Colors.white),
            ),
            const SizedBox(height: 5),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _ToolChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ToolChip({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Colors.white),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}
