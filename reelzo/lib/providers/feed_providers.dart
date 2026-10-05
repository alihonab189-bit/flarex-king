import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_notification.dart';
import '../models/post_model.dart';
import '../models/user_model.dart';
import '../data/demo/demo_data.dart';
import 'auth_providers.dart';
import 'settings_providers.dart';
import '../providers/feed_providers.dart';

enum FeedTab { following, forYou, favorites }

/// Current feed tab for the home screen tab bar.
final feedTabProvider = StateProvider<FeedTab>((ref) => FeedTab.following);

/// AUTOPLAY AUDIO OWNER — the ONE post currently allowed to play sound in
/// the feed. When a video/audio post scrolls into view (≥60% visible) it
/// claims this slot; the previous owner pauses & mutes. This is the core
/// of the Instagram-style "auto play system audio+post / audio+reels".
final feedAudioOwnerProvider = StateProvider<String?>((ref) => null);

/// Home feed state with engagement mutations.
final feedProvider =
    NotifierProvider<FeedNotifier, List<Post>>(FeedNotifier.new);

class FeedNotifier extends Notifier<List<Post>> {
  FeedTab _tab = FeedTab.following;

  @override
  List<Post> build() {
    // v4.4.0 FIX: the feed used to build ONCE and ignore everything the
    // mesh delivered afterwards (up to 60s staleness on the 1-minute
    // realtime tick). Watching the dataset version makes new posts/
    // likes/follows appear the instant the network lands them.
    ref.watch(usersVersionProvider);
    return switch (_tab) {
      FeedTab.forYou => ref.read(contentRepoProvider).recommendedFeed(),
      FeedTab.favorites => ref
          .read(contentRepoProvider)
          .followingFeed()
          .where((p) => p.saved)
          .toList(),
      _ => ref.read(contentRepoProvider).followingFeed(),
    };
  }

  void switchTab(FeedTab tab) {
    _tab = tab;
    ref.read(feedTabProvider.notifier).state = tab;
    state = build();
  }

  void refresh() => switchTab(_tab);

  /// Replace the mutated post object in-place so the UI reflects the
  /// change instantly (immutable model — object identity is the signal).
  void _apply(Post? updated) {
    if (updated == null) return;
    var next = [
      for (final p in state)
        if (p.id == updated.id) updated else p
    ];
    if (_tab == FeedTab.favorites) {
      next = next.where((p) => p.saved).toList();
    }
    state = next;
  }

  void toggleLike(String postId) =>
      _apply(ref.read(contentRepoProvider).toggleLike(postId));

  void toggleSave(String postId) =>
      _apply(ref.read(contentRepoProvider).toggleSave(postId));

  void toggleRepost(String postId) =>
      _apply(ref.read(contentRepoProvider).toggleRepost(postId));

  void togglePin(String postId) =>
      _apply(ref.read(contentRepoProvider).togglePin(postId));

  void hideLikeCount(String postId, bool hide) =>
      _apply(ref.read(contentRepoProvider).hideLikeCount(postId, hide));

  void toggleCommentsOff(String postId) =>
      _apply(ref.read(contentRepoProvider).toggleCommentsOff(postId));

  void updateCaption(String postId, String caption) =>
      _apply(ref.read(contentRepoProvider).updateCaption(postId, caption));

  void deletePost(String postId) {
    ref.read(contentRepoProvider).deletePost(postId);
    state = state.where((p) => p.id != postId).toList();
  }

  /// Hide from profile & feeds without deleting — visible in /archive.
  void archivePost(String postId) {
    ref.read(contentRepoProvider).archivePost(postId);
    state = state.where((p) => p.id != postId).toList();
  }

  void addPost(Post p) {
    state = [p, ...state];
  }

  /// Re-sync one post from the store (e.g. after a comment add/delete so the
  /// visible comment counter updates instantly).
  void syncPost(String postId) {
    final i = DemoData.I.posts.indexWhere((p) => p.id == postId);
    if (i < 0) return;
    _apply(DemoData.I.posts[i]);
  }
}

