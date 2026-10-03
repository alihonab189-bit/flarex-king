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
import 'auth_repository.dart' show AppLatency;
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
  final _liveSubs = <String, RtdbSubscription>{};
  final _seenCommentIds = <String, Set<String>>{};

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

  /// REAL viewer count — comes from the cloud (host merge + viewer
  /// heartbeats). No simulated drift anywhere.
  Stream<int> viewersStream(String sessionId) {
    return Stream.periodic(const Duration(seconds: 4), (_) {
      final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
      return i < 0 ? 0 : DemoData.I.lives[i].viewers;
    });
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
          final j = e.value as Map;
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
      // REAL: the host's heart counter grows on every device.
      if (CloudSync.I.attached) {
        _cloudL(CloudDb.instance.put(
            '${CloudConfig.nLives}/$sessionId/totalHearts',
            DemoData.I.lives[i].totalHearts));
      }
    }
  }

  void sendComment(String sessionId, String text) {
    _commentBus[sessionId]?.add(LiveComment(
      userId: DemoData.I.currentUserId,
      text: text,
      isHost: false,
    ));
    // REAL live chat — every viewer sees it instantly.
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
    await Future.delayed(AppLatency.medium);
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
