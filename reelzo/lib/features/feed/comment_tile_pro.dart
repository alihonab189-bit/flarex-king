import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/post_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../core/router/app_router.dart';
import 'comments_sheet.dart' show CommentSort, sortComments;

// ── Thread visibility helpers (shared by CommentsScreen + PostDetailScreen) ──

/// True when [c.text] contains any of the user's hidden words.
bool commentHasHiddenWord(Comment c, List<String> words) {
  final lower = c.text.toLowerCase();
  return words
      .any((w) => w.trim().isNotEmpty && lower.contains(w.toLowerCase()));
}

/// Blocked users' comments are removed from the thread entirely. Pending
/// (restricted) comments are visible ONLY to their author and to the post
/// owner — for the owner they are excluded here because they render in the
/// collapsed pending section instead.
List<Comment> visibleComments(
  List<Comment> all, {
  required String meId,
  required bool isPostOwner,
  required Set<String> blocked,
}) {
  return all.where((c) {
    if (c.userId != meId && blocked.contains(c.userId)) return false;
    if (c.pending) return !isPostOwner && c.userId == meId;
    return true;
  }).toList();
}

/// Pending comments for the owner's collapsed section (owner only).
List<Comment> pendingForOwner(List<Comment> all,
    {required bool isPostOwner}) {
  if (!isPostOwner) return const [];
  return all.where((c) => c.pending).toList();
}

// ── Comment tile with owner moderation, pending badge & hidden-words ──

/// A comment tile that supports:
///  • Pin / Unpin — for the POST OWNER (one pinned comment per thread)
///  • Delete — the author, or the post owner moderating someone else's comment
///  • "Pending approval" badge for restricted users' awaiting comments
///  • Collapsed "Hidden comment · tap to view" for hidden-word matches
///  • The usual reactions / reply / like interactions
class CommentTilePro extends ConsumerStatefulWidget {
  final Comment comment;
  final String postId;
  final bool isReply;
  final List<Widget> replies;
  final VoidCallback onReply;
  final VoidCallback onLike;
  final bool isPostOwner;
  final bool hiddenForViewer;

  const CommentTilePro({
    super.key,
    required this.comment,
    required this.postId,
    required this.onReply,
    required this.onLike,
    this.isReply = false,
    this.replies = const [],
    this.isPostOwner = false,
    this.hiddenForViewer = false,
  });

  @override
  ConsumerState<CommentTilePro> createState() => _CommentTileProState();
}

class _CommentTileProState extends ConsumerState<CommentTilePro> {
  bool _hiddenExpanded = false;

