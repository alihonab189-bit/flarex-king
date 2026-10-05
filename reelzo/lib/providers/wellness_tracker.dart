import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo/demo_data.dart';
import '../data/repositories/notification_repository.dart';
import '../models/app_notification.dart';
import 'auth_providers.dart';

/// v4.4.0 — REAL wellness engine. Four of the six wellness controls were
/// promises with nothing behind them (daily limit, break reminder, sleep
/// reminder, quiet mode). This tracker is wired into the app heartbeat:
///  • counts today's REAL active minutes (persisted, resets daily)
///  • fires a break nudge every [breakEveryMins] minutes of continuous use
///  • fires a daily-limit notification when the limit is reached
///  • quiet mode (read from prefs) is enforced by the notification intake:
///    messages/alerts arriving during quiet hours are marked read-on-arrive
class WellnessTracker extends Notifier<WellnessState> {
  static const _minsKey = 'rz_wellness_mins_v1';
  static const _dayKey = 'rz_wellness_day_v1';
  static const _lastBreakKey = 'rz_wellness_break_v1';

  @override
  WellnessState build() {
    _restore();
    return const WellnessState(activeMinsToday: 0);
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final today = _today();
      if (p.getString(_dayKey) != today) {
        await p.setString(_dayKey, today);
        await p.setInt(_minsKey, 0);
        return;
      }
      state = WellnessState(
          activeMinsToday: p.getInt(_minsKey) ?? 0);
    } catch (_) {}
  }

  String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  /// Called once per heartbeat minute — REAL usage accounting.
  Future<void> tick() async {
    try {
      final p = await SharedPreferences.getInstance();
      final today = _today();
      if (p.getString(_dayKey) != today) {
        await p.setString(_dayKey, today);
        await p.setInt(_minsKey, 0);
        await p.setInt(_lastBreakKey, 0);
        state = const WellnessState(activeMinsToday: 0);
      }
      final mins = (p.getInt(_minsKey) ?? 0) + 1;
      await p.setInt(_minsKey, mins);
      state = WellnessState(activeMinsToday: mins);

      // v4.4.0: keys match the Wellness screen's persisted settings.
      final breakOn = p.getBool('s_breakReminder') ?? false;
      final breakEvery = breakOn ? 30 : 0; // nudge every 30 min of use
      final dailyLimit = p.getInt('s_dailyLimitMin') ?? 0;
      final lastBreak = p.getInt(_lastBreakKey) ?? 0;

      final repo = ref.read(notifRepoProvider);
      if (breakEvery > 0 && mins - lastBreak >= breakEvery) {
        await p.setInt(_lastBreakKey, mins);
        repo.push(
          type: NotificationType.reminder,
          actorId: DemoData.I.currentUserId,
          text: 'Time for a break — you have been on FLAREX for $mins minutes',
        );
      }
      if (dailyLimit > 0 && mins == dailyLimit) {
        repo.push(
          type: NotificationType.reminder,
          actorId: DemoData.I.currentUserId,
          text: 'Daily limit reached ($dailyLimit min) — consider logging off for today',
        );
      }
      ref.read(usersVersionProvider.notifier).state++;
    } catch (_) {}
  }
}

class WellnessState {
  final int activeMinsToday;
  const WellnessState({required this.activeMinsToday});
}

final wellnessTrackerProvider =
    NotifierProvider<WellnessTracker, WellnessState>(WellnessTracker.new);
