import 'dart:async';

import '../../data/services/rz_mesh.dart';
import '../../data/services/rz_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/media_picker.dart';
import '../../core/utils/audio_selection.dart';
import '../../data/demo/demo_data.dart';
import '../../models/post_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/rz_media.dart';
import '../social/ai_caption_sheet.dart';
import '../../core/router/app_router.dart';

/// Create action sheet — Post · Reel · Story · Live · Collab.
class CreateSheet extends StatelessWidget {
  const CreateSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      decoration: BoxDecoration(
        color: RzColors.backgroundElev,
        borderRadius: BorderRadius.circular(RzTheme.rXl),
        border: Border.all(color: RzColors.stroke),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text('Create',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _BigAction(
                icon: Icons.grid_view_rounded,
                label: 'Post',
                subtitle: 'Photos & carousels',
                gradient: const LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)]),
                onTap: () {
                  Navigator.pop(context);
                  _openComposer(context, ComposerKind.post);
                },
              ),
              const SizedBox(width: 12),
              _BigAction(
                icon: Icons.play_arrow_rounded,
                label: 'Reel',
                subtitle: 'Short video',
                gradient: const LinearGradient(
                    colors: [Color(0xFFEC4899), Color(0xFFBE185D)]),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/camera');
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _BigAction(
                icon: Icons.add_photo_alternate_outlined,
                label: 'Story',
                subtitle: 'Disappears in 24h',
                gradient: const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)]),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/story-create');
                },
              ),
              const SizedBox(width: 12),
              _BigAction(
                icon: Icons.podcasts_rounded,
                label: 'Live',
                subtitle: 'Go live now',
                gradient: const LinearGradient(
                    colors: [Color(0xFFFF4E6A), Color(0xFFE11D48)]),
                onTap: () {
                  Navigator.pop(context);
                  context.push('/go-live');
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ListAction(
            icon: Icons.group_add_rounded,
            label: 'Collab post',
            subtitle: 'Co-author with someone you tag',
            onTap: () {
              Navigator.pop(context);
              _openComposer(context, ComposerKind.collab);
            },
          ),
          const SizedBox(height: 6),
          _ListAction(
            icon: Icons.videocam_outlined,
            label: 'Invite to your live',
            subtitle: 'Bring a guest on stream',
            onTap: () {
              Navigator.pop(context);
              context.push('/go-live');
            },
          ),
          const SizedBox(height: 6),
          _ListAction(
            icon: Icons.podcasts_rounded,
            label: 'Host an audio room',
            subtitle: 'Start a live conversation on stage',
            onTap: () {
              Navigator.pop(context);
              context.push('/audio-rooms');
            },
          ),
          const SizedBox(height: 6),
          _ListAction(
            icon: Icons.storefront_outlined,
            label: 'List an item on Marketplace',
            subtitle: 'Sell to people near you',
            onTap: () {
              Navigator.pop(context);
              context.push('/marketplace');
            },
          ),
        ],
      ),
    );
  }

  void _openComposer(BuildContext context, ComposerKind kind) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      barrierColor: Colors.black54,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (_) => _PostComposer(kind: kind),
    );
  }
}

enum ComposerKind { post, collab }

class _BigAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Gradient gradient;
  final VoidCallback onTap;

  const _BigAction({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.gradient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: RzColors.surface,
            borderRadius: BorderRadius.circular(RzTheme.rLg),
            border: Border.all(color: RzColors.stroke),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: gradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: RzColors.textPrimary)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 11,
                            color: RzColors.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  const _ListAction({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(icon, color: RzColors.accent),
      title: Text(label),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded,
          color: RzColors.textTertiary),
    );
  }
}

/// New post composer — pick media (demo: bundled art), caption, hashtags,
/// location, music, alt text, collab invite, privacy toggles.
/// Publishing goes through ContentRepository → DemoData → RzStore autosave.
class _PostComposer extends ConsumerStatefulWidget {
  final ComposerKind kind;

  const _PostComposer({required this.kind});

  @override
  ConsumerState<_PostComposer> createState() => _PostComposerState();
}

class _PostComposerState extends ConsumerState<_PostComposer> {
  final _caption = TextEditingController();
  final _location = TextEditingController();
  final _altText = TextEditingController();
  final _musicCtl = TextEditingController();
  String? _musicPath; // REAL audio file behind the chosen track
  final _collabCtl = TextEditingController();
  bool _hideLikes = false;
  bool _commentsOff = false;
  final _picked = <MediaPick>[]; // real gallery/camera media → carousel
  bool _posting = false;

