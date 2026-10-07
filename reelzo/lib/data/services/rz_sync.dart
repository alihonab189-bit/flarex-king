import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as im;
import 'package:shared_preferences/shared_preferences.dart';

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
import 'rz_agent.dart';
import 'rz_call.dart';
import 'rz_chunk_vault.dart';
import 'rz_crypto.dart';
import 'rz_guard.dart';
import 'rz_mesh.dart';
import 'rz_native.dart';
import 'rz_node_db.dart';
import 'rz_paths.dart';
import 'rz_referral.dart';
import 'rz_router.dart';
import 'rz_status.dart';
import 'rz_vault.dart' show dbgCloud;

/// FLAREX NET — REALTIME SYNC ENGINE (v4, zero cloud).
///
/// One job: keep the on-device reactive store (DemoData) in perfect sync
/// with [RzNodeDB] — the app's own database — and with every peer on the
/// mesh through [RzMesh].
///
///  PULL  — DB path listeners fire the moment anything changes locally or
///          arrives from a peer, so EVERY screen renders live data with
///          zero per-screen plumbing.
///  PUSH  — repositories call the push* helpers after local mutations; the
///          write lands in the device database instantly and chat/call/like
///          envelopes are routed to their FLAREX destinations over the
///          mesh (direct → relay → queued outbox).
class RzSync {
  RzSync._();
  static final RzSync I = RzSync._();

  String? _uid;
  final List<RzDbSub> _subs = [];
  Timer? _flushTimer;
  Timer? _expireTimer;

  /// Set by providers at startup — bumps riverpod lookups after merges.
  static void Function()? onDatasetChanged;

  String? get uid => _uid;
  bool get attached => _uid != null;
  bool get meshReady => RzMesh.I.started;

  // ────────────────────────────────────────────────────────── ATTACH ──
  Future<void> attach(String uid) async {
    if (_uid == uid && _subs.isNotEmpty) return;
    await detach();
    _uid = uid;

    _sub(RzDbPaths.nUsers, _mergeUsers);
    _sub(RzDbPaths.nPosts, _mergePosts);
    _sub('postsDeleted', _sweepTombstonesWrapper); // v4.7.0 — explicit deletions only
    _sub(RzDbPaths.nStories, _mergeStories);
    _sub('${RzDbPaths.nUserChats}/$uid', _mergeChatIndex);
    _sub('${RzDbPaths.nNotifications}/$uid', _mergeNotifications);
    _sub(RzDbPaths.nLives, _mergeLives);
    _sub(RzDbPaths.nFollows, _mergeFollows);
    _sub(RzDbPaths.nPresence, _mergePresence);
    _sub('${RzDbPaths.nSaves}/$uid', _mergeSaves);
    _sub(RzDbPaths.nMarket, _mergeMarket);
    _sub(RzDbPaths.nEvents, _mergeEvents);
    _sub(RzDbPaths.nRooms, _mergeRooms);

    // Ensure my profile node exists.
    final meNode = RzNodeDB.I.peek('${RzDbPaths.nUsers}/$uid');
    if (meNode == null) {
      final local = DemoData.I.userById(uid);
      await RzNodeDB.I.put('${RzDbPaths.nUsers}/$uid', {
        'uid': uid,
        'username': local.username,
        'name': local.name,
        'bio': local.bio,
        'avatar': local.avatar,
        'email': '',
        'accountType': local.accountType.name,
        'isPrivate': local.isPrivate,
        'followers': 0,
        'following': 0,
        'postsCount': 0,
        'nodeId': uid,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
    }

    // Boot the mesh with my real identity.
    final me = DemoData.I.userById(uid);
    await RzMesh.I.start(
      nodeId: uid,
      name: me.name,
      handle: me.username,
    );
    RzMesh.wireDelivery(_deliver);
    RzNodeDB.wireVaultPublisher(_vaultPublish);
    RzNodeDB.wireVaultFetcher(_vaultFetch);
    RzMesh.wireChunkStore(
      store: RzChunkVault.I.storeChunkRaw,
      has: RzChunkVault.I.hasChunk,
      file: RzChunkVault.I.chunkFile,
    );

    RzStatus.I.startPresence(uid);
    // v4.4.0 — real delivery receipts: mesh acks flip message ticks.
    RzMesh.wireChatAck(_onChatAck);
    // v4.4.0 — missed calls leave a real trace in the thread + history.
    RzCallService.wireMissedCall((peerId, video, callId) async {
      final ids = [_uid ?? '', peerId]..sort();
      final chatId = 'dm_${ids.first}_${ids[1]}';
      final now = DateTime.now().millisecondsSinceEpoch;
      await RzNodeDB.I.patch({
        '${RzDbPaths.nChats}/$chatId/msgs/m_missed_$callId': {
          'from': peerId,
          'kind': 'call',
          'text': video ? 'Missed video call' : 'Missed voice call',
          'missed': true,
          'ts': now,
        },
        '${RzDbPaths.nUserChats}/$_uid/$chatId': {'lastTs': now},
      });
    });
    // v4.3.0 — bind the REAL call engine to my FLAREX number.
    RzCallService.I.bind(uid);
    // v4.2.0 — wake the Smart AI Agent. Every device now runs its own
    // autonomous network intelligence (heal / deliver / prefetch / guard).
    RzAgent.I.start();
    // v4.4.0 GUARD — load persisted bans/quarantines; enforce chain truth.
    unawaited(RzGuard.I.load());
    // v4.7.2 REFERRAL — my pending +1GB claim rides every attach until the
    // inviter's device pays it (or it goes honestly stale after 7 days).
    unawaited(RzReferral.I.clearPendingIfStale());
    unawaited(RzReferral.I.resendPendingIfAny());
    // v4.4.0 CHAIN RUNTIME — the three login permissions (nearby / storage /
    // battery) plus the persistent "FLAREX DIRECT is running" service.
    // Ask-dialogs only fire once per install (persisted flag).
    unawaited(RzNative.ensureChainRuntime());
    _expireTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _expireStale();
    });
    dbgCloud('engine attached to $uid (FLAREX NET)');
  }

  Future<void> detach() async {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _expireTimer?.cancel();
    RzStatus.I.stopPresence();
    RzAgent.I.stop();
    _uid = null;
  }

  void _sub(String path, Future<void> Function() merge) {
    _subs.add(RzNodeDB.I.listen(path, onSnapshot: (_) {
      unawaited(_guarded(merge));
    }));
  }