  Comment get comment => widget.comment;
  bool get isMine => comment.userId == ref.read(meProvider).id;
  bool get canPin => widget.isPostOwner && comment.parentId == null;
  bool get canDelete => isMine || widget.isPostOwner;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userByIdProvider(comment.userId));
    final isHidden = widget.hiddenForViewer && !_hiddenExpanded;

    return GestureDetector(
      onLongPress: () => _actionsSheet(context),
      child: Padding(
        padding: EdgeInsets.fromLTRB(widget.isReply ? 54 : 14, 6, 14, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppAvatar(src: user.avatar, size: widget.isReply ? 28 : 34),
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
                            _badge('PINNED', RzColors.accent),
                          ],
                          if (comment.pending) ...[
                            const SizedBox(width: 6),
                            _badge('PENDING APPROVAL', RzColors.brandAmber),
                          ],
                          const SizedBox(width: 6),
                          Text(RzFormatters.timeAgo(comment.minutesAgo),
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: RzColors.textTertiary)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      if (isHidden)
                        // Hidden-words: collapsed until tapped (author and the
                        // expanded state show the real text).
                        GestureDetector(
                          onTap: () =>
                              setState(() => _hiddenExpanded = true),
                          child: Container(
                            margin: const EdgeInsets.only(top: 3),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: RzColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: RzColors.stroke),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.visibility_off_outlined,
                                    size: 13, color: RzColors.textTertiary),
                                const SizedBox(width: 6),
                                Text('Hidden comment · tap to view',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        fontStyle: FontStyle.italic,
                                        color: RzColors.textSecondary
                                            .withValues(alpha: 0.9))),
                              ],
                            ),
                          ),
                        )
                      else ...[
                        if (comment.text.isNotEmpty &&
                            comment.text != '📷 Photo')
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
                      ],
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _MiniBtn(label: 'Reply', onTap: widget.onReply),
                          const SizedBox(width: 14),
                          _MiniBtn(
                              label: 'React 😊',
                              onTap: () => _actionsSheet(context)),
                          if (canDelete || canPin) ...[
                            const SizedBox(width: 14),
                            _MiniBtn(
                                label: '⋯', onTap: () => _actionsSheet(context)),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: widget.onLike,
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
            ...widget.replies,
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 0.4)),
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

  /// Long-press / ⋯ — reactions plus moderation (pin / delete) when allowed.
  void _actionsSheet(BuildContext context) {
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
                          .read(commentsProvider(widget.postId).notifier)
                          .react(comment.id, e);
                      Navigator.pop(ctx);
                    },
                    child: Text(e,
                        style: TextStyle(
                            fontSize:
                                comment.reactions.contains(e) ? 30 : 26)),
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
            // Owner pins ONE comment to the top of their thread.
            if (canPin)
              ListTile(
                leading: Icon(
                    comment.pinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    color: comment.pinned ? RzColors.accent : null),
                title: Text(comment.pinned ? 'Unpin comment' : 'Pin comment',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: RzColors.textPrimary)),
                onTap: () {
                  ref
                      .read(commentsProvider(widget.postId).notifier)
                      .pin(comment.id);
                  Navigator.pop(ctx);
                  snackbar(context,
                      comment.pinned ? 'Comment unpinned' : 'Comment pinned 📌');
                },
              ),
            ListTile(
              leading: const Icon(Icons.alternate_email_rounded),
              title: const Text('Go to profile'),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/user/${comment.userId}');
              },
            ),
            // Author deletes their own comment; the post OWNER can also
            // delete other people's comments on their post.
            if (canDelete)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: RzColors.danger),
                title: Text(
                    isMine ? 'Delete comment' : 'Delete comment (moderator)',
                    style: const TextStyle(color: RzColors.danger)),
                onTap: () {
                  ref
                      .read(commentsProvider(widget.postId).notifier)
                      .delete(comment.id);
                  Navigator.pop(ctx);
                  snackbar(context, 'Comment deleted');
                },
              )
            else
              ListTile(
                leading:
                    const Icon(Icons.flag_outlined, color: RzColors.danger),
                title: const Text('Report comment',
                    style: TextStyle(color: RzColors.danger)),
                onTap: () {
                  ref
                      .read(socialRepoProvider)
                      .report(comment.userId, 'Inappropriate comment');
                  Navigator.pop(ctx);
                  snackbar(context, 'Report submitted');
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Collapsed "N pending comments" section for the POST OWNER — expands to
/// rows with Approve / Delete for each restricted user's awaiting comment.
class PendingCommentsSection extends ConsumerStatefulWidget {
  final String postId;
  final List<Comment> pending;

  const PendingCommentsSection({
    super.key,
    required this.postId,
    required this.pending,
  });

  @override
  ConsumerState<PendingCommentsSection> createState() =>
      _PendingCommentsSectionState();
}

class _PendingCommentsSectionState
    extends ConsumerState<PendingCommentsSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    if (widget.pending.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      decoration: BoxDecoration(
        color: RzColors.brandAmber.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RzColors.brandAmber.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: () => setState(() => _open = !_open),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.hourglass_top_rounded,
                      size: 16, color: RzColors.brandAmber),
                  const SizedBox(width: 8),
                  Text(
                      '${widget.pending.length} pending comment${widget.pending.length == 1 ? '' : 's'}',
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary)),
                  const Spacer(),
                  Icon(
                    _open
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: RzColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            for (final c in widget.pending)
              _PendingRow(comment: c, postId: widget.postId),
          SizedBox(height: _open ? 6 : 0),
        ],
      ),
    );
  }
}

class _PendingRow extends ConsumerWidget {
  final Comment comment;
  final String postId;

  const _PendingRow({required this.comment, required this.postId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(comment.userId));
    final notifier = ref.read(commentsProvider(postId).notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AppAvatar(src: user.avatar, size: 26),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('@${user.username}',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                Text(comment.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11.5, color: RzColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              notifier.approve(comment.id);
              snackbar(context, 'Comment approved ✅');
            },
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: RzColors.brandGradient,
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Text('Approve',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () {
              notifier.delete(comment.id);
              snackbar(context, 'Comment deleted');
            },
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(100),
                border: Border.all(
                    color: RzColors.danger.withValues(alpha: 0.5)),
              ),
              child: const Text('Delete',
                  style: TextStyle(
                      color: RzColors.danger,
                      fontSize: 11,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sort keeps pinned comments first — re-exported for convenience.
List<Comment> sortThread(List<Comment> list, CommentSort sort) =>
    sortComments(list, sort);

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
