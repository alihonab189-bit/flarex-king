import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../models/app_notification.dart';
import '../../models/live_model.dart';
import '../demo/demo_data.dart';
import '../services/rz_paths.dart';
import '../services/rz_node_db.dart';
import '../services/rz_mesh.dart';
import '../services/rz_sync.dart';
import '../services/rz_status.dart';
import '../../providers/settings_providers.dart';
import 'notification_repository.dart';

/// Fire-and-forget cloud write.
void _cloudL(Future<void> f) {
  f.catchError((_) {});
}

/// Live streaming repository — sessions, comments, reactions, guests.
class LiveRepository {
  LiveRepository(this._ref);
  final Ref _ref;

  bool get _demo => true;
  final _commentBus = <String, StreamController<LiveComment>>{};
  final _heartBus = <String, StreamController<int>>{};
  final _sessionBus = <String, StreamController<LiveSession>>{};
  final _liveSubs = <String, RzDbSub>{};
  final _seenCommentIds = <String, Set<String>>{};
  // Per-session cutoff: my own comments are shown optimistically; the cloud
  // echo of anything I sent after this timestamp is skipped (no dupes).
  final _selfEchoFrom = <String, int>{};

  /// Host uid for a session id ('live_<uid>' → '<uid>'). Legacy ids that
  /// don't carry the pattern fall back to the id itself.
  static String hostUidOf(String sessionId) =>
      sessionId.startsWith('live_') ? sessionId.substring(5) : sessionId;

  List<LiveSession> liveNow() {
    if (!_demo) return [];
    return DemoData.I.lives.where((l) => l.live).toList();
  }

  List<LiveSession> replays() {
    if (!_demo) return [];
    return DemoData.I.lives.where((l) => !l.live && l.replayAvailable).toList();
  }

  LiveSession sessionById(String id) =>
      DemoData.I.lives.firstWhere((l) => l.id == id, orElse: () => DemoData.I.lives.first);

  /// REAL session stream — a live cloud subscription on the session node.
  /// Viewer joins/leaves and gifts increment the same counter atomically
  /// ({"​.sv": {"increment": N}}), so every device sees the truth of the
  /// network. Emits the merged local session whenever the cloud changes.
  Stream<LiveSession> sessionStream(String sessionId) {
    _sessionBus.putIfAbsent(
        sessionId, () => StreamController<LiveSession>.broadcast());
    final bus = _sessionBus[sessionId]!;
    void emit() {
      final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
      if (i >= 0) bus.add(DemoData.I.lives[i]);
    }

    if (RzSync.I.attached && !_liveSubs.containsKey('s_$sessionId')) {
      final host = hostUidOf(sessionId);
      _liveSubs['s_$sessionId'] = RzNodeDB.I
          .listen('${RzDbPaths.nLives}/$host', onSnapshot: (v) {
        if (v is! Map) return;
        final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
        if (i < 0) return;
        final l = DemoData.I.lives[i];
        // v4.4.0: viewers is a REAL roster map (uid → presence) — the
        // count comes from its length; the old `.sv` increments stored a
        // corrupt literal Map and every count read back as 0.
        final vm = v['viewers'];
        final viewerCount = vm is Map
            ? vm.length
            : (vm is num ? vm.toInt() : l.viewers);
        DemoData.I.lives[i] = l.copyWith(
          viewers: viewerCount,
          totalHearts:
              (v['totalHearts'] as num?)?.toInt() ?? l.totalHearts,
          giftEarnings:
              (v['giftEarnings'] as num?)?.toInt() ?? l.giftEarnings,
        );
        emit();
      });
    }
    // Seed the bus with the current value so late listeners render instantly.
    Timer(const Duration(milliseconds: 10), emit);
    return bus.stream;
  }

  Stream<LiveComment> commentStream(String sessionId) {
    _commentBus.putIfAbsent(
        sessionId, () => StreamController<LiveComment>.broadcast());
    // REAL live chat: subscribe to the cloud comment node once.
    if (RzSync.I.attached && !_liveSubs.containsKey(sessionId)) {
      _seenCommentIds[sessionId] ??= {};
      _liveSubs[sessionId] = RzNodeDB.I
          .listen('${RzDbPaths.nLiveComments}/$sessionId',
              onSnapshot: (v) {
        if (v is! Map) return;
        final seen = _seenCommentIds[sessionId]!;
        final entries = v.entries.toList()
          ..sort((a, b) => ((a.value['ts'] as num?) ?? 0)
              .compareTo((b.value['ts'] as num?) ?? 0));
        for (final e in entries) {
          if (seen.contains('${e.key}')) continue;
          seen.add('${e.key}');
          if (seen.length > 500) {
            // Bound the dedup set — old keys leave, memory stays flat.
            seen.remove(seen.first);
          }
          final j = e.value as Map;
          final fromSelf = '${j['uid'] ?? ''}' == DemoData.I.currentUserId;
          final ts = (j['ts'] as num?)?.toInt() ?? 0;
          // Skip MY echo (already shown optimistically) — anything I sent
          // after this session's cutoff. Older history still renders.
          if (fromSelf && ts >= (_selfEchoFrom[sessionId] ?? 0)) continue;
          _commentBus[sessionId]?.add(LiveComment(
            userId: '${j['uid'] ?? ''}',
            text: j['text'] as String? ?? '',
            isHost: '${j['uid']}' == sessionId,
          ));
        }
      });
    }
    return _commentBus[sessionId]!.stream;
  }

