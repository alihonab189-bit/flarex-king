import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/app_notification.dart';
import '../../models/live_model.dart';
import '../../models/message_model.dart';
import '../../models/post_model.dart';
import '../../models/reel_model.dart';
import '../../models/story_model.dart';
import '../../models/user_model.dart';
import '../demo/demo_data.dart';
import '../demo/demo_social.dart'
    show AudioRoom, Fundraiser, MarketItem, RzEvent;
import 'cloud_auth.dart';
import 'cloud_config.dart';
import 'cloud_db.dart';
import 'firebase_service.dart';

/// FLAREX KING — REALTIME SYNC ENGINE.
///
/// One job: keep the on-device reactive store (DemoData) in perfect sync
/// with the REAL Firebase Realtime Database.
///
///  PULL  — SSE listeners stream remote changes into DemoData so EVERY
///          screen (feeds, reels, stories, chats, notifications, profiles)
///          renders live cloud data with zero per-screen plumbing.
///  PUSH  — repositories call the push* helpers after local mutations so
///          every action is persisted for all other users instantly.
class CloudSync {
  CloudSync._();
  static final CloudSync I = CloudSync._();

  String? _uid;
  final List<RtdbSubscription> _subs = [];
  Timer? _flushTimer;

  /// Set by providers at startup — bumps riverpod lookups after merges.
  static void Function()? onDatasetChanged;

  String? get uid => _uid;
  bool get attached => _uid != null;