/// Comments per post: {postId → comments}.
final commentsProvider = NotifierProviderFamily<CommentsNotifier,
    List<Comment>, String>(CommentsNotifier.new);

class CommentsNotifier extends FamilyNotifier<List<Comment>, String> {
  @override
  List<Comment> build(String arg) {
    // v4.4.0 FIX: open comment threads now converge LIVE — watching the
    // dataset version re-reads the thread whenever the mesh delivers a
    // new comment (previously you only saw peers' comments after
    // reopening the screen cold).
    ref.watch(usersVersionProvider);
    return ref.read(contentRepoProvider).commentsFor(arg);
  }

  void add(String text, {String? parentId, String? image}) {
    ref
        .read(contentRepoProvider)
        .addComment(arg, text, parentId: parentId, image: image);
    state = ref.read(contentRepoProvider).commentsFor(arg);
    ref.read(feedProvider.notifier).syncPost(arg); // counter refresh
  }

  void toggleLike(String commentId) {
    ref.read(contentRepoProvider).toggleCommentLike(arg, commentId);
    state = ref.read(contentRepoProvider).commentsFor(arg);
  }

  /// Real emoji reaction toggle (persisted with the thread).
  void react(String commentId, String emoji) {
    ref.read(contentRepoProvider).reactToComment(arg, commentId, emoji);
    state = ref.read(contentRepoProvider).commentsFor(arg);
  }

  void delete(String commentId) {
    ref.read(contentRepoProvider).deleteComment(arg, commentId);
    state = ref.read(contentRepoProvider).commentsFor(arg);
    ref.read(feedProvider.notifier).syncPost(arg); // counter refresh
  }

  /// Owner pins ONE comment (top of the thread) — real persisted toggle.
  void pin(String commentId) {
    ref.read(contentRepoProvider).pinComment(arg, commentId);
    state = ref.read(contentRepoProvider).commentsFor(arg);
  }

  /// Owner approves a restricted user's pending comment.
  void approve(String commentId) {
    ref.read(contentRepoProvider).approveComment(arg, commentId);
    state = ref.read(contentRepoProvider).commentsFor(arg);
  }
}

/// Reactively fetch any post by id (works for explore/search/grid posts).
final postByIdProvider = Provider.family<Post?, String>((ref, id) {
  ref.watch(feedProvider); // rebuild on any engagement mutation
  for (final p in DemoData.I.posts) {
    if (p.id == id) return p;
  }
  return null;
});

// ── Saved / archive ────────────────────────────────────────────────────
final savedPostsProvider = Provider<List<Post>>((ref) {
  ref.watch(feedProvider); // reactive to save toggles
  return ref.read(contentRepoProvider).savedPosts();
});

final archivedPostsProvider = Provider<List<Post>>((ref) {
  ref.watch(feedProvider); // reactive to archive/unarchive
  return ref.read(contentRepoProvider).archivedPosts();
});

/// Real per-user posts — independent of the home feed tab and always
/// archive-filtered (used by both profile screens).
final postsByUserProvider = Provider.family<List<Post>, String>((ref, userId) {
  ref.watch(feedProvider); // reactive to any engagement mutation
  return ref.read(contentRepoProvider).postsByUser(userId);
});

// ── Explore ────────────────────────────────────────────────────────────
final exploreGridProvider = Provider<List<Post>>((ref) {
  ref.watch(feedProvider); // reactive to like/save/archive mutations
  final blocked = ref.watch(blockedUsersProvider);
  final muted = ref.watch(mutedUsersProvider);
  // Private accounts only surface content to their followers.
  final visible = DemoData.I.users
      .where((u) =>
          u.id == DemoData.I.currentUserId ||
          u.isFollowing ||
          !u.isPrivate)
      .map((u) => u.id)
      .toSet();
  // Deterministic mixed grid (stable order, no random reshuffle), filtered.
  final posts = DemoData.I.posts
      .where((p) =>
          !p.archived &&
          visible.contains(p.userId) &&
          !blocked.contains(p.userId) &&
          !muted.contains(p.userId))
      .toList();
  // FRESH UPLOADS FIRST — brand-new posts lead the grid, then engagement.
  int rank(Post p) => p.minutesAgo <= 0 ? 0 : 1;
  posts.sort((a, b) {
    final ra = rank(a);
    final rb = rank(b);
    if (ra != rb) return ra.compareTo(rb);
    if (ra == 0) return a.minutesAgo.compareTo(b.minutesAgo);
    final sa = a.likes + a.comments * 2 + a.shares * 3;
    final sb = b.likes + b.comments * 2 + b.shares * 3;
    if (sa != sb) return sb.compareTo(sa);
    return a.minutesAgo.compareTo(b.minutesAgo);
  });
  return posts;
});