  Stream<int> heartStream(String sessionId) {
    _heartBus.putIfAbsent(
        sessionId, () => StreamController<int>.broadcast());
    // v4.4.0: remote hearts pulse the overlay too — the host's session
    // node is watched and every totalHearts increase emits a pulse.
    if (RzSync.I.attached && !_liveSubs.containsKey('h_$sessionId')) {
      var last = -1;
      _liveSubs['h_$sessionId'] = RzNodeDB.I.listen(
          '${RzDbPaths.nLives}/${hostUidOf(sessionId)}', onSnapshot: (v) {
        if (v is! Map) return;
        final hearts = (v['totalHearts'] as num?)?.toInt() ?? 0;
        if (last >= 0 && hearts > last) {
          for (var i = 0; i < (hearts - last).clamp(0, 6); i++) {
            _heartBus[sessionId]?.add(hearts);
          }
        }
        last = hearts;
      });
    }
    return _heartBus[sessionId]!.stream;
  }

  void sendHeart(String sessionId) {
    _heartBus[sessionId]?.add(1);
    final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
    if (i >= 0) {
      DemoData.I.lives[i] =
          DemoData.I.lives[i].copyWith(totalHearts: DemoData.I.lives[i].totalHearts + 1);
    }
    // v4.4.0: the heart is routed to the HOST device, which owns the
    // session counter (the old `.sv` increment corrupted the local DB).
    if (RzSync.I.attached) {
      _cloudL(RzMesh.I.sendTo(hostUidOf(sessionId), {
        't': 'live-heart',
        'liveId': hostUidOf(sessionId),
      }));
    }
  }

  void sendComment(String sessionId, String text) {
    // Optimistic local render — the room shows my comment NOW.
    _selfEchoFrom[sessionId] = DateTime.now().millisecondsSinceEpoch - 2000;
    _commentBus[sessionId]?.add(LiveComment(
      userId: DemoData.I.currentUserId,
      text: text,
      isHost: false,
    ));
    // REAL live chat — every device on the network receives it via the
    // cloud comment node (my own copy is deduped by the echo window).
    if (RzSync.I.attached) {
      _cloudL(RzSync.I.pushLiveComment(
          sessionId, text, DemoData.I.me.username));
    }
  }

  void sendGift(String sessionId, String gift, {required int coins}) {
    final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
    if (i >= 0) {
      final l = DemoData.I.lives[i];
      DemoData.I.lives[i] =
          l.copyWith(giftEarnings: l.giftEarnings + coins);
    }
    _commentBus[sessionId]?.add(LiveComment(
      userId: DemoData.I.currentUserId,
      text: 'sent a $gift 🎁',
    ));
    // v4.4.0: gifts travel to the HOST (real cross-device economy — the
    // corrupt `.sv` literal is gone).
    if (RzSync.I.attached) {
      _cloudL(RzMesh.I.sendTo(hostUidOf(sessionId), {
        't': 'live-gift',
        'liveId': hostUidOf(sessionId),
        'coins': coins,
      }));
    }
  }

  /// v4.4.0 REAL viewer presence: join/leave ride routed envelopes to the
  /// host, which maintains the roster map on its session node. Counts and
  /// the viewer SHEET finally show real people (the old `.sv` ±1s wrote
  /// corrupt literal maps into device-local DBs).
  void viewerJoined(String sessionId) {
    if (!RzSync.I.attached) return;
    final me = DemoData.I.currentUserId;
    if (hostUidOf(sessionId) == me) return; // host is always present
    _cloudL(RzMesh.I.sendTo(hostUidOf(sessionId), {
      't': 'live-ctl',
      'liveId': hostUidOf(sessionId),
      'act': 'join',
      'name': DemoData.I.me.name,
      'handle': DemoData.I.me.username,
    }));
  }

  void viewerLeft(String sessionId) {
    if (!RzSync.I.attached) return;
    final me = DemoData.I.currentUserId;
    if (hostUidOf(sessionId) == me) return;
    _cloudL(RzMesh.I.sendTo(hostUidOf(sessionId), {
      't': 'live-ctl',
      'liveId': hostUidOf(sessionId),
      'act': 'leave',
    }));
  }

  /// v4.4.0: host invites a viewer as a guest — routed invite with a real
  /// accept flow on the invitee's device.
  void inviteGuest(String sessionId, String userId) {
    if (!RzSync.I.attached) return;
    _cloudL(RzMesh.I.sendTo(userId, {
      't': 'live-ctl',
      'liveId': hostUidOf(sessionId),
      'act': 'guest-invite',
      'fromName': DemoData.I.me.username,
    }));
  }

