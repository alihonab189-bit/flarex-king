import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../models/app_notification.dart';
import '../../models/live_model.dart';
import '../demo/demo_data.dart';
import '../services/cloud_config.dart';
import '../services/cloud_db.dart';
import '../services/cloud_sync.dart';
import '../services/firebase_service.dart';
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
  final _liveSubs = <String, RtdbSubscription>{};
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

    if (CloudSync.I.attached && !_liveSubs.containsKey('s_$sessionId')) {
      final host = hostUidOf(sessionId);
      _liveSubs['s_$sessionId'] = CloudDb.instance
          .listen('${CloudConfig.nLives}/$host', onSnapshot: (v) {
        if (v is! Map) return;
        final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
        if (i < 0) return;
        final l = DemoData.I.lives[i];
        DemoData.I.lives[i] = l.copyWith(
          viewers: (v['viewers'] as num?)?.toInt() ?? l.viewers,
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
    if (CloudSync.I.attached && !_liveSubs.containsKey(sessionId)) {
      _seenCommentIds[sessionId] ??= {};
      _liveSubs[sessionId] = CloudDb.instance
          .listen('${CloudConfig.nLiveComments}/$sessionId',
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
    return _heartBus[sessionId]!.stream;
  }

  void sendHeart(String sessionId) {
    _heartBus[sessionId]?.add(1);
    final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
    if (i >= 0) {
      DemoData.I.lives[i] =
          DemoData.I.lives[i].copyWith(totalHearts: DemoData.I.lives[i].totalHearts + 1);
    }
    // REAL: atomic server-side increment — safe with many viewers at once
    // (last-writer-wins PUTs would silently drop hearts).
    if (CloudSync.I.attached) {
      _cloudL(CloudDb.instance.patch({
        '${CloudConfig.nLives}/${hostUidOf(sessionId)}/totalHearts':
            {'.sv': {'increment': 1}},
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
    if (CloudSync.I.attached) {
      _cloudL(CloudSync.I.pushLiveComment(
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
    // REAL cross-device gift economy: the counter increments atomically on
    // the session node; the HOST device hears the change and credits its
    // own wallet — the viewer's device never touches the host's money.
    if (CloudSync.I.attached) {
      _cloudL(CloudDb.instance.patch({
        '${CloudConfig.nLives}/${hostUidOf(sessionId)}/giftEarnings':
            {'.sv': {'increment': coins}},
      }));
    }
  }

  /// REAL viewer join/leave — atomic ±1 on the session node. Called by the
  /// room notifier on build/dispose so the count reflects actual presence.
  void viewerJoined(String sessionId) {
    if (!CloudSync.I.attached) return;
    _cloudL(CloudDb.instance.patch({
      '${CloudConfig.nLives}/${hostUidOf(sessionId)}/viewers':
          {'.sv': {'increment': 1}},
    }));
  }

  void viewerLeft(String sessionId) {
    if (!CloudSync.I.attached) return;
    _cloudL(CloudDb.instance.patch({
      '${CloudConfig.nLives}/${hostUidOf(sessionId)}/viewers':
          {'.sv': {'increment': -1}},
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
    if (CloudSync.I.attached) {
      _cloudL(CloudSync.I.pushLiveEnd());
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
    if (CloudSync.I.attached) {
      _cloudL(CloudSync.I.pushLiveStart(title: title, category: category));
      final followerIds = DemoData.I.followGraph.entries
          .where((e) => e.value.contains(me))
          .map((e) => e.key)
          .toList();
      if (followerIds.isNotEmpty) {
        final patch = <String, dynamic>{};
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final fid in followerIds) {
          patch['${CloudConfig.nNotifications}/$fid/n_live_$now'] = {
            'type': 'live',
            'from': me,
            'fromName': DemoData.I.me.username,
            'targetId': s.id,
            'text': 'is live: $title',
            'ts': now,
            'read': false,
          };
        }
        _cloudL(CloudDb.instance.patch(patch));
      }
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
  }

  void blockViewer(String sessionId, String userId) {
    if (!_demo) return;
    _ref.read(blockedUsersProvider.notifier).state =
        {..._ref.read(blockedUsersProvider), userId};
  }
}
