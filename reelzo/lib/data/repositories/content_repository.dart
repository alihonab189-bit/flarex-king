import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../models/post_model.dart';
import '../../models/reel_model.dart';
import '../../models/reel_ad_catalog.dart';
import '../../models/user_model.dart';
import '../demo/demo_data.dart';
import '../services/rz_node_db.dart';
import '../services/rz_paths.dart';
import '../services/rz_sync.dart';
import '../services/rz_status.dart';
import '../../providers/auth_providers.dart';
import '../../providers/settings_providers.dart';
import 'auth_repository.dart' show AppLatency;

/// Fire-and-forget cloud write (errors swallowed — retry loop handles it).
void _cloud(Future<void> f) {
  f.catchError((_) {});
}

/// Content operations: feed, posts, reels, comments, engagement.
abstract class ContentRepository {
  // Feed
  List<Post> followingFeed();
  List<Post> recommendedFeed();
  List<Post> postsByUser(String userId);
  List<Post> savedPosts();
  List<Post> archivedPosts();

  // Engagement
  Post? toggleLike(String postId);
  Post? toggleSave(String postId);
  Post? toggleRepost(String postId);
  Post? togglePin(String postId);
  Post? updateCaption(String postId, String caption);
  Post? deletePost(String postId);
  Post? hideLikeCount(String postId, bool hide);
  Post? toggleCommentsOff(String postId);
  Post? archivePost(String postId);
  Post? unarchivePost(String postId);

  // Comments
  List<Comment> commentsFor(String postId);
  Comment addComment(String postId, String text, {String? parentId, String? image});
  Comment toggleCommentLike(String postId, String commentId);
  Comment reactToComment(String postId, String commentId, String emoji);
  void deleteComment(String postId, String commentId);
  void pinComment(String postId, String commentId);
  void approveComment(String postId, String commentId);

  // Collections (saved posts, real persistence)
  Map<String, List<String>> collections();
  void saveToCollection(String postId, String collection);
  void removeFromCollection(String postId, String collection);
  void createCollection(String name);
  void deleteCollection(String name);

  // Reels
  List<Reel> reelsFeed();
  List<Reel> reelsByUser(String userId);
  Reel? reelById(String reelId);
  Reel toggleReelLike(String reelId);
  Reel toggleReelSave(String reelId);

  // Sharing (increments share counters; actual delivery via share sheet)
  void sharePost(String postId);
  void shareReel(String reelId);

  // Reel views (increments when a reel actually plays)
  void watchReel(String reelId);

  // Create
  Post createPost({
    required String caption,
    required List<MediaItem> media,
    String location = '',
    String? music,
    String? audioPath,
    String? altText,
    List<String> hashtags = const [],
    List<String> mentions = const [],
    String? collabUserId,
  });
  Reel createReel({
    required String caption,
    required String cover,
    String? videoUrl, // the REAL recorded/picked video (file path or url)
    String location = '',
    String? music,
    String? audioPath,
    List<String> hashtags = const [],
    String? collabUserId,
    bool isRemix = false,
  });
}

class ContentRepositoryImpl implements ContentRepository {
  final Ref _ref;
  ContentRepositoryImpl(this._ref);

  bool get _demo => true; // see ContentRepositoryImpl note
  String get _meId => DemoData.I.currentUserId;

  // (comment threads accessor restored below)
  Map<String, List<Comment>> get _comments => DemoData.I.commentsByPost;

