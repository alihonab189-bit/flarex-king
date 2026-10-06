import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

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

  /// A REAL account just signed in/up — it JOINS the living world.
  ///
  /// v4.5.0 NO-WIPE CONTRACT: the v4.4.0 version cleared every list here,
  /// so a lone device (no mesh peers yet) showed a blank void after login —
  /// the #1 complaint "Kisui to Cholsena shudhu matro ami login korte
  /// parchi". Nothing is wiped anymore: the community world, the user's
  /// own past content and cached peer content all stay. The account is
  /// inserted/updated, the session pointer moves, and a fresh account gets
  /// a starter Following graph so the Following feed, stories tray and
  /// reels are alive from the very first second.
  void adoptRealUser(RzUser me) {
    upsertUser(me);
    currentUserId = me.id;
    followGraph.putIfAbsent(me.id, () => <String>{});
    // First contact: follow the biggest community accounts so no screen
    // is ever empty on first login (idempotent — only fills gaps).
    final seeds = users.where((u) => u.id != me.id).toList()
      ..sort((a, b) => b.followers.compareTo(a.followers));
    for (final u in seeds.take(6)) {
      followGraph.putIfAbsent(u.id, () => <String>{}).add(me.id);
    }
    syncToFlags();
    RzStore.I.markDirty();
  }

  /// Signed out — drop the session pointer (cached cloud data may stay
  /// for an instant warm start when the same account logs back in).
  void signOutLocally() {
    currentUserId = '';
  }

  Future<void> load() async {
    if (users.isNotEmpty) return; // already loaded
    // v4.5.0 WORLD SEED — two paths, one guarantee: a FLAREX device is
    // NEVER a blank void.
    //  1) Restore the persisted world (RzStore autosave): the user's own
    //     posts, likes, chats, follows come back exactly as they left them.
    //  2) v4.4.0 shipped a world with NO bundled seed, so lone devices
    //     (no mesh peers nearby) restored/started an EMPTY world — empty
    //     feed, empty reels, empty stories, empty everything. A restored
    //     but LONELY world (fewer than 2 users: nobody but me) is healed
    //     with the bundled community seed; real mesh content merges in
    //     on top the moment peers connect (seed ids never collide with
    //     the p_/r_/pst_ network id space, and merges only touch those).
    if (RzStore.I.restore()) {
      // Legacy fake session pointers ('u01' demo ids) never resurface.
      if (currentUserId.isNotEmpty && currentUserId.length < 10) {
        currentUserId = '';
      }
      if (users.length >= 2) return; // a living world — nothing to heal
      await _loadBundledWorld(keepExisting: true);
      return;
    }
    await _loadBundledWorld();
  }

  /// Load the bundled FLAREX community world (assets/data/demo_dataset.json)
  /// so every screen — feed, reels, stories, live, chat, notifications,
  /// explore — has life from the first second, even with zero mesh peers.
  ///
  /// [keepExisting] merges into whatever RzStore already restored (heals a
  /// lonely v4.4.0 install without touching the user's own content);
  /// otherwise the bundled world IS the fresh install's starting world.
  Future<void> _loadBundledWorld({bool keepExisting = false}) async {
    try {
      final raw = await rootBundle.loadString('assets/data/demo_dataset.json');
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _namespaceSeedIds(j);
      if (!keepExisting) {
        users = (j['users'] as List)
            .map((u) => RzUser.fromJson(u as Map<String, dynamic>))
            .toList();
        posts = (j['posts'] as List)
            .map((p) => Post.fromJson(p as Map<String, dynamic>))
            .toList();
        reels = (j['reels'] as List)
            .map((r) => Reel.fromJson(r as Map<String, dynamic>))
            .toList();
        stories = (j['stories'] as List).map(_storyGroup).toList();
        highlights = (j['highlights'] as List?)
                ?.map((h) => Highlight(
                      id: h['id'] as String,
                      userId: h['userId'] as String,
                      title: h['title'] as String,
                      cover: h['cover'] as String,
                      itemIds: (h['itemIds'] as List?)?.cast<String>() ??
                          const [],
                    ))
                .toList() ??
            [];
        conversations = (j['conversations'] as List?)
                ?.map(_conversation)
                .toList() ??
            [];
        lives = (j['lives'] as List?)?.map(_liveSession).toList() ?? [];
        notifications = (j['notifications'] as List?)
                ?.map(_notification)
                .toList() ??
            [];
        commentsByPost.clear();
        (j['comments'] as Map<String, dynamic>?)?.forEach((k, v) {
          commentsByPost[k] = (v as List)
              .map((c) => Comment.fromJson(c as Map<String, dynamic>))
              .toList();
        });
        trendingTags =
            (j['trendingTags'] as List?)?.cast<String>().toList() ?? [];
        trendingAudio =
            (j['trendingAudio'] as List?)?.cast<String>().toList() ?? [];
        suggestedSearches =
            (j['suggestedSearches'] as List?)?.cast<String>().toList() ?? [];
      } else {
        // Lonely-world heal: add only what the device does not have yet.
        for (final u in (j['users'] as List)) {
          final u2 = RzUser.fromJson(u as Map<String, dynamic>);
          if (!users.any((x) => x.id == u2.id)) {
            users.add(u2);
            followGraph.putIfAbsent(u2.id, () => <String>{});
          }
        }
        void addUnique<T>(List<T> list, List<T> incoming, String Function(T) id) {
          final have = list.map(id).toSet();
          for (final item in incoming) {
            if (have.add(id(item))) list.add(item);
          }
        }
        addUnique<Post>(
            posts,
            (j['posts'] as List)
                .map((p) => Post.fromJson(p as Map<String, dynamic>))
                .toList(),
            (p) => p.id);
        addUnique<Reel>(
            reels,
            (j['reels'] as List)
                .map((r) => Reel.fromJson(r as Map<String, dynamic>))
                .toList(),
            (r) => r.id);
        addUnique<StoryGroup>(
            stories,
            (j['stories'] as List).map(_storyGroup).toList(),
            (g) => g.userId);
        addUnique<Conversation>(
            conversations,
            (j['conversations'] as List?)?.map(_conversation).toList() ??
                const [],
            (c) => c.id);
        addUnique<LiveSession>(
            lives,
            (j['lives'] as List?)?.map(_liveSession).toList() ?? const [],
            (l) => l.id);
        addUnique<RzNotification>(
            notifications,
            (j['notifications'] as List?)?.map(_notification).toList() ??
                const [],
            (n) => n.id);
        if (trendingTags.isEmpty) {
          trendingTags =
              (j['trendingTags'] as List?)?.cast<String>().toList() ?? [];
          trendingAudio =
              (j['trendingAudio'] as List?)?.cast<String>().toList() ?? [];
          suggestedSearches =
              (j['suggestedSearches'] as List?)?.cast<String>().toList() ?? [];
        }
      }
      seedFollowGraph();
      // The sponsored-reel publisher (reel_ad_catalog) is part of the seed
      // world so promoted reels always render a real author card.
      if (!users.any((u) => u.id == 'flx_ads')) {
        users.add(const RzUser(
          id: 'flx_ads',
          username: 'flarex_ads',
          name: 'FLAREX KING Ads',
          avatar: '',
          verified: true,
          followers: 1000000,
        ));
        followGraph.putIfAbsent('flx_ads', () => <String>{});
      }
      RzStore.I.markDirty();
    } catch (_) {
      // Bundle unreadable (should never happen) — stay with what we have;
      // the mesh fills real content as peers connect.
    }
  }

  /// Seed ids are namespaced ('u01' → 'flx_u01') so they can NEVER be
  /// mistaken for legacy v2/v3 demo residue: RzSync's user merge purges
  /// ids matching u0* (length ≤ 3) on every mesh cycle, which would
  /// otherwise vanish 9 of the 12 community members mid-session.
  static String _seedKey(String id) =>
      RegExp(r'^u\d{1,2}$').hasMatch(id) ? 'flx_$id' : id;

  static void _namespaceSeedIds(Map<String, dynamic> j) {
    String sk(String? id) => id == null ? '' : _seedKey(id);
    for (final u in (j['users'] as List)) {
      final m = u as Map<String, dynamic>;
      m['id'] = sk(m['id'] as String?);
    }
    for (final p in (j['posts'] as List)) {
      (p as Map<String, dynamic>)['userId'] = sk(p['userId'] as String?);
    }
    for (final r in (j['reels'] as List)) {
      (r as Map<String, dynamic>)['userId'] = sk(r['userId'] as String?);
    }
    for (final s in (j['stories'] as List)) {
      final m = s as Map<String, dynamic>;
      m['userId'] = sk(m['userId'] as String?);
    }
    for (final h in (j['highlights'] as List? ?? const [])) {
      (h as Map<String, dynamic>)['userId'] = sk(h['userId'] as String?);
    }
    for (final c in (j['conversations'] as List? ?? const [])) {
      final m = c as Map<String, dynamic>;
      if (m['participantIds'] is List) {
        m['participantIds'] =
            (m['participantIds'] as List).map((e) => sk('$e')).toList();
      }
      if (m['messages'] is List) {
        for (final msg in (m['messages'] as List)) {
          final mm = msg as Map<String, dynamic>;
          if (mm['senderId'] is String) {
            mm['senderId'] = sk(mm['senderId'] as String);
          }
        }
      }
    }
    for (final l in (j['lives'] as List? ?? const [])) {
      final m = l as Map<String, dynamic>;
      m['hostId'] = sk(m['hostId'] as String?);
      if (m['guestIds'] is List) {
        m['guestIds'] =
            (m['guestIds'] as List).map((e) => sk('$e')).toList();
      }
      if (m['comments'] is List) {
        for (final c in (m['comments'] as List)) {
          final cm = c as Map<String, dynamic>;
          if (cm['userId'] is String) {
            cm['userId'] = sk(cm['userId'] as String);
          }
        }
      }
    }
    for (final n in (j['notifications'] as List? ?? const [])) {
      final m = n as Map<String, dynamic>;
      if (m['actorId'] is String) m['actorId'] = sk(m['actorId'] as String);
      if (m['targetId'] is String) {
        m['targetId'] = sk(m['targetId'] as String);
      }
    }
  }

  StoryGroup _storyGroup(dynamic s) {
    final m = s as Map<String, dynamic>;
    return StoryGroup(
      userId: m['userId'] as String,
      allSeen: m['allSeen'] as bool? ?? false,
      closeFriendsOnly: m['closeFriendsOnly'] as bool? ?? false,
      items: (m['items'] as List?)
              ?.map((e) => _storyItem(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  StoryItem _storyItem(Map<String, dynamic> im) {
    final mins = im['minutesAgo'] as int? ?? 0;
    return StoryItem(
      id: im['id'] as String,
      type: StoryType.values.firstWhere(
          (t) => t.name == (im['type'] as String?),
          orElse: () => StoryType.photo),
      media: im['media'] as String?,
      text: im['text'] as String?,
      color: ColorToken.values.firstWhere(
          (c) => c.name == (im['color'] as String?),
          orElse: () => ColorToken.violet),
      music: im['music'] as String?,
      minutesAgo: mins,
      seen: im['seen'] as bool? ?? false,
      views: im['views'] as int? ?? 0,
      stickers: (im['stickers'] as List?)
              ?.map((sk) => _sticker(sk as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }

  StorySticker _sticker(Map<String, dynamic> s) => StorySticker(
        type: StoryStickerType.values.firstWhere(
            (t) => t.name == (s['type'] as String?),
            orElse: () => StoryStickerType.poll),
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

  Conversation _conversation(dynamic c) {
    final m = c as Map<String, dynamic>;
    return Conversation(
      id: m['id'] as String,
      participantIds: (m['participantIds'] as List).cast<String>(),
      isGroup: m['isGroup'] as bool? ?? false,
      groupName: m['groupName'] as String? ?? '',
      groupAvatar: m['groupAvatar'] as String? ?? '',
      adminId: m['adminId'] as String? ?? '',
      theme: m['theme'] as String? ?? 'aurora',
      isRequest: m['isRequest'] as bool? ?? false,
      pinned: m['pinned'] as bool? ?? false,
      muted: m['muted'] as bool? ?? false,
      archived: m['archived'] as bool? ?? false,
      hiddenForMe:
          (m['hiddenForMe'] as List?)?.cast<String>() ?? const [],
      adminIds: (m['adminIds'] as List?)?.cast<String>() ?? const [],
      defaultDisappear: DisappearAfter.values.firstWhere(
          (d) => d.name == m['defaultDisappear'],
          orElse: () => DisappearAfter.off),
      messages: (m['messages'] as List?)
              ?.map((e) => _message(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  Message _message(Map<String, dynamic> m) => Message(
        id: m['id'] as String,
        senderId: m['senderId'] as String,
        type: MessageType.values.firstWhere(
            (t) => t.name == (m['type'] as String?),
            orElse: () => MessageType.text),
        text: m['text'] as String? ?? '',
        media: m['media'] as String?,
        voiceSecs: m['voiceSecs'] as int? ?? 0,
        minutesAgo: m['minutesAgo'] as int? ?? 0,
        status: MessageStatus.values.firstWhere(
            (s) => s.name == (m['status'] as String?),
            orElse: () => MessageStatus.read),
        reactions: (m['reactions'] as List?)?.cast<String>() ?? const [],
        replyToId: m['replyToId'] as String?,
        pinned: m['pinned'] as bool? ?? false,
        editedText: m['editedText'] as String?,
      );

  LiveSession _liveSession(dynamic l) {
    final m = l as Map<String, dynamic>;
    return LiveSession(
      id: m['id'] as String,
      hostId: m['hostId'] as String,
      title: m['title'] as String,
      category: m['category'] as String? ?? 'Chat',
      thumbnail: m['thumbnail'] as String,
      viewers: m['viewers'] as int? ?? 0,
      live: m['live'] as bool? ?? true,
      replayAvailable: m['replayAvailable'] as bool? ?? false,
      guestIds: (m['guestIds'] as List?)?.cast<String>() ?? const [],
      followsHost: m['followsHost'] as bool? ?? false,
      totalHearts: m['totalHearts'] as int? ?? 0,
      allowComments: m['allowComments'] as bool? ?? true,
      allowGuests: m['allowGuests'] as bool? ?? true,
      moderatorIds:
          (m['moderatorIds'] as List?)?.cast<String>() ?? const [],
      giftEarnings: m['giftEarnings'] as int? ?? 0,
      comments: (m['comments'] as List?)
              ?.map((c) => LiveComment(
                    userId: c['userId'] as String,
                    text: c['text'] as String,
                    isHost: c['isHost'] as bool? ?? false,
                  ))
              .toList() ??
          [],
    );
  }

  RzNotification _notification(dynamic n) {
    final m = n as Map<String, dynamic>;
    return RzNotification(
      id: m['id'] as String,
      type: NotificationType.values.firstWhere(
          (t) => t.name == (m['type'] as String?),
          orElse: () => NotificationType.like),
      actorId: m['actorId'] as String,
      targetId: m['targetId'] as String?,
      targetPreview: m['targetPreview'] as String?,
      text: m['text'] as String?,
      minutesAgo: m['minutesAgo'] as int? ?? 0,
      read: m['read'] as bool? ?? false,
    );
  }
}
