import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/media_picker.dart';
import '../../models/post_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import '../../widgets/rz_media.dart';
import 'comments_sheet.dart' show CommentSort, sortComments;
import 'comment_tile_pro.dart';
import 'post_card.dart';
import '../../providers/settings_providers.dart';

/// Single post viewer — full card + inline comment thread.
/// Every grid tile (profile/explore/search/saved/hashtag) opens this.
class PostDetailScreen extends ConsumerStatefulWidget {
  final String postId;

  const PostDetailScreen({super.key, required this.postId});

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  String? _replyTo;
  String? _replyUsername;
  String? _attachedImage;
  CommentSort _sort = CommentSort.top;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty && _attachedImage == null) return;
    ref
        .read(commentsProvider(widget.postId).notifier)
        .add(
          text,
          parentId: _replyTo,
          image: _attachedImage,
        );
    _input.clear();
    // Own comment jumps to the TOP immediately (Newest sort).
    setState(() {
      _replyTo = null;
      _replyUsername = null;
      _attachedImage = null;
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
    final post = ref.watch(postByIdProvider(widget.postId));
    final me = ref.watch(meProvider);

    if (post == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Post')),
        body: const EmptyState(
          icon: Icons.remove_circle_outline_rounded,
          title: 'Post unavailable',
          subtitle: 'It may have been deleted by its author.',
        ),
      );
    }

    final comments = ref.watch(commentsProvider(widget.postId));
    final hidden = ref.watch(hiddenWordsProvider);
    final blocked = ref.watch(blockedUsersProvider);
    final settings = ref.watch(settingsProvider);
    final useHidden = settings.hiddenWords;
    final isOwner = post.userId == me.id;

    List<Comment> visible(List<Comment> all) => visibleComments(
          all,
          meId: me.id,
          isPostOwner: isOwner,
          blocked: blocked,
        );

    bool hiddenForViewer(Comment c) =>
        useHidden && c.userId != me.id && commentHasHiddenWord(c, hidden);

    final pending = pendingForOwner(comments, isPostOwner: isOwner);
    final visibleAll = visible(comments);
    final top = sortComments(
      visibleAll.where((c) => c.parentId == null).toList(),
      _sort,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Post',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4)),
        centerTitle: false,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.only(bottom: 20),
              children: [
                PostCard(
                  post: post,
                  onOpenComments: () => _focusInput(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                  child: Row(
                    children: [
                      Text('Comments',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      const SizedBox(width: 8),
                      Text('${visibleAll.length}',
                          style: const TextStyle(
                              fontSize: 12.5,
                              color: RzColors.textTertiary)),
                      const Spacer(),
                      PopupMenuButton<CommentSort>(
                        onSelected: (s) => setState(() => _sort = s),
                        color: RzColors.surfaceHigh,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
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
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: RzColors.accent)),
                            const Icon(Icons.keyboard_arrow_down_rounded,
                                size: 16, color: RzColors.accent),
                          ],
                        ),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: CommentSort.top, child: Text('Top 🔥')),
                          PopupMenuItem(
                              value: CommentSort.newest,
                              child: Text('Newest')),
                          PopupMenuItem(
                              value: CommentSort.oldest,
                              child: Text('Oldest')),
                        ],
                      ),
                    ],
                  ),
                ),
                if (pending.isNotEmpty)
                  PendingCommentsSection(
                      postId: widget.postId, pending: pending),
                if (top.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: EmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'No comments yet',
                      subtitle: 'Be the first to comment ✨',
                    ),
                  )
                else
                  ...top.map((c) {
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
                  }),
              ],
            ),
          ),

          // Composer bar
          if (_attachedImage != null)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Row(
                children: [
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: RzMediaImage(
                            src: _attachedImage!, width: 54, height: 54),
                      ),
                      Positioned(
                        right: -6,
                        top: -6,
                        child: GestureDetector(
                          onTap: () => setState(() => _attachedImage = null),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                                color: RzColors.danger, shape: BoxShape.circle),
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
          SafeArea(
            top: false,
            child: Container(
              padding: EdgeInsets.only(
                left: 14,
                right: 10,
                top: 8,
                bottom: 10 + MediaQuery.of(context).viewInsets.bottom,
              ),
              decoration: const BoxDecoration(
                color: RzColors.surface,
                border: Border(top: BorderSide(color: RzColors.stroke)),
              ),
              child: Row(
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
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13.5,
                          color: RzColors.textPrimary),
                      decoration: InputDecoration(
                        hintText: _replyTo != null
                            ? 'Reply to @$_replyUsername…'
                            : post.commentsDisabled
                                ? 'Comments are off'
                                : _attachedImage != null
                                    ? 'Photo attached — say something…'
                                    : 'Add a comment…',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        filled: true,
                        fillColor: RzColors.surfaceHigh,
                      ),
                      enabled: !post.commentsDisabled,
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: post.commentsDisabled ? null : _send,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: post.commentsDisabled
                            ? null
                            : RzColors.brandGradient,
                        color: post.commentsDisabled
                            ? RzColors.surfaceHigh
                            : null,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.arrow_upward_rounded,
                          color: Colors.white, size: 19),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Real focus: scrolls the thread to the composer and opens the keyboard.
  void _focusInput() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
    _focus.requestFocus();
  }

  void _reply(String id, String username) {
    setState(() {
      _replyTo = id;
      _replyUsername = username;
    });
    _focus.requestFocus();
  }
}
