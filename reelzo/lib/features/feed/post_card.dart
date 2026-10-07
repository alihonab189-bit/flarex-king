import 'dart:io';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/audio_selection.dart';
import '../../core/utils/formatters.dart';
import '../../models/post_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../widgets/rz_video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:async';
import '../social/share_sheet.dart';
import '../../core/utils/rz_toast.dart';
import '../../providers/reels_providers.dart';
import '../../data/demo/demo_data.dart';
import '../../core/router/app_router.dart';
import '../../widgets/gradient_button.dart';

/// The feed post card — carousels, double-tap like, full engagement bar,
/// captions with #hashtags and @mentions, location & music chips,
/// collab badge, long-press options.
class PostCard extends ConsumerStatefulWidget {
  final Post post;
  final VoidCallback onOpenComments;

  const PostCard({super.key, required this.post, required this.onOpenComments});

  @override
  ConsumerState<PostCard> createState() => _PostCardState();
}

class _PostCardState extends ConsumerState<PostCard>
    with SingleTickerProviderStateMixin {
  int _page = 0;
  bool _userMuted = false; // user's explicit mute choice for THIS card
  // TRUE when the attached audio track failed to play — the clip then
  // carries the sound itself instead of the post being SILENT forever
  // (video muted + dead track was the "post plays but no audio" bug).
  bool _trackFailed = false;
  bool _visible = false; // ≥60% of the media area on screen
  bool _captionExpanded = false;
  final List<TapGestureRecognizer> _recognizers = [];
  late final AnimationController _likeC =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  late final Animation<double> _likeScale =
      CurvedAnimation(parent: _likeC, curve: Curves.elasticOut);

  Post get post => widget.post;

  bool get _hasVideo => post.media.any((m) => m.type == 'video');
  bool get _hasAudioTrack => (post.audioPath ?? '').isNotEmpty;

  /// AUTOPLAY AUDIO OWNER — only the most-visible video/audio post in the
  /// feed plays sound; everything else pauses. Claimed when ≥60% visible.
  bool get _isAudioOwner => ref.watch(feedAudioOwnerProvider) == post.id;

  @override
  void dispose() {
    // If this card owned the feed audio, release the slot.
    if (ref.read(feedAudioOwnerProvider) == post.id) {
      ref.read(feedAudioOwnerProvider.notifier).state = null;
    }
    _likeC.dispose();
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  void _onVisibility(VisibilityInfo info) {
    final vis = info.visibleFraction >= 0.6;
    if (vis == _visible) return;
    _visible = vis;
    if (vis && (_hasVideo || _hasAudioTrack)) {
      // Claim the audio slot — the previous owner auto-pauses.
      ref.read(feedAudioOwnerProvider.notifier).state = post.id;
    }
    if (mounted) setState(() {});
  }

  /// Fullscreen VIDEO viewer — actually plays the clip (the old viewer
  /// rendered a frozen tile for videos). Photos keep the zoomable viewer.
  void _openViewer(String src, {bool isVideo = false}) {
    if (!isVideo) {
      showDialog(
        context: context,
        barrierColor: Colors.black.withOpacity(0.92),
        builder: (_) => Dialog.fullscreen(
          backgroundColor: Colors.transparent,
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: InteractiveViewer(
              maxScale: 4,
              child: Center(child: RzMediaImage(src: src, fit: BoxFit.contain)),
            ),
          ),
        ),
      );
      return;
    }
    showDialog(
      context: context,
      barrierColor: Colors.black,
      barrierDismissible: false,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              RzVideoPlayer(src: src, active: true, loop: false),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: Colors.white, size: 28),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _like({bool burst = false}) {
    // Double-tap only ADDS a like — never removes one (Instagram style).
    if (burst && post.liked) {
      _likeC.forward(from: 0);
      return;
    }
    ref.read(feedProvider.notifier).toggleLike(post.id);
    if (burst) _likeC.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userByIdProvider(post.userId));
    final collab =
        post.collabUserId != null ? ref.watch(userByIdProvider(post.collabUserId!)) : null;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(RzTheme.rLg),
        border: Border.all(color: RzColors.stroke),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
            child: Row(
              children: [
                AppAvatar(
                  src: user.avatar,
                  size: 40,
                  ring: true,
                  ringSeen: true,
                  online: user.isOnline,
                  onTap: () => context.push('/user/${user.id}'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: GestureDetector(
                              onTap: () => context.push('/user/${user.id}'),
                              child: Text(user.username,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontFamily: ReelzoTheme.fontFamily,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: RzColors.textPrimary)),
                            ),
                          ),
                          if (user.verified) ...[
                            const SizedBox(width: 4),
                            const VerifiedBadge(size: 14),
                          ],
                          if (collab != null) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.group_add_rounded,
                                size: 13, color: RzColors.accent),
                          ],
                          const SizedBox(width: 6),
                          Text('· ${RzFormatters.timeAgo(post.minutesAgo)}',
                              style: const TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 12,
                                  color: RzColors.textTertiary)),
                        ],
                      ),
                      if (post.location.isNotEmpty)
                        Text(post.location,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 11,
                                color: RzColors.textSecondary)),
                    ],
                  ),
                ),
                if (post.pinned)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Icon(Icons.push_pin_rounded,
                        size: 14, color: RzColors.textTertiary),
                  ),
                IconButton(
                  icon: const Icon(Icons.more_horiz_rounded,
                      color: RzColors.textSecondary),
                  onPressed: () => _postOptions(context),
                ),
              ],
            ),
          ),

          // ── Media (AUTOPLAY: visible video/audio posts play by
          // themselves; the audio owner is the one ≥60% on screen) ──
          VisibilityDetector(
            key: Key('post_media_${post.id}'),
            onVisibilityChanged: _onVisibility,
            child: GestureDetector(
              onDoubleTap: () => _like(burst: true),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: post.media.first.aspect,
                    child: PageView.builder(
                      itemCount: post.media.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (context, i) => _mediaView(
                            post.media[i].src,
                            isVideo: post.media[i].type == 'video',
                            index: i,
                          ),
                    ),
                  ),
                  // burst heart
                  FadeTransition(
                    opacity: _likeScale,
                    child: ScaleTransition(
                      scale: _likeScale,
                      child: const Icon(Icons.favorite_rounded,
                          size: 96, color: Colors.white70),
                    ),
                  ),
                  // carousel dots + counter
                  if (post.isCarousel)
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text('${_page + 1}/${post.media.length}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  if (post.music != null)
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: _MusicChip(
                        music: post.music!,
                        audioPath: post.audioPath,
                        // AUTOPLAY: the attached track IS the post's sound
                        // — it plays (with the clip muted) whenever this
                        // card owns the feed audio, video or not. If the
                        // track fails, [_trackFailed] unmutes the clip.
                        autoPlaying: _isAudioOwner && _visible,
                        onTrackFailed: () {
                          if (!_trackFailed) setState(() => _trackFailed = true);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),

          // ── Actions ──
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Row(
              children: [
                _ActionBtn(
                  icon: post.liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: post.liked ? RzColors.brandPink : RzColors.textPrimary,
                  label: post.hideLikeCount
                      ? ''
                      : RzFormatters.compact(post.likes),
                  onTap: () => _like(),
                ),
                _ActionBtn(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: RzFormatters.compact(post.comments),
                  onTap: post.commentsDisabled ? null : widget.onOpenComments,
                ),
                _ActionBtn(
                  icon: Icons.repeat_rounded,
                  color:
                      post.reposted ? RzColors.success : RzColors.textPrimary,
                  label: RzFormatters.compact(post.shares),
                  onTap: () =>
                      ref.read(feedProvider.notifier).toggleRepost(post.id),
                ),
                _ActionBtn(
                  icon: Icons.send_outlined,
                  label: '',
                  onTap: () async {
                    final shared = await openShareSheet(
                      context,
                      SharedItem(
                        kind: 'post',
                        id: post.id,
                        caption: post.caption,
                        media: post.media.isNotEmpty ? post.media.first.src : null,
                      ),
                    );
                    // Only count REAL shares (sent to a chat / copied / linked out).
                    if (shared == true) {
                      ref.read(contentRepoProvider).sharePost(post.id);
                    }
                  },
                ),
                const Spacer(),
                _ActionBtn(
                  icon: post.saved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: post.saved ? RzColors.brandAmber : RzColors.textPrimary,
                  label: '',
                  onTap: () =>
                      ref.read(feedProvider.notifier).toggleSave(post.id),
                ),
              ],
            ),
          ),

          // ── Caption ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: GestureDetector(
              onTap: () =>
                  setState(() => _captionExpanded = !_captionExpanded),
              child: RichText(
                maxLines: _captionExpanded ? null : 2,
                overflow: _captionExpanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                text: _buildCaption(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Videos in the post AUTOPLAY with sound when ≥60% visible AND this card
  // owns the feed audio slot — only one post sounds at a time. The user's
  // mute choice always wins. With a HEALTHY attached audio track the clip
  // plays muted (the track is the sound, played focus-free); if the track
  // failed, the clip unmutes so the post is never silent.
  Widget _mediaView(String src, {bool isVideo = false, int index = 0}) {
    if (isVideo) {
      final pageActive = _page == index;
      final autoSound = _isAudioOwner && _visible && !_userMuted;
      return GestureDetector(
        onTap: () => _openViewer(src, isVideo: true),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RzVideoPlayer(
              key: ValueKey(src),
              src: src,
              active: pageActive && _visible,
              // AUTOPLAY AUDIO: the owner's clip plays unmuted; a healthy
              // attached track keeps the clip silent — the track plays instead.
              muted: (_hasAudioTrack && !_trackFailed) ? true : !autoSound,
              cover: RzMediaImage(src: src, fit: BoxFit.cover),
            ),
            Center(
              child: GestureDetector(
                onTap: () => setState(() => _userMuted = !_userMuted),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.black38,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white30),
                  ),
                  child: Icon(
                    _hasAudioTrack && !_trackFailed
                        ? Icons.music_note_rounded
                        : (!_userMuted && autoSound
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded),
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return GestureDetector(
      onTap: () => _openViewer(src),
      child: RzMediaImage(src: src, fit: BoxFit.cover, width: double.infinity),
    );
  }

  TextSpan _buildCaption(BuildContext context) {
    final spans = <TextSpan>[];
    final pattern = RegExp(r'(#[\w]+|@[\w.]+)');
    final text = post.caption;
    var start = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > start) {
        spans.add(TextSpan(text: text.substring(start, m.start)));
      }
      final token = m.group(0)!;
      final isTag = token.startsWith('#');
      final rec = TapGestureRecognizer()
        ..onTap = () {
          if (isTag) {
            context.push('/hashtag/${token.substring(1)}');
          } else {
            final uname = token.substring(1);
            final u = DemoData.I.users.cast().firstWhere(
                  (u) => u.username == uname,
                  orElse: () => null,
                );
            if (u != null) {
              context.push('/user/${u.id}');
            } else {
              snackbar(context, 'No user @ $uname found');
            }
          }
        };
      _recognizers.add(rec);
      spans.add(TextSpan(
        text: token,
        style: TextStyle(
          color: isTag ? RzColors.accent : RzColors.accentPink,
          fontWeight: FontWeight.w700,
        ),
        recognizer: rec,
      ));
      start = m.end;
    }
    if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
    return TextSpan(
      style: const TextStyle(
          fontFamily: ReelzoTheme.fontFamily,
          fontSize: 13,
          color: RzColors.textPrimary,
          height: 1.45),
      children: spans,
    );
  }

  void _postOptions(BuildContext context) {
    final isMine = post.userId == ref.read(meProvider).id;
    // isScrollControlled + useSafeArea: the sheet can grow to full height
    // and its items NEVER slide under the system/navigation bar.
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isMine) ...[
              _SheetItem(
                icon: Icons.push_pin_outlined,
                label: post.pinned ? 'Unpin from profile' : 'Pin to profile',
                onTap: () {
                  ref.read(feedProvider.notifier).togglePin(post.id);
                  Navigator.pop(sheetCtx);
                },
              ),
              _SheetItem(
                icon: Icons.edit_outlined,
                label: 'Edit caption',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _editCaption(context);
                },
              ),
              _SheetItem(
                icon: Icons.visibility_off_outlined,
                label: post.hideLikeCount
                    ? 'Unhide like count'
                    : 'Hide like count',
                onTap: () {
                  ref
                      .read(feedProvider.notifier)
                      .hideLikeCount(post.id, !post.hideLikeCount);
                  Navigator.pop(sheetCtx);
                },
              ),
              _SheetItem(
                icon: Icons.comment_bank_outlined,
                label: post.commentsDisabled
                    ? 'Turn on commenting'
                    : 'Turn off commenting',
                onTap: () {
                  ref.read(feedProvider.notifier).toggleCommentsOff(post.id);
                  Navigator.pop(sheetCtx);
                },
              ),
              _SheetItem(
                icon: Icons.archive_outlined,
                label: 'Archive',
                onTap: () {
                  ref.read(feedProvider.notifier).archivePost(post.id);
                  Navigator.pop(sheetCtx);
                  snackbar(context, 'Post archived — find it in Archive 📦');
                },
              ),
              _SheetItem(
                icon: Icons.delete_outline_rounded,
                label: 'Delete',
                danger: true,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _confirmDelete(context);
                },
              ),
            ] else ...[
              _SheetItem(
                icon: Icons.bookmark_border_rounded,
                label: post.saved ? 'Remove from saved' : 'Save post',
                onTap: () {
                  ref.read(feedProvider.notifier).toggleSave(post.id);
                  Navigator.pop(sheetCtx);
                },
              ),
              _SheetItem(
                icon: Icons.collections_bookmark_outlined,
                label: 'Save to collection…',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _collectionsSheet(context);
                },
              ),
              _SheetItem(
                icon: Icons.copy_rounded,
                label: 'Copy caption',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: post.caption));
                  Navigator.pop(sheetCtx);
                  snackbar(context, 'Caption copied 🔗');
                },
              ),
              _SheetItem(
                icon: Icons.repeat_rounded,
                label: 'Remix this post',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  // Remix: the reel editor will credit this post's author.
                  ref.read(remixOfProvider.notifier).state = post.id;
                  context.push('/camera');
                },
              ),
              _SheetItem(
                icon: Icons.person_add_disabled_outlined,
                label:
                    'Mute ${ref.read(userByIdProvider(post.userId)).username}',
                onTap: () {
                  ref.read(socialRepoProvider).mute(post.userId);
                  Navigator.pop(sheetCtx);
                  snackbar(context, 'Muted — their posts won\u2019t appear');
                },
              ),
              _SheetItem(
                icon: Icons.flag_outlined,
                label: 'Report',
                danger: true,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _reportSheet(context);
                },
              ),
              _SheetItem(
                icon: Icons.block_rounded,
                label: 'Block @${ref.read(userByIdProvider(post.userId)).username}',
                danger: true,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _confirmBlock(context);
                },
              ),
            ],
            const SizedBox(height: 8),
          ],
          ),
        ),
      ),
    );
  }

  void _editCaption(BuildContext context) {
    final ctl = TextEditingController(text: post.caption);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 20,
            right: 20,
            top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Edit caption',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              maxLines: 4,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary,
                  fontSize: 13.5),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: GhostButton(
                    label: 'Cancel',
                    color: RzColors.textSecondary,
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GhostButton(
                    label: 'Save',
                    color: RzColors.accent,
                    onPressed: () {
                      ref
                          .read(feedProvider.notifier)
                          .updateCaption(post.id, ctl.text);
                      Navigator.pop(ctx);
                      snackbar(context, 'Caption updated');
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // ── Delete with confirmation (destructive = must be explicit) ──
  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AlertDialog(
        backgroundColor: RzColors.surfaceHigh,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RzTheme.rLg)),
        title: const Text('Delete post?',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: RzColors.textPrimary)),
        content: const Text(
            'This post, its likes and its comments will be permanently removed.',
            style: TextStyle(fontSize: 13, color: RzColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: RzColors.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(feedProvider.notifier).deletePost(post.id);
              snackbar(context, 'Post deleted');
            },
            child: const Text('Delete',
                style: TextStyle(
                    color: RzColors.danger, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  // ── Report — a REAL reason picker (Spam / Harassment / Scam /
  //    Misinformation / Other with a text field) ──
  void _reportSheet(BuildContext context) {
    final other = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text('Why are you reporting this post?',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: RzColors.textPrimary)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text(
                    'Your report is anonymous. We review every report.',
                    style:
                        TextStyle(fontSize: 11.5, color: RzColors.textTertiary)),
              ),
              for (final reason in const [
                'Spam',
                'Harassment',
                'Scam or fraud',
                'Misinformation',
              ])
                ListTile(
                  leading: const Icon(Icons.flag_outlined, size: 20),
                  title: Text(reason,
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: RzColors.textPrimary)),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    ref.read(socialRepoProvider).report(post.userId, reason);
                    snackbar(context, 'Report submitted');
                  },
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: TextField(
                  controller: other,
                  maxLines: 2,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      color: RzColors.textPrimary,
                      fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: 'Other — tell us what\u2019s wrong…',
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: GestureDetector(
                    onTap: () {
                      final reason = other.text.trim();
                      if (reason.isEmpty) {
                        snackbar(context, 'Describe the problem first',
                            error: true);
                        return;
                      }
                      Navigator.pop(sheetCtx);
                      ref
                          .read(socialRepoProvider)
                          .report(post.userId, reason);
                      snackbar(context, 'Report submitted');
                    },
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text('Submit report',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Block with confirmation — REAL deep block via SocialRepository ──
  void _confirmBlock(BuildContext context) {
    final user = ref.read(userByIdProvider(post.userId));
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => AlertDialog(
        backgroundColor: RzColors.surfaceHigh,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RzTheme.rLg)),
        title: Text('Block @${user.username}?',
            style: const TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: RzColors.textPrimary)),
        content: const Text(
            'They won\u2019t be able to follow you, comment on your posts or see your content.',
            style: TextStyle(fontSize: 13, color: RzColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel',
                style: TextStyle(color: RzColors.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(socialRepoProvider).block(post.userId);
              snackbar(context, 'Blocked @${user.username} 🚫');
            },
            child: const Text('Block',
                style: TextStyle(
                    color: RzColors.danger, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  // ── Save to collection — REAL collections with instant checkmarks ──
  void _collectionsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (_) => _SaveToCollectionSheet(
        postId: post.id,
        onAddedToCollection: () {
          if (!post.saved) {
            ref.read(feedProvider.notifier).toggleSave(post.id);
          }
        },
      ),
    );
  }
}

/// Bottom sheet listing the user's saved collections. Tapping a collection
/// toggles the post's membership (checkmark feedback is instant); a
/// "New collection" field creates one on the fly.
class _SaveToCollectionSheet extends ConsumerStatefulWidget {
  final String postId;
  final VoidCallback onAddedToCollection;

  const _SaveToCollectionSheet({
    required this.postId,
    required this.onAddedToCollection,
  });

  @override
  ConsumerState<_SaveToCollectionSheet> createState() =>
      _SaveToCollectionSheetState();
}

class _SaveToCollectionSheetState
    extends ConsumerState<_SaveToCollectionSheet> {
  final _name = TextEditingController();
  late Map<String, List<String>> _cols;

  @override
  void initState() {
    super.initState();
    // Local copy → setState gives instant checkmark feedback.
    _cols = {
      for (final e in ref.read(contentRepoProvider).collections().entries)
        e.key: [...e.value],
    };
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _toggle(String name) {
    final repo = ref.read(contentRepoProvider);
    final inCol = _cols[name]?.contains(widget.postId) ?? false;
    if (inCol) {
      repo.removeFromCollection(widget.postId, name);
      setState(() => _cols[name]?.remove(widget.postId));
    } else {
      repo.saveToCollection(widget.postId, name);
      widget.onAddedToCollection();
      setState(() => _cols[name]?.add(widget.postId));
    }
  }

  void _create() {
    final n = _name.text.trim();
    if (n.isEmpty) {
      snackbar(context, 'Give the collection a name', error: true);
      return;
    }
    ref.read(contentRepoProvider).createCollection(n);
    setState(() => _cols.putIfAbsent(n, () => []));
    _name.clear();
  }

  @override
  Widget build(BuildContext context) {
    final names = _cols.keys.toList();
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text('Save to collection',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: RzColors.textPrimary)),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Text('Tap a collection to add or remove this post',
                  style:
                      TextStyle(fontSize: 11.5, color: RzColors.textTertiary)),
            ),
            if (names.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Text('No collections yet — create your first one ⤵',
                    style:
                        TextStyle(fontSize: 12.5, color: RzColors.textSecondary)),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final name in names)
                      ListTile(
                        leading: const Icon(Icons.folder_special_outlined,
                            size: 21, color: RzColors.accent),
                        title: Text(name,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: RzColors.textPrimary)),
                        subtitle: Text(
                            '${_cols[name]!.length} saved',
                            style: const TextStyle(
                                fontSize: 11,
                                color: RzColors.textTertiary)),
                        trailing: Icon(
                            _cols[name]!.contains(widget.postId)
                                ? Icons.check_circle_rounded
                                : Icons.add_circle_outline_rounded,
                            size: 22,
                            color: _cols[name]!.contains(widget.postId)
                                ? RzColors.success
                                : RzColors.textTertiary),
                        onTap: () => _toggle(name),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _name,
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          color: RzColors.textPrimary,
                          fontSize: 13.5),
                      decoration: const InputDecoration(
                          hintText: 'New collection name'),
                      onSubmitted: (_) => _create(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: _create,
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text('Create',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _ActionBtn({
    required this.icon,
    required this.label,
    this.color = RzColors.textPrimary,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 23, color: color),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 5),
              Text(label,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: RzColors.textSecondary)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Post music chip — with an attached REAL audio file it plays on its own
/// when the card owns the feed-audio slot (AUTOPLAY), plus tap toggle.
/// A missing file surfaces an honest toast instead of dying silently.
class _MusicChip extends StatefulWidget {
  final String music;
  final String? audioPath;
  final bool autoPlaying; // feed autoplay wants this track playing NOW
  final VoidCallback? onTrackFailed; // clip must take over the sound

  const _MusicChip({
    required this.music,
    required this.autoPlaying,
    this.audioPath,
    this.onTrackFailed,
  });

  @override
  State<_MusicChip> createState() => _MusicChipState();
}

class _MusicChipState extends State<_MusicChip> {
  AudioPlayer? _player;
  bool _playing = false;
  bool _starting = false; // guards double autoplay ticks
  bool _failedOnce = false;
  StreamSubscription? _doneSub;

  bool get playable =>
      widget.audioPath != null && widget.audioPath!.isNotEmpty;

  @override
  void dispose() {
    _doneSub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    if (_starting) return;
    _starting = true;
    // v4.7.0 VAULT-AWARE RESOLVE — the track may live in the 3GB vault
    // (vault://) with chunks still arriving from the mesh; we ask for
    // them and WAIT instead of instantly toasting "file not found".
    // Bundled FLAREX KING tracks ('asset:...') ship inside the APK.
    final resolved = await resolveAudioToDevicePath(widget.audioPath!);
    if (resolved == null) {
      if (mounted) setState(() => _playing = false);
      if (mounted && !_failedOnce) {
        setState(() => _failedOnce = true);
        rzToast('Audio file is missing on this device', error: true);
      }
      widget.onTrackFailed?.call();
      _starting = false;
      return;
    }
    try {
      _player ??= AudioPlayer();
      // Focus-free playback — the track must never steal Android audio
      // focus from (or lose it to) the post's video ExoPlayer. They
      // coexist; the muted clip stays silent while the track sounds.
      await _player!.setAudioContext(
          AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
      _doneSub?.cancel();
      _doneSub = _player!.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _playing = false);
      });
      await _player!.play(rzAudioSource(resolved));
      // VERIFY playback really started — async failures otherwise read
      // as "post plays but the audio doesn't".
      await Future.delayed(const Duration(milliseconds: 700));
      if (_player?.state != PlayerState.playing) {
        if (mounted) setState(() => _playing = false);
        widget.onTrackFailed?.call();
        return;
      }
      if (mounted) {
        setState(() {
          _playing = true;
          _failedOnce = false;
        });
      }
    } catch (_) {
      // The file may be gone (re-install, storage clean) — be honest.
      if (mounted && !_failedOnce) {
        setState(() => _failedOnce = true);
        rzToast('Audio file is missing on this device', error: true);
      }
      if (mounted) setState(() => _playing = false);
      // Tell the card so the VIDEO un-mutes — the post never goes silent.
      widget.onTrackFailed?.call();
    } finally {
      _starting = false;
    }
  }

  Future<void> _toggle() async {
    if (!playable) return;
    if (_playing) {
      await _player?.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    await _play();
  }

  @override
  void didUpdateWidget(covariant _MusicChip old) {
    super.didUpdateWidget(old);
    // AUTOPLAY sync — starts when the card scrolls into view, stops when
    // another post claims the audio slot (or the card scrolls away).
    if (!playable) return;
    if (widget.autoPlaying && !_playing) {
      _play();
    } else if (!widget.autoPlaying && _playing) {
      _player?.stop();
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(100),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black38,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (playable)
                GestureDetector(
                  onTap: _toggle,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: _playing
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: _EqBars(),
                          )
                        : const Icon(Icons.play_arrow_rounded,
                            size: 15, color: Colors.white),
                  ),
                )
              else
                const Icon(Icons.music_note_rounded,
                    size: 13, color: Colors.white),
              const SizedBox(width: 5),
              Flexible(
                child: Text(widget.music,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tiny 3-bar equalizer shown while the track auto-plays.
class _EqBars extends StatefulWidget {
  const _EqBars();

  @override
  State<_EqBars> createState() => _EqBarsState();
}

class _EqBarsState extends State<_EqBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 2.4,
              height: 5 +
                  8 * (0.4 + 0.6 * (1 - (2 * _c.value - 1).abs())).toDouble() *
                      (i == 1 ? 1 : 0.6),
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}

class _SheetItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool danger;
  final VoidCallback onTap;

  const _SheetItem({
    required this.icon,
    required this.label,
    this.danger = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon,
          color: danger ? RzColors.danger : RzColors.textPrimary, size: 22),
      title: Text(label,
          style: TextStyle(
              fontFamily: ReelzoTheme.fontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: danger ? RzColors.danger : RzColors.textPrimary)),
    );
  }
}
