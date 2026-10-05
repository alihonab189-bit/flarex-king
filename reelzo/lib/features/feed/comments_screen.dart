import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/media_picker.dart';
import '../../models/post_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../data/repositories/content_repository.dart' show RzCommentClosed;
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import 'comment_tile_pro.dart';
import 'comments_sheet.dart'
    show CommentSort, sortComments;

/// Comments — FULL SCREEN page (not a bottom sheet).
///
/// Comments used to open inside a draggable sheet and on many devices the
/// input bar ended up hidden behind the floating bottom navigation bar /
/// system gesture bar, making typing impossible. A pushed page is immune:
/// the Scaffold resizes with the keyboard and nothing can overlay it.
class CommentsScreen extends ConsumerStatefulWidget {
  final String postId;

  const CommentsScreen({super.key, required this.postId});

  @override
  ConsumerState<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends ConsumerState<CommentsScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  String? _replyTo;
  String? _replyUsername;
  CommentSort _sort = CommentSort.top;
  String? _attachedImage;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty && _attachedImage == null) return;
    try {
      ref.read(commentsProvider(widget.postId).notifier).add(
            text,
            parentId: _replyTo,
            image: _attachedImage,
          );
    } on RzCommentClosed catch (e) {
      // v4.4.0: the author's commentControl policy is enforced — show
      // why instead of throwing a raw exception.
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message), behavior: SnackBarBehavior.floating));
      return;
    }
    _input.clear();
    setState(() {
      _replyTo = null;
      _replyUsername = null;
      _attachedImage = null;
      _sort = CommentSort.newest; // own comment jumps to the top
    });
  }

  Future<void> _attachPhoto() async {
    final pick = await RzMediaPicker.pickWithSheet(context);
    if (pick != null && !pick.isVideo) {
      setState(() => _attachedImage = pick.path);
    }
  }

  void _reply(String id, String username) {
    setState(() {
      _replyTo = id;
      _replyUsername = username;
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final comments = ref.watch(commentsProvider(widget.postId));
    final me = ref.watch(meProvider);
    final post = ref.watch(postByIdProvider(widget.postId));
    final isOwner = post?.userId == me.id;

    // Privacy enforcement: blocked users' comments are gone; pending
    // (restricted) comments render only for author + owner; hidden words
    // collapse unless the master toggle is off (author always sees own).
    final blocked = ref.watch(blockedUsersProvider);
    final settings = ref.watch(settingsProvider);
    final hiddenWords = ref.watch(hiddenWordsProvider);
    final useHidden = settings.hiddenWords;

    List<Comment> visible(List<Comment> all) => visibleComments(
          all,
          meId: me.id,
          isPostOwner: isOwner,
          blocked: blocked,
        );

    bool hiddenForViewer(Comment c) =>
        useHidden && c.userId != me.id && commentHasHiddenWord(c, hiddenWords);

    final pending = pendingForOwner(comments, isPostOwner: isOwner);
    final visibleAll = visible(comments);
    final top = sortComments(
      visibleAll.where((c) => c.parentId == null).toList(),
      _sort,
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            const Text('Comments',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w900)),
            const SizedBox(width: 8),
            Text('${visibleAll.length}',
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 13,
                    color: RzColors.textTertiary)),
          ],
        ),
        actions: [
          PopupMenuButton<CommentSort>(
            onSelected: (s) => setState(() => _sort = s),
            color: RzColors.surfaceHigh,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            icon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(switch (_sort) {
                  CommentSort.top => 'Top',
                  CommentSort.newest => 'Newest',
                  CommentSort.oldest => 'Oldest',
                },
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.accent)),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 17, color: RzColors.accent),
              ],
            ),
            itemBuilder: (_) => const [
              PopupMenuItem(value: CommentSort.top, child: Text('Top 🔥')),
              PopupMenuItem(value: CommentSort.newest, child: Text('Newest')),
              PopupMenuItem(value: CommentSort.oldest, child: Text('Oldest')),
            ],
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          // ── Owner moderation: restricted users' comments awaiting approval ──
          if (pending.isNotEmpty)
            PendingCommentsSection(postId: widget.postId, pending: pending),

          // ── Comment list ──
          Expanded(
            child: top.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.forum_outlined,
                            size: 42, color: RzColors.textTertiary),
                        const SizedBox(height: 12),
                        const Text('No comments yet',
                            style: TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: RzColors.textPrimary)),
                        const SizedBox(height: 4),
                        const Text('Start the conversation ✨',
                            style: TextStyle(
                                fontSize: 12.5,
                                color: RzColors.textSecondary)),
                      ],
                    ),
                  )
                : ListView.builder(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    itemCount: top.length,
                    itemBuilder: (context, i) {
                      final c = top[i];
                      final replies = sortComments(
                        visible(
                          comments.where((r) => r.parentId == c.id).toList(),
                        ),
                        _sort,
                      );
                      return CommentTilePro(
                        comment: c,
                        postId: widget.postId,
                        isPostOwner: isOwner,
                        hiddenForViewer: hiddenForViewer(c),
                        onReply: () => _reply(c.id, c.userId),
                        onLike: () => ref
                            .read(commentsProvider(widget.postId).notifier)
                            .toggleLike(c.id),
                        replies: replies
                            .map((r) => CommentTilePro(
                                  comment: r,
                                  postId: widget.postId,
                                  isReply: true,
                                  isPostOwner: isOwner,
                                  hiddenForViewer: hiddenForViewer(r),
                                  onReply: () => _reply(r.id, r.userId),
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

          // ── Input bar (pinned above the system bar; Scaffold auto-resizes
          //    for the keyboard — no sheet, no nav bar, no overlap) ──
          if (_replyTo != null) _replyBar(comments),
          Container(
            decoration: const BoxDecoration(
              color: RzColors.background,
              border: Border(top: BorderSide(color: RzColors.stroke)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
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
                            focusNode: _focus,
                            textInputAction: TextInputAction.send,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 13.5,
                                color: RzColors.textPrimary),
                            decoration: InputDecoration(
                              hintText: _replyTo != null
                                  ? 'Reply to @$_replyUsername…'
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

  Widget _replyBar(List<Comment> comments) {
    final target = comments.where((c) => c.id == _replyTo).firstOrNull;
    if (target == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RzColors.stroke),
      ),
      child: Row(
        children: [
          Container(width: 3, height: 28, color: RzColors.brandPink),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Replying to @$_replyUsername',
                    style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.accent)),
                Text(target.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: RzColors.textSecondary)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 16),
            onPressed: () => setState(() {
              _replyTo = null;
              _replyUsername = null;
            }),
          ),
        ],
      ),
    );
  }
}
