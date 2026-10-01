import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One finished call — a row of the on-device call history.
class RzCallLogEntry {
  final String convId; // thread the call belongs to
  final String peerUserId; // the other participant
  final bool isVideo;
  final bool outgoing; // true → I dialed (every call from the call screen)
  final int startedAtMs; // when the call session started
  final int secs; // connected duration

  const RzCallLogEntry({
    required this.convId,
    required this.peerUserId,
    required this.isVideo,
    required this.outgoing,
    required this.startedAtMs,
    required this.secs,
  });

  Map<String, dynamic> toJson() => {
        'convId': convId,
        'peerUserId': peerUserId,
        'isVideo': isVideo,
        'outgoing': outgoing,
        'startedAtMs': startedAtMs,
        'secs': secs,
      };

  factory RzCallLogEntry.fromJson(Map<String, dynamic> j) => RzCallLogEntry(
        convId: j['convId'] as String? ?? '',
        peerUserId: j['peerUserId'] as String? ?? '',
        isVideo: j['isVideo'] as bool? ?? false,
        outgoing: j['outgoing'] as bool? ?? true,
        startedAtMs: j['startedAtMs'] as int? ?? 0,
        secs: j['secs'] as int? ?? 0,
      );
}

/// Call history — its OWN SharedPreferences key ('rz_call_log_v1'), kept
/// newest-first and capped at 50 entries. Device-local only, like every
/// other FLAREX KING store.
class RzCallLog {
  RzCallLog._();

  static const String _key = 'rz_call_log_v1';
  static const int _cap = 50;

  /// All stored entries in insertion order (oldest → newest).
  static Future<List<RzCallLogEntry>> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null || raw.isEmpty) return [];
      return (jsonDecode(raw) as List)
          .map((e) => RzCallLogEntry.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Append an entry — newest kept first, capped at [_cap].
  static Future<void> add(RzCallLogEntry entry) async {
    try {
      final all = await load();
      final kept = [entry, ...all].take(_cap).toList();
      final p = await SharedPreferences.getInstance();
      await p.setString(
          _key, jsonEncode(kept.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  /// Newest-first history for UI surfaces (capped at [_cap]).
  static Future<List<RzCallLogEntry>> recentCalls() async {
    final all = await load();
    all.sort((a, b) => b.startedAtMs.compareTo(a.startedAtMs));
    return all.take(_cap).toList();
  }

  /// Wipes the history.
  static Future<void> clear() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_key);
    } catch (_) {}
  }
}
