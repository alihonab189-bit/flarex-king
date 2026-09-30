import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/media_picker.dart';
import '../../providers/auth_providers.dart';
import '../../models/post_model.dart';
import '../../providers/feed_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../core/router/app_router.dart';

enum CommentSort { top, newest, oldest }

/// Comments bottom sheet — replies, likes, reactions, sort, moderation.
class CommentsSheet extends ConsumerStatefulWidget {
  final String postId;

  const CommentsSheet({super.key, required this.postId});

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  final _input = TextEditingController();
  String? _replyTo;
  CommentSort _sort = CommentSort.top;
  String? _attachedImage;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty && _attachedImage == null) return;
    ref.read(commentsProvider(widget.postId).notifier).add(
          text.isEmpty ? '📷 Photo' : text,
          parentId: _replyTo,
          image: _attachedImage,
        );
    _input.clear();
    setState(() {
      _replyTo = null;
      _attachedImage = null;
      // Own comment jumps to the TOP immediately (Newest sort).
      _sort = CommentSort.newest;
    });
  }

  Future<void> _attachPhoto() async {
    final pick = await RzMediaPicker.pickWithSheet(context);
    if (pick != null && !pick.isVideo) {
      setState(() => _attachedImage = pick.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final comments = ref.watch(commentsProvider(widget.postId));
    final me = ref.watch(meProvider);
    final top = sortComments(
      comments.where((c) => c.parentId == null).toList(),
      _sort,
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (context, scrollCtl) => Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: [
                const Text('Comments',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(width: 8),
                Text('${comments.length}',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 13,
                        color: RzColors.textTertiary)),
                const Spacer(),
                _SortChip(
                  sort: _sort,
                  onChanged: (s) => setState(() => _sort = s),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      size: 20, color: RzColors.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(color: RzColors.stroke, height: 1),

          // List
          Expanded(
            child: top.isEmpty
                ? Center(
                    child: Text('No comments yet — start the convo ✨',
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 13,
                            color: RzColors.textSecondary)),
                  )
                : ListView.builder(
                    controller: scrollCtl,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    itemCount: top.length,
                    itemBuilder: (context, i) {
                      final c = top[i];
                      final replies = sortComments(
                        comments.where((r) => r.parentId == c.id).toList(),
                        _sort,
                      );
                      return CommentTile(
                        comment: c,
                        postId: widget.postId,
                        onReply: () {
                          setState(() => _replyTo = c.id);
                        },
                        onLike: () => ref
                            .read(commentsProvider(widget.postId).notifier)
                            .toggleLike(c.id),
                        replies: replies
                            .map((r) => CommentTile(
                                  comment: r,
                                  postId: widget.postId,
                                  isReply: true,
                                  onReply: () =>
                                      setState(() => _replyTo = r.id),
                                  onLike: () => ref
                                      .read(commentsProvider(widget.postId)
                                          .notifier)
                                      .toggleLike(r.id),
                                ))
                            .toList(),
                      );
                    },
                  ),
          ),

          // Input bar — SafeArea keeps it ABOVE the system navigation bar
          // so it is always reachable and tappable.
          Container(
            decoration: const BoxDecoration(
              color: RzColors.surface,
              border: Border(top: BorderSide(color: RzColors.stroke)),
            ),
            child: Padding(
              padding: EdgeInsets.only(
                left: 14,
                right: 10,
                top: 8,
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_attachedImage != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: RzMediaImage(
                                      src: _attachedImage!,
                                      width: 54,
                                      height: 54),
                                ),
                                Positioned(
                                  right: -6,
                                  top: -6,
                                  child: GestureDetector(
                                    onTap: () =>
                                        setState(() => _attachedImage = null),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                          color: RzColors.danger,
                                          shape: BoxShape.circle),
                                      child: const Icon(Icons.close_rounded,
                                          size: 12, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: _attachPhoto,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: RzColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(color: RzColors.stroke),
                            ),
                            child: const Icon(Icons.add_photo_alternate_outlined,
                                size: 19, color: RzColors.accent),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppAvatar(src: me.avatar, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _input,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 13.5,
                                color: RzColors.textPrimary),
                            decoration: InputDecoration(
                              hintText: _replyTo != null
                                  ? 'Replying…'
                                  : 'Add a comment…',
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              filled: true,
                              fillColor: RzColors.surfaceHigh,
                            ),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _send,
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              gradient: RzColors.brandGradient,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.arrow_upward_rounded,
                                color: Colors.white, size: 19),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  final CommentSort sort;
  final ValueChanged<CommentSort> onChanged;

  const _SortChip({required this.sort, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<CommentSort>(
      onSelected: onChanged,
      color: RzColors.surfaceHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      icon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(switch (sort) {
            CommentSort.top => 'Top',
            CommentSort.newest => 'Newest',
            CommentSort.oldest => 'Oldest',
          },
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: RzColors.accent)),
          const Icon(Icons.keyboard_arrow_down_rounded,
              size: 16, color: RzColors.accent),
        ],
      ),
      itemBuilder: (_) => const [
        PopupMenuItem(value: CommentSort.top, child: Text('Top 🔥')),
        PopupMenuItem(value: CommentSort.newest, child: Text('Newest')),
        PopupMenuItem(value: CommentSort.oldest, child: Text('Oldest')),
      ],
    );
  }
}

List<Comment> sortComments(List<Comment> list, CommentSort sort) {
  final l = [...list];
  switch (sort) {
    case CommentSort.top:
      l.sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.likes.compareTo(a.likes);
      });
    case CommentSort.newest:
      l.sort((a, b) => a.minutesAgo.compareTo(b.minutesAgo));
    case CommentSort.oldest:
      l.sort((a, b) => b.minutesAgo.compareTo(a.minutesAgo));
  }
  return l;
}

/// Privacy → Hidden words: comments containing any hidden word are filtered
/// from view (your own comments are never hidden from you).
List<Comment> filterHiddenComments(
    List<Comment> list, List<String> hidden, String meId) {
  if (hidden.isEmpty) return list;
  return list.where((c) {
    if (c.userId == meId) return true;
    final lower = c.text.toLowerCase();
    return !hidden.any((w) => w.trim().isNotEmpty && lower.contains(w.toLowerCase()));
  }).toList();
}

class CommentTile extends ConsumerWidget {
  final Comment comment;
  final String postId;
  final bool isReply;
  final List<Widget> replies;
  final VoidCallback onReply;
  final VoidCallback onLike;

  const CommentTile({
    super.key,
    required this.comment,
    required this.postId,
    required this.onReply,
    required this.onLike,
    this.isReply = false,
    this.replies = const [],
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(comment.userId));
    final isMine = comment.userId == ref.watch(meProvider).id;

    return GestureDetector(
      onLongPress: () => _reactOrActions(context, ref, isMine),
      child: Padding(
      padding: EdgeInsets.fromLTRB(isReply ? 54 : 14, 6, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppAvatar(src: user.avatar, size: isReply ? 28 : 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(user.username,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: RzColors.textPrimary)),
                        ),
                        if (comment.pinned) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: RzColors.brandViolet.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: const Text('PINNED',
                                style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    color: RzColors.accent,
                                    letterSpacing: 0.4)),
                          ),
                        ],
                        const SizedBox(width: 6),
                        Text(RzFormatters.timeAgo(comment.minutesAgo),
                            style: const TextStyle(
                                fontSize: 11,
                                color: RzColors.textTertiary)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    // Photo-only comments render just the image.
                    if (comment.text.isNotEmpty && comment.text != '📷 Photo')
                      Text(comment.text,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13,
                              color: RzColors.textPrimary,
                              height: 1.4)),
                    if (comment.image != null) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: GestureDetector(
                          onTap: () => _openImage(context, comment.image!),
                          child: RzMediaImage(
                            src: comment.image!,
                            width: 190,
                            height: 190 * 0.75,
                          ),
                        ),
                      ),
                    ],
                    if (comment.reactions.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5,
                        children: [
                          for (final r in comment.reactions.take(4))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: RzColors.surfaceHigh,
                                borderRadius: BorderRadius.circular(100),
                                border: Border.all(
                                    color: RzColors.accent
                                        .withValues(alpha: 0.55)),
                              ),
                              child: Text(r,
                                  style: const TextStyle(fontSize: 12)),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _MiniBtn(label: 'Reply', onTap: onReply),
                        const SizedBox(width: 14),
                        _MiniBtn(
                            label: 'React 😊',
                            onTap: () =>
                                _reactOrActions(context, ref, isMine)),
                      ],
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: onLike,
                child: Column(
                  children: [
                    Icon(
                      comment.liked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 15,
                      color: comment.liked
                          ? RzColors.brandPink
                          : RzColors.textTertiary,
                    ),
                    if (comment.likes > 0)
                      Text(RzFormatters.compact(comment.likes),
                          style: const TextStyle(
                              fontSize: 10, color: RzColors.textTertiary)),
                  ],
                ),
              ),
            ],
          ),
          ...replies,
          const SizedBox(height: 8),
        ],
      ),
      ),
    );
  }

  void _openImage(BuildContext context, String src) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: RzMediaImage(src: src, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }

  static const _emojiSet = ['❤️', '😍', '😂', '😮', '😢', '🔥', '👍', '🙌'];

  /// Long-press: quick reaction bar + the usual actions.
  void _reactOrActions(BuildContext context, WidgetRef ref, bool isMine) {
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
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final e in _emojiSet)
                  GestureDetector(
                    onTap: () {
                      ref
                          .read(commentsProvider(postId).notifier)
                          .react(comment.id, e);
                      Navigator.pop(ctx);
                    },
                    child: Text(e,
                        style: TextStyle(
                            fontSize: comment.reactions.contains(e) ? 30 : 26)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(color: RzColors.stroke, height: 1),
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Copy text'),
              onTap: () {
                Clipboard.setData(ClipboardData(text: comment.text));
                Navigator.pop(ctx);
                snackbar(context, 'Copied 🔗');
              },
            ),
            if (isMine)
              ListTile(
                leading:
                    const Icon(Icons.delete_outline_rounded, color: RzColors.danger),
                title: const Text('Delete comment',
                    style: TextStyle(color: RzColors.danger)),
                onTap: () {
                  ref
                      .read(commentsProvider(postId).notifier)
                      .delete(comment.id);
                  Navigator.pop(ctx);
                  snackbar(context, 'Comment deleted');
                },
              )
            else ...[
              ListTile(
                leading: const Icon(Icons.alternate_email_rounded),
                title: const Text('Go to profile'),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/user/${comment.userId}');
                },
              ),
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: RzColors.danger),
                title: const Text('Report comment',
                    style: TextStyle(color: RzColors.danger)),
                onTap: () {
                  ref
                      .read(socialRepoProvider)
                      .report(comment.userId, 'Inappropriate comment');
                  Navigator.pop(ctx);
                  snackbar(context, 'Report saved 🛡️ — their content is easier to mute now');
                },
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _MiniBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MiniBtn({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Text(label,
          style: const TextStyle(
              fontFamily: ReelzoTheme.fontFamily,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: RzColors.textTertiary)),
    );
  }
}