  Future<void> _guarded(Future<void> Function() fn) async {
    try {
      await fn();
      _notifyUi();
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

  Future<dynamic> _safeGet(String path) async {
    try {
      return RzNodeDB.I.peek(path);
    } catch (_) {
      return null;
    }
  }

  // ────────────────────────────────────────────────────────── PULLS ──
  Future<void> _mergeUsers() async {
    final v = await _safeGet(RzDbPaths.nUsers);
    if (v is! Map) return;
    final d = DemoData.I;
    final presence = await _safeGet(RzDbPaths.nPresence);
    v.forEach((key, raw) {
      if (raw is! Map) return;
      if ('$key' == _uid) return; // my own node is authoritative locally
      final j = Map<String, dynamic>.from(raw as Map);
      j['id'] = key;
      final remote = _userFromDb(j);
      if (remote == null) return;
      final idx = d.users.indexWhere((u) => u.id == key);
      if (idx >= 0) {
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
    d.users.removeWhere((u) => u.id.startsWith('u0') && u.id.length <= 3);
  }

  bool _isOnline(dynamic presence, String nodeId) {
    // v4.2.0 ACTIVE/INACTIVE — three independent live signals:
    //  1. heartbeat in the presence tree (< 2 min, incl. mesh gossip),
    //  2. a live TCP link to that FLAREX number right now,
    //  3. a fresh discovery beacon (< 20 s) from that device.
    // Any one of them means the user is ACTIVE.
    final p = presence is Map ? presence[nodeId] : null;
    if (p is Map) {
      final ts = (p['ts'] as num?)?.toInt() ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - ts < 120 * 1000) {
        return true;
      }
    }
    final peer = RzMesh.I.peers[nodeId];
    if (peer == null) return false;
    if (peer.linked) return true;
    return DateTime.now().difference(peer.lastSeen).inSeconds < 20;
  }

  Future<void> _mergePosts() async {
    final v = await _safeGet(RzDbPaths.nPosts);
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
      // v4.7.0 IMPORT GATE — when the world already holds ≥500 items from
      // other people, new imports pause (nothing is ever deleted to make
      // room). My own content always merges.
      final mine = '${j['author'] ?? ''}' == _uid;
      if (!mine && _netImportPaused) return;
      if (isReel) {
        final reel = _reelFromDb(j);
        if (reel == null) return;
        final i = d.reels.indexWhere((r) => r.id == id);
        if (i >= 0) {
          d.reels[i] = reel.copyWith(
              liked: d.reels[i].liked, saved: d.reels[i].saved);
        } else {
          d.reels.add(reel);
        }
      } else {
        final post = _postFromDb(j);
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
    // v4.7.0 NEVER AUTO-DELETE — the old code removed any net post/reel
    // that was missing from the DB map. That was a silent content killer:
    // a reel published while the mesh was still attaching (or while a
    // DB write failed on a full disk) existed ONLY in the restored world —
    // the very next merge cycle ERASED it ("auto file not found" / reels
    // disappearing). Removal now happens ONLY through explicit deletion
    // tombstones (postsDeleted/{id}), written when the author deletes.
    // A missing DB row NEVER deletes anything.
    final tombs = RzNodeDB.I.peek('postsDeleted');
    if (tombs is Map && tombs.isNotEmpty) {
      d.posts.removeWhere((p) => tombs.containsKey(p.id));
      d.reels.removeWhere((r) => tombs.containsKey(r.id));
    }
    // Chunk prefetch: every vault:// media this device does not fully
    // hold yet gets pulled from peers right here — feed content arrives
    // PLAYABLE, not as a broken tile waiting for a lucky gossip cycle.
    for (final p in d.posts) {
      _prefetchPostMedia(p.id, p.media.map((m) => m.src).toList());
    }
    for (final r in d.reels) {
      _prefetchPostMedia(r.id, [r.videoUrl, r.cover]);
    }
  }

  /// v4.7.0 — the world imports others' content until 500 net items; past
  /// that new imports pause (older engines DELETED the oldest instead —
  /// that auto-delete is gone forever).
  bool get _netImportPaused {
    final d = DemoData.I;
    var net = 0;
    for (final p in d.posts) {
      if (_isNetPost(p.id) && p.userId != _uid) net++;
    }
    for (final r in d.reels) {
      if (_isNetPost(r.id) && r.userId != _uid) net++;
    }
    return net >= 500;
  }

  /// v4.7.0 — ask the mesh for any missing chunk of a vault:// medium.
  /// Safe to call constantly: it is a no-op when the manifest is unknown
  /// (gossip will bring it) or every chunk is already local.
  void _prefetchPostMedia(String postId, List<String?> srcs) {
    for (final s in srcs) {
      if (s == null || !s.startsWith('vault://')) continue;
      final man = RzNodeDB.I
          .peek('${RzDbPaths.nVaultManifests}/${s.substring(8)}');
      if (man is Map) RzMesh.I.requestManifestChunks(man);
    }
  }

  bool _isNetPost(String id) =>
      id.startsWith('p_') || id.startsWith('r_') || id.startsWith('pst_');

  /// v4.7.0 — a tombstone landed (locally or from a peer): remove exactly
  /// those ids from the live world. This is the ONLY path that deletes
  /// posts/reels from a device besides the author's own tap.
  void _sweepTombstones() async {
    final tombs = RzNodeDB.I.peek('postsDeleted');
    if (tombs is! Map || tombs.isEmpty) return;
    final d = DemoData.I;
    d.posts.removeWhere((p) => tombs.containsKey(p.id));
    d.reels.removeWhere((r) => tombs.containsKey(r.id));
  }

  // _sub expects an async callback — thin adapter.
  Future<void> _sweepTombstonesWrapper() async => _sweepTombstones();

  Future<void> _mergeStories() async {
    final v = await _safeGet(RzDbPaths.nStories);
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
        final viewers = <String>[for (final k in seenBy.keys) '$k'];
        final kind = '${j['kind'] ?? 'photo'}';
        final cf = (j['closeFriendsOnly'] as bool?) ?? false;
        items.add(StoryItem(
          id: '$sid',
          type: kind == 'text'
              ? StoryType.text
              : kind == 'video'
                  ? StoryType.video
                  : StoryType.photo,
          media: j['media'] as String?,
          text: j['text'] as String?,
          color: ColorToken.values.firstWhere(
              (c) => c.name == (j['color'] as String?),
              orElse: () => ColorToken.violet),
          music: j['music'] as String?,
          audioPath: j['audioPath'] as String?,
          minutesAgo: ((now - ts) / 60000).round(),
          seen: viewers.contains(_uid),
          views: (j['views'] as num?)?.toInt() ?? viewers.length,
          viewers: viewers,
          mediaScale: (j['mediaScale'] as num?)?.toDouble() ?? 1.0,
          mediaDx: (j['mediaDx'] as num?)?.toDouble() ?? 0,
          mediaDy: (j['mediaDy'] as num?)?.toDouble() ?? 0,
          stickers: _stickersFromDb(j['stickers'] as List?),
          closeFriendsOnly: cf,
          archived: (j['archived'] as bool?) ?? false,
        ));
      });
      if (items.isNotEmpty) {
        // v4.4.0: closeFriendsOnly now lives PER STORY on the wire; the
        // group flag is the OR of its stories.
        final cfOnly = items.any((s) => s.closeFriendsOnly);
        groups.add(StoryGroup(
          userId: ownerId,
          items: items,
          allSeen: items.every((i) => i.seen),
          closeFriendsOnly: cfOnly,
        ));
      }
    });
    // v4.7.0 UPSERT MERGE (was clear()+rebuild): the old code REPLACED the
    // whole story list with the DB view every cycle — any locally-held
    // story whose DB row was missing (offline publish, failed write) was
    // wiped silently. Now: DB groups merge INTO the existing world by
    // owner; nothing is ever removed here. The 24h expiry still applies
    // (it filters what the DB offers AND the renderer ages items out).
    for (final g in groups) {
      final i = d.stories.indexWhere((x) => x.userId == g.userId);
      if (i < 0) {
        d.stories.add(g);
        _prefetchStoryMedia(g);
        continue;
      }
      final cur = d.stories[i];
      final byId = {for (final it in cur.items) it.id: it};
      for (final it in g.items) {
        final local = byId[it.id];
        if (local == null) {
          byId[it.id] = it;
        } else {
          // network copy brings seen receipts / votes / freshest counters
          byId[it.id] = it.copyWith(
            views: it.views > local.views ? it.views : local.views,
            viewers: it.viewers.length >= local.viewers.length
                ? it.viewers
                : local.viewers,
            seen: it.seen || local.seen,
            stickers: _mergeStickerVotes(local.stickers, it.stickers),
          );
        }
      }
      d.stories[i] = StoryGroup(
        userId: cur.userId,
        items: byId.values.toList(),
        allSeen: cur.allSeen,
        closeFriendsOnly: cur.closeFriendsOnly || g.closeFriendsOnly,
      );
      _prefetchStoryMedia(g);
    }
  }

  /// v4.7.0 — pull missing chunks for vault:// story media/audio so a
  /// story opens PLAYABLE the first time (not "file not found").
  void _prefetchStoryMedia(StoryGroup g) {
    for (final it in g.items) {
      for (final s in [it.media, it.audioPath]) {
        if (s == null || !s.startsWith('vault://')) continue;
        final man = RzNodeDB.I
            .peek('${RzDbPaths.nVaultManifests}/${s.substring(8)}');
        if (man is Map) RzMesh.I.requestManifestChunks(man);
      }
    }
  }

  /// v4.4.0: merge network poll/slider votes into the local sticker copy
  /// (votes arrive on the owner's device through the story-vote envelope).
  List<StorySticker> _mergeStickerVotes(
      List<StorySticker> local, List<StorySticker> net) {
    if (local.isEmpty || net.isEmpty) return local;
    return [
      for (var i = 0; i < local.length; i++)
        (i < net.length && net[i].votes.length > local[i].votes.length)
            ? local[i].copyWith(votes: net[i].votes)
            : local[i]
    ];
  }

  List<StorySticker> _stickersFromDb(List? raw) {
    if (raw == null) return const [];
    final out = <StorySticker>[];
    for (final e in raw) {
      if (e is! Map) continue;
      final j = Map<String, dynamic>.from(e);
      out.add(StorySticker(
        type: StoryStickerType.values.firstWhere(
            (t) => t.name == (j['type'] as String?),
            orElse: () => StoryStickerType.poll),
        question: j['question'] as String? ?? '',
        options: (j['options'] as List?)?.cast<String>() ?? const [],
        votes: ((j['votes'] as Map?)?.cast<String, dynamic>() ?? {})
            .map((k, v) => MapEntry(k, (v as num).toInt())),
        sliderValue: (j['sliderValue'] as num?)?.toInt() ?? 50,
        emoji: j['emoji'] as String? ?? '🔥',
        countdownEnds:
            j['countdownEnds'] != null ? DateTime.tryParse(j['countdownEnds'] as String) : null,
        link: j['link'] as String? ?? '',
        location: j['location'] as String? ?? '',
        mention: j['mention'] as String? ?? '',
      ));
    }
    return out;
  }

  Future<void> _mergeChatIndex() async {
    final v = await _safeGet('${RzDbPaths.nUserChats}/$_uid');
    if (v is! Map) return;
    final d = DemoData.I;
    for (final chatId in v.keys) {
      await _pullChat('$chatId');
    }
    // v4.4.0 FIX: deleted chats resurrected because only 'ch_'-prefixed
    // ids were pruned while real ids are dm_/grp_ — a "deleted" chat came
    // back on the next DB snapshot. Any network chat missing from my
    // index is gone for good.
    d.conversations.removeWhere((c) =>
        (c.id.startsWith('dm_') ||
            c.id.startsWith('grp_') ||
            c.id.startsWith('ch_')) &&
        !v.keys.contains(c.id));
  }

  Future<void> _pullChat(String chatId) async {
    final meta = await _safeGet('${RzDbPaths.nChats}/$chatId/meta') as Map?;
    if (meta == null) return;
    final msgs = await _safeGet('${RzDbPaths.nChats}/$chatId/msgs') as Map?;
    final reads = await _safeGet('${RzDbPaths.nChats}/$chatId/reads') as Map?;
    final members = <String>[
      ...((meta['members'] as Map?)?.keys.map((e) => '$e') ?? const [])
    ];
    if (!members.contains(_uid)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    // v4.4.0 REAL RECEIPTS: my read timestamp decides which incoming
    // messages render 'read' — the old code hardcoded EVERY message as
    // 'read', which broke unread counts AND made sender ticks meaningless.
    final myReadTs = (reads?[_uid] as num?)?.toInt() ?? 0;
    final list = <Message>[];
    final sorted = msgs == null
        ? <MapEntry<String, dynamic>>[]
        : (msgs as Map).entries.toList()
          ..sort((a, b) => ((a.value['ts'] as num?) ?? 0)
              .compareTo((b.value['ts'] as num?) ?? 0));
    for (final e in sorted) {
      final j = Map<String, dynamic>.from(e.value as Map);
      final ts = (j['ts'] as num?)?.toInt() ?? now;
      final from = '${j['from']}';
      MessageStatus status;
      if (from == _uid) {
        // MY message: read when any other member has a newer read stamp.
        var someoneRead = false;
        reads?.forEach((uid, rts) {
          final rt = rts is num ? rts.toInt() : 0;
          if ('$uid' != _uid && rt >= ts) {
            someoneRead = true;
          }
        });
        status = someoneRead
            ? MessageStatus.read
            : MessageStatus.delivered;
      } else {
        status = myReadTs >= ts ? MessageStatus.read : MessageStatus.delivered;
      }
      list.add(Message(
        id: '${e.key}',
        senderId: from,
        type: _msgType('${j['kind'] ?? 'text'}'),
        text: j['text'] as String? ?? '',
        media: j['media'] as String?,
        voiceSecs: (j['voiceSecs'] as num?)?.toInt() ?? 0,
        minutesAgo: ((now - ts) / 60000).round(),
        status: status,
        reactions: (j['reactions'] as List?)?.cast<String>() ?? const [],
        replyToId: j['replyToId'] as String?,
        editedText: j['editedText'] as String?,
        pinned: (j['pinned'] as bool?) ?? false,
      ));
      // v4.4.0: fetch media chunks on arrival for EVERY kind — the old
      // code only prefetched shares, so images/videos/voice showed a
      // broken tile until the slow gossip cycle (or forever).
      final media = j['media'] as String?;
      if (media != null && media.startsWith('vault://')) {
        final man = RzNodeDB.I
            .peek('${RzDbPaths.nVaultManifests}/${media.substring(8)}');
        if (man is Map) unawaited(RzMesh.I.fetchMissingChunks(man));
      }
    }
    final d = DemoData.I;
    // v4.4.0 MESSAGE REQUESTS: a brand-new DM from someone I don't follow
    // lands in Requests (the old code always forced isRequest:false, so
    // the requests inbox could never receive anything).
    final peer = members.where((m) => m != _uid).toList();
    final isBrandNewDm =
        chatId.startsWith('dm_') && sorted.isEmpty;
    final peerFollowsMe = peer.isNotEmpty &&
        (RzNodeDB.I.peek('${RzDbPaths.nFollows}/$_uid/followers/${peer.first}')
            != null);
    final iFollowPeer = peer.isNotEmpty &&
        (RzNodeDB.I
                .peek('${RzDbPaths.nFollows}/$_uid/following/${peer.first}') !=
            null);
    final requestFlag = isBrandNewDm && !peerFollowsMe && !iFollowPeer;
    final existing = d.conversations
        .where((c) => c.id == chatId)
        .firstOrNull;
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
      isRequest: requestFlag || (existing?.isRequest ?? false),
      pinned: (meta['pinnedBy'] as Map?)?.containsKey(_uid) ?? false,
      muted: (meta['mutedBy'] as Map?)?.containsKey(_uid) ?? false,
      archived: (meta['archivedBy'] as Map?)?.containsKey(_uid) ?? false,
    );
    // v4.3.0 — keep the newest 150 messages in memory per conversation.
    if (conv.messages.length > 150) {
      conv.messages.removeRange(0, conv.messages.length - 150);
    }
    final i = d.conversations.indexWhere((c) => c.id == chatId);
    if (i >= 0) {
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
    final v = await _safeGet('${RzDbPaths.nNotifications}/$_uid');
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
        minutesAgo:
            ((now - ((j['ts'] as num?)?.toInt() ?? now)) / 60000).round(),
        read: (j['read'] as bool?) ?? false,
      ));
    });
    list.sort((a, b) => a.minutesAgo.compareTo(b.minutesAgo));
    final locals =
        d.notifications.where((n) => n.id.startsWith('n_')).toList();
    d.notifications
      ..clear()
      ..addAll([...locals, ...list]);
  }

  Future<void> _mergeLives() async {
    final v = await _safeGet(RzDbPaths.nLives);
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
        // v4.6.2: the live node's 'viewers' is the REAL roster MAP
        // (pushLiveStart/ live-ctl append into it) — the old parse
        // expected a number, so every remote live showed "0 viewers".
        viewers: j['viewers'] is Map
            ? (j['viewers'] as Map).length
            : ((j['viewers'] as num?)?.toInt() ?? 0),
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
    final v = await _safeGet(RzDbPaths.nFollows);
    if (v is! Map) return;
    final d = DemoData.I;
    d.followGraph.clear();
    v.forEach((uid, g) {
      if (g is! Map) return;
      // v4.4.0 CRITICAL FIX: the real tree is
      // follows/{uid}/followers/{fan} = true. The old merge iterated the
      // TOP-LEVEL map and used the container keys ('following',
      // 'followers') as follower IDs — poisoning every follower list with
      // two phantom users after every merge.
      final followers = g['followers'];
      if (followers is Map) {
        d.followGraph['$uid'] = followers.keys.map((e) => '$e').toSet();
      } else {
        // Legacy flat shape: follows/{uid}/{fanId} = true.
        d.followGraph['$uid'] = g.keys.map((e) => '$e').toSet();
      }
    });
    // v4.4.0: my close-friends set travels with the graph, so the
    // Close Friends flag (and close-friends-only stories) survive
    // restarts and appear correctly on every device.
    final myCf = v[d.currentUserId];
    if (myCf is Map && myCf['closeFriends'] is Map) {
      final ids = (myCf['closeFriends'] as Map).keys.map((e) => '$e').toSet();
      d.users = d.users
          .map((u) => u.copyWith(isCloseFriend: ids.contains(u.id)))
          .toList();
    }
    final mine = d.followingIds(d.currentUserId);
    d.users = d.users
        .map((u) => u.copyWith(isFollowing: mine.contains(u.id)))
        .toList();
    final reqs = await _safeGet('${RzDbPaths.nFollowRequests}/$_uid');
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
    final v = await _safeGet('${RzDbPaths.nSaves}/$_uid');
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

  Future<void> _mergeMarket() async {
    final v = await _safeGet(RzDbPaths.nMarket);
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
    final v = await _safeGet(RzDbPaths.nEvents);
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
    final v = await _safeGet(RzDbPaths.nRooms);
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

  // ─────────────────────────────────────────────────────────── PUSH ──
  Future<void> pushProfile(RzUser u) {
    // Keep the mesh beacon identity in sync with profile edits.
    unawaited(RzMesh.I.updateIdentity(u.name, u.username));
    RzMesh.I.broadcastEnvelope({
      't': 'obj',
      'path': '${RzDbPaths.nUsers}/${u.id}',
      'data': {
        'uid': u.id,
        'username': u.username,
        'name': u.name,
        'bio': u.bio,
        'avatar': u.avatar,
        'email': '',
        'phone': u.phone,
        'links': u.links,
        'pronouns': u.pronouns,
        'category': u.category,
        'accountType': u.accountType.name,
        'isPrivate': u.isPrivate,
        'verified': u.verified,
        'nodeId': u.id,
        '_gossipTs': DateTime.now().millisecondsSinceEpoch,
      },
    });
    return RzNodeDB.I.patch({
      '${RzDbPaths.nUsers}/${u.id}': {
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
        'nodeId': u.id,
      },
      '${RzDbPaths.nUsernames}/${u.username.toLowerCase()}': u.id,
    });
  }

  Future<bool> claimUsername(String lc, String uid) async {
    final existing =
        await _safeGet('${RzDbPaths.nUsernames}/$lc');
    if (existing != null && '$existing' != uid) return false;
    return RzNodeDB.I.put('${RzDbPaths.nUsernames}/$lc', uid);
  }

  Future<void> pushPost(Post p, {bool isReel = false}) {
    final node = '${RzDbPaths.nPosts}/${p.id}';
    final data = {
      'id': p.id,
      'author': p.userId,
      'authorName': DemoData.I.userById(p.userId).name,
      'type': isReel ? 'reel' : 'post',
      'caption': p.caption,
      'hashtags': p.hashtags,
      'mentions': p.mentions,
      'location': p.location,
      'music': p.music,
      // v4.7.0 — the attached song now TRAVELS (vault:// or asset: only;
      // device-local raw paths never leave the phone — the repository
      // vaults the track before calling this).
      if (p.audioPath != null && p.audioPath!.isNotEmpty)
        'audioPath': p.audioPath,
      'media': p.media
          .map((m) => {'type': m.type, 'src': m.src, 'aspect': m.aspect})
          .toList(),
      'likeCount': p.likes,
      'commentCount': p.comments,
      'shareCount': p.shares,
      'saveCount': p.saves,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'commentsDisabled': p.commentsDisabled,
      'hideLikeCount': p.hideLikeCount,
      'allowRemix': p.allowRemix,
    };
    // v4.3.0 INSTANT MESH PUBLISH — the object rides every live link the
    // moment it is created (gossip stays as the catch-up path for peers
    // that were offline). No more 30s wait for new content to appear.
    RzMesh.I.broadcastEnvelope({'t': 'obj', 'path': node, 'data': data});
    return RzNodeDB.I.put(node, data);
  }

  Future<void> bumpPostsCount(String uid, int delta) async {
    final v = await _safeGet('${RzDbPaths.nUsers}/$uid/postsCount');
    final cur = (v is num) ? v.toInt() : 0;
    await RzNodeDB.I.put('${RzDbPaths.nUsers}/$uid/postsCount',
        cur + delta.clamp(-1000000, 1000000) < 0 ? 0 : cur + delta);
  }

  Future<void> deletePost(String postId) {
    // v4.7.0 TOMBSTONE — deletion is explicit and travels: a postsDeleted/
    // record (not a missing DB row!) is the ONLY thing that removes a post
    // from any device. The old obj-del alone let the merge resurrect or
    // over-delete content; now both directions are precise.
    unawaited(RzNodeDB.I.put('postsDeleted/$postId',
        DateTime.now().millisecondsSinceEpoch));
    RzMesh.I.broadcastEnvelope({
      't': 'obj',
      'path': 'postsDeleted/$postId',
      'data': DateTime.now().millisecondsSinceEpoch,
    });
    // v4.3.0 — the deletion itself is announced so peers drop it too
    // (with the NodeDB delete fix this actually removes now).
    RzMesh.I.broadcastEnvelope({'t': 'obj-del', 'path': '${RzDbPaths.nPosts}/$postId'});
    return RzNodeDB.I.remove('${RzDbPaths.nPosts}/$postId');
  }

  /// REAL like: flip flag + rewrite count + notify the author over the mesh
  /// + broadcast the fresh post object so every peer's count converges.
  Future<void> pushLike({
    required String postId,
    required String authorUid,
    required bool liked,
    required int newCount,
    required String myName,
  }) async {
    await RzNodeDB.I.patch({
      '${RzDbPaths.nPostLikes}/$postId/$_uid': liked ? true : null,
      '${RzDbPaths.nPosts}/$postId/likeCount': newCount,
    }..removeWhere((k, v) => v == null));
    _broadcastPostStats(postId);
    if (liked && authorUid != _uid) {
      await RzMesh.I.sendTo(authorUid, {
        't': 'notify',
        'kind': 'like',
        'targetId': postId,
        'fromName': myName,
      });
    }
  }

  /// v4.3.0 — push the CURRENT local post node to every live peer. The
  /// gossip stat signature catches up peers that were offline.
  void _broadcastPostStats(String postId) {
    final node = RzNodeDB.I.peek('${RzDbPaths.nPosts}/$postId');
    if (node is Map) {
      RzMesh.I.broadcastEnvelope(
          {'t': 'obj', 'path': '${RzDbPaths.nPosts}/$postId', 'data': node});
    }
  }

  /// v4.4.0 — public broadcast hook so repositories can push an updated
  /// post node (pin/hide-like-count/caption edits) to every peer.
  void broadcastPost(String postId) => _broadcastPostStats(postId);

  /// v4.4.0 — increment a reel/post engagement counter on the network
  /// node (views, shares) and broadcast so counts converge mesh-wide.
  Future<void> bumpReelStat(String reelId, String field, int by) async {
    if (reelId.isEmpty) return;
    await RzNodeDB.I.increment('${RzDbPaths.nPosts}/$reelId/$field', by);
    _broadcastPostStats(reelId);
  }

  /// v4.4.0 — reel saves ride the same nSaves tree as post saves (the
  /// old reel save was device-local only and died on every merge).
  Future<void> pushReelSave(String reelId, bool saved) =>
      RzNodeDB.I.patch({
        '${RzDbPaths.nSaves}/$_uid/$reelId': saved ? 'Reels' : null,
      });

  /// v4.4.0 — a post's comment thread is deleted WITH the post (the old
  /// code left orphaned threads that gossip kept re-serving).
  Future<void> deleteCommentsTree(String postId) async {
    await RzNodeDB.I.remove('${RzDbPaths.nComments}/$postId');
    RzMesh.I.broadcastEnvelope({
      't': 'obj-del',
      'path': '${RzDbPaths.nComments}/$postId',
    });
  }

  /// v4.4.0 — comment DELETION finally leaves the device: the old delete
  /// was local-only, so gossip re-delivered the deleted comment forever.
  Future<void> pushCommentDelete({
    required String postId,
    required String commentId,
    required int newCount,
  }) async {
    await RzNodeDB.I.remove('${RzDbPaths.nComments}/$postId/$commentId');
    await RzNodeDB.I
        .put('${RzDbPaths.nPosts}/$postId/commentCount', newCount);
    RzMesh.I.broadcastEnvelope({
      't': 'obj-del',
      'path': '${RzDbPaths.nComments}/$postId/$commentId',
    });
    _broadcastPostStats(postId);
  }

  /// v4.4.0 — comment likes with a real PER-USER map (the old code wrote
  /// a raw total: last-writer-wins trampled other people's likes).
  Future<void> pushCommentLike({
    required String postId,
    required String commentId,
    required bool liked,
  }) async {
    await RzNodeDB.I.put(
        '${RzDbPaths.nComments}/$postId/$commentId/likedBy/$_uid',
        liked ? true : null);
    final node = RzNodeDB.I
        .peek('${RzDbPaths.nComments}/$postId/$commentId') as Map?;
    if (node != null) {
      RzMesh.I.broadcastEnvelope({
        't': 'obj',
        'path': '${RzDbPaths.nComments}/$postId/$commentId',
        'data': node,
      });
    }
  }

  /// v4.4.0 — comment reactions/pin/approve persist on the node and
  /// broadcast, so moderation state survives restarts and reaches peers.
  Future<void> pushCommentPatch({
    required String postId,
    required Comment c,
  }) async {
    final node = RzNodeDB.I
        .peek('${RzDbPaths.nComments}/$postId/${c.id}') as Map?;
    if (node == null) return;
    await RzNodeDB.I.patch({
      '${RzDbPaths.nComments}/$postId/${c.id}/reactions': c.reactions,
      '${RzDbPaths.nComments}/$postId/${c.id}/pinned': c.pinned,
      '${RzDbPaths.nComments}/$postId/${c.id}/pending': c.pending,
    });
    RzMesh.I.broadcastEnvelope({
      't': 'obj',
      'path': '${RzDbPaths.nComments}/$postId/${c.id}',
      'data': RzNodeDB.I.peek('${RzDbPaths.nComments}/$postId/${c.id}'),
    });
  }

  Future<void> pushComment({
    required String postId,
    required String authorUid,
    required Comment c,
    required int newCount,
    required String myName,
  }) async {
    final j = {
      'uid': c.userId,
      'text': c.text,
      'image': c.image,
      'parentId': c.parentId,
      'ts': DateTime.now().millisecondsSinceEpoch,
      'likes': c.likes,
    };
    await RzNodeDB.I.patch({
      '${RzDbPaths.nComments}/$postId/${c.id}': j,
      '${RzDbPaths.nPosts}/$postId/commentCount': newCount,
    });
    // v4.3.0 — the comment itself AND the new count travel the mesh, so
    // the discussion is complete and the counter moves on every device.
    RzMesh.I.broadcastEnvelope({
      't': 'obj',
      'path': '${RzDbPaths.nComments}/$postId/${c.id}',
      'data': j,
    });
    _broadcastPostStats(postId);
    if (authorUid != _uid) {
      await RzMesh.I.sendTo(authorUid, {
        't': 'notify',
        'kind': 'comment',
        'targetId': postId,
        'preview': c.text.length > 60 ? c.text.substring(0, 60) : c.text,
        'fromName': myName,
      });
    }
  }

  /// REAL comments (device-local + mesh-merged).
  Future<List<Comment>> pullComments(String postId) async {
    final v = await _safeGet('${RzDbPaths.nComments}/$postId') as Map?;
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
        minutesAgo:
            ((now - ((j['ts'] as num?)?.toInt() ?? now)) / 60000).round(),
        parentId: j['parentId'] as String?,
        image: j['image'] as String?,
      ));
    });
    list.sort((a, b) => a.minutesAgo.compareTo(b.minutesAgo));
    return list;
  }

  /// REAL follow / unfollow — local graph + notify the target over the mesh.
  Future<void> pushFollow({
    required String target,
    required bool follow,
    required String myName,
  }) async {
    // v4.4.0 FIX: the old `..removeWhere((k, v) => v == null)` DELETED the
    // null entries from the patch map — so UNFOLLOW never removed the DB
    // edges and the graph resurrected the followed user on every merge.
    await RzNodeDB.I.patch({
      '${RzDbPaths.nFollows}/$target/followers/$_uid': follow ? true : null,
      '${RzDbPaths.nFollows}/$_uid/following/$target': follow ? true : null,
    });
    final targetCounts = await _readCounts(target);
    final myCounts = await _readCounts(_uid!);
    await RzNodeDB.I.patch({
      '${RzDbPaths.nUsers}/$target/followers':
          (targetCounts.$1 + (follow ? 1 : -1)).clamp(0, 1 << 30),
      '${RzDbPaths.nUsers}/$_uid/following':
          (myCounts.$2 + (follow ? 1 : -1)).clamp(0, 1 << 30),
    });
    if (follow) {
      await RzMesh.I.sendTo(target, {
        't': 'notify',
        'kind': 'follow',
        'fromName': myName,
      });
    }
  }

  Future<(int, int)> _readCounts(String uid) async {
    final v = await _safeGet('${RzDbPaths.nUsers}/$uid') as Map?;
    return (
      (v?['followers'] as num?)?.toInt() ?? 0,
      (v?['following'] as num?)?.toInt() ?? 0
    );
  }

  /// v4.4.0: private-account follow request now TRAVELS — the old code
  /// only wrote a local DB node, so the target's device never saw the
  /// request (it lived and died on the requester's phone).
  Future<void> pushFollowRequest(String target) async {
    await RzNodeDB.I.patch({
      '${RzDbPaths.nFollowRequests}/$target/$_uid': {
        'from': _uid,
        'ts': DateTime.now().millisecondsSinceEpoch,
      }
    });
    await RzMesh.I.sendTo(target, {
      't': 'follow-req',
      'fromName': DemoData.I.me.username,
      'fullName': DemoData.I.me.name,
    });
  }

  /// v4.4.0 — poll/slider votes on a story route to the OWNER (the old
  /// votes died on the voter's device; the owner's poll never moved).
  Future<void> sendStoryVote({
    required String ownerId,
    required String storyId,
    required int stickerIdx,
    int? choice,
    int? slider,
  }) =>
      RzMesh.I.sendTo(ownerId, {
        't': 'story-vote',
        'ownerId': ownerId,
        'storyId': storyId,
        'stickerIdx': stickerIdx,
        if (choice != null) 'choice': choice,
        if (slider != null) 'slider': slider,
        'viewer': _uid,
      });

  /// v4.4.0: the owner ACCEPTED my request — my device learns instantly.
  Future<void> sendFollowAccept(String requesterId) =>
      RzMesh.I.sendTo(requesterId, {'t': 'follow-accept'});

  /// v4.4.0: request declined/cancelled — clear it on the other side.
  Future<void> sendFollowRequestDel(String otherId) =>
      RzMesh.I.sendTo(otherId, {'t': 'follow-req-del'});

  /// FULL-FIDELITY story node: kind (text/photo/video), text, color,
  /// music, stickers, framing (scale/dx/dy) — everything the composer
  /// captured, so a merged-back story is exactly the story that was shared.
  Future<void> pushStory({
    required String ownerId,
    required String storyId,
    StoryItem? item,
    required String? media,
    String? text,
    String? color,
    String? music,
    bool closeFriendsOnly = false,
  }) {
    final full = item;
    final kindText = full != null
        ? full.type == StoryType.text
        : (text != null && text.isNotEmpty);
    final node = {
      'kind': full != null
          ? (full.type == StoryType.video
              ? 'video'
              : kindText
                  ? 'text'
                  : 'photo')
          : (kindText ? 'text' : 'photo'),
      'media': media,
      'text': full?.text ?? text,
      'color': full?.color.name ?? color,
      'music': full?.music ?? music,
      'audioPath': full?.audioPath,
      'mediaScale': full?.mediaScale,
      'mediaDx': full?.mediaDx,
      'mediaDy': full?.mediaDy,
      'stickers': full == null
          ? null
          : [
              for (final s in full.stickers)
                {
                  'type': s.type.name,
                  'question': s.question,
                  'options': s.options,
                  'votes': s.votes,
                  'sliderValue': s.sliderValue,
                  'emoji': s.emoji,
                  'countdownEnds': s.countdownEnds?.toIso8601String(),
                  'link': s.link,
                  'location': s.location,
                  'mention': s.mention,
                }
            ],
      'ts': DateTime.now().millisecondsSinceEpoch,
      'views': 0,
      // v4.4.0: the privacy flag finally travels — a Close-Friends story
      // was visible to EVERYONE on other devices because the merge read
      // this field from a map where it was never stored.
      if (closeFriendsOnly) 'closeFriendsOnly': true,
      if (full?.archived == true) 'archived': true,
    };
    // v4.3.0 — stories FINALLY travel the mesh (the reported
    // "story upload hoy dekha jay na" across devices ends here).
    RzMesh.I.broadcastEnvelope({
      't': 'obj',
      'path': '${RzDbPaths.nStories}/$ownerId/$storyId',
      'data': node,
    });
    return RzNodeDB.I.put('${RzDbPaths.nStories}/$ownerId/$storyId', node);
  }

  /// v4.3.0 — remote removal of MY story: local DB delete + obj-del
  /// broadcast so peers drop it from their trays immediately.
  Future<void> deleteStoryRemote(String ownerId, String storyId) {
    RzMesh.I.broadcastEnvelope({
      't': 'obj-del',
      'path': '${RzDbPaths.nStories}/$ownerId/$storyId',
    });
    return RzNodeDB.I.remove('${RzDbPaths.nStories}/$ownerId/$storyId');
  }

  Future<void> pushStorySeen(String ownerId, String storyId) {
    // v4.3.0 — the OWNER learns about the view through a routed envelope
    // (the old code only wrote to the VIEWER's local database, so view
    // counts never moved on the owner's device).
    if (ownerId != _uid) {
      RzMesh.I.sendTo(ownerId, {
        't': 'story-seen',
        'ownerId': ownerId,
        'storyId': storyId,
        'viewer': _uid,
      });
    }
    return RzNodeDB.I.patch({
      '${RzDbPaths.nStories}/$ownerId/$storyId/seenBy/$_uid': true,
    });
  }

  // ── CHATS ─────────────────────────────────────────────────────────────
  String newChatId() =>
      'ch_${DateTime.now().millisecondsSinceEpoch.toString()}${(_uid ?? 'me').substring(0, 4)}';

  /// Deterministic dm id — BOTH devices compute the same id offline.
  /// v4.4.0 — username → email via the mesh username table + user node
  /// (second chance for accounts that logged in on this device).
  Future<String?> emailForUsername(String uname) async {
    final lc = uname.toLowerCase();
    final uid = await RzNodeDB.I.get('${RzDbPaths.nUsernames}/$lc');
    if (uid is! String || uid.isEmpty) return null;
    final u = await RzNodeDB.I.get('${RzDbPaths.nUsers}/$uid');
    if (u is Map) {
      final em = '${u['email'] ?? ''}';
      if (em.isNotEmpty) return em;
    }
    return null;
  }

  String dmIdFor(String peerUid) {
    final ids = [_uid ?? '', peerUid]..sort();
    return 'dm_${ids.first}_${ids[1]}';
  }

  /// Create/refresh the deterministic dm node.
  Future<void> ensureDirectChatCreate(String peerUid) async {
    final chatId = dmIdFor(peerUid);
    final meta =
        await _safeGet('${RzDbPaths.nChats}/$chatId/meta') as Map?;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (meta != null) {
      await RzNodeDB.I
          .put('${RzDbPaths.nUserChats}/$_uid/$chatId', {'lastTs': now});
      return;
    }
    await RzNodeDB.I.patch({
      '${RzDbPaths.nChats}/$chatId/meta': {
        'type': 'dm',
        'members': {_uid: true, peerUid: true},
        'owner': _uid,
        'createdAt': now,
      },
      '${RzDbPaths.nUserChats}/$_uid/$chatId': {'lastTs': now},
      '${RzDbPaths.nUserChats}/$peerUid/$chatId': {'lastTs': now},
    });
  }

  /// Push a chat message into the device DB AND route it over the mesh to
  /// every member's FLAREX address.
  Future<void> pushChatMessage({
    required String chatId,
    required List<String> members,
    required Message m,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await RzNodeDB.I.patch({
      '${RzDbPaths.nChats}/$chatId/msgs/${m.id}': {
        'from': m.senderId,
        'kind': _kindOf(m.type),
        'text': m.text,
        'media': m.media,
        'voiceSecs': m.voiceSecs,
        'replyToId': m.replyToId,
        // v4.4.0: the disappearing window travels with the message —
        // receivers used to keep "expired" messages forever.
        'disappear': m.disappear.name,
        'ts': now,
      },
      '${RzDbPaths.nChats}/$chatId/meta/lastMsg': m.text.isNotEmpty
          ? (m.text.length > 80 ? m.text.substring(0, 80) : m.text)
          : _mediaPreview(m),
      '${RzDbPaths.nChats}/$chatId/meta/lastTs': now,
      for (final member in members)
        '${RzDbPaths.nUserChats}/$member/$chatId': {'lastTs': now},
    });
    // Mesh delivery to every other member.
    for (final member in members) {
      if (member == _uid || member.isEmpty) continue;
      unawaited(RzMesh.I.sendTo(member, {
        't': 'msg',
        'chatId': chatId,
        'mid': m.id,
        'kind': _kindOf(m.type),
        'text': m.text,
        'media': m.media,
        'voiceSecs': m.voiceSecs,
        'replyToId': m.replyToId,
        'disappear': m.disappear.name,
        'ts': now,
        'members': members,
        'fromName': DemoData.I.userById(_uid ?? '').name,
      }).then((sent) {
        if (!sent) RzRouter.I.bumpOutbox(member, 1);
      }));
    }
  }

  // ── v4.4.0 chat control/typing/meta senders ──────────────────────────
  /// Routed chat control action (unsend/edit/react/read/pin/membership).
  Future<void> sendChatControl({
    required String chatId,
    required String act,
    String? mid,
    String? text,
    String? emoji,
    String? target,
  }) async {
    final meta = RzNodeDB.I.peek('${RzDbPaths.nChats}/$chatId/meta') as Map?;
    final members =
        (meta?['members'] as Map?)?.keys.map((e) => '$e').toSet() ?? <String>{};
    for (final member in members) {
      if (member == _uid || member.isEmpty) continue;
      unawaited(RzMesh.I.sendTo(member, {
        't': 'chat-ctl',
        'chatId': chatId,
        'act': act,
        if (mid != null) 'mid': mid,
        if (text != null) 'text': text,
        if (emoji != null) 'emoji': emoji,
        if (target != null) 'target': target,
      }));
    }
  }

  /// Routed typing indicator to a chat's members (throttled upstream).
  Future<void> sendTyping(
      {required String chatId,
      required bool typing,
      List<String> members = const []}) async {
    for (final member in members) {
      if (member == _uid || member.isEmpty) continue;
      unawaited(RzMesh.I.sendTo(
          member, {'t': 'typing', 'chatId': chatId, 'on': typing}));
    }
  }

  /// Group identity broadcast to every member.
  Future<void> broadcastChatMeta({
    required String chatId,
    required List<String> members,
    required Map<String, dynamic> meta,
  }) async {
    for (final member in members) {
      if (member == _uid || member.isEmpty) continue;
      unawaited(RzMesh.I.sendTo(member, {
        't': 'chat-meta',
        'chatId': chatId,
        'members': members,
        'meta': meta,
      }));
    }
  }

  String _mediaPreview(Message m) => switch (m.type) {
        MessageType.image => '📷 Photo',
        MessageType.video => '🎬 Video',
        MessageType.voice => '🎙️ Voice message',
        MessageType.share => '↩️ Shared post',
        MessageType.call => '📞 Call',
        _ => 'Message',
      };

  // ── v4.4.0 typing + delivery-receipt plumbing ────────────────────────
  /// Fires on any typing state change (chat screens listen).
  Stream<String> get typingChanged => RzTypingRegistry.I.typingChanged;

  /// User ids currently typing in [chatId].
  List<String> typingNamesFor(String chatId) =>
      RzTypingRegistry.I.typingIn(chatId);

  /// The receiving device confirmed a chat message — flip the sender's
  /// tick to 'delivered' locally (in-memory + DB so it survives restarts).
  void _onChatAck(String chatId, String mid) {
    final d = DemoData.I;
    final i = d.conversations.indexWhere((c) => c.id == chatId);
    if (i < 0) return;
    final c = d.conversations[i];
    final idx = c.messages.indexWhere((m) => m.id == mid);
    if (idx < 0 || c.messages[idx].status == MessageStatus.read) return;
    final msgs = [...c.messages];
    msgs[idx] = msgs[idx].copyWith(status: MessageStatus.delivered);
    d.conversations[i] = c.copyWith(messages: msgs);
    unawaited(RzNodeDB.I
        .put('${RzDbPaths.nChats}/$chatId/msgs/$mid/ack', true));
  }

  Future<void> pushChatMeta(String chatId, Map<String, dynamic> meta) =>
      RzNodeDB.I.patch(
          meta.map((k, v) => MapEntry('${RzDbPaths.nChats}/$chatId/meta/$k', v)));

  Future<void> pushChatReactions(
          String chatId, String msgId, List<String> all) =>
      RzNodeDB.I.put(
          '${RzDbPaths.nChats}/$chatId/msgs/$msgId/reactions', all);

  Future<void> markChatRead(String chatId) => RzNodeDB.I.patch({
        '${RzDbPaths.nUserChats}/$_uid/$chatId/readTs':
            DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> leaveChat(String chatId, List<String> members) {
    final idx = <String, dynamic>{
      '${RzDbPaths.nChats}/$chatId/meta/members/$_uid': null,
      '${RzDbPaths.nUserChats}/$_uid/$chatId': null,
    };
    return RzNodeDB.I.patch(idx);
  }

  // ── LIVES ─────────────────────────────────────────────────────────────
  Future<void> pushLiveStart({
    required String title,
    required String category,
    String? cover,
    bool allowComments = true,
    bool allowGuests = true,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final node = {
      'id': 'live_$_uid',
      'hostId': _uid,
      'title': title,
      'category': category,
      'startedAt': now,
      // v4.4.0: the roster is a REAL map — the host is its first entry;
      // remote joins append via live-ctl envelopes.
      'viewers': {
        _uid: {
          'name': DemoData.I.me.name,
          'handle': DemoData.I.me.username,
          'ts': now,
        }
      },
      // v4.4.0: the real cover (vault ref) travels — remote live cards
      // rendered broken Image.asset('') tiles before.
      'thumbnail': cover,
      'totalHearts': 0,
      'giftEarnings': 0,
      'allowComments': allowComments,
      'allowGuests': allowGuests,
    };
    await RzNodeDB.I.put('${RzDbPaths.nLives}/$_uid', node);
    RzMesh.I.broadcastEnvelope({
      't': 'obj',
      'path': '${RzDbPaths.nLives}/$_uid',
      'data': node,
    });
  }

  Future<void> pushLiveEnd() async {
    await RzNodeDB.I.remove('${RzDbPaths.nLives}/$_uid');
    await RzNodeDB.I.remove('${RzDbPaths.nLiveFrames}/live_$_uid');
  }

  Future<void> pushLiveViewers(String hostUid, int viewers) =>
      RzNodeDB.I.put('${RzDbPaths.nLives}/$hostUid/viewers', viewers);

  Future<void> pushLiveComment(String liveId, String text, String myName) {
    final env = {
      't': 'live-comment',
      'liveId': liveId,
      'uid': _uid,
      'name': myName,
      'text': text,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
    RzMesh.I.broadcastEnvelope(env);
    return RzNodeDB.I.put(
        '${RzDbPaths.nLiveComments}/$liveId/lc_${DateTime.now().millisecondsSinceEpoch}',
        {'uid': _uid, 'name': myName, 'text': text, 'ts': env['ts']});
  }

  // ── SOCIAL ECOSYSTEM (market / events / rooms) ───────────────────────

  Future<void> pushMarketItem(Map<String, dynamic> j) {
    // v4.3.0 — listings ride the mesh instantly.
    RzMesh.I.broadcastEnvelope(
        {'t': 'obj', 'path': '${RzDbPaths.nMarket}/${j['id']}', 'data': j});
    return RzNodeDB.I.put('${RzDbPaths.nMarket}/${j['id']}', j);
  }

  /// v4.4.0 — listing deletion is REAL: node removed + obj-del so peers
  /// drop it instead of resurrecting it on the next gossip pull.
  Future<void> deleteMarketItem(String id) {
    RzMesh.I.broadcastEnvelope(
        {'t': 'obj-del', 'path': '${RzDbPaths.nMarket}/$id'});
    return RzNodeDB.I.remove('${RzDbPaths.nMarket}/$id');
  }

  Future<void> pushEvent(Map<String, dynamic> j) {
    RzMesh.I.broadcastEnvelope(
        {'t': 'obj', 'path': '${RzDbPaths.nEvents}/${j['id']}', 'data': j});
    return RzNodeDB.I.put('${RzDbPaths.nEvents}/${j['id']}', j);
  }

  Future<void> pushRoom(Map<String, dynamic> j) {
    RzMesh.I.broadcastEnvelope(
        {'t': 'obj', 'path': '${RzDbPaths.nRooms}/${j['id']}', 'data': j});
    return RzNodeDB.I.put('${RzDbPaths.nRooms}/${j['id']}', j);
  }

  Future<void> pushRoomEnd(String roomId) {
    RzMesh.I
        .broadcastEnvelope({'t': 'obj-del', 'path': '${RzDbPaths.nRooms}/$roomId'});
    return RzNodeDB.I.remove('${RzDbPaths.nRooms}/$roomId');
  }

  Future<void> pushRoomJoin(String roomId) => RzNodeDB.I.patch({
        '${RzDbPaths.nRooms}/$roomId/listeners': {'.sv': {'increment': 1}},
      });

  Future<void> pushRoomLeave(String roomId) => RzNodeDB.I.patch({
        '${RzDbPaths.nRooms}/$roomId/listeners': {'.sv': {'increment': -1}},
      });

  Future<void> pushRoomComment(String roomId, String text, String name) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    RzMesh.I.broadcastEnvelope({
      't': 'room-comment',
      'roomId': roomId,
      'uid': _uid,
      'name': name,
      'text': text,
      'ts': ts,
    });
    return RzNodeDB.I.put(
        '${RzDbPaths.nRoomThreads}/$roomId/c_$ts',
        {'uid': _uid, 'name': name, 'text': text, 'ts': ts});
  }

  /// Walkie-talkie voice segment — broadcast to the room over the mesh.
  /// v4.4.0 — room stage control: raise/lower hand, promote/demote,
  /// join/leave presence (routed to the host; the host node is
  /// authoritative and gossips out).
  Future<void> sendRoomControl({
    required String roomId,
    required String act,
    String? target,
  }) async {
    final room = RzNodeDB.I.peek('${RzDbPaths.nRooms}/$roomId') as Map?;
    final hostId = '${room?['hostId'] ?? ''}';
    final env = {
      't': 'room-ctl',
      'roomId': roomId,
      'act': act,
      if (target != null) 'target': target,
    };
    if (hostId == _uid || hostId.isEmpty) {
      // I AM the host — apply locally through the same handler.
      await _onRoomControl(env, _uid ?? '');
    } else {
      unawaited(RzMesh.I.sendTo(hostId, env));
    }
  }

  Future<void> pushRoomAudio(String roomId, String seq, String b64,
      {String uid = ''}) {
    RzMesh.I.broadcastEnvelope({
      't': 'room-audio',
      'roomId': roomId,
      'seq': seq,
      'uid': uid.isEmpty ? _uid : uid,
      'b64': b64,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
    return RzNodeDB.I.put('${RzDbPaths.nRoomAudio}/$roomId/$seq', {
      'uid': uid.isEmpty ? _uid : uid,
      'b64': b64,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Live video frame — broadcast to the mesh; viewers receive instantly.
  Future<void> pushLiveFrame(String liveId, String b64, {String sub = 'f'}) {
    RzMesh.I.broadcastEnvelope({
      't': 'frame',
      'liveId': liveId,
      'sub': sub,
      'b64': b64,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
    return RzNodeDB.I.put('${RzDbPaths.nLiveFrames}/$liveId/$sub',
        {'b64': b64, 'ts': DateTime.now().millisecondsSinceEpoch});
  }

  // ── SAVES / REPORTS ───────────────────────────────────────────────────
  // v4.4.0 FIX: the old `..removeWhere((k, v) => v == null)` stripped the
  // null entries — UNSAVING never deleted the DB node and saves
  // resurrected on every merge (same class of bug as unfollow).
  Future<void> pushSave(String postId, String? collection) =>
      RzNodeDB.I.patch({
        '${RzDbPaths.nSaves}/$_uid/$postId': collection,
      });

  Future<void> pushReport(String target, String reason, String detail) async {
    await RzNodeDB.I.put(
        '${RzDbPaths.nReports}/r_${DateTime.now().millisecondsSinceEpoch}',
        {
          'by': _uid,
          'target': target,
          'reason': reason,
          'detail': detail,
          'ts': DateTime.now().millisecondsSinceEpoch
        });
    // v4.4.0 SMART REPORT — the Guardian verifies: 2 DISTINCT reporters (or
    // one severe report) → instant chain-wide ban. Feed my own report in,
    // then tell every peer so distinct reporters converge chain-wide.
    unawaited(RzGuard.I.report(
        targetId: target, reason: reason, reporterId: _uid ?? ''));
    final env = <String, dynamic>{
      't': 'guard-report',
      'target': target,
      'reason': reason,
      'by': _uid,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
    env['sig'] = envelopeSig(env);
    RzMesh.I.broadcastEnvelope(env);
  }

  // ───────────────────────────── MESH INBOUND DELIVERY ──
  Future<void> _deliver(Map<String, dynamic> env) async {
    final t = '${env['t'] ?? ''}';
    final from = '${env['from'] ?? ''}';
    try {
      switch (t) {
        case 'guard-report':
          // v4.4.0 — a peer's report joined the chain. The Guardian counts
          // DISTINCT reporters across devices; two agree → ban everywhere.
          if ('${env['target'] ?? ''}'.isNotEmpty) {
            unawaited(RzGuard.I.report(
              targetId: '${env['target']}',
              reason: '${env['reason'] ?? ''}',
              reporterId: '${env['by'] ?? from}',
            ));
          }
          break;
        case 'msg':
          await _deliverChatMessage(env, from);
          break;
        case 'notify':
          await _deliverNotification(env, from);
          break;
        case 'frame':
          // v4.4.0: guests stream into their own sub-node (g_<uid>) so a
          // multi-host live renders every camera; hosts use 'f'.
          final sub = '${env['sub'] ?? 'f'}';
          await RzNodeDB.I.put(
              '${RzDbPaths.nLiveFrames}/${env['liveId']}/$sub',
              {'b64': env['b64'], 'ts': env['ts']});
          break;
        case 'room-audio':
          await RzNodeDB.I.put(
              '${RzDbPaths.nRoomAudio}/${env['roomId']}/${env['seq']}',
              {
                'uid': env['uid'],
                'b64': env['b64'],
                'ts': env['ts'],
              });
          break;
        case 'room-comment':
          await RzNodeDB.I.put(
              '${RzDbPaths.nRoomThreads}/${env['roomId']}/c_${env['ts']}',
              {
                'uid': env['uid'],
                'name': env['name'],
                'text': env['text'],
                'ts': env['ts'],
              });
          break;
        case 'story-seen':
          // v4.3.0 — the story OWNER records the remote viewer locally.
          if ('${env['ownerId'] ?? ''}' == _uid) {
            await RzNodeDB.I.patch({
              '${RzDbPaths.nStories}/$_uid/${env['storyId']}/seenBy/${env['viewer']}':
                  true,
            });
          }
          break;
        case 'sig':
          // v4.3.0 REAL CALLS — call signalling now lands in the call
          // service directly (the old path only wrote a DB record that
          // nothing ever read, so calls never rang on the peer).
          await RzCallService.I.onSignal(from, env);
          break;
        case 'call-audio':
          await RzCallService.I.onCallAudio(env);
          break;
        case 'call-frame':
          await RzCallService.I.onCallFrame(env);
          break;
        case 'live-comment':
          await RzNodeDB.I.put(
              '${RzDbPaths.nLiveComments}/${env['liveId']}/lc_${env['ts']}',
              {
                'uid': env['uid'],
                'name': env['name'],
                'text': env['text'],
                'ts': env['ts'],
              });
          break;
        // ── v4.4.0: real-time social + live + chat control envelopes ──
        case 'follow-req':
          // A private-account follow request reached its target.
          if (from != _uid) {
            await RzNodeDB.I.put(
                '${RzDbPaths.nFollowRequests}/$_uid/$from', {
              'from': from,
              'ts': DateTime.now().millisecondsSinceEpoch,
            });
            await _deliverNotification({
              'kind': 'followRequest',
              'fromName': env['fromName'],
              'from': from,
            }, from);
          }
          break;
        case 'follow-accept':
          // The owner accepted MY request: add the edge on my side too.
          if (from != _uid) {
            await RzNodeDB.I.patch({
              '${RzDbPaths.nFollows}/$from/followers/$_uid': true,
              '${RzDbPaths.nFollows}/$_uid/following/$from': true,
              '${RzDbPaths.nFollowRequests}/$from/$_uid': null,
            });
            final counts = await _readCounts(from);
            await RzNodeDB.I.patch({
              '${RzDbPaths.nUsers}/$from/followers': counts.$1 + 1,
              '${RzDbPaths.nUsers}/$_uid/following':
                  (await _readCounts(_uid!)).$2 + 1,
            });
            await _deliverNotification({
              'kind': 'followAccept',
              'fromName': env['fromName'] ?? '',
              'from': from,
            }, from);
          }
          break;
        case 'follow-req-del':
          await RzNodeDB.I.remove('${RzDbPaths.nFollowRequests}/$_uid/$from');
          break;
        case 'story-vote':
          // Poll/quiz/slider votes route to the story OWNER (v4.4.0 —
          // votes used to die on the voter's device).
          if ('${env['ownerId'] ?? ''}' == _uid) {
            final stickerIdx = (env['stickerIdx'] as num?)?.toInt() ?? -1;
            if (stickerIdx >= 0) {
              final sid = '${env['storyId'] ?? ''}';
              final existing = RzNodeDB.I
                      .peek('${RzDbPaths.nStories}/$_uid/$sid/stickers') as List?;
              if (existing != null && stickerIdx < existing.length) {
                final sticker = Map<String, dynamic>.from(
                    existing[stickerIdx] as Map? ?? {});
                final votes = Map<String, dynamic>.from(
                    (sticker['votes'] as Map?)?.cast<String, dynamic>() ?? {});
                if (env['choice'] != null) {
                  votes[env['viewer']] = env['choice'];
                } else if (env['slider'] != null) {
                  votes[env['viewer']] = env['slider'];
                }
                sticker['votes'] = votes;
                existing[stickerIdx] = sticker;
                await RzNodeDB.I.put(
                    '${RzDbPaths.nStories}/$_uid/$sid/stickers', existing);
              }
            }
          }
          break;
        case 'live-heart':
          // v4.4.0 — hearts land on the HOST's counter (the old `.sv`
          // increment wrote a corrupt literal map into the local DB).
          final liveId = '${env['liveId'] ?? ''}';
          if (liveId.isNotEmpty) {
            await RzNodeDB.I.increment(
                '${RzDbPaths.nLives}/$liveId/totalHearts', 1);
            await RzNodeDB.I.put('${RzDbPaths.nLives}/$liveId/updatedAt',
                DateTime.now().millisecondsSinceEpoch);
          }
          break;
        case 'live-gift':
          // v4.4.0 — the gift economy crosses devices: coins credit the
          // HOST's session node (the host device owns its wallet math).
          final gliveId = '${env['liveId'] ?? ''}';
          if (gliveId.isNotEmpty) {
            final coins = (env['coins'] as num?)?.toInt() ?? 0;
            await RzNodeDB.I.increment(
                '${RzDbPaths.nLives}/$gliveId/giftEarnings', coins);
            await RzNodeDB.I.increment(
                '${RzDbPaths.nLives}/$gliveId/totalHearts', 5);
            await RzNodeDB.I.put('${RzDbPaths.nLives}/$gliveId/updatedAt',
                DateTime.now().millisecondsSinceEpoch);
          }
          break;
        case 'live-ctl':
          await _onLiveControl(env, from);
          break;
        case 'room-ctl':
          await _onRoomControl(env, from);
          break;
        case 'typing':
          // Routed typing signal — surfaces through the typing stream.
          if (from != _uid) {
            final chatId = '${env['chatId'] ?? ''}';
            if (chatId.isNotEmpty) {
              RzTypingRegistry.I.note(chatId, from);
            }
          }
          break;
        case 'chat-meta':
          // v4.4.0 — GROUP identity finally travels: name/photo/owner/
          // admins/members ride a routed envelope so a group created on
          // device A renders as a real group on every member's device.
          await _onChatMeta(env, from);
          break;
        case 'chat-ctl':
          await _onChatControl(env, from);
          break;
        case 'collab':
          // v4.4.0 — REAL reel collab invites (acceptance flow included).
          if ('${env['act'] ?? ''}' == 'invite') {
            await _deliverNotification({
              'kind': 'collabInvite',
              'fromName': env['fromName'],
              'from': from,
              'targetId': env['postId'],
              'preview': env['preview'],
            }, from);
          }
          break;
        case 'live-audio':
          // v4.4.0 — LIVE has a real voice track now (1s AAC segments from
          // the host mic, same transport as calls/rooms).
          await RzNodeDB.I.put(
              '${RzDbPaths.nLiveAudio}/${env['liveId']}/${env['seq']}',
              {'b64': env['b64'], 'ts': env['ts']});
          break;
      }
    } catch (e) {
      dbgCloud('deliver $t: $e');
    }
  }

  Future<void> _deliverChatMessage(
      Map<String, dynamic> env, String from) async {
    final me = _uid;
    if (me == null) return;
    final chatId = '${env['chatId'] ?? ''}';
    final mid = '${env['mid'] ?? ''}';
    if (chatId.isEmpty || mid.isEmpty) return;
    var members = <String>[
      for (final m in (env['members'] as List? ?? [])) '$m'
    ];
    if (!members.contains(me)) members = [...members, me];
    if (!members.contains(from)) members = [...members, from];
    final now = DateTime.now().millisecondsSinceEpoch;
    final kind = '${env['kind'] ?? 'text'}';
    final lastPreview =
        '${(env['text'] as String?)?.isNotEmpty == true ? (env['text'].length > 80 ? env['text'].substring(0, 80) : env['text']) : switch (kind) {'image' => '📷 Photo', 'video' => '🎬 Video', 'voice' => '🎙️ Voice message', 'share' => '↩️ Shared post', 'call' => '📞 Call', _ => 'New message'}}';
    await RzNodeDB.I.patch({
      '${RzDbPaths.nChats}/$chatId/msgs/$mid': {
        'from': from,
        'kind': kind,
        'text': env['text'] ?? '',
        'media': env['media'],
        'voiceSecs': (env['voiceSecs'] as num?)?.toInt() ?? 0,
        'replyToId': env['replyToId'],
        'disappear': env['disappear'],
        'ts': (env['ts'] as num?)?.toInt() ?? now,
      },
      '${RzDbPaths.nChats}/$chatId/meta/members': {
        for (final m in members) m: true,
      },
      '${RzDbPaths.nChats}/$chatId/meta/lastMsg': lastPreview,
      '${RzDbPaths.nChats}/$chatId/meta/lastTs':
          (env['ts'] as num?)?.toInt() ?? now,
      '${RzDbPaths.nUserChats}/$me/$chatId': {'lastTs': now},
    });
    if ((env['kind'] ?? 'text') == 'share' && env['media'] != null) {
      await _fetchSharedMediaChunks('${env['media']}');
    }
    // v4.4.0 FIX: incoming messages never produced a notification — the
    // message type existed but nothing generated it. Every delivered DM
    // now raises one (the chat list + notification centre light up).
    if (env['kind'] != 'call') {
      await _deliverNotification({
        'kind': 'message',
        'from': from,
        'fromName': env['fromName'],
        'targetId': chatId,
        'preview': lastPreview,
      }, from);
    }
  }

  /// When a peer shares a reel/post card, make sure we hold its chunks.
  Future<void> _fetchSharedMediaChunks(String media) async {
    final id = media.split('|').first;
    if (id.startsWith('reel:')) _requestMedia('r_${id.substring(5)}');
    if (id.startsWith('post:')) _requestMedia('p_${id.substring(5)}');
  }

  void _requestMedia(String postId) {
    final p = RzNodeDB.I.peek('${RzDbPaths.nPosts}/$postId');
    if (p is! Map) return;
    for (final m in (p['media'] as List? ?? [])) {
      if (m is Map && '${m['src']}'.startsWith('vault://')) {
        final man = RzNodeDB.I
            .peek('${RzDbPaths.nVaultManifests}/${m['src'].substring(8)}');
        if (man is Map) unawaited(RzMesh.I.fetchMissingChunks(man));
      }
    }
  }

  // ── v4.4.0 LIVE / ROOM / CHAT CONTROL PLANES ─────────────────────────
  /// Real live-room control: viewers JOIN/LEAVE (real viewer roster),
  /// guests are invited/accepted, hosts moderate. All state lands on the
  /// HOST's session node, which the gossip cycle then replicates.
  Future<void> _onLiveControl(Map<String, dynamic> env, String from) async {
    final liveId = '${env['liveId'] ?? ''}';
    if (liveId.isEmpty) return;
    final session = RzNodeDB.I.peek('${RzDbPaths.nLives}/$liveId') as Map?;
    if (session == null) return; // live already ended
    final act = '${env['act'] ?? ''}';
    final now = DateTime.now().millisecondsSinceEpoch;
    switch (act) {
      case 'join':
        // Only the HOST's copy is authoritative — ignore echo.
        if ('${session['hostId'] ?? ''}' != _uid) return;
        await RzNodeDB.I.put(
            '${RzDbPaths.nLives}/$liveId/viewers/$from', {
          'name': env['name'],
          'handle': env['handle'],
          'ts': now,
        });
        break;
      case 'leave':
        if ('${session['hostId'] ?? ''}' != _uid) return;
        await RzNodeDB.I.remove('${RzDbPaths.nLives}/$liveId/viewers/$from');
        break;
      case 'guest-invite':
        // Host → invitee: surface as a notification with Accept action.
        if ('${session['hostId'] ?? ''}' == _uid) return;
        await _deliverNotification({
          'kind': 'liveGuestInvite',
          'fromName': env['fromName'],
          'from': from,
          'targetId': liveId,
          'preview': 'You are invited to join this live as a guest',
        }, from);
        break;
      case 'guest-accept':
        if ('${session['hostId'] ?? ''}' != _uid) return;
        await RzNodeDB.I.put(
            '${RzDbPaths.nLives}/$liveId/guests/$from', {
          'name': env['name'],
          'handle': env['handle'],
          'ts': now,
        });
        break;
      case 'guest-decline':
        if ('${session['hostId'] ?? ''}' != _uid) return;
        await RzNodeDB.I.remove('${RzDbPaths.nLives}/$liveId/guests/$from');
        break;
      case 'kick':
        // Host removes a viewer: they see 'removed' and stop writing.
        if ('${session['hostId'] ?? ''}' != _uid) return;
        final target = '${env['target'] ?? ''}';
        await RzNodeDB.I.remove('${RzDbPaths.nLives}/$liveId/viewers/$target');
        await RzNodeDB.I.put('${RzDbPaths.nLives}/$liveId/blocked/$target', true);
        break;
      case 'ping-viewers':
        // A viewer checking in — refresh their roster entry.
        if ('${session['hostId'] ?? ''}' != _uid) return;
        final v = RzNodeDB.I.peek('${RzDbPaths.nLives}/$liveId/viewers/$from');
        if (v is Map) {
          await RzNodeDB.I.put('${RzDbPaths.nLives}/$liveId/viewers/$from/ts',
              now);
        }
        break;
    }
    await RzNodeDB.I.put('${RzDbPaths.nLives}/$liveId/updatedAt', now);
  }

  /// Audio-room control: raise hand / promote to speaker / enforce stage.
  Future<void> _onRoomControl(Map<String, dynamic> env, String from) async {
    final roomId = '${env['roomId'] ?? ''}';
    if (roomId.isEmpty) return;
    final room = RzNodeDB.I.peek('${RzDbPaths.nRooms}/$roomId') as Map?;
    if (room == null) return;
    final act = '${env['act'] ?? ''}';
    final now = DateTime.now().millisecondsSinceEpoch;
    final hostId = '${room['hostId'] ?? ''}';
    switch (act) {
      case 'hand':
        // Anyone may raise a hand — visible to the host instantly.
        await RzNodeDB.I.put('${RzDbPaths.nRooms}/$roomId/raisedHands/$from',
            {'ts': now});
        break;
      case 'lower-hand':
        await RzNodeDB.I.remove('${RzDbPaths.nRooms}/$roomId/raisedHands/$from');
        break;
      case 'promote':
        if (hostId != _uid) return;
        final target = '${env['target'] ?? ''}';
        if (target.isEmpty) return;
        await RzNodeDB.I.put('${RzDbPaths.nRooms}/$roomId/speakers/$target', true);
        await RzNodeDB.I.remove('${RzDbPaths.nRooms}/$roomId/raisedHands/$target');
        break;
      case 'demote':
        if (hostId != _uid) return;
        final target = '${env['target'] ?? ''}';
        await RzNodeDB.I.remove('${RzDbPaths.nRooms}/$roomId/speakers/$target');
        break;
      case 'join':
        if (hostId != _uid) return;
        await RzNodeDB.I.put('${RzDbPaths.nRooms}/$roomId/listeners/$from',
            {'ts': now});
        break;
      case 'leave':
        if (hostId != _uid) return;
        await RzNodeDB.I.remove('${RzDbPaths.nRooms}/$roomId/listeners/$from');
        break;
    }
    await RzNodeDB.I.put('${RzDbPaths.nRooms}/$roomId/updatedAt', now);
  }

  /// Group identity broadcast (create/rename/photo/members/admins).
  Future<void> _onChatMeta(Map<String, dynamic> env, String from) async {
    final me = _uid;
    if (me == null) return;
    final chatId = '${env['chatId'] ?? ''}';
    if (chatId.isEmpty) return;
    final members = <String>[
      for (final m in (env['members'] as List? ?? [])) '$m'
    ];
    if (!members.contains(me)) return; // only members receive group meta
    final meta = (env['meta'] as Map?) ?? {};
    await RzNodeDB.I.patch({
      '${RzDbPaths.nChats}/$chatId/meta/type':
          meta['type'] ?? 'group',
      '${RzDbPaths.nChats}/$chatId/meta/name': meta['name'] ?? '',
      '${RzDbPaths.nChats}/$chatId/meta/owner': meta['owner'] ?? from,
      '${RzDbPaths.nChats}/$chatId/meta/admins':
          meta['admins'] ?? {from: true},
      '${RzDbPaths.nChats}/$chatId/meta/members': {
        for (final m in members) m: true,
      },
      if (meta['photo'] != null)
        '${RzDbPaths.nChats}/$chatId/meta/photo': meta['photo'],
      '${RzDbPaths.nUserChats}/$me/$chatId': {'lastTs': meta['ts'] ?? 0},
    });
  }

  /// Chat control plane: unsend/edit/react/read/pin/membership — actions
  /// that used to be one-sided lies now apply on EVERY member's device.
  Future<void> _onChatControl(Map<String, dynamic> env, String from) async {
    final me = _uid;
    if (me == null) return;
    final chatId = '${env['chatId'] ?? ''}';
    final act = '${env['act'] ?? ''}';
    if (chatId.isEmpty || act.isEmpty) return;
    final meta = RzNodeDB.I.peek('${RzDbPaths.nChats}/$chatId/meta') as Map?;
    final members = (meta?['members'] as Map?)?.keys.map((e) => '$e').toSet() ??
        <String>{};
    if (members.isNotEmpty && !members.contains(me) && me != from) return;
    final mid = '${env['mid'] ?? ''}';
    switch (act) {
      case 'unsend':
        if (mid.isNotEmpty) {
          await RzNodeDB.I.remove('${RzDbPaths.nChats}/$chatId/msgs/$mid');
          await RzNodeDB.I.put('${RzDbPaths.nChats}/$chatId/meta/lastMsg',
              'message unsent');
        }
        break;
      case 'edit':
        if (mid.isNotEmpty) {
          await RzNodeDB.I.patch({
            '${RzDbPaths.nChats}/$chatId/msgs/$mid/text': env['text'] ?? '',
            '${RzDbPaths.nChats}/$chatId/msgs/$mid/edited': true,
          });
        }
        break;
      case 'react':
        if (mid.isNotEmpty) {
          final uid = '${env['reactor'] ?? from}';
          final emoji = env['emoji'];
          await RzNodeDB.I.put(
              '${RzDbPaths.nChats}/$chatId/msgs/$mid/reactions/$uid',
              emoji);
        }
        break;
      case 'read':
        // Real read receipt: sender's ticks turn blue per chat.
        await RzNodeDB.I.put(
            '${RzDbPaths.nChats}/$chatId/reads/$from',
            DateTime.now().millisecondsSinceEpoch);
        break;
      case 'pin':
        await RzNodeDB.I.put(
            '${RzDbPaths.nChats}/$chatId/meta/pinnedBy/$from', mid);
        break;
      case 'unpin':
        await RzNodeDB.I.remove('${RzDbPaths.nChats}/$chatId/meta/pinnedBy/$from');
        break;
      case 'add-member':
        final target = '${env['target'] ?? ''}';
        if (target.isNotEmpty) {
          await RzNodeDB.I.put('${RzDbPaths.nChats}/$chatId/meta/members/$target', true);
          await RzNodeDB.I.put('${RzDbPaths.nUserChats}/$target/$chatId',
              {'lastTs': DateTime.now().millisecondsSinceEpoch});
          // Tell the new member about the group so their device pulls it.
          final full = RzNodeDB.I.peek('${RzDbPaths.nChats}/$chatId/meta') as Map?;
          if (full != null) {
            unawaited(RzMesh.I.sendTo(target, {
              't': 'chat-meta',
              'chatId': chatId,
              'members': members.union({target}).toList(),
              'meta': {
                'type': full['type'],
                'name': full['name'],
                'owner': full['owner'],
                'admins': full['admins'],
                'photo': full['photo'],
              },
            }));
          }
        }
        break;
      case 'remove-member':
        final target = '${env['target'] ?? ''}';
        if (target.isNotEmpty) {
          await RzNodeDB.I.remove('${RzDbPaths.nChats}/$chatId/meta/members/$target');
          await RzNodeDB.I.remove('${RzDbPaths.nUserChats}/$target/$chatId');
          unawaited(RzMesh.I.sendTo(target, {
            't': 'chat-ctl',
            'chatId': chatId,
            'act': 'removed',
          }));
        }
        break;
      case 'removed':
        // I was removed from the group — drop the room locally.
        await RzNodeDB.I.remove('${RzDbPaths.nChats}/$chatId');
        await RzNodeDB.I.remove('${RzDbPaths.nUserChats}/$me/$chatId');
        break;
      case 'leave':
        // A member left: drop them from the shared member set.
        await RzNodeDB.I.remove('${RzDbPaths.nChats}/$chatId/meta/members/$from');
        await RzNodeDB.I.put('${RzDbPaths.nChats}/$chatId/meta/left/$from', true);
        break;
    }
  }

  Future<void> _deliverNotification(
      Map<String, dynamic> env, String from) async {
    final me = _uid;
    if (me == null) return;
    final kind = '${env['kind'] ?? 'like'}';
    // v4.4.0: quiet hours are ENFORCED at intake — alerts arriving inside
    // the sleep window are delivered silently (already read, no badge).
    // The old toggle changed nothing: presence and beacons kept buzzing.
    final silent = await RzWellnessGate.quietHoursActive();
    await RzNodeDB.I.put(
        '${RzDbPaths.nNotifications}/$me/cn_${DateTime.now().millisecondsSinceEpoch}_${from.length >= 4 ? from.substring(0, 4) : from}_${env['id'] ?? ''}',
        {
          'type': kind,
          'from': from,
          'fromName': env['fromName'],
          'targetId': env['targetId'],
          'preview': env['preview'],
          'ts': DateTime.now().millisecondsSinceEpoch,
          'read': silent,
        });
  }

  // ───────────────────────────── CHUNK VAULT BRIDGE ──
  Future<String?> _vaultPublish(String path, String mime) =>
      RzChunkVault.I.publishFile(path, mime: mime);

  Future<Uint8List?> _vaultFetch(String manifestId) =>
      RzChunkVault.I.readManifest(manifestId);

  // ───────────────────────────── HOUSEKEEPING ──
  void _expireStale() {
    // v4.3.0 SCALE — real hygiene for EVERY time-bounded tree. The old job
    // only touched stories (and the NodeDB delete bug made it a no-op),
    // so live frames / live comments / room threads / room audio / outbox
    // rows grew forever and slowed every manifest + snapshot.
    final now = DateTime.now().millisecondsSinceEpoch;
    void pruneOlder(String root, int maxAgeMs, {int? cap}) {
      final v = RzNodeDB.I.peek(root);
      if (v is! Map) return;
      final cutoff = now - maxAgeMs;
      v.forEach((key, raw) {
        if (raw is! Map) return;
        final ts = (raw['ts'] as num?)?.toInt() ??
            (raw['createdAt'] as num?)?.toInt() ??
            (raw['startedAt'] as num?)?.toInt() ??
            0;
        if (ts > 0 && ts < cutoff) {
          unawaited(RzNodeDB.I.remove('$root/$key'));
        }
      });
      if (cap != null && v.length > cap) {
        final keys = v.keys.toList();
        for (final k in keys.take(v.length - cap)) {
          unawaited(RzNodeDB.I.remove('$root/$k'));
        }
      }
    }

    // Stories: 24 h life.
    final cutoff = now - 24 * 3600 * 1000;
    final stories = RzNodeDB.I.peek(RzDbPaths.nStories);
    if (stories is Map) {
      stories.forEach((owner, raw) {
        if (raw is! Map) return;
        (raw as Map).forEach((sid, s) {
          if (s is Map && ((s['ts'] as num?)?.toInt() ?? 0) < cutoff) {
            unawaited(RzNodeDB.I.remove(
                '${RzDbPaths.nStories}/$owner/$sid'));
          }
        });
      });
    }
    // Live machinery: frames 30 min, comments 6 h, sessions 6 h.
    pruneOlder(RzDbPaths.nLiveFrames, 30 * 60 * 1000);
    pruneOlder(RzDbPaths.nLiveComments, 6 * 3600 * 1000, cap: 300);
    pruneOlder(RzDbPaths.nLives, 6 * 3600 * 1000);
    // Rooms: threads 12 h, audio 6 h.
    pruneOlder(RzDbPaths.nRoomThreads, 12 * 3600 * 1000, cap: 200);
    pruneOlder(RzDbPaths.nRoomAudio, 6 * 3600 * 1000, cap: 200);
    // Notifications: keep the freshest 80.
    pruneOlder('${RzDbPaths.nNotifications}/$_uid', 30 * 24 * 3600 * 1000,
        cap: 80);
    // Outbox: give up on envelopes older than 7 days.
    final outbox = RzNodeDB.I.peek(RzDbPaths.nMeshOutbox);
    if (outbox is Map) {
      outbox.forEach((dest, items) {
        if (items is! Map) return;
        (items as Map).forEach((id, env) {
          if (env is Map) {
            final q = (env['queuedAt'] as num?)?.toInt() ?? 0;
            if (q > 0 && now - q > 7 * 24 * 3600 * 1000) {
              unawaited(RzNodeDB.I
                  .remove('${RzDbPaths.nMeshOutbox}/$dest/$id'));
            }
          }
        });
      });
    }
  }

  // ───────────────────────────── CLOUD → MODEL ──
  RzUser? _userFromDb(Map<String, dynamic> j) {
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

  Post? _postFromDb(Map<String, dynamic> j) {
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
        // v4.7.0 — attached songs travel the mesh (vault:// or bundled
        // asset: only; a foreign device-local path is dropped — it can
        // never resolve here and only produced "file not found").
        audioPath: _portableAudio(j['audioPath']),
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

  Reel? _reelFromDb(Map<String, dynamic> j) {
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
        // v4.7.0 — the attached song rides the mesh too.
        audioPath: _portableAudio(j['audioPath']),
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

  /// v4.7.0 — an audio ref that can play on ANY device: bundled asset or
  /// a vault manifest. Raw device paths are mine-only — never portable.
  String? _portableAudio(dynamic v) {
    final s = '$v';
    if (s.isEmpty || s == 'null') return null;
    if (s.startsWith('asset:') || s.startsWith('vault://')) return s;
    return null;
  }

  // ─────────────────────────────── MEDIA PIPELINE ──
  /// Publish an image into the 3GB vault → vault:// ref (chunked, deduped).
  Future<String?> uploadImageFile(String path,
      {int maxBase64 = 380000, String mime = 'image/jpeg'}) async {
    try {
      var f = File(path);
      if (!f.existsSync()) return null;
      // v4.4.0: Data Saver is ENFORCED — uploads are downscaled before
      // they enter the vault (the toggle used to change nothing).
      if (await RzWellnessGate.dataSaverActive()) {
        try {
          final bytes = await f.readAsBytes();
          if (bytes.lengthInBytes > 200 * 1024) {
            final img = im.decodeImage(bytes);
            if (img != null) {
              final smaller = im.copyResize(img, width: 854);
              final tmp = Directory.systemTemp
                  .createTempSync('rz_ds');
              final out =
                  '${tmp.path}/ds_${DateTime.now().millisecondsSinceEpoch}.jpg';
              await File(out).writeAsBytes(
                  im.encodeJpg(smaller, quality: 70));
              f = File(out);
            }
          }
        } catch (_) {/* keep original on any decode failure */}
      }
      return await RzChunkVault.I.publishFile(f.path, mime: mime);
    } catch (e) {
      dbgCloud('uploadImageFile: $e');
      return null;
    }
  }

  /// v4.7.0 — publish an audio track into the 3GB vault → vault:// ref.
  /// The attached song of a post/reel travels the mesh like every medium
  /// (raw device paths NEVER leave the phone — they died as "file not
  /// found" on every other device).
  Future<String?> uploadAudioFile(String path,
      {String mime = 'audio/mp4'}) async {
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      return await RzChunkVault.I.publishFile(path, mime: mime);
    } catch (e) {
      dbgCloud('uploadAudioFile: $e');
      return null;
    }
  }

  Future<String?> uploadVideoFile(String path) async {
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      return await RzChunkVault.I.publishFile(path, mime: 'video/mp4');
    } catch (e) {
      dbgCloud('uploadVideoFile: $e');
      return null;
    }
  }
}

/// v4.4.0 — quiet-hours gate (read at notification intake). Lives in the
/// services layer so the sync engine can enforce it without importing the
/// provider graph.
class RzWellnessGate {
  RzWellnessGate._();

  /// v4.4.0: Data Saver preference (enforced at upload time).
  static Future<bool> dataSaverActive() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool('s_dataSaver') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> quietHoursActive() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool('s_quietMode') != true) return false;
      final from = p.getInt('s_quietFrom') ?? 1380; // 23:00
      final to = p.getInt('s_quietTo') ?? 420; // 07:00
      final now = DateTime.now().hour * 60 + DateTime.now().minute;
      return from > to
          ? (now >= from || now < to)
          : (now >= from && now < to);
    } catch (_) {
      return false;
    }
  }
}

/// v4.4.0 — REAL typing indicators. Routed 'typing' envelopes land here;
/// the chat screen streams [streamFor] instead of the old dead-code stream
/// that could never emit. Entries auto-expire after 4s (typical typing UX).
class RzTypingRegistry {
  RzTypingRegistry._();
  static final RzTypingRegistry I = RzTypingRegistry._();

  final Map<String, Map<String, DateTime>> _typing = {};
  final Map<String, StreamController<String>> _controllers = {};
  final Map<String, Timer> _sweeps = {};
  final StreamController<String> _anyChange = StreamController.broadcast();

  /// Fires on every typing state change anywhere (cheap: one string).
  Stream<String> get typingChanged => _anyChange.stream;

  /// A peer is typing in [chatId].
  void note(String chatId, String uid) {
    final bag = _typing.putIfAbsent(chatId, () => {});
    final isNew = !bag.containsKey(uid);
    bag[uid] = DateTime.now();
    if (isNew) _emit(chatId);
    _sweeps[chatId] ??= Timer.periodic(const Duration(seconds: 2), (_) {
      final now = DateTime.now();
      _typing[chatId]?.removeWhere((_, t) => now.difference(t).inSeconds >= 4);
      _emit(chatId);
    });
  }

  void clearChat(String chatId) {
    _typing.remove(chatId);
    _sweeps.remove(chatId)?.cancel();
    _controllers.remove(chatId)?.close();
  }

  /// Names of peers currently typing in [chatId] (max 2 for display).
  List<String> typingIn(String chatId) =>
      _typing[chatId]?.keys.take(2).toList() ?? const [];

  Stream<String> streamFor(String chatId) =>
      (_controllers.putIfAbsent(
              chatId, () => StreamController<String>.broadcast()))
          .stream;

  void _emit(String chatId) {
    final c = _controllers[chatId];
    if (c != null && !c.isClosed) c.add('');
    if (!_anyChange.isClosed) _anyChange.add(chatId);
  }
}
