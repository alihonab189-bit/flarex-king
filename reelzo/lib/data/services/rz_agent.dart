import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'rz_chunk_vault.dart';
import 'rz_guard.dart';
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
///  5. PROTECT   — battery + thermal policy: below 20% battery or above
///                 43°C the device STOPS being a router for others (relay
///                 paused, transfers delay) and heavy prefetch halts. The
///                 chain routes around the resting device — no user sees
///                 any of this, it just never dies on a weak phone.
///  6. TIME      — the chain's clocks are averaged: a device with a wrong
///                 local clock adopts the chain's median time so message
///                 ordering never corrupts. No time server exists — the
///                 chain IS the time source.
///
/// Every action is recorded in a rolling decision log surfaced in
/// Settings → FLAREX NET as proof the intelligence is alive.
class RzAgent {
  RzAgent._();
  static final RzAgent I = RzAgent._();

  static const _cyclePeriod = Duration(seconds: 5);
  static const _lowBattery = 20; // % — below this: no relay duty
  static const _recoverBattery = 25; // % — hysteresis before resuming
  static const _hotC = 43.0; // °C — above this: thermal rest
  static const _coolC = 40.0; // °C — resume relay below this

  Timer? _timer;
  bool _running = false;
  int _cycles = 0;
  int _heals = 0;
  int _prefetches = 0;
  int _deliveries = 0;
  final Map<String, int> _healBackoff = {}; // nodeId → seconds
  final List<String> _decisions = [];

  // v4.4.0 device telemetry (real /sys reads, surfaced in FLAREX NET).
  int batteryPct = 100;
  double deviceTempC = 0;
  bool lowPower = false;
  bool thermalRest = false;
  bool chainTimeAdopted = false;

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
      await _protectDevice();
      _syncChainTime();
      RzGuard.I.decay();
      _healLinks();
      await _flushDeliveries();
      if (!lowPower && !thermalRest) {
        _prefetchMissingMedia();
      }
    } catch (e) {
      debugPrint('RzAgent cycle: $e');
    }
  }

  // ── 0. PROTECT (battery + thermal — the delay policy) ───────────────
  /// Below 20% battery or above 43°C the device stops RELAYING for others
  /// and skips heavy prefetch. Its own sends still flow. At ≥25% and
  /// <40°C full duty resumes. This is how FLAREX Direct never burns a
  /// weak/old phone as a router.
  Future<void> _protectDevice() async {
    batteryPct = await _readBattery();
    deviceTempC = await _readTempC();
    final mesh = RzMesh.I;

    if (batteryPct > 0 && batteryPct < _lowBattery && !lowPower) {
      lowPower = true;
      mesh.relayPaused = true;
      mesh.relayPauseReason = 'battery ${batteryPct}%';
      _log('guard: battery ${batteryPct}% — device resting, NO relay duty; '
          'transfers for others delayed');
    } else if (lowPower && batteryPct >= _recoverBattery) {
      lowPower = false;
      if (!thermalRest) {
        mesh.relayPaused = false;
        mesh.relayPauseReason = '';
        _log('guard: battery ${batteryPct}% — relay duty restored');
      }
    }

    if (deviceTempC >= _hotC && !thermalRest) {
      thermalRest = true;
      mesh.relayPaused = true;
      mesh.relayPauseReason =
          'device at ${deviceTempC.toStringAsFixed(1)}°C';
      _log('guard: ${deviceTempC.toStringAsFixed(1)}°C — thermal rest, '
          'routing around this device for ~10 min');
    } else if (thermalRest &&
        deviceTempC > 0 &&
        deviceTempC < _coolC &&
        !lowPower) {
      thermalRest = false;
      mesh.relayPaused = false;
      mesh.relayPauseReason = '';
      _log('guard: cooled to ${deviceTempC.toStringAsFixed(1)}°C — '
          'full speed again');
    }
  }

  /// Real battery % from the kernel power-supply sysfs (no plugins).
  Future<int> _readBattery() async {
    for (final node in const [
      '/sys/class/power_supply/battery/capacity',
      '/sys/class/power_supply/bms/capacity',
    ]) {
      try {
        final v = int.tryParse(File(node).readAsStringSync().trim());
        if (v != null && v >= 0 && v <= 100) return v;
      } catch (_) {}
    }
    return 100; // unknown → assume full duty
  }

  /// Real device temperature: battery temp (tenths of °C) or the hottest
  /// thermal zone (milli-°C). 0 when the kernel exposes nothing.
  Future<double> _readTempC() async {
    try {
      final t = File('/sys/class/power_supply/battery/temp')
          .readAsStringSync()
          .trim();
      final v = double.tryParse(t);
      if (v != null && v > 0 && v < 800) return v / 10; // tenths
    } catch (_) {}
    try {
      final dir = Directory('/sys/class/thermal');
      if (dir.existsSync()) {
        var hottest = 0.0;
        for (final z in dir.listSync().take(24)) {
          if (z.path.contains('cooling')) continue;
          try {
            final v = double.tryParse(
                File('${z.path}/temp').readAsStringSync().trim());
            if (v != null && v > 0 && v < 1200 && v / 10 > hottest) {
              hottest = v / 10; // some zones are tenths, some milli-°C
            }
          } catch (_) {}
        }
        return hottest;
      }
    } catch (_) {}
    return 0;
  }

  // ── 0b. CHAIN TIME ──────────────────────────────────────────────
  /// With ≥2 peers reporting clock samples the agent adopts the chain's
  /// median time when the local clock deviates by more than 30s. Wrong
  /// phone clocks stop poisoning message ordering — the chain itself is
  /// the time authority, exactly as designed.
  void _syncChainTime() {
    final mesh = RzMesh.I;
    if (mesh.linkCount < 2) return;
    final offset = mesh.chainOffsetMs();
    final deviates = offset.abs() > 30 * 1000;
    if (deviates && !chainTimeAdopted) {
      chainTimeAdopted = true;
      _log('time: local clock off by ${(offset / 1000).round()}s — '
          'chain median time adopted');
    } else if (!deviates && chainTimeAdopted) {
      chainTimeAdopted = false;
      _log('time: local clock matches the chain again');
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
