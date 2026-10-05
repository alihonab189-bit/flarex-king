import 'dart:async';

import 'package:flutter/foundation.dart';

import 'rz_crypto.dart';
import 'rz_node_db.dart';
import 'rz_paths.dart';

/// FLAREX NET — the Smart AI Firewall & Guardian.
///
/// Two responsibilities, both hidden from the user:
///
/// 1. FIREWALL — every link is watched. A device that floods the chain,
///    sends malformed envelopes, or fails signature checks earns strikes.
///    Three strikes inside ten minutes and the AI quarantines it: every
///    envelope from that node is dropped on sight for 30 minutes. A device
///    that tries to "eat" data (black-hole) is detected the same way —
///    its traffic never spreads beyond the reporting node.
///
/// 2. REPORT → VERIFY → BAN — reports from real users feed the guardian.
///    Two DISTINCT reporters (or one high-severity report) verify a target,
///    and a verified target is banned instantly: the ban is persisted,
///    gossiped chain-wide, and enforced at every device's intake. Banned
///    ids are dropped before their packets are even parsed.
///
/// Everything lands in the node database, so bans and quarantines survive
/// restarts and spread through the chain like every other truth.
class RzGuard {
  RzGuard._();
  static final RzGuard I = RzGuard._();

  static const _strikeWindow = Duration(minutes: 10);
  static const _strikeLimit = 3;
  static const _quarantine = Duration(minutes: 30);
  static const _floodLimit = 60; // envelopes per link per 5s

  /// node/user id → strike timestamps (ms).
  final Map<String, List<int>> _strikes = {};
  /// node/user id → quarantine expiry (ms).
  final Map<String, int> _quarantinedUntil = {};
  /// Flood bookkeeping: nodeId → [timestamps].
  final Map<String, List<int>> _flood = {};
  /// node id → TRUE when a verified ban is on file.
  final Set<String> _banned = {};

  /// Rolling guardian log, surfaced in Settings → FLAREX NET.
  final List<String> _decisions = [];
  int _reportsSeen = 0;
  int _verifiedBans = 0;
  int _drops = 0;

  static void Function(Map<String, dynamic> envelope)? _broadcastHook;

  /// Wire the chain broadcast (main.dart: RzGuard.I.wireBroadcast(...) —
  /// guard stays transport-agnostic, no import of the mesh here).
  static void wireBroadcast(void Function(Map<String, dynamic>) hook) =>
      _broadcastHook = hook;

  List<String> get decisions => List.unmodifiable(_decisions);
  int get reportsSeen => _reportsSeen;
  int get verifiedBans => _verifiedBans;
  int get drops => _drops;
  Set<String> get bannedIds => Set.unmodifiable(_banned);
  int get quarantinedCount {
    final now = DateTime.now().millisecondsSinceEpoch;
    _quarantinedUntil.removeWhere((_, until) => until < now);
    return _quarantinedUntil.length;
  }

  // ── INTAKE (called by the mesh for EVERY envelope) ────────────────────
  /// TRUE when the envelope from [fromNodeId] may be processed.
  bool allowFrom(String fromNodeId, {bool signed = true}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    // Verified bans drop before anything else happens.
    if (_banned.contains(fromNodeId)) {
      _drops++;
      return false;
    }
    final until = _quarantinedUntil[fromNodeId];
    if (until != null && until > now) {
      _drops++;
      return false;
    }
    if (until != null && until <= now) {
      _quarantinedUntil.remove(fromNodeId);
      _log('firewall: quarantine lifted for ${_short(fromNodeId)} — '
          'watching again');
    }
    // Flood guard: more than _floodLimit envelopes in 5s → strike + drop.
    final window = _flood.putIfAbsent(fromNodeId, () => []);
    window.add(now);
    while (window.isNotEmpty && now - window.first > 5000) {
      window.removeAt(0);
    }
    if (window.length > _floodLimit) {
      strike(fromNodeId, 'flood (${window.length} env/5s)');
      return false;
    }
    if (!signed) {
      // Grace for legacy peers — but unsigned traffic cannot pile up.
      if (window.length > _floodLimit ~/ 2) return false;
    }
    return true;
  }