  @override
  void dispose() {
    _caption.dispose();
    _location.dispose();
    _altText.dispose();
    _musicCtl.dispose();
    _collabCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(widget.kind == ComposerKind.collab
                    ? 'New collab post'
                    : 'New post',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const Spacer(),
                if (widget.kind == ComposerKind.collab)
                  const Icon(Icons.group_add_rounded,
                      color: RzColors.accent, size: 20),
              ],
            ),
            const SizedBox(height: 14),
            // Media strip — pick REAL photos/videos from gallery or camera
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _picked.length + 2,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  // Gallery add tile
                  if (i == _picked.length) {
                    return GestureDetector(
                      onTap: _addFromGallery,
                      child: Container(
                        width: 74,
                        height: 92,
                        decoration: BoxDecoration(
                          color: RzColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: RzColors.brandPink, width: 1.4),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.photo_library_outlined,
                                color: RzColors.brandPink, size: 22),
                            SizedBox(height: 5),
                            Text('Gallery',
                                style: TextStyle(
                                    color: RzColors.textSecondary,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    );
                  }
                  // Camera tile
                  if (i == _picked.length + 1) {
                    return GestureDetector(
                      onTap: _captureWithCamera,
                      child: Container(
                        width: 74,
                        height: 92,
                        decoration: BoxDecoration(
                          color: RzColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: RzColors.accent, width: 1.4),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.photo_camera_outlined,
                                color: RzColors.accent, size: 22),
                            SizedBox(height: 5),
                            Text('Camera',
                                style: TextStyle(
                                    color: RzColors.textSecondary,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    );
                  }
                  final pick = _picked[i];
                  return Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: RzMediaImage(
                            src: pick.path, width: 74, height: 92),
                      ),
                      Positioned(
                        right: 2,
                        top: 2,
                        child: GestureDetector(
                          onTap: () => setState(() => _picked.removeAt(i)),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle),
                            child: const Icon(Icons.close_rounded,
                                size: 12, color: Colors.white),
                          ),
                        ),
                      ),
                      if (pick.isVideo)
                        const Positioned.fill(
                          child: Center(
                            child: Icon(Icons.play_circle_fill_rounded,
                                color: Colors.white70, size: 26),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _caption,
              maxLines: 3,
              maxLength: 2200,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary,
                  fontSize: 14),
              decoration: const InputDecoration(
                hintText:
                    'Write a caption… use #hashtags and @mentions',
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _location,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        color: RzColors.textPrimary,
                        fontSize: 13),
                    decoration: const InputDecoration(
                        hintText: '📍 Add location',
                        prefixIcon: null,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () async {
                      final raw =
                          await context.push<String>('/music-picker');
                      if (raw != null && mounted) {
                        final sel = PickedAudio.decode(raw);
                        setState(() {
                          _musicCtl.text = sel.title;
                          _musicPath = sel.path;
                        });
                      }
                    },
                    child: AbsorbPointer(
                      child: TextField(
                        controller: _musicCtl,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            color: RzColors.textPrimary,
                            fontSize: 13),
                        decoration: const InputDecoration(
                            hintText: '🎵 Add music',
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // AI caption generator entry — result REALLY fills the composer.
            GestureDetector(
              onTap: () async {
                final picked = await showModalBottomSheet<String>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: RzColors.backgroundElev,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                        top: Radius.circular(RzTheme.rXl)),
                  ),
                  builder: (_) => const AiCaptionSheet(),
                );
                if (picked != null && picked.isNotEmpty) {
                  _caption.text = picked;
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  gradient: RzColors.brandTint(0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: RzColors.brandViolet.withValues(alpha: 0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded,
                        size: 16, color: RzColors.accent),
                    SizedBox(width: 8),
                    Text('Need a caption? Ask AI ✨',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: RzColors.accent)),
                  ],
                ),
              ),
            ),
            if (widget.kind == ComposerKind.collab) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _collabCtl,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    color: RzColors.textPrimary,
                    fontSize: 13),
                decoration: const InputDecoration(
                    hintText: '@ Invite co-author (they must accept)',
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _altText,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary,
                  fontSize: 13),
              decoration: const InputDecoration(
                  hintText: '♿ Alt text (accessibility)',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _hideLikes,
              onChanged: (v) => setState(() => _hideLikes = v),
              title: const Text('Hide like count',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13.5,
                      color: RzColors.textPrimary)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _commentsOff,
              onChanged: (v) => setState(() => _commentsOff = v),
              title: const Text('Turn off commenting',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13.5,
                      color: RzColors.textPrimary)),
            ),
            const SizedBox(height: 8),
            _GradientSubmit(
              loading: _posting,
              label: widget.kind == ComposerKind.collab
                  ? 'Send collab invite'
                  : 'Share post',
              onPressed: _publish,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addFromGallery() async {
    final picks = await RzMediaPicker.photos(max: 10 - _picked.length);
    if (picks.isNotEmpty) setState(() => _picked.addAll(picks));
  }

  Future<void> _captureWithCamera() async {
    final pick = await RzMediaPicker.photo(source: ImageSource.camera);
    if (pick != null) setState(() => _picked.add(pick));
  }

  Future<void> _publish() async {
    if (_posting) return;
    if (_picked.isEmpty) {
      snackbar(context, 'Add at least one photo or video first 📸', error: true);
      return;
    }
    setState(() => _posting = true);

    final caption = _caption.text.trim();
    final media = _picked
        .map((p) => MediaItem(
              type: p.isVideo ? 'video' : 'image',
              src: p.path,
              aspect: p.isVideo ? 0.5625 : 1.0,
            ))
        .toList();
    // Parse #hashtags and @mentions straight from the caption.
    final hashtags = RegExp(r'#\w+')
        .allMatches(caption)
        .map((m) => m.group(0)!.substring(1))
        .toList();
    final mentions = RegExp(r'@[\w.]+')
        .allMatches(caption)
        .map((m) => m.group(0)!.substring(1))
        .toList();
    String? collabWith;
    if (widget.kind == ComposerKind.collab) {
      final handle = _collabCtl.text.trim().replaceFirst('@', '');
      final match = DemoData.I.users
          .where((u) => u.username.toLowerCase() == handle.toLowerCase())
          .toList();
      collabWith = match.isNotEmpty ? match.first.id : null;
    }

    final post = ref.read(contentRepoProvider).createPost(
          caption: caption.isEmpty ? '✨ New on FLAREX KING' : caption,
          media: media,
          location: _location.text.trim(),
          music: _musicCtl.text.trim().isEmpty ? null : _musicCtl.text.trim(),
          audioPath: _musicPath,
          hashtags: hashtags,
          mentions: [
            ...mentions,
            if (collabWith != null) collabWith,
          ],
          collabUserId: collabWith,
          // ♿ Accessibility alt text from the composer field.
          altText:
              _altText.text.trim().isEmpty ? null : _altText.text.trim(),
        );
    if (_hideLikes) {
      ref.read(contentRepoProvider).hideLikeCount(post.id, true);
    }
    if (_commentsOff) {
      ref.read(contentRepoProvider).toggleCommentsOff(post.id);
    }
    // v4.4.0 FIX: the collab INVITE was a lie — a co-author badge appeared
    // on a post the other person never agreed to. A real routed invite
    // goes out now; the badge claims acceptance only after they accept.
    if (collabWith != null && RzSync.I.attached) {
      unawaited(RzMesh.I.sendTo(collabWith, {
        't': 'collab',
        'act': 'invite',
        'fromName': DemoData.I.me.username,
        'postId': post.id,
        'preview': caption.isEmpty
            ? '✨ New collab post'
            : (caption.length > 60 ? caption.substring(0, 60) : caption),
      }));
    }
    ref.read(feedProvider.notifier).addPost(post);

    await Future.delayed(const Duration(milliseconds: 600));
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(widget.kind == ComposerKind.collab
            ? 'Collab post shared 🎉'
            : 'Posted to your profile 🎉'),
      ));
    }
  }
}

class _GradientSubmit extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  final bool loading;

  const _GradientSubmit(
      {required this.label, required this.onPressed, this.loading = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onPressed,
      child: Container(
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: RzColors.brandGradient,
          borderRadius: BorderRadius.circular(100),
        ),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2.2, color: Colors.white))
            : Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800)),
      ),
    );
  }
}