final trendingTagsProvider = Provider<List<String>>((ref) {
  ref.watch(feedProvider);
  // REAL trending: rank by how many posts actually use the tag.
  final counts = <String, int>{};
  for (final p in DemoData.I.posts) {
    if (p.archived) continue;
    for (final h in p.hashtags) {
      counts[h] = (counts[h] ?? 0) + 1;
    }
  }
  final real = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final tags = real.map((e) => e.key).toList();
  // Fall back to seeded trends when the corpus has no tags yet.
  if (tags.length < 8) {
    for (final t in DemoData.I.trendingTags) {
      if (!tags.contains(t)) tags.add(t);
    }
  }
  return tags.take(12).toList();
});

final trendingAudioProvider = Provider<List<String>>((ref) {
  ref.watch(feedProvider);
  // v4.4.0 FIX: this returned a seeded list that is EMPTY in real mode,
  // so the "Trending audio" discover section silently vanished. It now
  // ranks the tracks actually attached to real posts/reels.
  final counts = <String, int>{};
  for (final p in DemoData.I.posts) {
    final m = p.music;
    if (m != null && m.isNotEmpty) counts[m] = (counts[m] ?? 0) + 1;
  }
  for (final r in DemoData.I.reels) {
    if (r.audio.name.isNotEmpty) {
      counts[r.audio.name] = (counts[r.audio.name] ?? 0) + 1;
    }
  }
  final ranked = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return ranked.map((e) => e.key).toList();
});

final suggestedUsersProvider = Provider<List<RzUser>>((ref) {
  ref.watch(usersVersionProvider); // follow toggles refresh suggestions
  return ref.read(socialRepoProvider).suggestions();
});

// ── Search ─────────────────────────────────────────────────────────────
enum SearchTab { top, users, reels, tags, audio, places }

final searchQueryProvider = StateProvider<String>((ref) => '');

final searchProvider = FutureProvider.autoDispose
    .family<SearchResult, String>((ref, query) async {
  // No fake latency — the store is local, results are instant.
  final q = query.toLowerCase().trim();
  final blocked = ref.watch(blockedUsersProvider);
  // Private accounts stay invisible until you follow them — EXCEPT for a
  // direct 16-digit FLAREX Number lookup: typing someone's address IS the
  // intent, so identity resolves even when their content stays gated
  // (defect #12: "Eke oporer I'd khujei pacchena").
  final numericQ = q.replaceAll(' ', '');
  final byNumber = RegExp(r'^\d{4,}$').hasMatch(numericQ);
  final canSee = DemoData.I.users
      .where((u) =>
          u.id == DemoData.I.currentUserId ||
          u.isFollowing ||
          (!u.isPrivate && !blocked.contains(u.id)))
      .map((u) => u.id)
      .toSet();
  final users = DemoData.I.users.where((u) {
    final nameHit = u.username.toLowerCase().contains(q) ||
        u.name.toLowerCase().contains(q);
    final numberHit = byNumber && u.id.contains(numericQ);
    if (numberHit) return true;
    return canSee.contains(u.id) && nameHit;
  }).toList();
  final posts = DemoData.I.posts
      .where((p) =>
          canSee.contains(p.userId) &&
          !blocked.contains(p.userId) &&
          (p.caption.toLowerCase().contains(q) ||
              p.hashtags.any((h) => h.toLowerCase().contains(q)) ||
              p.location.toLowerCase().contains(q)))
      .toList();
  final reels = DemoData.I.reels
      .where((r) =>
          canSee.contains(r.userId) &&
          !blocked.contains(r.userId) &&
          (r.caption.toLowerCase().contains(q) ||
              r.audio.name.toLowerCase().contains(q)))
      .toList();
  final audio = DemoData.I.reels
      .map((r) => r.audio)
      .where((a) =>
          a.name.toLowerCase().contains(q) ||
          a.artist.toLowerCase().contains(q))
      .toList();
  // v4.4.0 FIX: the Tags tab searched only the (empty) seeded list, so
  // hashtags that exist on real posts returned nothing. Real ranking now.
  final tags = ref.watch(trendingTagsProvider) as List<String>;
  final tagHits = tags
      .where((t) => t.toLowerCase().contains(q))
      .toList();
  final places = DemoData.I.posts
      .map((p) => p.location)
      .where((l) => l.isNotEmpty && l.toLowerCase().contains(q))
      .toSet()
      .toList();
  return SearchResult(
      users: users, posts: posts, reels: reels, audio: audio, tags: tagHits, places: places);
});

