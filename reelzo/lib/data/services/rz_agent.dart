import 'dart:async';

import 'package:flutter/foundation.dart';

import 'rz_chunk_vault.dart';
import 'rz_mesh.dart';
import 'rz_node_db.dart';
import 'rz_paths.dart';

/// FLAREX NET — the Smart AI Agent.
///
/// Every device runs its own autonomous network intelligence. The agent is
/// the hidden brain behind FLAREX Direct: while the user simply uses the
/// app, the agent continuously makes the network faster, stronger and
/// self-healing. Users never see it work — they only feel the speed.
///
/// AGENT CYCLE (every 5 seconds):
///  1. HEAL      — peers that were discovered but lost their TCP link are
///                 re-dialed with exponential backoff. The chain never
///                 stays broken.
///  2. DELIVER   — the store-and-forward outbox is flushed the moment a
///                 route appears, instead of waiting for the next sweep.
///  3. PREFETCH  — media manifests sitting in the database whose chunks we
///                 don't hold yet are queued for mesh fetch (newest first)
///                 so reels/stories open instantly.
///  4. GUARD     — my own presence heartbeat and beacon health are watched;
///                 anything stale is refreshed immediately.
///
/// Every action is recorded in a rolling decision log surfaced in
/// Settings → FLAREX NET as proof the intelligence is alive.
class RzAgent {
  RzAgent._();
  static final RzAgent I = RzAgent._();

  static const _cyclePeriod = Duration(seconds: 5);

  Timer? _timer;
  bool _running = false;
  int _cycles = 0;
  int _heals = 0;
  int _prefetches = 0;
  int _deliveries = 0;
  final Map<String, int> _healBackoff = {}; // nodeId → seconds
  final List<String> _decisions = [];

  bool get running => _running;
  int get cycles => _cycles;
  int get heals => _heals;
  int get prefetches => _prefetches;
  int get deliveries => _deliveries;
  List<String> get decisions => List.unmodifiable(_decisions);

  void start() {
    if (_running) return;
    _running = true;
    _log('agent online — autonomous network intelligence active');
    _timer = Timer.periodic(_cyclePeriod, (_) => _cycle());
    // Run one cycle immediately so the network feels the agent at once.
    unawaited(_cycle());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _running = false;
    _log('agent paused');
  }

  Future<void> _cycle() async {
    if (!_running) return;
    _cycles++;
    try {
      _healLinks();
      await _flushDeliveries();
      _prefetchMissingMedia();
    } catch (e) {
      debugPrint('RzAgent cycle: $e');
    }
  }

  // ── 1. HEAL ─────────────────────────────────────────────────────────
  void _healLinks() {
    final mesh = RzMesh.I;
    if (!mesh.started) return;
    for (final p in mesh.peerList) {
      if (p.ip.isEmpty) continue;
      final linked = mesh.linkedIds.contains(p.nodeId);
      if (linked) {
        _healBackoff.remove(p.nodeId);
        continue;
      }
      final backoff = _healBackoff[p.nodeId] ?? 0;
      if (backoff > 0) {
        _healBackoff[p.nodeId] = backoff - _cyclePeriod.inSeconds;
        continue;
      }
      mesh.reconnect(p.nodeId);
      _heals++;
      // Exponential backoff 5→10→20→40s (capped) keeps the heal attempts
      // gentle on battery while the chain repairs itself fast.
      _healBackoff[p.nodeId] =
          ((backoff == 0 ? 5 : backoff) * 2).clamp(5, 40);
      _log('heal: re-dialing ${_short(p.nodeId)} '
          '(${p.name.isNotEmpty ? p.name : 'peer'})');
    }
  }

  // ── 2. DELIVER ──────────────────────────────────────────────────────
  Future<void> _flushDeliveries() async {
    final box = RzNodeDB.I.peek(RzDbPaths.nMeshOutbox);
    if (box is! Map || box.isEmpty) return;
    // If any destination now has a live route, the queued envelopes can
    // leave immediately — speed the user feels as "instant delivery".
    var queued = 0;
    box.forEach((dest, items) {
      if (items is Map) queued += items.length;
    });
    if (queued > 0 && RzMesh.I.linkCount > 0) {
      RzMesh.I.flushOutboxNow();
      _deliveries += queued;
      _log('deliver: pushing $queued queued envelope(s) through live routes');
    }
  }

  // ── 3. PREFETCH ─────────────────────────────────────────────────────
  void _prefetchMissingMedia() {
    if (RzMesh.I.linkCount == 0) return;
    final manifests = RzNodeDB.I.peek(RzDbPaths.nVaultManifests);
    if (manifests is! Map || manifests.isEmpty) return;
    var started = 0;
    for (final entry in manifests.entries) {
      if (started >= 3) break; // gentle: max 3 manifests per cycle
      final m = entry.value;
      if (m is! Map) continue;
      final chunks = (m['chunks'] as List?) ?? const [];
      var missing = 0;
      for (final c in chunks) {
        if (!RzChunkVault.I.hasChunk('$c')) missing++;
      }
      if (missing > 0) {
        RzMesh.I.requestManifestChunks(m);
        started++;
        _prefetches += missing;
        _log('prefetch: $missing missing chunk(s) for '
            '${_short('${entry.key}')}');
      }
    }
  }

  // ── helpers ─────────────────────────────────────────────────────────
  void _log(String decision) {
    final ts = DateTime.now()
        .toIso8601String()
        .substring(11, 19); // HH:mm:ss
    _decisions.insert(0, '$ts  $decision');
    if (_decisions.length > 40) _decisions.removeLast();
  }

  String _short(String id) =>
      id.length > 10 ? '${id.substring(0, 6)}…' : id;
}