  // ────────────────────────────────────────────────────────── ATTACH ──
  Future<void> attach(String uid) async {
    if (_uid == uid && _subs.isNotEmpty) return;
    await detach();
    _uid = uid;

    _sub(CloudConfig.nUsers, () => _mergeUsers());
    _sub(CloudConfig.nPosts, () => _mergePosts(),
        q: {'orderBy': '"createdAt"', 'limitToLast': '300'});
    _sub('${CloudConfig.nStories}', () => _mergeStories());
    _sub('${CloudConfig.nUserChats}/$uid', () => _mergeChatIndex());
    _sub('${CloudConfig.nNotifications}/$uid', () => _mergeNotifications());
    _sub(CloudConfig.nLives, () => _mergeLives());
    _sub('${CloudConfig.nFollows}', () => _mergeFollows());
    _sub(CloudConfig.nPresence, () => _mergePresence());
    _sub('${CloudConfig.nSaves}/$uid', () => _mergeSaves());
    // Social ecosystem — marketplace, events & fundraisers, audio rooms.
    _sub(CloudConfig.nMarket, () => _mergeMarket());
    _sub(CloudConfig.nEvents, () => _mergeEvents());
    _sub(CloudConfig.nRooms, () => _mergeRooms());

    // Ensure my profile node exists (fresh logins on new devices).
    final meNode =
        await _safeGet('${CloudConfig.nUsers}/$uid') as Map<String, dynamic>?;
    if (meNode == null) {
      final local = DemoData.I.userById(uid);
      await CloudDb.instance.put('${CloudConfig.nUsers}/$uid', {
        'uid': uid,
        'username': local.username,
        'name': local.name,
        'bio': local.bio,
        'avatar': local.avatar,
        'email': CloudAuth.instance.email ?? local.email,
        'accountType': local.accountType.name,
        'isPrivate': local.isPrivate,
        'followers': 0,
        'following': 0,
        'postsCount': 0,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
    }
    FirebaseService.instance.startPresence(uid);
    dbgCloud('engine attached to $uid');
  }

  Future<void> detach() async {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    FirebaseService.instance.stopPresence();
    _uid = null;
  }

  void _sub(String path, void Function() merge,
      {Map<String, String>? q}) {
    _subs.add(CloudDb.instance.listen(path, query: q, onSnapshot: (_) {
      unawaited(_guarded(merge));
    }));
  }

  Future<void> _guarded(void Function() fn) async {
    try {
      fn();
      _notifyUi();
    } on CloudDbLockedException {
      FirebaseService.instance.degradeToOffline();
    } catch (e) {
      dbgCloud('merge error: $e');
    }
  }

  void _notifyUi() {
    _flushTimer?.cancel();
    _flushTimer = Timer(const Duration(milliseconds: 300), () {
      onDatasetChanged?.call();
    });
  }

  Future<dynamic> _safeGet(String path, {Map<String, String>? q}) async {
    try {
      return await CloudDb.instance.get(path, q: q);
    } on CloudDbLockedException {
      FirebaseService.instance.degradeToOffline();
      rethrow;
    } catch (_) {
      return null;
    }
  }

  // ────────────────────────────────────────────────────────── PULLS ──
  Future<void> _mergeUsers() async {
    final v = await _safeGet(CloudConfig.nUsers);
    if (v is! Map) return;
    final d = DemoData.I;
    final presence = await _safeGet(CloudConfig.nPresence);
    v.forEach((key, raw) {
      if (raw is! Map) return;
      final j = Map<String, dynamic>.from(raw as Map);
      j['id'] = key;
      final remote = _userFromCloud(j);
      if (remote == null) return;
      final idx = d.users.indexWhere((u) => u.id == key);
      if (idx >= 0) {
        // Keep device-local flags (isFollowing/isFavorite/isCloseFriend).
        final local = d.users[idx];
        d.users[idx] = remote.copyWith(
          isFollowing: local.isFollowing,
          isFavorite: local.isFavorite,
          isCloseFriend: local.isCloseFriend,
          isOnline: _isOnline(presence, key),
        );
      } else {
        d.users.add(remote.copyWith(
            isOnline: _isOnline(presence, key),
            isFollowing: d.followGraph[key]?.contains(d.currentUserId) ?? false));
      }
    });
    // Purge legacy fake users that somehow persisted.
    d.users.removeWhere((u) => u.id.startsWith('u0') && u.id.length <= 3);
  }

  bool _isOnline(dynamic presence, String uid) {
    if (presence is! Map) return false;
    final p = presence[uid];
    if (p is! Map) return false;
    final ts = (p['ts'] as num?)?.toInt() ?? 0;
    return DateTime.now().millisecondsSinceEpoch - ts <
        CloudConfig.onlineWindowMs;
  }

  Future<void> _mergePosts() async {
    final v = await _safeGet(CloudConfig.nPosts,
        q: {'orderBy': '"createdAt"', 'limitToLast': '300'});
    if (v is! Map) return;
    final d = DemoData.I;
    v.forEach((id, raw) {
      if (raw is! Map) return;
      final j = Map<String, dynamic>.from(raw as Map);
      j['id'] = id;
      final ts = (j['createdAt'] as num?)?.toInt() ?? 0;
      j['minutesAgo'] =
          ((DateTime.now().millisecondsSinceEpoch - ts) / 60000).round();
      final isReel = '${j['type'] ?? 'post'}' == 'reel';
      if (isReel) {
        final reel = _reelFromCloud(j);
        if (reel == null) return;
        final i = d.reels.indexWhere((r) => r.id == id);
        if (i >= 0) {
          d.reels[i] = reel.copyWith(liked: d.reels[i].liked, saved: d.reels[i].saved);
        } else {
          d.reels.add(reel);
        }
      } else {
        final post = _postFromCloud(j);
        if (post == null) return;
        final i = d.posts.indexWhere((p) => p.id == id);
        if (i >= 0) {
          d.posts[i] = post.copyWith(
              liked: d.posts[i].liked,
              saved: d.posts[i].saved,
              archived: d.posts[i].archived || post.archived);
        } else {
          d.posts.insert(0, post);
        }
      }
    });
    // Drop posts deleted remotely.
    final remoteIds = v.keys.toSet();
    d.posts.removeWhere((p) => _isCloudPost(p.id) && !remoteIds.contains(p.id));
    d.reels.removeWhere((r) => _isCloudPost(r.id) && !remoteIds.contains(r.id));
  }

  bool _isCloudPost(String id) =>
      id.startsWith('p_') || id.startsWith('r_') || id.startsWith('pst_');

  Future<void> _mergeStories() async {
    final v = await _safeGet(CloudConfig.nStories);
    if (v is! Map) return;
    final d = DemoData.I;
    final now = DateTime.now().millisecondsSinceEpoch;
    final cutoff = now - 24 * 3600 * 1000;
    final groups = <StoryGroup>[];
    v.forEach((ownerId, raw) {
      if (raw is! Map) return;
      final items = <StoryItem>[];
      (raw as Map).forEach((sid, sraw) {
        if (sraw is! Map) return;
        final j = Map<String, dynamic>.from(sraw as Map);
        final ts = (j['ts'] as num?)?.toInt() ?? 0;
        if (ts < cutoff) return; // 24 h expiry — REAL stories only
        final seenBy = (j['seenBy'] as Map?) ?? {};
        final viewers = <String>[
          for (final k in seenBy.keys) '$k'
        ];
        items.add(StoryItem(
          id: '$sid',
          type: '${j['kind'] ?? 'photo'}' == 'text'
              ? StoryType.text
              : StoryType.photo,
          media: j['media'] as String?,
          text: j['text'] as String?,
          color: ColorToken.values.firstWhere(
              (c) => c.name == (j['color'] as String?),
              orElse: () => ColorToken.violet),
          music: j['music'] as String?,
          minutesAgo: ((now - ts) / 60000).round(),
          seen: viewers.contains(_uid),
          views: (j['views'] as num?)?.toInt() ?? viewers.length,
          viewers: viewers,
          stickers: const [],
        ));
      });
      if (items.isNotEmpty) {
        groups.add(StoryGroup(
          userId: ownerId,
          items: items,
          allSeen: items.every((i) => i.seen),
          closeFriendsOnly: (raw['closeFriendsOnly'] as bool?) ?? false,
        ));
      }
    });
    // Keep MY archived/highlighted stories local; replace live groups.
    final mine =
        d.stories.where((g) => g.userId == d.currentUserId).toList();
    d.stories
      ..clear()
      ..addAll(groups);
    for (final g in mine) {
      final i = d.stories.indexWhere((x) => x.userId == g.userId);
      if (i >= 0) {
        d.stories[i] = StoryGroup(
          userId: g.userId,
          items: [...g.items, ...d.stories[i].items],
          allSeen: d.stories[i].allSeen,
          closeFriendsOnly: d.stories[i].closeFriendsOnly,
        );
      } else {
        d.stories.add(g);
      }
    }
  }

  Future<void> _mergeChatIndex() async {
    final v = await _safeGet('${CloudConfig.nUserChats}/$_uid');
    if (v is! Map) return;
    final d = DemoData.I;
    for (final chatId in v.keys) {
      await _pullChat('$chatId');
    }
    // Remove cloud chats deleted remotely.
    d.conversations.removeWhere((c) =>
        c.id.startsWith('ch_') && !v.keys.contains(c.id));
  }

  Future<void> _pullChat(String chatId) async {
    final meta =
        await _safeGet('${CloudConfig.nChats}/$chatId/meta') as Map?;
    if (meta == null) return;
    final msgs =
        await _safeGet('${CloudConfig.nChats}/$chatId/msgs') as Map?;
    final members = <String>[
      ...((meta['members'] as Map?)?.keys.map((e) => '$e') ?? const [])
    ];
    if (!members.contains(_uid)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = <Message>[];
    final sorted = msgs == null
        ? <MapEntry<String, dynamic>>[]
        : (msgs as Map).entries.toList()
      ..sort((a, b) => ((a.value['ts'] as num?) ?? 0)
          .compareTo((b.value['ts'] as num?) ?? 0));
    for (final e in sorted) {
      final j = Map<String, dynamic>.from(e.value as Map);
      list.add(Message(
        id: '${e.key}',
        senderId: '${j['from']}',
        type: _msgType('${j['kind'] ?? 'text'}'),
        text: j['text'] as String? ?? '',
        media: j['media'] as String?,
        voiceSecs: (j['voiceSecs'] as num?)?.toInt() ?? 0,
        minutesAgo: ((now - ((j['ts'] as num?)?.toInt() ?? now)) / 60000)
            .round(),
        status: MessageStatus.read,
        reactions: (j['reactions'] as List?)?.cast<String>() ?? const [],
        replyToId: j['replyToId'] as String?,
        editedText: j['editedText'] as String?,
      ));
    }
    final d = DemoData.I;
    final conv = Conversation(
      id: chatId,
      participantIds: members,
      isGroup: (meta['type'] ?? 'dm') == 'group',
      groupName: meta['name'] as String? ?? '',
      groupAvatar: meta['photo'] as String? ?? '',
      adminId: meta['owner'] as String? ?? members.first,
      adminIds: (meta['admins'] as Map?)?.keys.map((e) => '$e').toList() ??
          [meta['owner'] as String? ?? members.first],
      theme: meta['theme'] as String? ?? 'aurora',
      messages: list,
      isRequest: false,
      pinned: (meta['pinnedBy'] as Map?)?.containsKey(_uid) ?? false,
      muted: (meta['mutedBy'] as Map?)?.containsKey(_uid) ?? false,
      archived: (meta['archivedBy'] as Map?)?.containsKey(_uid) ?? false,
    );
    final i = d.conversations.indexWhere((c) => c.id == chatId);
    if (i >= 0) {
      // Preserve per-device flags.
      final old = d.conversations[i];
      d.conversations[i] = conv.copyWith(
          pinned: conv.pinned || old.pinned,
          muted: conv.muted || old.muted,
          archived: conv.archived || old.archived);
    } else {
      d.conversations.add(conv);
    }
  }

  MessageType _msgType(String kind) => switch (kind) {
        'voice' => MessageType.voice,
        'image' => MessageType.image,
        'video' => MessageType.video,
        'share' => MessageType.share,
        'call' => MessageType.call,
        'sticker' => MessageType.sticker,
        _ => MessageType.text,
      };

  String _kindOf(MessageType t) => switch (t) {
        MessageType.voice => 'voice',
        MessageType.image => 'image',
        MessageType.video => 'video',
        MessageType.share => 'share',
        MessageType.call => 'call',
        MessageType.sticker => 'sticker',
        _ => 'text',
      };

  Future<void> _mergeNotifications() async {
    final v = await _safeGet('${CloudConfig.nNotifications}/$_uid');
    if (v is! Map) return;
    final d = DemoData.I;
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = <RzNotification>[];
    v.forEach((id, raw) {
      if (raw is! Map) return;
      final j = Map<String, dynamic>.from(raw as Map);
      list.add(RzNotification(
        id: id,
        type: NotificationType.values.firstWhere(
            (t) => t.name == (j['type'] ?? 'like'),
            orElse: () => NotificationType.like),
        actorId: '${j['from'] ?? ''}',
        targetId: j['targetId'] as String?,
        targetPreview: j['preview'] as String?,
        text: j['text'] as String?,
        minutesAgo: ((now - ((j['ts'] as num?)?.toInt() ?? now)) / 60000)
            .round(),
        read: (j['read'] as bool?) ?? false,
      ));
    });
    list.sort((a, b) => a.minutesAgo.compareTo(b.minutesAgo));
    // Merge: cloud notifications + local-only ones (offline actions).
    final locals =
        d.notifications.where((n) => n.id.startsWith('n_')).toList();
    d.notifications
      ..clear()
      ..addAll([...locals, ...list]);
  }

  Future<void> _mergeLives() async {
    final v = await _safeGet(CloudConfig.nLives);
    if (v is! Map) return;
    final d = DemoData.I;
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = <LiveSession>[];
    v.forEach((hostId, raw) {
      if (raw is! Map) return;
      final j = Map<String, dynamic>.from(raw as Map);
      final startedAt = (j['startedAt'] as num?)?.toInt() ?? now;
      if (now - startedAt > 6 * 3600 * 1000) return; // stale session
      list.add(LiveSession(
        id: '${j['id'] ?? hostId}',
        hostId: hostId,
        title: j['title'] as String? ?? 'Live',
        category: j['category'] as String? ?? 'Chat',
        thumbnail: j['thumbnail'] as String? ?? '',
        viewers: (j['viewers'] as num?)?.toInt() ?? 0,
        live: true,
        guestIds: (j['guests'] as List?)?.cast<String>() ?? const [],
      ));
    });
    final locals = d.lives.where((l) => l.hostId == d.currentUserId).toList();
    d.lives
      ..clear()
      ..addAll([...locals, ...list]);
  }

  Future<void> _mergeFollows() async {
    final v = await _safeGet(CloudConfig.nFollows);
    if (v is! Map) return;
    final d = DemoData.I;
    d.followGraph.clear();
    v.forEach((target, followers) {
      if (followers is! Map) return;
      d.followGraph[target] = followers.keys.map((e) => '$e').toSet();
    });
    // My following flags → isFollowing on users.
    final mine = d.followingIds(d.currentUserId);
    d.users = d.users
        .map((u) =>
            u.copyWith(isFollowing: mine.contains(u.id)))
        .toList();
    // Follow requests TO me.
    final reqs = await _safeGet('${CloudConfig.nFollowRequests}/$_uid');
    d.followRequests
      ..clear();
    if (reqs is Map) {
      for (final e in reqs.entries) {
        d.followRequests.add({'from': '${e.key}', 'to': _uid!});
      }
    }
  }

  Future<void> _mergePresence() => _mergeUsers();

  Future<void> _mergeSaves() async {
    final v = await _safeGet('${CloudConfig.nSaves}/$_uid');
    if (v is! Map) return;
    final d = DemoData.I;
    d.savedCollections.clear();
    v.forEach((postId, col) {
      final name = '$col' == '' ? 'All posts' : '$col';
      d.savedCollections.putIfAbsent(name, () => []).add('$postId');
      final i = d.posts.indexWhere((p) => p.id == '$postId');
      if (i >= 0) d.posts[i] = d.posts[i].copyWith(saved: true);
    });
  }

  // ─────────────────────────────────────────────────────────── PUSH ──
  Future<void> pushProfile(RzUser u) => CloudDb.instance.patch({
        '${CloudConfig.nUsers}/${u.id}': {
          'uid': u.id,
          'username': u.username,
          'name': u.name,
          'bio': u.bio,
          'avatar': u.avatar,
          'email': u.email,
          'phone': u.phone,
          'links': u.links,
          'pronouns': u.pronouns,
          'category': u.category,
          'accountType': u.accountType.name,
          'isPrivate': u.isPrivate,
          'verified': u.verified,
        },
        '${CloudConfig.nUsernames}/${u.username.toLowerCase()}': u.id,
      });

  Future<bool> claimUsername(String lc, String uid) async {
    final existing = await _safeGet('${CloudConfig.nUsernames}/$lc');
    if (existing != null && '$existing' != uid) return false;
    return CloudDb.instance
        .put('${CloudConfig.nUsernames}/$lc', uid, timeout: const Duration(seconds: 8));
  }

  Future<void> pushPost(Post p, {bool isReel = false}) {
    final node = '${CloudConfig.nPosts}/${p.id}';
    return CloudDb.instance.patch({
      node: {
        'id': p.id,
        'author': p.userId,
        'type': isReel ? 'reel' : 'post',
        'caption': p.caption,
        'hashtags': p.hashtags,
        'mentions': p.mentions,
        'location': p.location,
        'music': p.music,
        'media': p.media.map((m) => {'type': m.type, 'src': m.src, 'aspect': m.aspect}).toList(),
        'likeCount': p.likes,
        'commentCount': p.comments,
        'shareCount': p.shares,
        'saveCount': p.saves,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
        'commentsDisabled': p.commentsDisabled,
        'hideLikeCount': p.hideLikeCount,
        'allowRemix': p.allowRemix,
      },
    });
  }

  Future<void> bumpPostsCount(String uid, int delta) async {
    final v = await _safeGet('${CloudConfig.nUsers}/$uid/postsCount');
    final cur = (v is num) ? v.toInt() : 0;
    await CloudDb.instance
        .put('${CloudConfig.nUsers}/$uid/postsCount', cur + delta.clamp(-1000000, 1000000) < 0 ? 0 : cur + delta);
  }

  Future<void> deletePost(String postId) => CloudDb.instance.remove(
      '${CloudConfig.nPosts}/$postId',
      timeout: const Duration(seconds: 8));

  /// REAL like: flip flag + rewrite count + notify the author.
  Future<void> pushLike({
    required String postId,
    required String authorUid,
    required bool liked,
    required int newCount,
    required String myName,
  }) =>
      CloudDb.instance.patch({
        '${CloudConfig.nPostLikes}/$postId/${_uid}': liked ? true : null,
        '${CloudConfig.nPosts}/$postId/likeCount': newCount,
        if (liked && authorUid != _uid)
          '${CloudConfig.nNotifications}/$authorUid/cn_${DateTime.now().millisecondsSinceEpoch}_${_uid?.substring(0, 4) ?? 'me'}':
              {
                'type': 'like',
                'from': _uid,
                'fromName': myName,
                'targetId': postId,
                'ts': DateTime.now().millisecondsSinceEpoch,
                'read': false,
              },
      }..removeWhere((k, v) => v == null));

  Future<void> pushComment({
    required String postId,
    required String authorUid,
    required Comment c,
    required int newCount,
    required String myName,
  }) =>
      CloudDb.instance.patch({
        '${CloudConfig.nComments}/$postId/${c.id}': {
          'uid': c.userId,
          'text': c.text,
          'image': c.image,
          'parentId': c.parentId,
          'ts': DateTime.now().millisecondsSinceEpoch,
          'likes': c.likes,
        },
        '${CloudConfig.nPosts}/$postId/commentCount': newCount,
        if (authorUid != _uid)
          '${CloudConfig.nNotifications}/$authorUid/cn_${DateTime.now().millisecondsSinceEpoch}_${_uid?.substring(0, 4) ?? 'me'}':
              {
                'type': 'comment',
                'from': _uid,
                'fromName': myName,
                'targetId': postId,
                'preview': c.text.length > 60 ? c.text.substring(0, 60) : c.text,
                'ts': DateTime.now().millisecondsSinceEpoch,
                'read': false,
              },
      }..removeWhere((k, v) => v == null));

  /// REAL comments pull for a post (on-demand, fresh).
  Future<List<Comment>> pullComments(String postId) async {
    final v = await _safeGet('${CloudConfig.nComments}/$postId') as Map?;
    if (v == null) return [];
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = <Comment>[];
    v.forEach((id, raw) {
      if (raw is! Map) return;
      final j = Map<String, dynamic>.from(raw as Map);
      list.add(Comment(
        id: '$id',
        userId: '${j['uid'] ?? ''}',
        text: j['text'] as String? ?? '',
        likes: (j['likes'] as num?)?.toInt() ?? 0,
        minutesAgo: ((now - ((j['ts'] as num?)?.toInt() ?? now)) / 60000).round(),
        parentId: j['parentId'] as String?,
        image: j['image'] as String?,
      ));
    });
    list.sort((a, b) => a.minutesAgo.compareTo(b.minutesAgo));
    return list;
  }

  /// REAL follow / unfollow — mutual multi-path write + counts + notify.
  Future<void> pushFollow({
    required String target,
    required bool follow,
    required String myName,
  }) async {
    final myCounts = await _readCounts(_uid!);
    final targetCounts = await _readCounts(target);
    final meNode = <String, dynamic>{
      '${CloudConfig.nFollows}/$target/followers/${_uid}': follow ? true : null,
      '${CloudConfig.nFollows}/$_uid/following/$target': follow ? true : null,
      '${CloudConfig.nUsers}/$target/followers':
          (targetCounts.$1 + (follow ? 1 : -1)).clamp(0, 1 << 30),
      '${CloudConfig.nUsers}/$_uid/following':
          (myCounts.$2 + (follow ? 1 : -1)).clamp(0, 1 << 30),
    }..removeWhere((k, v) => v == null);
    if (follow) {
      meNode['${CloudConfig.nNotifications}/$target/cn_f_${DateTime.now().millisecondsSinceEpoch}'] = {
        'type': 'follow',
        'from': _uid,
        'fromName': myName,
        'ts': DateTime.now().millisecondsSinceEpoch,
        'read': false,
      };
    }
    await CloudDb.instance.patch(meNode);
  }

  Future<(int, int)> _readCounts(String uid) async {
    final v = await _safeGet('${CloudConfig.nUsers}/$uid') as Map?;
    return (
      (v?['followers'] as num?)?.toInt() ?? 0,
      (v?['following'] as num?)?.toInt() ?? 0
    );
  }

  Future<void> pushFollowRequest(String target) => CloudDb.instance.patch({
        '${CloudConfig.nFollowRequests}/$target/${_uid}': {
          'from': _uid,
          'ts': DateTime.now().millisecondsSinceEpoch,
        }
      });

  Future<void> pushStory({
    required String ownerId,
    required String storyId,
    required String? media,
    String? text,
    String? color,
    String? music,
  }) =>
      CloudDb.instance.patch({
        '${CloudConfig.nStories}/$ownerId/$storyId': {
          'kind': text != null && text.isNotEmpty ? 'text' : 'photo',
          'media': media,
          'text': text,
          'color': color,
          'music': music,
          'ts': DateTime.now().millisecondsSinceEpoch,
          'views': 0,
        }
      });

  Future<void> pushStorySeen(String ownerId, String storyId) =>
      CloudDb.instance.patch({
        '${CloudConfig.nStories}/$ownerId/$storyId/seenBy/$_uid': true,
      });

  // ── CHATS ─────────────────────────────────────────────────────────────
  String newChatId() => 'ch_${DateTime.now().millisecondsSinceEpoch.toString()}${(_uid ?? 'me').substring(0, 4)}';

  /// Deterministic dm id — BOTH devices compute the same id offline.
  String dmIdFor(String peerUid) {
    final ids = [_uid ?? '', peerUid]..sort();
    return 'dm_${ids.first}_${ids[1]}';
  }

  /// Create/refresh the deterministic dm node in the background.
  Future<void> ensureDirectChatCreate(String peerUid) async {
    final chatId = dmIdFor(peerUid);
    final meta = await _safeGet('${CloudConfig.nChats}/$chatId/meta') as Map?;
    if (meta != null) return; // already exists
    final now = DateTime.now().millisecondsSinceEpoch;
    await CloudDb.instance.patch({
      '${CloudConfig.nChats}/$chatId/meta': {
        'type': 'dm',
        'members': {_uid: true, peerUid: true},
        'owner': _uid,
        'createdAt': now,
      },
      '${CloudConfig.nUserChats}/$_uid/$chatId': {'lastTs': now},
      '${CloudConfig.nUserChats}/$peerUid/$chatId': {'lastTs': now},
    });
  }

  Future<void> pushChatMessage({
    required String chatId,
    required List<String> members,
    required Message m,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final idx = {
      '${CloudConfig.nChats}/$chatId/msgs/${m.id}': {
        'from': m.senderId,
        'kind': _kindOf(m.type),
        'text': m.text,
        'media': m.media,
        'voiceSecs': m.voiceSecs,
        'replyToId': m.replyToId,
        'ts': now,
      },
      '${CloudConfig.nChats}/$chatId/meta/lastMsg': m.text.isNotEmpty
          ? (m.text.length > 80 ? m.text.substring(0, 80) : m.text)
          : _mediaPreview(m),
      '${CloudConfig.nChats}/$chatId/meta/lastTs': now,
    };
    for (final member in members) {
      idx['${CloudConfig.nUserChats}/$member/$chatId'] = {'lastTs': now};
    }
    return CloudDb.instance.patch(idx);
  }

  String _mediaPreview(Message m) => switch (m.type) {
        MessageType.image => '📷 Photo',
        MessageType.video => '🎬 Video',
        MessageType.voice => '🎙️ Voice message',
        MessageType.share => '↩️ Shared post',
        MessageType.call => '📞 Call',
        _ => 'Message',
      };

  Future<void> pushChatMeta(String chatId, Map<String, dynamic> meta) =>
      CloudDb.instance.patch(
          meta.map((k, v) => MapEntry('${CloudConfig.nChats}/$chatId/meta/$k', v)));

  /// Reactions replace the list client-side (v1 — small lists only).
  Future<void> pushChatReactions(String chatId, String msgId, List<String> all) {
    return CloudDb.instance.put(
        '${CloudConfig.nChats}/$chatId/msgs/$msgId/reactions', all);
  }

  Future<void> markChatRead(String chatId) => CloudDb.instance.patch({
        '${CloudConfig.nUserChats}/$_uid/$chatId/readTs':
            DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> leaveChat(String chatId, List<String> members) {
    final idx = <String, dynamic>{
      '${CloudConfig.nChats}/$chatId/meta/members/$_uid': null,
      '${CloudConfig.nUserChats}/$_uid/$chatId': null,
    };
    return CloudDb.instance.patch(idx);
  }

  // ── LIVES ─────────────────────────────────────────────────────────────
  Future<void> pushLiveStart({
    required String title,
    required String category,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await CloudDb.instance.patch({
      '${CloudConfig.nLives}/$_uid': {
        'id': 'live_$_uid',
        'title': title,
        'category': category,
        'startedAt': now,
        'viewers': 1,
        'thumbnail': '',
      }
    });
  }

  Future<void> pushLiveEnd() async {
    // Session gone + frames gone — no stale stream data left behind.
    await CloudDb.instance.remove('${CloudConfig.nLives}/$_uid');
    await CloudDb.instance
        .remove('${CloudConfig.nLiveFrames}/live_$_uid');
  }

  Future<void> pushLiveViewers(String hostUid, int viewers) =>
      CloudDb.instance.put('${CloudConfig.nLives}/$hostUid/viewers', viewers);

  Future<void> pushLiveComment(String liveId, String text, String myName) =>
      CloudDb.instance.put(
          '${CloudConfig.nLiveComments}/$liveId/lc_${DateTime.now().millisecondsSinceEpoch}',
          {'uid': _uid, 'name': myName, 'text': text, 'ts': DateTime.now().millisecondsSinceEpoch});

  // ── SOCIAL ECOSYSTEM (market / events / rooms) ───────────────────────

  /// Publish a marketplace listing to the network.
  Future<void> pushMarketItem(Map<String, dynamic> j) =>
      CloudDb.instance.put('${CloudConfig.nMarket}/${j['id']}', j);

  /// Publish an event / fundraiser to the network.
  Future<void> pushEvent(Map<String, dynamic> j) =>
      CloudDb.instance.put('${CloudConfig.nEvents}/${j['id']}', j);

  /// Publish an audio room session.
  Future<void> pushRoom(Map<String, dynamic> j) =>
      CloudDb.instance.put('${CloudConfig.nRooms}/${j['id']}', j);

  /// End/close an audio room.
  Future<void> pushRoomEnd(String roomId) =>
      CloudDb.instance.remove('${CloudConfig.nRooms}/$roomId');

  /// REAL room listener join/leave — atomic ±1 on the shared counter.
  Future<void> pushRoomJoin(String roomId) => CloudDb.instance.patch({
        '${CloudConfig.nRooms}/$roomId/listeners':
            {'.sv': {'increment': 1}},
      });

  Future<void> pushRoomLeave(String roomId) => CloudDb.instance.patch({
        '${CloudConfig.nRooms}/$roomId/listeners':
            {'.sv': {'increment': -1}},
      });

  /// In-room chat — every listener sees every message.
  Future<void> pushRoomComment(String roomId, String text, String name) =>
      CloudDb.instance.put(
          '${CloudConfig.nRoomThreads}/$roomId/c_${DateTime.now().millisecondsSinceEpoch}',
          {'uid': _uid, 'name': name, 'text': text, 'ts': DateTime.now().millisecondsSinceEpoch});

  /// Walkie-talkie voice segment (base64 AAC) — the room's real audio.
  Future<void> pushRoomAudio(String roomId, String seq, String b64,
          {String uid = ''}) =>
      CloudDb.instance.put('${CloudConfig.nRoomAudio}/$roomId/$seq',
          {'uid': uid.isEmpty ? _uid : uid, 'b64': b64, 'ts': DateTime.now().millisecondsSinceEpoch});

  /// Live video frame (base64 JPEG) — host pushes, viewers render.
  Future<void> pushLiveFrame(String liveId, String b64) =>
      CloudDb.instance.put('${CloudConfig.nLiveFrames}/$liveId/f',
          {'b64': b64, 'ts': DateTime.now().millisecondsSinceEpoch});

  Future<void> _mergeMarket() async {
    final v = await _safeGet(CloudConfig.nMarket);
    if (v is! Map) return;
    final d = DemoData.I;
    final list = <MarketItem>[];
    v.forEach((id, raw) {
      if (raw is! Map) return;
      try {
        list.add(MarketItem.fromJson(
            Map<String, dynamic>.from(raw as Map)));
      } catch (_) {}
    });
    // Newest first (id carries the publish timestamp).
    list.sort((a, b) => b.id.compareTo(a.id));
    d.cloudMarketItems
      ..clear()
      ..addAll(list);
  }

  Future<void> _mergeEvents() async {
    final v = await _safeGet(CloudConfig.nEvents);
    if (v is! Map) return;
    final d = DemoData.I;
    final events = <RzEvent>[];
    final causes = <Fundraiser>[];
    v.forEach((id, raw) {
      if (raw is! Map) return;
      final j = Map<String, dynamic>.from(raw as Map);
      try {
        if (j['kind'] == 'fundraiser') {
          causes.add(Fundraiser.fromJson(j));
        } else {
          events.add(RzEvent.fromJson(j));
        }
      } catch (_) {}
    });
    events.sort((a, b) => b.id.compareTo(a.id));
    d.cloudEvents
      ..clear()
      ..addAll(events);
    d.cloudFundraisers
      ..clear()
      ..addAll(causes);
  }

  Future<void> _mergeRooms() async {
    final v = await _safeGet(CloudConfig.nRooms);
    if (v is! Map) return;
    final d = DemoData.I;
    final list = <AudioRoom>[];
    v.forEach((id, raw) {
      if (raw is! Map) return;
      try {
        list.add(AudioRoom.fromJson(
            Map<String, dynamic>.from(raw as Map)));
      } catch (_) {}
    });
    d.cloudRooms
      ..clear()
      ..addAll(list.where((r) => r.live));
  }

  // ── SAVES / REPORTS ───────────────────────────────────────────────────
  Future<void> pushSave(String postId, String? collection) => CloudDb.instance.patch({
        '${CloudConfig.nSaves}/$_uid/$postId': collection ?? null,
      }..removeWhere((k, v) => v == null));

  Future<void> pushReport(String target, String reason, String detail) =>
      CloudDb.instance.put(
          '${CloudConfig.nReports}/r_${DateTime.now().millisecondsSinceEpoch}',
          {'by': _uid, 'target': target, 'reason': reason, 'detail': detail, 'ts': DateTime.now().millisecondsSinceEpoch});

  // ───────────────────────────────────────────────── CLOUD → MODEL ──
  RzUser? _userFromCloud(Map<String, dynamic> j) {
    try {
      return RzUser(
        id: j['id'] as String,
        username: j['username'] as String? ?? 'user',
        name: j['name'] as String? ?? 'FLAREX user',
        avatar: j['avatar'] as String? ?? '',
        bio: j['bio'] as String? ?? '',
        email: j['email'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        links: (j['links'] as List?)?.cast<String>() ?? const [],
        pronouns: j['pronouns'] as String? ?? '',
        verified: (j['verified'] as bool?) ?? false,
        accountType: AccountType.values.firstWhere(
            (e) => e.name == (j['accountType'] ?? 'personal'),
            orElse: () => AccountType.personal),
        isPrivate: (j['isPrivate'] as bool?) ?? false,
        followers: (j['followers'] as num?)?.toInt() ?? 0,
        following: (j['following'] as num?)?.toInt() ?? 0,
        postsCount: (j['postsCount'] as num?)?.toInt() ?? 0,
        category: j['category'] as String? ?? '',
      );
    } catch (e) {
      dbgCloud('user parse: $e');
      return null;
    }
  }

  Post? _postFromCloud(Map<String, dynamic> j) {
    try {
      final media = <MediaItem>[
        for (final m in (j['media'] as List? ?? []))
          if (m is Map)
            MediaItem(
                type: '${m['type'] ?? 'image'}',
                src: '${m['src'] ?? ''}',
                aspect: (m['aspect'] as num?)?.toDouble() ?? 1.0)
      ];
      if (media.isEmpty) return null;
      return Post(
        id: j['id'] as String,
        userId: '${j['author'] ?? ''}',
        media: media,
        caption: j['caption'] as String? ?? '',
        hashtags: (j['hashtags'] as List?)?.cast<String>() ?? const [],
        mentions: (j['mentions'] as List?)?.cast<String>() ?? const [],
        location: j['location'] as String? ?? '',
        music: j['music'] as String?,
        likes: (j['likeCount'] as num?)?.toInt() ?? 0,
        comments: (j['commentCount'] as num?)?.toInt() ?? 0,
        shares: (j['shareCount'] as num?)?.toInt() ?? 0,
        saves: (j['saveCount'] as num?)?.toInt() ?? 0,
        minutesAgo: (j['minutesAgo'] as num?)?.toInt() ?? 0,
        pinned: (j['pinned'] as bool?) ?? false,
        hideLikeCount: (j['hideLikeCount'] as bool?) ?? false,
        commentsDisabled: (j['commentsDisabled'] as bool?) ?? false,
        allowRemix: (j['allowRemix'] as bool?) ?? true,
        archived: (j['archived'] as bool?) ?? false,
      );
    } catch (e) {
      dbgCloud('post parse: $e');
      return null;
    }
  }

  Reel? _reelFromCloud(Map<String, dynamic> j) {
    try {
      final media = j['media'] as List? ?? const [];
      String video = '${j['videoUrl'] ?? ''}';
      String cover = '${j['cover'] ?? ''}';
      if (media.isNotEmpty && media.first is Map) {
        final m = media.first as Map;
        if ('${m['type']}' == 'video') video = '${m['src']}';
        cover = cover.isEmpty ? '${m['thumb'] ?? m['src']}' : cover;
      }
      if (video.isEmpty) return null;
      final hashtags = (j['hashtags'] as List?)?.cast<String>() ?? const [];
      return Reel(
        id: j['id'] as String,
        userId: '${j['author'] ?? ''}',
        cover: cover,
        videoUrl: video,
        caption: j['caption'] as String? ?? '',
        hashtags: hashtags,
        audio: AudioTrack(
            name: j['music'] as String? ?? 'Original audio',
            artist: '${j['authorName'] ?? 'Original audio'}',
            original: true),
        likes: (j['likeCount'] as num?)?.toInt() ?? 0,
        comments: (j['commentCount'] as num?)?.toInt() ?? 0,
        shares: (j['shareCount'] as num?)?.toInt() ?? 0,
        saves: (j['saveCount'] as num?)?.toInt() ?? 0,
        views: (j['viewCount'] as num?)?.toInt() ?? 0,
        location: j['location'] as String? ?? '',
        createdAtMs: (j['createdAt'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      dbgCloud('reel parse: $e');
      return null;
    }
  }

  // ─────────────────────────────── MEDIA UPLOAD PIPELINE ──
  /// Storage-first (public URL) → base64-in-RTDB fallback → local path.
  Future<String?> uploadImageFile(String path,
      {int maxBase64 = 380000}) async {
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      final bytes = await f.readAsBytes().timeout(const Duration(seconds: 15));
      final url = await CloudDb.instance.uploadMedia(
          bytes,
          'media/$_uid/p${DateTime.now().millisecondsSinceEpoch}.jpg',
          'image/jpeg');
      if (url != null) return url;
      return await CloudDb.instance.putBase64Media(bytes, 'image/jpeg',
          maxBytes: maxBase64);
    } catch (e) {
      dbgCloud('uploadImageFile: $e');
      return null;
    }
  }

  Future<String?> uploadVideoFile(String path) async {
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      // Videos go Storage-only (too big for the base64 channel).
      final stream = f.openRead();
      final builder = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      return await CloudDb.instance.uploadMedia(
          bytes,
          'media/$_uid/v${DateTime.now().millisecondsSinceEpoch}.mp4',
          'video/mp4',
          timeout: const Duration(minutes: 5));
    } catch (e) {
      dbgCloud('uploadVideoFile: $e');
      return null;
    }
  }
}