  @override
  List<Post> followingFeed() {
    if (_demo) {
      final blocked = _ref.read(blockedUsersProvider);
      final muted = _ref.read(mutedUsersProvider);
      final followingIds = DemoData.I.users
          .where((u) => u.id != _meId && u.isFollowing)
          .map((u) => u.id)
          .toSet();
      final feed = DemoData.I.posts
          .where((p) =>
              !p.archived &&
              (followingIds.contains(p.userId) || p.userId == _meId) &&
              !blocked.contains(p.userId) &&
              !muted.contains(p.userId))
          .toList();
      feed.sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return a.minutesAgo.compareTo(b.minutesAgo);
      });
      // Followed hashtags surface fresh posts in the Following feed.
      final tagPosts = DemoData.I.posts
          .where((p) =>
              !p.archived &&
              !followingIds.contains(p.userId) &&
              p.userId != _meId &&
              !blocked.contains(p.userId) &&
              !muted.contains(p.userId) &&
              p.hashtags.any(_followedTags.contains))
          .toList()
        ..sort((a, b) => a.minutesAgo.compareTo(b.minutesAgo));
      feed.addAll(tagPosts.take(8));
      return feed;
    }
    return [];
  }

  Set<String> get _followedTags =>
      followedTagsCache; // preloaded in main() before the first frame

  @override
  List<Post> recommendedFeed() {
    if (_demo) {
      final blocked = _ref.read(blockedUsersProvider);
      // Private accounts only surface content to their followers.
      final visible = DemoData.I.users
          .where((u) => !u.isPrivate || u.id == _meId || u.isFollowing)
          .map((u) => u.id)
          .toSet();
      // Deterministic engagement ranking (no random reshuffle): heavier
      // weight on conversations & shares, decayed by post age.
      final f = DemoData.I.posts
          .where((p) =>
              !p.archived &&
              visible.contains(p.userId) &&
              !blocked.contains(p.userId))
          .toList();
      double score(Post p) =>
          (p.likes + p.comments * 2.5 + p.shares * 3 + p.saves * 1.5) /
          (p.minutesAgo + 120);
      // FRESH UPLOADS FIRST — your brand-new post is always at the very
      // top of For You (it used to sink under big demo posts and look
      // like "nothing happened").
      int rank(Post p) => p.minutesAgo <= 0 ? 0 : 1;
      f.sort((a, b) {
        final ra = rank(a);
        final rb = rank(b);
        if (ra != rb) return ra.compareTo(rb);
        if (ra == 0) return a.minutesAgo.compareTo(b.minutesAgo);
        return score(b).compareTo(score(a));
      });
      return f;
    }
    return [];
  }

  @override
  List<Post> postsByUser(String userId) => _demo
      ? DemoData.I.posts
          .where((p) => p.userId == userId && !p.archived)
          .toList()
      : [];

  @override
  List<Post> savedPosts() => _demo
      ? DemoData.I.posts.where((p) => p.saved && !p.archived).toList()
      : [];

  @override
  List<Post> archivedPosts() {
    if (_demo) {
      final archived = DemoData.I.posts
          .where((p) => p.userId == _meId && p.archived)
          .toList();
      return archived;
    }
    return [];
  }

  Post? _mutate(String postId, Post Function(Post) fn) {
    final i = DemoData.I.posts.indexWhere((p) => p.id == postId);
    if (i < 0) return null; // not a post (reel ids are handled separately)
    DemoData.I.posts[i] = fn(DemoData.I.posts[i]);
    return DemoData.I.posts[i];
  }

  @override
  Post? toggleLike(String postId) {
    final p = _mutate(postId, (p) {
      final liked = !p.liked;
      return p.copyWith(
          liked: liked, likes: p.likes + (liked ? 1 : -1));
    });
    if (p != null && RzSync.I.attached) {
      _cloud(RzSync.I.pushLike(
        postId: postId,
        authorUid: p.userId,
        liked: p.liked,
        newCount: p.likes,
        myName: DemoData.I.me.username,
      ));
    }
    return p;
  }

  @override
  Post? toggleSave(String postId) {
    final p = _mutate(postId, (p) {
      final saved = !p.saved;
      return p.copyWith(saved: saved, saves: p.saves + (saved ? 1 : -1));
    });
    if (p != null && RzSync.I.attached) {
      _cloud(RzSync.I.pushSave(postId, p.saved ? 'All posts' : null));
    }
    return p;
  }

  /// Repost creates a REAL artifact: a copy of the post on your profile/feed
  /// (id `rp_<me>_<postId>`). Un-reposting removes it again.
  @override
  Post? toggleRepost(String postId) {
    final updated = _mutate(postId, (p) {
      final r = !p.reposted;
      return p.copyWith(reposted: r, shares: p.shares + (r ? 1 : -1));
    });
    if (updated == null) return null;
    final artifactId = 'rp_${_meId}_$postId';
    final existing =
        DemoData.I.posts.indexWhere((p) => p.id == artifactId);
    if (updated.reposted && existing < 0) {
      final author = DemoData.I.userById(updated.userId).username;
      final artifact = updated.copyWith(
        id: artifactId,
        userId: _meId,
        caption: '⟳ Reposted from @$author\n\n${updated.caption}',
        minutesAgo: 0,
        pinned: false,
        liked: false,
        saved: false,
        reposted: false,
        likes: 0,
        comments: 0,
        shares: 0,
        saves: 0,
      );
      DemoData.I.posts.insert(0, artifact);
      // REAL: the repost artifact is a real post on the network too.
      if (RzSync.I.attached) {
        _cloud(RzSync.I.pushPost(artifact));
      }
    } else if (!updated.reposted && existing >= 0) {
      DemoData.I.posts.removeAt(existing);
      if (RzSync.I.attached) {
        _cloud(RzSync.I.deletePost(artifactId));
      }
    }
    return updated;
  }

  @override
  Post? togglePin(String postId) {
    final p = _mutate(postId, (p) => p.copyWith(pinned: !p.pinned));
    // v4.4.0 FIX: the pinned flag now writes to the network node AND
    // broadcasts — new followers/devices see the pin.
    if (p != null && RzSync.I.attached) {
      _cloud(RzNodeDB.I.put('${RzDbPaths.nPosts}/$postId/pinned', p.pinned)
          .then((_) => RzSync.I.broadcastPost(postId)));
    }
    return p;
  }

  @override
  Post? updateCaption(String postId, String caption) {
    final p = _mutate(postId, (p) => p.copyWith(caption: caption));
    if (p != null && RzSync.I.attached) {
      _cloud(RzNodeDB.I
          .put('${RzDbPaths.nPosts}/$postId/caption', caption)
          .then((_) => RzSync.I.broadcastPost(postId)));
    }
    return p;
  }

  @override
  Post? deletePost(String postId) {
    final i = DemoData.I.posts.indexWhere((e) => e.id == postId);
    if (i < 0) return null;
    final p = DemoData.I.posts[i];
    DemoData.I.posts.removeAt(i);
    DemoData.I.commentsByPost.remove(postId);
    // v4.4.0 FIX: the comment thread is deleted with the post (the old
    // code left an orphaned thread the UI promised was gone).
    if (RzSync.I.attached) {
      _cloud(RzSync.I.deleteCommentsTree(postId));
      if (!postId.startsWith('rp_')) {
        _cloud(RzSync.I.deletePost(postId));
        _cloud(RzSync.I.bumpPostsCount(_meId, -1));
      }
    }
    return p;
  }

  @override
  Post? hideLikeCount(String postId, bool hide) {
    final p = _mutate(postId, (p) => p.copyWith(hideLikeCount: hide));
    // v4.4.0 FIX: hide-like-count now travels (was a local illusion).
    if (p != null && RzSync.I.attached) {
      _cloud(RzNodeDB.I.put('${RzDbPaths.nPosts}/$postId/hideLikeCount', hide)
          .then((_) => RzSync.I.broadcastPost(postId)));
    }
    return p;
  }

  @override
  Post? toggleCommentsOff(String postId) {
    final p = _mutate(postId, (p) => p.copyWith(commentsDisabled: !p.commentsDisabled));
    if (p != null && RzSync.I.attached) {
      _cloud(RzNodeDB.I
          .put('${RzDbPaths.nPosts}/$postId/commentsDisabled', p.commentsDisabled)
          .then((_) => RzSync.I.broadcastPost(postId)));
    }
    return p;
  }

  @override
  Post? archivePost(String postId) =>
      _mutate(postId, (p) => p.copyWith(archived: true, pinned: false));

  @override
  Post? unarchivePost(String postId) =>
      _mutate(postId, (p) => p.copyWith(archived: false));

  @override
  List<Comment> commentsFor(String postId) {
    final list = _comments.putIfAbsent(postId, () => []);
    // REAL comments arrive from the mesh — pull and MERGE on first open
    // and again while the thread stays open (v4.4.0: merge instead of
    // only-first-open, so peers' comments appear live; dedupe by id).
    final netKey = postId.startsWith('reel_') ? postId.substring(5) : postId;
    if (RzSync.I.attached && !postId.startsWith('local')) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final last = _lastCommentPull[postId] ?? 0;
      if (now - last > 4000) {
        _lastCommentPull[postId] = now;
        _cloud(RzSync.I.pullComments(netKey).then((remote) {
          if (remote.isEmpty) return;
          final cur = _comments[postId];
          if (cur == null) return;
          final have = cur.map((c) => c.id).toSet();
          var changed = false;
          for (final rc in remote) {
            if (!have.contains(rc.id)) {
              cur.add(rc);
              changed = true;
            }
          }
          if (changed) {
            cur.sort((a, b) => b.minutesAgo.compareTo(a.minutesAgo));
            _ref.read(usersVersionProvider.notifier).state++;
          }
        }));
      }
    }
    return list;
  }

  final Map<String, int> _lastCommentPull = {};

  @override
  Comment addComment(String postId, String text, {String? parentId, String? image}) {
    // v4.4.0 FIX: commentControl ("Comments: everyone/followers/off") was
    // persisted but enforced NOWHERE — every post accepted comments.
    final owner = postId.startsWith('reel_')
        ? DemoData.I.reels.cast<Reel?>().firstWhere(
              (r) => 'reel_${r!.id}' == postId,
              orElse: () => null,
            )?.userId
        : DemoData.I.posts.cast<Post?>().firstWhere(
              (p) => p!.id == postId,
              orElse: () => null,
            )?.userId;
    if (owner != null && owner != _meId) {
      final policy = _ref.read(settingsProvider).commentControl;
      if (policy == 'off') {
        throw RzCommentClosed('The author has limited comments on this post');
      }
      if (policy == 'followers' &&
          !(DemoData.I.followGraph[owner]?.contains(_meId) ?? false)) {
        throw RzCommentClosed(
            'Only followers can comment on this post');
      }
    }
    // Restricted users' comments land behind approval on posts they don't own.
    final restricted = _ref.read(restrictedUsersProvider).contains(_meId);
    final needsApproval = restricted && owner != null && owner != _meId;
    final c = Comment(
      id: 'c_${const Uuid().v4().substring(0, 8)}',
      userId: _meId,
      text: text,
      minutesAgo: 0,
      parentId: parentId,
      image: image,
      pending: needsApproval,
    );
    if (_demo) {
      _comments.putIfAbsent(postId, () => []).insert(0, c);
      // Reels keep their comment count on the Reel object ('reel_<id>').
      if (postId.startsWith('reel_')) {
        _mutateReel(postId.substring(5),
            (r) => r.copyWith(comments: r.comments + 1));
      } else {
        _mutate(postId, (p) => p.copyWith(comments: p.comments + 1));
      }
    }
    // REAL cloud comment (+ optional photo upload).
    if (RzSync.I.attached) {
      final authorUid = owner ?? '';
      // v4.4.0 FIX: reel threads are keyed 'reel_<id>' locally but the
      // network post node is 'posts/<id>' (the id itself is 'r_…'). The
      // old code pushed the whole LOCAL key into the DB — comments and
      // counts landed on a junk node no other device ever read.
      final netId =
          postId.startsWith('reel_') ? postId.substring(5) : postId;
      _cloud(() async {
        String? img = c.image;
        if (img != null && img.startsWith('/')) {
          img = await RzSync.I.uploadImageFile(img) ?? img;
        }
        final newCount = postId.startsWith('reel_')
            ? (DemoData.I.reels
                        .cast<Reel?>()
                        .firstWhere((r) => r?.id == netId,
                            orElse: () => null)
                        ?.comments ??
                    0)
            : (DemoData.I.posts
                        .cast<Post?>()
                        .firstWhere((p) => p?.id == netId,
                            orElse: () => null)
                        ?.comments ??
                    0);
        await RzSync.I.pushComment(
          postId: netId,
          authorUid: authorUid,
          c: c.copyWith(image: img),
          newCount: newCount,
          myName: DemoData.I.me.username,
        );
      }());
    }
    return c;
  }

  @override
  Comment toggleCommentLike(String postId, String commentId) {
    final list = _comments[postId]!;
    final i = list.indexWhere((c) => c.id == commentId);
    final c = list[i];
    final liked = !c.liked;
    list[i] = c.copyWith(liked: liked, likes: c.likes + (liked ? 1 : -1));
    if (RzSync.I.attached) {
      // v4.4.0: per-user likedBy map + node broadcast — the old raw total
      // was last-writer-wins across the mesh.
      _cloud(RzSync.I.pushCommentLike(
        postId: postId.startsWith('reel_')
            ? postId.substring(5)
            : postId,
        commentId: commentId,
        liked: liked,
      ));
    }
    return list[i];
  }

  /// REAL emoji reaction toggle (persisted with the comment thread).
  @override
  Comment reactToComment(String postId, String commentId, String emoji) {
    final list = _comments[postId]!;
    final i = list.indexWhere((c) => c.id == commentId);
    final c = list[i];
    final reactions = [...c.reactions];
    if (reactions.contains(emoji)) {
      reactions.remove(emoji);
    } else {
      reactions.add(emoji);
    }
    list[i] = c.copyWith(reactions: reactions);
    // v4.4.0: reactions now PERSIST on the comment node and broadcast.
    if (RzSync.I.attached) {
      _cloud(RzSync.I.pushCommentPatch(
        postId: postId.startsWith('reel_')
            ? postId.substring(5)
            : postId,
        c: list[i],
      ));
    }
    return list[i];
  }

  @override
  void deleteComment(String postId, String commentId) {
    final list = _comments[postId];
    if (list == null) return;
    final removed = list
        .where((c) => c.id == commentId || c.parentId == commentId)
        .length;
    list.removeWhere((c) =>
        c.id == commentId || c.parentId == commentId); // drop replies too
    if (postId.startsWith('reel_')) {
      _mutateReel(postId.substring(5),
          (r) => r.copyWith(comments: max(0, r.comments - removed)));
    } else {
      _mutate(postId, (p) =>
          p.copyWith(comments: max(0, p.comments - removed)));
    }
    // v4.4.0 FIX: the deletion now leaves the device (node remove +
    // obj-del + count push) — deleted comments no longer resurrect from
    // the gossip pull on this device or any other.
    if (RzSync.I.attached) {
      final netId =
          postId.startsWith('reel_') ? postId.substring(5) : postId;
      final newCount = postId.startsWith('reel_')
          ? (DemoData.I.reels
                      .cast<Reel?>()
                      .firstWhere((r) => r?.id == netId, orElse: () => null)
                      ?.comments ??
                  0)
          : (DemoData.I.posts
                      .cast<Post?>()
                      .firstWhere((p) => p?.id == netId, orElse: () => null)
                      ?.comments ??
                  0);
      _cloud(RzSync.I.pushCommentDelete(
        postId: netId,
        commentId: commentId,
        newCount: newCount,
      ));
    }
  }

  /// Post author pins ONE comment to the top (unpins the rest).
  @override
  void pinComment(String postId, String commentId) {
    final list = _comments[postId];
    if (list == null) return;
    for (var i = 0; i < list.length; i++) {
      final c = list[i];
      list[i] = c.copyWith(pinned: c.id == commentId ? !c.pinned : false);
    }
    if (RzSync.I.attached) {
      final pinned = list.firstWhere((c) => c.id == commentId,
          orElse: () => list.first);
      _cloud(RzSync.I.pushCommentPatch(
        postId: postId.startsWith('reel_')
            ? postId.substring(5)
            : postId,
        c: pinned,
      ));
    }
  }

  /// Owner approves a restricted user's pending comment.
  @override
  void approveComment(String postId, String commentId) {
    final list = _comments[postId];
    if (list == null) return;
    final i = list.indexWhere((c) => c.id == commentId);
    if (i >= 0) {
      list[i] = list[i].copyWith(pending: false);
      // v4.4.0: approval persists and broadcasts to the author's device.
      if (RzSync.I.attached) {
        _cloud(RzSync.I.pushCommentPatch(
          postId: postId.startsWith('reel_')
              ? postId.substring(5)
              : postId,
          c: list[i],
        ));
      }
    }
  }

  // ── REAL saved collections ──────────────────────────────────────────
  @override
  Map<String, List<String>> collections() => DemoData.I.savedCollections;

  @override
  void saveToCollection(String postId, String collection) {
    final list = DemoData.I.savedCollections.putIfAbsent(collection, () => []);
    if (!list.contains(postId)) list.insert(0, postId);
    // Saving to a collection also saves the post itself.
    _mutate(postId, (p) => p.saved ? p : p.copyWith(saved: true, saves: p.saves + 1));
    // v4.4.0: the membership syncs (old code was local-only and the
    // merge wiped custom collections on every pull).
    if (RzSync.I.attached) {
      _cloud(RzSync.I.pushSave(postId, collection));
    }
  }

  @override
  void removeFromCollection(String postId, String collection) {
    DemoData.I.savedCollections[collection]?.remove(postId);
    // v4.4.0 FIX: push the removal or _mergeSaves resurrected the
    // membership on every gossip pull.
    if (RzSync.I.attached) {
      _cloud(RzSync.I.pushSave(postId, null));
    }
  }

  @override
  void createCollection(String name) {
    final n = name.trim();
    if (n.isEmpty) return;
    DemoData.I.savedCollections.putIfAbsent(n, () => []);
  }

  @override
  void deleteCollection(String name) {
    final ids = DemoData.I.savedCollections.remove(name);
    // v4.4.0: every membership of a deleted collection is unsaved on the
    // network too (old code left them, so the collection grew back).
    if (RzSync.I.attached && ids != null) {
      for (final id in ids) {
        _cloud(RzSync.I.pushSave(id, null));
      }
    }
  }

  @override
  List<Reel> reelsFeed() {
    if (_demo) {
      final blocked = _ref.read(blockedUsersProvider);
      final visible = DemoData.I.users
          .where((u) => !u.isPrivate || u.id == _meId || u.isFollowing)
          .map((u) => u.id)
          .toSet();
      final r = DemoData.I.reels
          .where((x) => visible.contains(x.userId) && !blocked.contains(x.userId))
          .toList();
      double score(Reel x) =>
          (x.likes + x.comments * 2.0 + x.shares * 3.0 + x.views * 0.1);
      // FRESH UPLOADS FIRST — a reel you just posted plays at the top of
      // the feed (newest first), classic demo reels rank below it by
      // engagement. This is why new reels are never "lost" anymore.
      int rank(Reel x) => x.createdAtMs > 0 ? 0 : 1;
      r.sort((a, b) {
        final ra = rank(a);
        final rb = rank(b);
        if (ra != rb) return ra.compareTo(rb);
        if (ra == 0) return b.createdAtMs.compareTo(a.createdAtMs);
        return score(b).compareTo(score(a));
      });
      // SPONSORED PLACEMENTS — ads ride inside the feed every few reels,
      // rendered exactly like organic reels (Instagram-style). Synthetic
      // objects: never persisted, never mutated by view counting.
      return ReelAdCatalog.buildFeed(r);
    }
    return [];
  }

  @override
  List<Reel> reelsByUser(String userId) => _demo
      ? DemoData.I.reels.where((r) => r.userId == userId).toList()
      : [];

  @override
  Reel? reelById(String reelId) {
    for (final r in DemoData.I.reels) {
      if (r.id == reelId) return r;
    }
    return null;
  }

  Reel _mutateReel(String reelId, Reel Function(Reel) fn) {
    final i = DemoData.I.reels.indexWhere((r) => r.id == reelId);
    DemoData.I.reels[i] = fn(DemoData.I.reels[i]);
    return DemoData.I.reels[i];
  }

  @override
  Reel toggleReelLike(String reelId) {
    final r = _mutateReel(reelId, (r) {
      final liked = !r.liked;
      return r.copyWith(liked: liked, likes: r.likes + (liked ? 1 : -1));
    });
    if (r != null && RzSync.I.attached) {
      _cloud(RzSync.I.pushLike(
        postId: reelId,
        authorUid: r.userId,
        liked: r.liked,
        newCount: r.likes,
        myName: DemoData.I.me.username,
      ));
    }
    return r!;
  }

  @override
  Reel toggleReelSave(String reelId) {
    final r = _mutateReel(reelId, (r) {
      final saved = !r.saved;
      return r.copyWith(saved: saved, saves: r.saves + (saved ? 1 : -1));
    });
    // v4.4.0: reel saves sync on the network (were device-local only).
    if (RzSync.I.attached && r != null) {
      _cloud(RzSync.I.pushReelSave(reelId, r.saved));
    }
    return r!;
  }

  @override
  void watchReel(String reelId) {
    _mutateReel(reelId, (r) => r.copyWith(views: r.views + 1));
    // v4.4.0 FIX: reel views never left the device — the view counter on
    // every other phone froze at 0. Now the network node increments.
    if (RzSync.I.attached) {
      _cloud(RzSync.I.bumpReelStat(reelId, 'viewCount', 1));
    }
  }

  @override
  void sharePost(String postId) =>
      _mutate(postId, (p) => p.copyWith(shares: p.shares + 1));

  @override
  void shareReel(String reelId) {
    _mutateReel(reelId, (r) => r.copyWith(shares: r.shares + 1));
    // v4.4.0: share counter syncs like views/likes.
    if (RzSync.I.attached) {
      _cloud(RzSync.I.bumpReelStat(reelId, 'shareCount', 1));
    }
  }

  @override
  Post createPost({
    required String caption,
    required List<MediaItem> media,
    String location = '',
    String? music,
    String? audioPath,
    String? altText,
    List<String> hashtags = const [],
    List<String> mentions = const [],
    String? collabUserId,
  }) {
    final p = Post(
      id: 'p_${const Uuid().v4().substring(0, 8)}',
      userId: _meId,
      media: media,
      caption: caption,
      hashtags: hashtags,
      mentions: mentions,
      location: location,
      music: music,
      audioPath: audioPath,
      altText: altText,
      minutesAgo: 0,
      collabUserId: collabUserId,
    );
    if (_demo) {
      DemoData.I.posts.insert(0, p);
      final i =
          DemoData.I.users.indexWhere((u) => u.id == _meId);
      DemoData.I.users[i] = DemoData.I.users[i]
          .copyWith(postsCount: DemoData.I.users[i].postsCount + 1);
      DemoData.I.logActivity('Posted',
          caption.isEmpty ? 'New post' : caption.split('\n').first);
    }
    // REAL publish: images AND videos → 3GB chunk vault (durable vault://
    // refs, the local post is upgraded in place) → write the post for
    // EVERYONE. v4.4.0 FIX: video media was NEVER uploaded — the create
    // sheet lets users pick videos for posts, but only m.type == 'image'
    // was vaulted, so every video post arrived dead on other devices.
    // v4.7.0: the attached SONG is vaulted too — a device-local audio
    // path can never play on another device ("audio file not found").
    if (RzSync.I.attached) {
      _cloud(() async {
        final cloudMedia = <MediaItem>[];
        for (final m in p.media) {
          var src = m.src;
          if (src.startsWith('/') && !src.startsWith('vault://')) {
            final ref = m.type == 'video'
                ? await RzSync.I.uploadVideoFile(src)
                : await RzSync.I.uploadImageFile(src);
            if (ref != null && ref.isNotEmpty) {
              src = ref;
              final i =
                  DemoData.I.posts.indexWhere((x) => x.id == p.id);
              if (i >= 0) {
                final pi = DemoData.I.posts[i].media
                    .indexWhere((mm) => mm.src == m.src);
                if (pi >= 0) {
                  final media = [...DemoData.I.posts[i].media];
                  media[pi] = MediaItem(
                      type: media[pi].type,
                      src: src,
                      aspect: media[pi].aspect);
                  DemoData.I.posts[i] =
                      DemoData.I.posts[i].copyWith(media: media);
                }
              }
            }
          }
          cloudMedia.add(MediaItem(type: m.type, src: src, aspect: m.aspect));
        }
        var audio = p.audioPath;
        if (audio != null &&
            audio.startsWith('/') &&
            !audio.startsWith('vault://')) {
          final aref = await RzSync.I.uploadAudioFile(audio);
          if (aref != null && aref.isNotEmpty) {
            audio = aref;
            final i = DemoData.I.posts.indexWhere((x) => x.id == p.id);
            if (i >= 0) {
              DemoData.I.posts[i] =
                  DemoData.I.posts[i].copyWith(audioPath: aref);
            }
          }
        }
        await RzSync.I
            .pushPost(p.copyWith(media: cloudMedia, audioPath: audio));
        await RzSync.I.bumpPostsCount(_meId, 1);
      }());
    }
    return p;
  }

  @override
  Reel createReel({
    required String caption,
    required String cover,
    String? videoUrl,
    String location = '',
    String? music,
    String? audioPath,
    List<String> hashtags = const [],
    String? collabUserId,
    bool isRemix = false,
  }) {
    final r = Reel(
      id: 'r_${const Uuid().v4().substring(0, 8)}',
      userId: _meId,
      cover: cover,
      videoUrl: videoUrl,
      caption: caption,
      hashtags: hashtags,
      location: location,
      audio: AudioTrack(
          name: music ?? 'Original audio',
          artist: DemoData.I.userById(_meId).username,
          original: true),
      collabUserId: collabUserId,
      isRemix: isRemix,
      audioPath: audioPath,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (_demo) DemoData.I.reels.insert(0, r);
    // REAL publish: video → 3GB chunk vault FIRST (durable vault:// ref,
    // survives restarts — temp picker paths do not), cover next, then the
    // network post. The local object is upgraded to the vault ref instantly
    // so playback works forever, even with zero peers around.
    // v4.7.0: the attached SONG is vaulted and travels with the reel —
    // before this the track was a device-local path that produced
    // "Audio file is missing" on every other device.
    if (RzSync.I.attached) {
      _cloud(() async {
        String video = r.videoUrl ?? '';
        String cover = r.cover;
        String? audio = r.audioPath;
        if (video.startsWith('/') && !video.startsWith('vault://')) {
          final ref = await RzSync.I.uploadVideoFile(video);
          if (ref != null && ref.isNotEmpty) {
            video = ref;
            final i =
                DemoData.I.reels.indexWhere((x) => x.id == r.id);
            if (i >= 0) {
              DemoData.I.reels[i] =
                  DemoData.I.reels[i].copyWith(videoUrl: ref);
            }
          }
        }
        if (cover.startsWith('/') && !cover.startsWith('vault://')) {
          final cref = await RzSync.I.uploadImageFile(cover);
          if (cref != null && cref.isNotEmpty) {
            cover = cref;
            final i =
                DemoData.I.reels.indexWhere((x) => x.id == r.id);
            if (i >= 0) {
              DemoData.I.reels[i] =
                  DemoData.I.reels[i].copyWith(cover: cref);
            }
          }
        }
        if (audio != null &&
            audio.startsWith('/') &&
            !audio.startsWith('vault://')) {
          final aref = await RzSync.I.uploadAudioFile(audio);
          if (aref != null && aref.isNotEmpty) {
            audio = aref;
            final i = DemoData.I.reels.indexWhere((x) => x.id == r.id);
            if (i >= 0) {
              DemoData.I.reels[i] =
                  DemoData.I.reels[i].copyWith(audioPath: aref);
            }
          }
        }
        if (video.isEmpty) return; // no transport for video yet — stays local
        await RzSync.I.pushPost(
          Post(
            id: r.id,
            userId: r.userId,
            media: [MediaItem(type: 'video', src: video, aspect: 0.56)],
            caption: r.caption,
            hashtags: r.hashtags,
            location: r.location,
            music: r.audio.name,
            audioPath: audio,
          ),
          isReel: true,
        );
        await RzSync.I.bumpPostsCount(_meId, 1);
      }());
    }
    return r;
  }
}

