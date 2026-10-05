import '../../models/message_model.dart';
import '../../models/live_model.dart';
import '../../models/app_notification.dart';
import '../../models/post_model.dart';
import '../../models/reel_model.dart';
import '../../models/story_model.dart';
import '../../models/user_model.dart';
import '../local/rz_store.dart';
import 'demo_social.dart' show AudioRoom, Fundraiser, MarketItem, RzEvent;

/// Loads the bundled demo dataset (assets/data/demo_dataset.json) and
/// keeps the current user session pointer. In FLAREX NET this file is
/// unused; repositories talk to Firestore instead.
class DemoData {
  DemoData._();
  static DemoData? _instance;
  static DemoData get I => _instance ??= DemoData._();

  List<RzUser> users = [];
  List<Post> posts = [];
  List<Reel> reels = [];
  List<StoryGroup> stories = [];
  List<Highlight> highlights = [];
  List<Conversation> conversations = [];
  List<LiveSession> lives = [];
  List<RzNotification> notifications = [];
  List<String> trendingTags = [];
  List<String> trendingAudio = [];
  List<String> suggestedSearches = [];

  /// Comment threads keyed by post id / 'reel_<id>' — persisted so the
  /// user's comments (and photo attachments) survive restarts.
  final Map<String, List<Comment>> commentsByPost = {};

  /// REAL follow graph: userId → set of users who follow them.
  /// (followGraph[X] = the people who follow X; the union of keys where
  /// X appears in the set = the people X follows.)
  final Map<String, Set<String>> followGraph = {};

  /// Pending follow requests for PRIVATE accounts: {'from': userId, 'to': userId}.
  final List<Map<String, String>> followRequests = [];

  /// Seed the graph from the bundled dataset's isFollowing flags + give
  /// every account a believable follower base. Called on FIRST install
  /// (demo load) and whenever a restored session has no graph yet.
  void seedFollowGraph() {
    if (users.isEmpty) return;
    followGraph.clear();
    for (final u in users) {
      followGraph.putIfAbsent(u.id, () => <String>{});
    }
    for (final target in users) {
      for (final follower in users) {
        if (follower.id == target.id) continue;
        // Big accounts get followed by everyone; smaller ones by ~half.
        final follows = target.followers > 40000 ||
            (follower.id.hashCode + target.id.hashCode).isEven;
        if (follows) followGraph[target.id]!.add(follower.id);
      }
    }
    // The current user's own follow edges → keep the isFollowing flags.
    syncFromFlags();
  }

  /// Rebuild ME's follow edges from the isFollowing flags (legacy state).
  void syncFromFlags() {
    for (final u in users) {
      if (u.id == currentUserId) continue;
      if (u.isFollowing) {
        followGraph.putIfAbsent(u.id, () => <String>{}).add(currentUserId);
      } else {
        followGraph[u.id]?.remove(currentUserId);
      }
    }
  }

  /// Push the isFollowing flags from the graph (graph is the source of truth).
  void syncToFlags() {
    final mine = followGraph.entries
        .where((e) => e.value.contains(currentUserId))
        .map((e) => e.key)
        .toSet();
    users = users
        .map((u) => u.id == currentUserId
            ? u
            : u.copyWith(isFollowing: mine.contains(u.id)))
        .toList();
  }

  int followerCount(String userId) => followGraph[userId]?.length ?? 0;

  /// Users who follow [userId].
  List<String> followerIds(String userId) =>
      followGraph[userId]?.toList() ?? const [];

  /// Users that [userId] follows.
  List<String> followingIds(String userId) => [
        for (final e in followGraph.entries)
          if (e.value.contains(userId)) e.key
      ];

  /// Listings the user published on Marketplace (persisted).
  final List<MarketItem> userMarketItems = [];

  /// REAL network listings — cloud-synced marketplace from every FLAREX
  /// user (replaces the old bundled demo catalog entirely).
  final List<MarketItem> cloudMarketItems = [];

  /// REAL network events — cloud-synced from every host.
  final List<RzEvent> cloudEvents = [];

  /// REAL network audio rooms — cloud-synced sessions.
  final List<AudioRoom> cloudRooms = [];

  /// REAL network fundraisers — cloud-synced causes.
  final List<Fundraiser> cloudFundraisers = [];