  /// Record a firewall violation. Returns TRUE when this strike was the
  /// third inside the window → the node is now quarantined.
  bool strike(String nodeId, String why) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = _strikes.putIfAbsent(nodeId, () => []);
    list.add(now);
    while (list.isNotEmpty && now - list.first > _strikeWindow.inMilliseconds) {
      list.removeAt(0);
    }
    _log('firewall: strike ${list.length}/$_strikeLimit for '
        '${_short(nodeId)} — $why');
    if (list.length >= _strikeLimit) {
      _quarantinedUntil[nodeId] = now + _quarantine.inMilliseconds;
      list.clear();
      _log('firewall: ${_short(nodeId)} QUARANTINED for '
          '${_quarantine.inMinutes} min — chain protected');
      _persistQuarantine(nodeId);
      return true;
    }
    return false;
  }

  // ── REPORTS ───────────────────────────────────────────────────────────
  /// A user reports [targetId] (a user id) for [reason]. Reports with a
  /// high-severity reason verify on the first report; everything else
  /// verifies when two DISTINCT reporters agree. Verified → instant ban.
  Future<Map<String, dynamic>> report({
    required String targetId,
    required String reason,
    required String reporterId,
  }) async {
    _reportsSeen++;
    const severe = ['scam', 'fraud', 'impersonation', 'illegal', 'csam'];
    final severeHit =
        severe.any((s) => reason.toLowerCase().contains(s));
    final path = '${RzDbPaths.nGuardReports}/$targetId';
    final rec = (await RzNodeDB.I.get(path)) is Map
        ? Map<String, dynamic>.from(await RzNodeDB.I.get(path) as Map)
        : <String, dynamic>{};
    final reporters = Set<String>.from(
        ((rec['reporters'] as List?) ?? const []).map((e) => '$e'));
    final count = ((rec['count'] as num?)?.toInt() ?? 0) + 1;
    reporters.add(reporterId);
    final verified = severeHit || reporters.length >= 2;
    await RzNodeDB.I.put(path, {
      'count': count,
      'reporters': reporters.toList(),
      'reasons': [
        ...((rec['reasons'] as List?) ?? const []).map((e) => '$e'),
        reason,
      ].take(20),
      'verified': verified,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
    _log('report: ${_short(targetId)} "$reason"'
        '${severeHit ? " [severe]" : ""} — '
        '${reporters.length} distinct reporter(s)');
    if (verified) {
      await ban(targetId, 'verified report: $reason');
      return {
        'verified': true,
        'banned': true,
        'reporters': reporters.length,
      };
    }
    return {
      'verified': false,
      'banned': false,
      'reporters': reporters.length,
      'needed': 2 - reporters.length,
    };
  }

  /// Instant, chain-wide ban. Persisted + gossiped; every device enforces
  /// it at intake the moment the ban envelope lands.
  Future<void> ban(String id, String reason) async {
    if (_banned.contains(id)) return;
    _banned.add(id);
    _quarantinedUntil.remove(id);
    _verifiedBans++;
    await RzNodeDB.I.put('${RzDbPaths.nGuardBanned}/$id', {
      'reason': reason,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
    _log('BAN: ${_short(id)} — $reason (instant, chain-wide)');
    final env = <String, dynamic>{
      't': 'guard-ban',
      'id': id,
      'reason': reason,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
    env['sig'] = envelopeSig(env);
    _broadcastHook?.call(env);
  }

  /// Apply a ban that arrived over the chain (already trusted transport).
  Future<void> applyChainBan(String id, String reason) async {
    if (_banned.contains(id)) return;
    _banned.add(id);
    await RzNodeDB.I.put('${RzDbPaths.nGuardBanned}/$id', {
      'reason': 'chain: $reason',
      'at': DateTime.now().millisecondsSinceEpoch,
    });
    _log('BAN adopted from chain: ${_short(id)} — $reason');
  }

  bool isBanned(String id) => _banned.contains(id);

  // ── LIFECYCLE ─────────────────────────────────────────────────────────
  Future<void> load() async {
    try {
      final banned = await RzNodeDB.I.get(RzDbPaths.nGuardBanned);
      if (banned is Map) _banned.addAll(banned.keys.map((k) => '$k'));
      final quars = await RzNodeDB.I.get(RzDbPaths.nGuardQuarantine);
      if (quars is Map) {
        quars.forEach((k, v) {
          final until = v is Map ? (v['until'] as num?)?.toInt() ?? 0 : 0;
          if (until > DateTime.now().millisecondsSinceEpoch) {
            _quarantinedUntil['$k'] = until;
          }
        });
      }
      if (_banned.isNotEmpty) {
        _log('guardian online — ${_banned.length} ban(s) enforced');
      }
    } catch (e) {
      debugPrint('RzGuard.load: $e');
    }
  }

  Future<void> _persistQuarantine(String nodeId) async {
    await RzNodeDB.I.put('${RzDbPaths.nGuardQuarantine}/$nodeId', {
      'until': _quarantinedUntil[nodeId],
    });
  }

  /// Periodic decay — call from the agent cycle so stale bookkeeping dies.
  void decay() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _flood.removeWhere((_, list) {
      list.removeWhere((t) => now - t > 5000);
      return list.isEmpty;
    });
    _strikes.removeWhere((_, list) {
      list.removeWhere((t) => now - t > _strikeWindow.inMilliseconds);
      return list.isEmpty;
    });
  }

  void _log(String line) {
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    _decisions.insert(0, '$ts  $line');
    if (_decisions.length > 50) _decisions.removeLast();
  }

  String _short(String id) => id.length > 10 ? '${id.substring(0, 6)}…' : id;
}