/// v4.4.0 — comment policy rejection (commentControl enforcement).
class RzCommentClosed implements Exception {
  final String message;
  RzCommentClosed(this.message);
  @override
  String toString() => message;
}

/// Follow graph & social graph operations.
class SocialRepository {
  SocialRepository(this._ref) {
    _restorePrivacy();
  }
  final Ref _ref;

  bool get _demo => true; // v4.4.0 FIX: was RzStatus.I.demoMode (false) —
  // this single inverted gate DELETED the entire social layer: follow,
  // unfollow, followers, following, suggestions, close friends, private
  // account access ALL returned empty/no-op. Every other repository runs
  // its real branches; now the social graph does too.
  String get _meId => DemoData.I.currentUserId;

  // ── Privacy sets persistence (blocked / restricted / muted) ──────────
  static const _privacyKey = 'rz_privacy_sets';

  Future<void> _persistPrivacy() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_privacyKey, jsonEncode({
            'blocked': _ref.read(blockedUsersProvider).toList(),
            'restricted': _ref.read(restrictedUsersProvider).toList(),
            'muted': _ref.read(mutedUsersProvider).toList(),
          }));
    } catch (_) {}
  }

  Future<void> _restorePrivacy() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_privacyKey);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _ref.read(blockedUsersProvider.notifier).state =
          ((j['blocked'] as List?) ?? []).cast<String>().toSet();
      _ref.read(restrictedUsersProvider.notifier).state =
          ((j['restricted'] as List?) ?? []).cast<String>().toSet();
      _ref.read(mutedUsersProvider.notifier).state =
          ((j['muted'] as List?) ?? []).cast<String>().toSet();
    } catch (_) {}
  }

  // ── REAL follow graph operations ─────────────────────────────────────
  // The graph lives in DemoData.followGraph (persisted by RzStore):
  // followersOf(X) = followGraph[X]; X follows Y ⇔ Y ∈ followGraph[X].
  // Private accounts route through a follow-REQUEST queue instead.

  bool isFollowing(String userId) {
    if (!_demo) return false;
    if (userId == DemoData.I.currentUserId) return false;
    return DemoData.I.followGraph[userId]
            ?.contains(DemoData.I.currentUserId) ??
        false;
  }

  /// I requested to follow this private account and it's still pending.
  bool hasRequested(String userId) {
    final me = DemoData.I.currentUserId;
    return DemoData.I.followRequests
        .any((r) => r['from'] == me && r['to'] == userId);
  }

  /// Incoming requests for ME (I own a private account).
  List<String> incomingFollowRequests() => [
        for (final r in DemoData.I.followRequests)
          if (r['to'] == DemoData.I.currentUserId) r['from']!,
      ];

  void acceptFollowRequest(String fromId) {
    DemoData.I.followRequests
        .removeWhere((r) => r['from'] == fromId && r['to'] == _meId);
    _addEdge(fromId, _meId);
    // REAL: the requester's follow lands on the network graph.
    if (RzSync.I.attached) {
      _cloud(RzNodeDB.I.patch({
        '${RzDbPaths.nFollows}/$_meId/followers/$fromId': true,
        '${RzDbPaths.nFollows}/$fromId/following/$_meId': true,
        '${RzDbPaths.nFollowRequests}/$_meId/$fromId': null,
      }));
      // v4.4.0: tell the REQUESTER — their 'Requested' button becomes
      // 'Following' and the edge appears on their device instantly.
      _cloud(RzSync.I.sendFollowAccept(fromId));
    }
    _ref.read(usersVersionProvider.notifier).state++;
  }

  void declineFollowRequest(String fromId) {
    DemoData.I.followRequests
        .removeWhere((r) => r['from'] == fromId && r['to'] == _meId);
    // v4.4.0 FIX: without this null-patch the request node stayed in the
    // DB and _mergeFollows resurrected the DECLINED request on every pull.
    if (RzSync.I.attached) {
      _cloud(RzNodeDB.I
          .remove('${RzDbPaths.nFollowRequests}/$_meId/$fromId'));
    }
    _ref.read(usersVersionProvider.notifier).state++;
  }

  void _addEdge(String followerId, String targetId) {
    if (followerId == targetId) return;
    final added = (DemoData.I.followGraph[targetId] ??= {})
        .add(followerId);
    if (!added) return;
    final ti = DemoData.I.users.indexWhere((u) => u.id == targetId);
    if (ti >= 0) {
      DemoData.I.users[ti] = DemoData.I.users[ti]
          .copyWith(followers: DemoData.I.users[ti].followers + 1);
    }
    final fi = DemoData.I.users.indexWhere((u) => u.id == followerId);
    if (fi >= 0) {
      DemoData.I.users[fi] = DemoData.I.users[fi]
          .copyWith(following: DemoData.I.users[fi].following + 1);
    }
    DemoData.I.syncToFlags();
    _ref.read(usersVersionProvider.notifier).state++;
  }

  void _removeEdge(String followerId, String targetId) {
    final removed = DemoData.I.followGraph[targetId]?.remove(followerId) ?? false;
    if (!removed) return;
    final ti = DemoData.I.users.indexWhere((u) => u.id == targetId);
    if (ti >= 0) {
      DemoData.I.users[ti] = DemoData.I.users[ti]
          .copyWith(followers: max(0, DemoData.I.users[ti].followers - 1));
    }
    final fi = DemoData.I.users.indexWhere((u) => u.id == followerId);
    if (fi >= 0) {
      DemoData.I.users[fi] = DemoData.I.users[fi]
          .copyWith(following: max(0, DemoData.I.users[fi].following - 1));
    }
    DemoData.I.syncToFlags();
    _ref.read(usersVersionProvider.notifier).state++;
  }

  /// Follow / unfollow. For PRIVATE accounts the first follow becomes a
  /// REQUEST (UI shows 'Requested') — the owner accepts it later.
  /// Returns the action taken: 'followed' | 'unfollowed' | 'requested' | 'cancelled'.
  String toggleFollow(String userId) {
    final meId = DemoData.I.currentUserId;
    if (userId == meId || !_demo) return 'noop';
    if (isFollowing(userId)) {
      _removeEdge(meId, userId);
      if (RzSync.I.attached) {
        _cloud(RzSync.I.pushFollow(
            target: userId, follow: false, myName: DemoData.I.me.username));
      }
      return 'unfollowed';
    }
    final target = DemoData.I.userById(userId);
    if (target.isPrivate && !hasRequested(userId)) {
      DemoData.I.followRequests.add({'from': meId, 'to': userId});
      _ref.read(usersVersionProvider.notifier).state++;
      if (RzSync.I.attached) {
        _cloud(RzSync.I.pushFollowRequest(userId));
      }
      return 'requested';
    }
    if (target.isPrivate && hasRequested(userId)) {
      // Tap again on 'Requested' → cancel it.
      DemoData.I.followRequests
          .removeWhere((r) => r['from'] == meId && r['to'] == userId);
      _ref.read(usersVersionProvider.notifier).state++;
      // v4.4.0 FIX: clear the request on the network too, or the owner's
      // device still shows it and it resurrects here after a merge.
      if (RzSync.I.attached) {
        _cloud(RzSync.I.sendFollowRequestDel(userId));
      }
      return 'cancelled';
    }
    _addEdge(meId, userId);
    if (RzSync.I.attached) {
      _cloud(RzSync.I.pushFollow(
          target: userId, follow: true, myName: DemoData.I.me.username));
    }
    return 'followed';
  }

  /// Owner removes one of their own followers.
  void removeFollower(String followerId, String ownerId) {
    _removeEdge(followerId, ownerId);
    if (RzSync.I.attached && ownerId == _meId) {
      _cloud(RzNodeDB.I.patch({
        '${RzDbPaths.nFollows}/$ownerId/followers/$followerId': null,
        '${RzDbPaths.nFollows}/$followerId/following/$ownerId': null,
      }));
    }
  }

  /// REAL follower list — actual graph edges, mapped to users.
  List<RzUser> followersOf(String userId) {
    if (!_demo) return [];
    final ids = DemoData.I.followerIds(userId);
    return [
      for (final id in ids)
        if (id != userId) DemoData.I.userById(id)
    ];
  }

  /// REAL following list — everyone [userId] actually follows.
  List<RzUser> followingOf(String userId) {
    if (!_demo) return [];
    return [
      for (final id in DemoData.I.followingIds(userId))
        if (id != userId) DemoData.I.userById(id)
    ];
  }

  /// People who follow the user AND whom the current user also follows.
  List<RzUser> mutualsWith(String userId) {
    if (!_demo) return [];
    final mine = DemoData.I.followingIds(_meId).toSet();
    return [
      for (final id in DemoData.I.followerIds(userId))
        if (mine.contains(id) && id != userId) DemoData.I.userById(id)
    ];
  }

  List<RzUser> suggestions() => _demo
      ? DemoData.I.users
          .where((u) =>
              u.id != DemoData.I.currentUserId &&
              !u.verified &&
              !u.isFollowing)
          .take(6)
          .toList()
      : [];

  /// Block / restrict / mute — persisted in settings sets so the privacy
  /// screen lists reflect them; muted/blocked posts are filtered from feed.
  /// Blocking is DEEP: removes follow edges both ways + logs the action.
  void block(String userId) {
    _addTo(blockedUsersProvider, userId);
    // Blocked users can no longer follow each other — cut both edges.
    _removeEdge(userId, _meId);
    _removeEdge(_meId, userId);
    // v4.4.0 FIX: cut the NETWORK edges too — _mergeFollows used to
    // rebuild the graph from the DB and resurrect the blocked edge.
    if (RzSync.I.attached) {
      _cloud(RzNodeDB.I.patch({
        '${RzDbPaths.nFollows}/$_meId/followers/$userId': null,
        '${RzDbPaths.nFollows}/$userId/followers/$_meId': null,
        '${RzDbPaths.nFollows}/$_meId/following/$userId': null,
        '${RzDbPaths.nFollows}/$userId/following/$_meId': null,
      }));
    }
    DemoData.I.logActivity('Blocked',
        '@${DemoData.I.userById(userId).username}');
  }
  void unblock(String userId) => _removeFrom(blockedUsersProvider, userId);

  /// Restrict — the user's comments on MY posts go behind approval.
  void restrict(String userId) {
    _addTo(restrictedUsersProvider, userId);
    // Move their existing comments on my posts behind approval (visible
    // only to them + to me with Approve/Hide controls).
    final restrictedByMe = _ref.read(restrictedUsersProvider);
    DemoData.I.commentsByPost.forEach((postId, list) {
      final post = DemoData.I.posts.cast<Post?>().firstWhere(
            (p) => p!.id == postId,
            orElse: () => null,
          );
      if (post == null || post.userId != _meId) return;
      for (var i = 0; i < list.length; i++) {
        if (restrictedByMe.contains(list[i].userId)) {
          list[i] = list[i].copyWith(pending: true);
        }
      }
    });
    DemoData.I.logActivity('Restricted',
        '@${DemoData.I.userById(userId).username} — comments need approval');
  }

  void unrestrict(String userId) {
    _removeFrom(restrictedUsersProvider, userId);
    // Restore their held comments.
    DemoData.I.commentsByPost.forEach((_, list) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].userId == userId && list[i].pending) {
          list[i] = list[i].copyWith(pending: false);
        }
      }
    });
  }

  void mute(String userId) => _addTo(mutedUsersProvider, userId);
  void unmute(String userId) => _removeFrom(mutedUsersProvider, userId);

  /// True when [viewerId] can see [targetId]'s private content.
  bool canView(String targetId) {
    final t = DemoData.I.userById(targetId);
    return !t.isPrivate || targetId == _meId || isFollowing(targetId);
  }

  void report(String targetId, String reason) {
    final entry = {
      'targetId': targetId,
      'reason': reason,
      'status': 'Under review',
      'at': DateTime.now().toIso8601String(),
    };
    _ref.read(reportsProvider.notifier).state = [
      ..._ref.read(reportsProvider),
      entry,
    ];
    _persistReports();
    DemoData.I.logActivity('Reported @${DemoData.I.userById(targetId).username}', reason);
    // REAL moderation queue on the server.
    if (RzSync.I.attached) {
      _cloud(RzSync.I.pushReport(targetId, reason, ''));
    }
  }

  /// Persisted reports (shown in Help & Support → Reports you've submitted).
  static const _reportsKey = 'rz_reports_v1';

  Future<void> _persistReports() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_reportsKey,
          jsonEncode(_ref.read(reportsProvider).toList()));
    } catch (_) {}
  }

  Future<void> restoreReports() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_reportsKey);
      if (raw != null && raw.isNotEmpty) {
        final list = (jsonDecode(raw) as List)
            .map((e) => Map<String, String>.from(e as Map))
            .toList();
        _ref.read(reportsProvider.notifier).state = list;
      }
    } catch (_) {}
  }

  void _addTo(StateProvider<Set<String>> p, String id) {
    final cur = _ref.read(p);
    if (cur.contains(id)) return;
    _ref.read(p.notifier).state = {...cur, id};
    _ref.read(usersVersionProvider.notifier).state++;
    _persistPrivacy();
  }

  void _removeFrom(StateProvider<Set<String>> p, String id) {
    final cur = _ref.read(p);
    if (!cur.contains(id)) return;
    _ref.read(p.notifier).state = {...cur}..remove(id);
    _ref.read(usersVersionProvider.notifier).state++;
    _persistPrivacy();
  }

  Future<void> setCloseFriend(String userId, bool close) async {
    // FLAREX NET: instant local write — zero artificial latency.
    final i = DemoData.I.users.indexWhere((u) => u.id == userId);
    if (i >= 0) {
      DemoData.I.users[i] =
          DemoData.I.users[i].copyWith(isCloseFriend: close);
    }
    // v4.4.0 FIX: sync the close-friends set so the flag survives merges
    // AND close-friends-only stories gate correctly on every device.
    if (RzSync.I.attached) {
      _cloud(RzNodeDB.I.put(
          '${RzDbPaths.nFollows}/$_meId/closeFriends/$userId',
          close ? true : null));
    }
    _ref.read(usersVersionProvider.notifier).state++;
  }
}