  /// REAL saved collections: collection name → saved post ids (persisted).
  final Map<String, List<String>> savedCollections = {};

  /// REAL reel drafts (JSON blobs: media/caption/music/audioPath/cover).
  final List<Map<String, dynamic>> reelDrafts = [];

  /// REAL activity log — every meaningful account action appends here.
  final List<Map<String, dynamic>> activityLog = [];

  /// Subscription payment history (plan, amount, method, when).
  final List<Map<String, dynamic>> paymentHistory = [];

  /// Coin economy ledger — every gift/top-up/receipt entry.
  final List<Map<String, dynamic>> coinLedger = [];

  /// Verification request status (null = never requested).
  Map<String, dynamic>? verificationRequest;

  void logActivity(String action, String detail) {
    activityLog.insert(0, {
      'action': action,
      'detail': detail,
      'at': DateTime.now().toIso8601String(),
    });
    if (activityLog.length > 200) activityLog.removeLast();
  }

  /// The signed-in REAL account (16-digit FLAREX address). Empty when logged out.
  String currentUserId = '';

  RzUser get me {
    for (final u in users) {
      if (u.id == currentUserId) return u;
    }
    // v4.3.0 — NEVER render a different real user as "me". If the session
    // identity is not (yet) in the merged user list, build a placeholder
    // from the id itself (the old users.first fallback showed a STRANGER's
    // profile as the user's own).
    return _placeholder(
        id: currentUserId.isEmpty ? 'me_local' : currentUserId,
        username: 'you',
        name: 'FLAREX user');
  }

  RzUser userById(String id) {
    for (final u in users) {
      if (u.id == id) return u;
    }
    // v4.3.0 — an unknown id (mesh peer before merge, notification actor,
    // 16-digit number pasted from anywhere) renders as a NEUTRAL
    // placeholder, never as another user's profile.
    return _placeholder(
        id: id.isEmpty ? 'unknown' : id,
        username: 'user',
        name: 'FLAREX user');
  }

  /// Stable per-id placeholder (cached so identical ids stay identical
  /// objects across rebuilds — keeps Riverpod/Flutter equality happy).
  final Map<String, RzUser> _placeholders = {};
  RzUser _placeholder(
      {required String id, required String username, required String name}) {
    return _placeholders.putIfAbsent(
        id,
        () => RzUser(
              id: id,
              username: id == 'me_local' || id == 'unknown'
                  ? username
                  : 'user_${id.length > 4 ? id.substring(id.length - 4) : id}',
              name: name,
              avatar: '',
            ));
  }

  /// Insert-or-update a single user (profile edits, cloud merges).
  void upsertUser(RzUser u) {
    final i = users.indexWhere((x) => x.id == u.id);
    if (i >= 0) {
      users[i] = u;
    } else {
      users.add(u);
      followGraph.putIfAbsent(u.id, () => <String>{});
    }
  }

  /// A REAL account just signed in/up — wipe any local residue and adopt
  /// the authentic cloud-backed identity. The world now comes from RTDB.
  void adoptRealUser(RzUser me) {
    users
      ..clear()
      ..add(me);
    posts.clear();
    reels.clear();
    stories.clear();
    highlights.clear();
    conversations.clear();
    lives.clear();
    notifications.clear();
    commentsByPost.clear();
    followGraph
      ..clear()
      ..putIfAbsent(me.id, () => <String>{});
    followRequests.clear();
    savedCollections.clear();
    currentUserId = me.id;
    trendingTags = [];
    suggestedSearches = [];
  }

  /// Signed out — drop the session pointer (cached cloud data may stay
  /// for an instant warm start when the same account logs back in).
  void signOutLocally() {
    currentUserId = '';
  }

  Future<void> load() async {
    if (users.isNotEmpty) return; // already loaded
    // REAL mode: restore the cached cloud state (RzStore autosave) for an
    // instant warm start. There are NO bundled fake seeds — the world is
    // whatever real users have published, filled live by RzSync.
    if (RzStore.I.restore()) {
      // Legacy fake accounts ('u01' demo ids) never resurface.
      if (currentUserId.isNotEmpty && currentUserId.length < 10) {
        currentUserId = '';
      }
      return;
    }
    return;
  }
}
