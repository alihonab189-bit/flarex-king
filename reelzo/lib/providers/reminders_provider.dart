import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo/demo_data.dart';
import '../data/repositories/notification_repository.dart';
import '../models/app_notification.dart';
import 'auth_providers.dart';

/// v4.4.0 — REAL in-app reminders. The sports board, audio rooms and
/// wellness screens promised reminders that never existed ("Set reminder
/// & watch live" just navigated). This store persists them, the
/// RealtimeEngine heartbeat checks them every minute, and each due
/// reminder becomes a REAL notification row the user actually sees.
class RzReminder {
  final String id;
  final int fireAtMs;
  final String title;
  final String body;

  const RzReminder({
    required this.id,
    required this.fireAtMs,
    required this.title,
    required this.body,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fireAtMs': fireAtMs,
        'title': title,
        'body': body,
      };

  static RzReminder fromJson(Map<String, dynamic> j) => RzReminder(
        id: '${j['id']}',
        fireAtMs: (j['fireAtMs'] as num?)?.toInt() ?? 0,
        title: '${j['title'] ?? ''}',
        body: '${j['body'] ?? ''}',
      );
}

class RemindersNotifier extends Notifier<List<RzReminder>> {
  static const _key = 'rz_reminders_v1';

  @override
  List<RzReminder> build() {
    _restore();
    return const [];
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return;
      state = [
        for (final e in (jsonDecode(raw) as List))
          RzReminder.fromJson(Map<String, dynamic>.from(e as Map))
      ];
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode([for (final r in state) r.toJson()]));
    } catch (_) {}
  }

  /// Schedule a reminder [delayMs] from now.
  Future<void> schedule(
      {required String id,
      required int delayMs,
      required String title,
      required String body}) async {
    // Replace any older reminder with the same id (re-set reminder).
    final next = [
      ...state.where((r) => r.id != id),
      RzReminder(
          id: id,
          fireAtMs: DateTime.now().millisecondsSinceEpoch + delayMs,
          title: title,
          body: body),
    ];
    state = next;
    await _persist();
  }

  Future<void> cancel(String id) async {
    state = state.where((r) => r.id != id).toList();
    await _persist();
  }

  /// Called every minute by the heartbeat — fires everything that is due
  /// as a real notification and clears it.
  Future<void> fireDue() async {
    if (state.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final due = state.where((r) => r.fireAtMs <= now).toList();
    if (due.isEmpty) return;
    final repo = ref.read(notifRepoProvider);
    for (final r in due) {
      repo.push(
        type: NotificationType.reminder,
        actorId: DemoData.I.currentUserId,
        text: '${r.title} — ${r.body}',
      );
    }
    state = state.where((r) => r.fireAtMs > now).toList();
    await _persist();
  }
}

final remindersProvider =
    NotifierProvider<RemindersNotifier, List<RzReminder>>(
        RemindersNotifier.new);
