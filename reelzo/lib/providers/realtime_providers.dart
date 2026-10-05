import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo/demo_data.dart';
import 'settings_providers.dart';
import 'auth_providers.dart';
import 'reminders_provider.dart';
import 'wellness_tracker.dart';
import 'feed_providers.dart';

/// Friends currently online — derived from the seeded presence flags.
final onlineFriendsProvider = Provider<List<String>>((ref) {
  ref.watch(usersVersionProvider);
  final me = DemoData.I.currentUserId;
  return DemoData.I.users
      .where((u) => u.id != me && u.isOnline)
      .map((u) => u.id)
      .toList();
});

/// Heartbeat payload — tick counter + online ids for widgets that want it.
class RealtimePulse {
  final int tick;
  final int onlineCount;
  const RealtimePulse({required this.tick, required this.onlineCount});
}

/// The app heartbeat. NO fake traffic — no simulated DMs, no fabricated
/// notifications, no random presence flips. Its one REAL job: make time
/// actually pass. Every minute, every item's `minutesAgo` ages by 1 so
/// "2m ago" becomes "3m ago", stories really expire after 24h and the
/// engagement rankings change as content gets older.
final realtimeEngineProvider =
    NotifierProvider<RealtimeEngine, RealtimePulse>(RealtimeEngine.new);

class RealtimeEngine extends Notifier<RealtimePulse> {
  Timer? _t;

  @override
  RealtimePulse build() {
    ref.onDispose(() => _t?.cancel());
    _t = Timer.periodic(const Duration(minutes: 1), (_) => _ageEverything());
    return const RealtimePulse(tick: 0, onlineCount: 0);
  }

  /// Time passes — every stored timestamp ages by one real minute.
  void _ageEverything() {
    if (DemoData.I.users.isEmpty) return;
    for (var i = 0; i < DemoData.I.posts.length; i++) {
      final p = DemoData.I.posts[i];
      DemoData.I.posts[i] = p.copyWith(minutesAgo: p.minutesAgo + 1);
    }
    // Story items age → the 24h expiry in StoriesRepository really kicks in.
    for (var i = 0; i < DemoData.I.stories.length; i++) {
      final g = DemoData.I.stories[i];
      DemoData.I.stories[i] = g.copyWith(items: [
        for (final s in g.items) s.copyWith(minutesAgo: s.minutesAgo + 1)
      ]);
    }
    for (var i = 0; i < DemoData.I.notifications.length; i++) {
      final n = DemoData.I.notifications[i];
      DemoData.I.notifications[i] = n.copyWith(minutesAgo: n.minutesAgo + 1);
    }
    final cm = DemoData.I.commentsByPost;
    for (final key in cm.keys.toList()) {
      cm[key] = [
        for (final c in cm[key]!) c.copyWith(minutesAgo: c.minutesAgo + 1)
      ];
    }
    for (var i = 0; i < DemoData.I.conversations.length; i++) {
      final c = DemoData.I.conversations[i];
      DemoData.I.conversations[i] = c.copyWith(messages: [
        for (final m in c.messages) m.copyWith(minutesAgo: m.minutesAgo + 1)
      ]);
    }
    // v4.4.0: due reminders (sports matches, rooms, wellness) become
    // REAL notifications on this heartbeat.
    ref.read(remindersProvider.notifier).fireDue();
    // v4.4.0: REAL wellness accounting (active minutes, break nudges,
    // daily limit notifications).
    unawaited(ref.read(wellnessTrackerProvider.notifier).tick());
    // Refresh everything that renders timestamps or expiry.
    ref.read(usersVersionProvider.notifier).state++;
    ref.read(feedProvider.notifier).refresh();
    state = RealtimePulse(
      tick: state.tick + 1,
      onlineCount: DemoData.I.users
          .where((u) => u.id != DemoData.I.currentUserId && u.isOnline)
          .length,
    );
  }
}