  /// v4.4.0: invitee accepts the guest invitation.
  void acceptGuestInvite(String sessionId) {
    if (!RzSync.I.attached) return;
    _cloudL(RzMesh.I.sendTo(hostUidOf(sessionId), {
      't': 'live-ctl',
      'liveId': hostUidOf(sessionId),
      'act': 'guest-accept',
      'name': DemoData.I.me.name,
      'handle': DemoData.I.me.username,
    }));
  }

  /// v4.4.0: host removes (kicks) a viewer — they are dropped from the
  /// roster and blocked from rejoining for this session.
  void kickViewer(String sessionId, String userId) {
    if (!RzSync.I.attached) return;
    _cloudL(RzMesh.I.sendTo(hostUidOf(sessionId) == DemoData.I.currentUserId
        ? userId
        : hostUidOf(sessionId), {
      't': 'live-ctl',
      'liveId': hostUidOf(sessionId),
      'act': 'kick',
      'target': userId,
    }));
  }

  void endLive(String sessionId) {
    if (!_demo) return;
    final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
    if (i >= 0) {
      DemoData.I.lives[i] =
          DemoData.I.lives[i].copyWith(live: false, replayAvailable: true);
    }
    // REAL: remove the session from the network's live list.
    if (RzSync.I.attached) {
      _cloudL(RzSync.I.pushLiveEnd());
    }
  }

  Future<LiveSession> goLive({
    required String title,
    required String category,
    String? cover,
    bool allowGuests = true,
    bool allowComments = true,
  }) async {
    // No artificial latency — going live is instant, the cloud push below
    // is the real network work.
    final me = DemoData.I.currentUserId;
    final s = LiveSession(
      id: 'live_$me',
      hostId: me,
      title: title,
      category: category,
      thumbnail: cover ?? '',
      viewers: 1, // REAL: starts with just the host
      comments: const [],
      allowComments: allowComments,
      allowGuests: allowGuests,
    );
    if (_demo) {
      DemoData.I.lives.insert(0, s);
      DemoData.I.logActivity('Went live', title);
    }
    // REAL broadcast presence + notify EVERY follower on the network.
    if (RzSync.I.attached) {
      // v4.4.0: the cover is vault-published so remote live cards render
      // a real thumbnail (they showed broken Image.asset('') before).
      _cloudL(() async {
        String? coverRef;
        if (cover != null && cover.startsWith('/') && !cover.startsWith('vault://')) {
          coverRef = await RzSync.I.uploadImageFile(cover);
        }
        await RzSync.I.pushLiveStart(
          title: title,
          category: category,
          cover: coverRef,
          allowComments: allowComments,
          allowGuests: allowGuests,
        );
        // v4.4.0: follower notifications are ROUTED envelopes now — the
        // old DB patch wrote into MY database (nodes named after my
        // followers) and no follower ever received anything.
        final followerIds = DemoData.I.followGraph.entries
            .where((e) => e.value.contains(me))
            .map((e) => e.key)
            .toList();
        for (final fid in followerIds) {
          await RzMesh.I.sendTo(fid, {
            't': 'notify',
            'kind': 'live',
            'fromName': DemoData.I.me.username,
            'from': me,
            'targetId': s.id,
            'preview': 'is live: $title',
          });
        }
      }());
    }
    return s;
  }

  // Moderation hooks (Firebase: server-side enforcement too).
  // Demo: comments list is mutable — host can pin/remove live comments.
  void pinComment(String sessionId, LiveComment c) {
    if (!_demo) return;
    final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
    if (i < 0) return;
    final l = DemoData.I.lives[i];
    DemoData.I.lives[i] = l.copyWith(comments: [
      for (final x in l.comments)
        (x.userId == c.userId && x.text == c.text)
            ? LiveComment(
                userId: x.userId, text: x.text, isHost: x.isHost, isPinned: true)
            : x,
    ]);
  }

  void removeComment(String sessionId, LiveComment c) {
    if (!_demo) return;
    final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
    if (i < 0) return;
    final l = DemoData.I.lives[i];
    DemoData.I.lives[i] = l.copyWith(
        comments: l.comments
            .where((x) => !(x.userId == c.userId && x.text == c.text))
            .toList());
    // v4.4.0: the moderation is REAL — the comment node is deleted and
    // every other device drops it (was a local edit the ticker ignored).
    if (RzSync.I.attached) {
      _cloudL(() async {
        final v = RzNodeDB.I.peek('${RzDbPaths.nLiveComments}/$sessionId');
        if (v is Map) {
          for (final e in v.entries) {
            final cm = e.value;
            if (cm is Map &&
                '${cm['uid']}' == c.userId &&
                '${cm['text']}' == c.text) {
              await RzNodeDB.I
                  .remove('${RzDbPaths.nLiveComments}/$sessionId/${e.key}');
              RzMesh.I.broadcastEnvelope({
                't': 'obj-del',
                'path': '${RzDbPaths.nLiveComments}/$sessionId/${e.key}',
              });
            }
          }
        }
      }());
    }
  }

  void blockViewer(String sessionId, String userId) {
    if (!_demo) return;
    _ref.read(blockedUsersProvider.notifier).state =
        {..._ref.read(blockedUsersProvider), userId};
  }
}