class SearchResult {
  final List<RzUser> users;
  final List<Post> posts;
  final List<dynamic> reels;
  final List<dynamic> audio;
  final List<String> tags;
  final List<String> places;

  const SearchResult({
    required this.users,
    required this.posts,
    required this.reels,
    required this.audio,
    required this.tags,
    required this.places,
  });

  bool get isEmpty =>
      users.isEmpty &&
      posts.isEmpty &&
      reels.isEmpty &&
      tags.isEmpty &&
      audio.isEmpty &&
      places.isEmpty;
}

// ── Notifications ──────────────────────────────────────────────────────
final notificationsProvider =
    NotifierProvider<NotificationsNotifier, List<RzNotification>>(
        NotificationsNotifier.new);

class NotificationsNotifier extends Notifier<List<RzNotification>> {
  @override
  List<RzNotification> build() => ref.read(notifRepoProvider).all();

  /// Re-sync from the repository — called by the realtime engine when
  /// fresh alerts land in DemoData.
  void syncFromRepo() => state = ref.read(notifRepoProvider).all();

  void markAllRead() {
    ref.read(notifRepoProvider).markAllRead();
    state = ref.read(notifRepoProvider).all();
  }

  void markRead(String id) {
    ref.read(notifRepoProvider).markRead(id);
    state = [...state];
  }

  /// REAL swipe-to-delete.
  void delete(String id) {
    ref.read(notifRepoProvider).delete(id);
    state = ref.read(notifRepoProvider).all();
  }
}

/// Notification preferences ARE enforced: pause-all hides every row and
/// zeroes the badge; per-type switches filter their categories.
final visibleNotificationsProvider = Provider<List<RzNotification>>((ref) {
  final all = ref.watch(notificationsProvider);
  final s = ref.watch(settingsProvider);
  if (s.pauseAll) return const [];
  bool allowed(RzNotification n) => switch (n.type) {
        NotificationType.like => s.notifLikes,
        NotificationType.comment => s.notifComments,
        NotificationType.reply => s.notifComments,
        NotificationType.mention => s.notifComments,
        NotificationType.follow || NotificationType.followRequest => s.notifFollows,
        NotificationType.message => s.notifMessages,
        NotificationType.live => s.notifLives,
        _ => true, // loginAlert / tag / storyInteraction / reelInteraction
      };
  return all.where(allowed).toList();
});

final unreadCountProvider = Provider<int>((ref) {
  final s = ref.watch(settingsProvider);
  if (s.pauseAll) return 0; // pause-all really zeroes the badge
  final all = ref.watch(notificationsProvider);
  final visible = ref.watch(visibleNotificationsProvider).map((n) => n.id).toSet();
  return all.where((n) => !n.read && visible.contains(n.id)).length;
});
