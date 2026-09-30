import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../../models/app_notification.dart';
import '../../models/live_model.dart';
import '../../models/message_model.dart';
import '../../models/post_model.dart';
import '../../models/reel_model.dart';
import '../../models/story_model.dart';
import '../../models/user_model.dart';
import '../local/rz_store.dart';
import 'demo_social.dart' show MarketItem;

/// Loads the bundled demo dataset (assets/data/demo_dataset.json) and
/// keeps the current user session pointer. In Firebase mode this file is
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

  /// The signed-in demo account.
  String currentUserId = 'u01';

  RzUser get me =>
      users.firstWhere((u) => u.id == currentUserId, orElse: () => users.first);

  RzUser userById(String id) =>
      users.firstWhere((u) => u.id == id, orElse: () => users.first);

  Future<void> load() async {
    if (users.isNotEmpty) return; // already loaded
    // Restore the persisted session (RzStore autosave) when available —
    // the user's posts, likes, chats, follows all come back exactly as
    // they left them. Falls back to bundled demo assets on first run.
    if (RzStore.I.restore()) return;
    final raw = await rootBundle.loadString('assets/data/demo_dataset.json');
    final j = jsonDecode(raw) as Map<String, dynamic>;
    users = (j['users'] as List)
        .map((u) => RzUser.fromJson(u as Map<String, dynamic>))
        .toList();
    // Seed the follow graph on first install: big accounts start followed.
    users = users
        .map((u) => u.id == currentUserId
            ? u
            : u.copyWith(isFollowing: u.followers > 40000))
        .toList();
    seedFollowGraph();
    posts = (j['posts'] as List)
        .map((p) => Post.fromJson(p as Map<String, dynamic>))
        .toList();
    reels = (j['reels'] as List)
        .map((r) => Reel.fromJson(r as Map<String, dynamic>))
        .toList();

    stories = (j['stories'] as List).map((s) {
      final m = s as Map<String, dynamic>;
      return StoryGroup(
        userId: m['userId'] as String,
        allSeen: m['allSeen'] as bool? ?? false,
        closeFriendsOnly: m['closeFriendsOnly'] as bool? ?? false,
        items: (m['items'] as List).map((it) {
          final im = it as Map<String, dynamic>;
          final mins = im['minutesAgo'] as int? ?? 0;
          return StoryItem(
            id: im['id'] as String,
            type: StoryType.values
                .firstWhere((t) => t.name == im['type'], orElse: () => StoryType.photo),
            media: im['media'] as String?,
            text: im['text'] as String?,
            color: ColorToken.values.firstWhere(
                (c) => c.name == (im['color'] as String?),
                orElse: () => ColorToken.violet),
            music: im['music'] as String?,
            minutesAgo: mins,
            seen: im['seen'] as bool? ?? false,
            // Seed view counts for demo: older stories accrue more views.
            views: m['userId'] == currentUserId
                ? 180 + (mins % 700) + (im['seen'] as bool? ?? false ? 0 : 60)
                : (im['views'] as int? ?? 0),
            stickers: (im['stickers'] as List?)
                    ?.map((sk) => _sticker(sk as Map<String, dynamic>))
                    .toList() ??
                const [],
          );
        }).toList(),
      );
    }).toList();

    highlights = (j['highlights'] as List)
        .map((h) => Highlight(
              id: h['id'] as String,
              userId: h['userId'] as String,
              title: h['title'] as String,
              cover: h['cover'] as String,
            ))
        .toList();

    conversations = (j['conversations'] as List).map((c) {
      final m = c as Map<String, dynamic>;
      return Conversation(
        id: m['id'] as String,
        participantIds: (m['participantIds'] as List).cast<String>(),
        isGroup: m['isGroup'] as bool? ?? false,
        groupName: m['groupName'] as String? ?? '',
        theme: m['theme'] as String? ?? 'aurora',
        isRequest: m['isRequest'] as bool? ?? false,
        pinned: m['pinned'] as bool? ?? false,
        messages: (m['messages'] as List?)
                ?.map((msg) => _message(msg as Map<String, dynamic>))
                .toList() ??
            [],
      );
    }).toList();

    lives = (j['lives'] as List).map((l) {
      final m = l as Map<String, dynamic>;
      return LiveSession(
        id: m['id'] as String,
        hostId: m['hostId'] as String,
        title: m['title'] as String,
        category: m['category'] as String? ?? 'Chat',
        thumbnail: m['thumbnail'] as String,
        viewers: m['viewers'] as int? ?? 0,
        replayAvailable: m['replayAvailable'] as bool? ?? false,
        guestIds: (m['guestIds'] as List?)?.cast<String>() ?? const [],
        comments: (m['comments'] as List?)
                ?.map((c) => LiveComment(
                      userId: c['userId'] as String,
                      text: c['text'] as String,
                      isHost: c['isHost'] as bool? ?? false,
                    ))
                .toList() ??
            [],
      );
    }).toList();

    notifications = (j['notifications'] as List).map((n) {
      final m = n as Map<String, dynamic>;
      return RzNotification(
        id: m['id'] as String,
        type: NotificationType.values
            .firstWhere((t) => t.name == m['type'], orElse: () => NotificationType.like),
        actorId: m['actorId'] as String,
        targetId: m['targetId'] as String?,
        targetPreview: m['targetPreview'] as String?,
        text: m['text'] as String?,
        minutesAgo: m['minutesAgo'] as int? ?? 0,
        read: m['read'] as bool? ?? false,
      );
    }).toList();

    trendingTags = (j['trendingTags'] as List?)?.cast<String>() ?? [];
    trendingAudio = (j['trendingAudio'] as List?)?.cast<String>() ?? [];
    suggestedSearches =
        (j['suggestedSearches'] as List?)?.cast<String>() ?? [];

    // Seed INCOMING follow requests so the request inbox + accept/decline
    // flow is immediately real (the graph accepts them for real).
    const requesters = ['u12', 'u05', 'u09'];
    for (final uid in requesters) {
      if (users.any((u) => u.id == uid)) {
        followRequests.add({'from': uid, 'to': currentUserId});
      }
    }
  }

  StorySticker _sticker(Map<String, dynamic> s) => StorySticker(
        type: StoryStickerType.values
            .firstWhere((t) => t.name == s['type'], orElse: () => StoryStickerType.poll),
        question: s['question'] as String? ?? '',
        options: (s['options'] as List?)?.cast<String>() ?? const [],
        votes: ((s['votes'] as Map?)?.cast<String, dynamic>() ?? {})
            .map((k, v) => MapEntry(k, (v as num).toInt())),
        sliderValue: s['sliderValue'] as int? ?? 50,
        emoji: s['emoji'] as String? ?? '🔥',
        link: s['link'] as String? ?? '',
        location: s['location'] as String? ?? '',
        mention: s['mention'] as String? ?? '',
      );

  Message _message(Map<String, dynamic> m) => Message(
        id: m['id'] as String,
        senderId: m['senderId'] as String,
        type: MessageType.values
            .firstWhere((t) => t.name == m['type'], orElse: () => MessageType.text),
        text: m['text'] as String? ?? '',
        media: m['media'] as String?,
        voiceSecs: m['voiceSecs'] as int? ?? 0,
        minutesAgo: m['minutesAgo'] as int? ?? 0,
        status: MessageStatus.values
            .firstWhere((s) => s.name == m['status'], orElse: () => MessageStatus.read),
        reactions: (m['reactions'] as List?)?.cast<String>() ?? const [],
        replyToId: m['replyToId'] as String?,
        pinned: m['pinned'] as bool? ?? false,
        editedText: m['editedText'] as String?,
      );
}
