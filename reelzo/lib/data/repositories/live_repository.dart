import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../models/app_notification.dart';
import '../../models/live_model.dart';
import '../demo/demo_data.dart';
import '../services/firebase_service.dart';
import '../../providers/settings_providers.dart';
import 'auth_repository.dart' show AppLatency;
import 'notification_repository.dart';

/// Live streaming repository — sessions, comments, reactions, guests.
class LiveRepository {
  LiveRepository(this._ref);
  final Ref _ref;

  bool get _demo => FirebaseService.instance.demoMode;
  final _rng = Random();
  final _commentBus = <String, StreamController<LiveComment>>{};
  final _heartBus = <String, StreamController<int>>{};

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

  /// Simulated viewer drift — numbers breathe like a real room.
  Stream<int> viewersStream(String sessionId) {
    return Stream.periodic(const Duration(seconds: 3), (tick) {
      final i = DemoData.I.lives.indexWhere((l) => l.id == sessionId);
      if (i < 0) return 0;
      final l = DemoData.I.lives[i];
      final drift = _rng.nextInt(41) - 18; // -18..+22
      final nv = max(120, l.viewers + drift);
      DemoData.I.lives[i] = l.copyWith(viewers: nv);
      return nv;
    });
  }

  Stream<LiveComment> commentStream(String sessionId) {
    _commentBus.putIfAbsent(
        sessionId, () => StreamController<LiveComment>.broadcast());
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
  }

  void sendComment(String sessionId, String text) {
    _commentBus[sessionId]?.add(LiveComment(
      userId: DemoData.I.currentUserId,
      text: text,
      isHost: false,
    ));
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
      id: 'lv_${const Uuid().v4().substring(0, 8)}',
      hostId: me,
      title: title,
      category: category,
      thumbnail: cover ?? 'assets/demo/live/live_01.png',
      viewers: 3 + _rng.nextInt(20),
      comments: const [],
      allowComments: allowComments,
      allowGuests: allowGuests,
    );
    if (_demo) {
      DemoData.I.lives.insert(0, s);
      // REAL notifications: every follower learns the host went live.
      final notifRepo = NotificationRepository(_ref);
      for (final fid in DemoData.I.followerIds(me)) {
        if (fid == me) continue;
        notifRepo.push(
          type: NotificationType.live,
          actorId: me,
          targetId: s.id,
          targetPreview: s.thumbnail,
          text: 'is live: $title',
        );
      }
      DemoData.I.logActivity('Went live', title);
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
