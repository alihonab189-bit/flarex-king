import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/services/rz_agent.dart';
import '../../data/services/rz_chunk_vault.dart';
import '../../data/services/rz_guard.dart';
import '../../data/services/rz_id.dart';
import '../../data/services/rz_mesh.dart';
import '../../data/services/rz_router.dart';
import '../../data/services/rz_status.dart';
import '../../data/services/rz_vault.dart';
import '../../core/router/app_router.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/common.dart';

/// FLAREX NET hub — the live control room of the offline mesh:
///  • your permanent 16-digit node address
///  • discovered peers + direct links with real measured latency
///  • the 3GB chunk vault (usage, chunks, manifests)
///  • the smart router (DIRECT / RELAY / QUEUE decisions, path stats)
class NetHubScreen extends ConsumerStatefulWidget {
  const NetHubScreen({super.key});

  @override
  ConsumerState<NetHubScreen> createState() => _NetHubScreenState();
}

class _NetHubScreenState extends ConsumerState<NetHubScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider);
    final nodeId = me.id.isNotEmpty ? me.id : (RzVault.I.nodeId ?? '');
    final mesh = RzMesh.I;
    final router = RzRouter.I;
    final vault = RzChunkVault.I;
    final agent = RzAgent.I;
    final guard = RzGuard.I;
    final peers = mesh.peerList;
    final transport = RzStatus.I.transportLabel.isEmpty
        ? 'Auto (WiFi/Data)'
        : RzStatus.I.transportLabel;

    return Scaffold(
      backgroundColor: RzColors.background,
      appBar: AppBar(
        backgroundColor: RzColors.background,
        foregroundColor: RzColors.textPrimary,
        title: const Text('FLAREX NET',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4)),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_link_rounded),
            tooltip: 'Add peer by IP',
            onPressed: () => _addPeerDialog(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── NODE ADDRESS ────────────────────────────────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: RzColors.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.badge_outlined,
                          color: RzColors.accent, size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Text('MY NODE ADDRESS',
                        style: TextStyle(
                            color: RzColors.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4)),
                    const Spacer(),
                    Text(mesh.started ? 'MESH ON' : 'MESH OFF',
                        style: TextStyle(
                            color: mesh.started
                                ? const Color(0xFF4ADE80)
                                : RzColors.textTertiary,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1)),
                  ],
                ),
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: nodeId));
                    snackbar(context, '16-digit address copied');
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        vertical: 14, horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D1A2B),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: RzColors.accent.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      RzId.pretty(nodeId),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: RzColors.textPrimary,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.6),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tap to copy · this number is your identity across the chain. Chats, follows and calls route to it — it rides YOUR internet connection, no third-party server.',
                  style: TextStyle(
                      color: RzColors.textTertiary, fontSize: 11, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── v4.6.0 INTERNET TRANSPORT ────────────────────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.travel_explore_rounded,
                        color: Color(0xFF4ADE80), size: 19),
                    const SizedBox(width: 8),
                    const Text('INTERNET TRANSPORT',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1)),
                    const Spacer(),
                    Text(mesh.internetLinkCount > 0 ? 'ROUTED ON' : 'RIDING NET',
                        style: TextStyle(
                            color: mesh.internetLinkCount > 0
                                ? const Color(0xFF4ADE80)
                                : RzColors.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _Stat(label: 'YOUR PIPES', value: transport),
                    _Stat(
                        label: 'CHAIN SPEED',
                        value: _fmtSpeed(mesh.throughputBps)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _Stat(
                        label: 'LIVE LINKS',
                        value:
                            '${mesh.linkCount} (${mesh.internetLinkCount} net)'),
                    _Stat(
                        label: 'GRID POOL',
                        value:
                            '${_fmtBytes(mesh.poolQuotaBytes)} / ${mesh.gridDevices} dev'),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'FLAREX Direct cholche apnar internet connection er upor diye — WiFi ar Mobile Data dutoi bebohar hoy. Prottek user tar nijer 3GB vault diye chain er storage grid shajiye rakhe.',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 10.5,
                      height: 1.5),
                ),
                const SizedBox(height: 6),
                const Text(
                  'আপনার Data শেষ হবে না — এটা FLAREX Direct, Internet Pack না।',
                  style: TextStyle(
                      color: RzColors.accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── MESH PEERS ──────────────────────────────────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.hub_outlined,
                        color: RzColors.accent, size: 19),
                    const SizedBox(width: 8),
                    Text('MESH PEERS  ·  ${peers.length} found  ·  '
                        '${mesh.linkCount} linked',
                        style: const TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                  ],
                ),
                const SizedBox(height: 10),
                if (peers.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      'No peers on this network yet.\n\n'
                      'FLAREX KING discovers every nearby device running the app — same Wi-Fi or your own hotspot, ZERO internet needed. Install FLAREX on a second phone, join the same Wi-Fi/hotspot, and it appears here within seconds.',
                      style: TextStyle(
                          color: RzColors.textTertiary,
                          fontSize: 12, height: 1.5),
                    ),
                  )
                else
                  ...peers.take(12).map((p) {
                    final linked = p.linked;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: linked
                                  ? const Color(0xFF4ADE80)
                                  : RzColors.textTertiary
                                      .withValues(alpha: 0.5),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        p.name.isEmpty
                                            ? 'FLAREX peer ${p.nodeId.substring(p.nodeId.length - 4)}'
                                            : p.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: RzColors.textPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    // v4.4.0 — FLAREX BOX: tower-grade relay
                                    // (solar FLAREX Box deployments).
                                    if (p.isBox) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: RzColors.accent
                                              .withValues(alpha: 0.15),
                                          borderRadius:
                                              BorderRadius.circular(100),
                                        ),
                                        child: Text('BOX',
                                            style: TextStyle(
                                                color: RzColors.accent,
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 0.8)),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  '${RzId.pretty(p.nodeId)}  ·  ${p.ip}',
                                  style: TextStyle(
                                      color: RzColors.textTertiary,
                                      fontSize: 10.5),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            linked
                                ? (p.rttMs > 0 ? '${p.rttMs}ms' : 'linked')
                                : 'seen',
                            style: TextStyle(
                                color: linked
                                    ? const Color(0xFF4ADE80)
                                    : RzColors.textTertiary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── SMART ROUTER ────────────────────────────────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.alt_route_rounded,
                        color: RzColors.accent, size: 19),
                    const SizedBox(width: 8),
                    const Text('SMART AI ROUTER',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                    const Spacer(),
                    Text(
                        'DIRECT ${router.routedDirect} · RELAY ${router.routedRelay} · QUEUE ${router.queued}',
                        style: TextStyle(
                            color: RzColors.textTertiary, fontSize: 10.5)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _Stat(label: 'Avg latency',
                        value: router.avgLatencyMs == 0
                            ? '—'
                            : '${router.avgLatencyMs.round()}ms'),
                    _Stat(label: 'Delivered',
                        value: '${router.delivered}'),
                    _Stat(label: 'Queued now',
                        value: '${router.queueDepth}'),
                    _Stat(label: 'Known nodes',
                        value: '${router.knownNodeCount}'),
                  ],
                ),
                if (router.decisions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ...router.decisions.take(5).map((d) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: d.kind == RouteKind.direct
                                    ? const Color(0xFF4ADE80)
                                        .withValues(alpha: 0.15)
                                    : d.kind == RouteKind.relay
                                        ? RzColors.accent
                                            .withValues(alpha: 0.15)
                                        : Colors.orange
                                            .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(d.kindLabel,
                                  style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: d.kind == RouteKind.direct
                                          ? const Color(0xFF4ADE80)
                                          : d.kind == RouteKind.relay
                                              ? RzColors.accent
                                              : Colors.orange)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(d.reason,
                                  style: TextStyle(
                                      color: RzColors.textSecondary,
                                      fontSize: 11)),
                            ),
                          ],
                        ),
                      )),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── SMART AI AGENT ──────────────────────────────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.psychology_alt_outlined,
                        color: RzColors.accent, size: 19),
                    const SizedBox(width: 8),
                    const Text('SMART AI AGENT',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                    const Spacer(),
                    Text(agent.running ? 'ACTIVE' : 'STANDBY',
                        style: TextStyle(
                            color: agent.running
                                ? const Color(0xFF4ADE80)
                                : RzColors.textTertiary,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _agentStat('CYCLES', '${agent.cycles}'),
                    const SizedBox(width: 18),
                    _agentStat('HEALS', '${agent.heals}'),
                    const SizedBox(width: 18),
                    _agentStat('PREFETCH', '${agent.prefetches}'),
                    const SizedBox(width: 18),
                    _agentStat('DELIVERED', '${agent.deliveries}'),
                  ],
                ),
                const SizedBox(height: 12),
                if (agent.decisions.isEmpty)
                  Text(
                    'The agent watches every link, repairs the chain, prefetches media before you open it and reroutes around slow paths — automatically.',
                    style: TextStyle(
                        color: RzColors.textTertiary,
                        fontSize: 11, height: 1.45),
                  )
                else
                  ...agent.decisions.take(4).map((d) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(d,
                            style: TextStyle(
                                color: RzColors.textTertiary,
                                fontSize: 10.5,
                                height: 1.4,
                                fontFamily: 'monospace')),
                      )),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── v4.4.0 GUARD & AGENT TELEMETRY ──────────────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.health_and_safety_outlined,
                        color: RzColors.accent, size: 19),
                    const SizedBox(width: 8),
                    const Text('GUARD & DEVICE',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                    const Spacer(),
                    if (mesh.relayPaused)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: RzColors.warning.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text('RELAY RESTING',
                            style: TextStyle(
                                color: RzColors.warning,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8)),
                      )
                    else
                      Text('FULL DUTY',
                          style: TextStyle(
                              color: RzColors.accent,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _agentStat('BATTERY', '${agent.batteryPct}%'),
                    const SizedBox(width: 18),
                    _agentStat('TEMP',
                        agent.deviceTempC > 0
                            ? '${agent.deviceTempC.toStringAsFixed(0)}°C'
                            : '—'),
                    const SizedBox(width: 18),
                    _agentStat(
                        'CHAIN TIME',
                        agent.chainTimeAdopted ? 'SYNCED' : 'LOCAL'),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  mesh.relayPaused
                      ? 'The agent paused relay duty (${mesh.relayPauseReason}) — your own traffic flows, the chain routes around this device until it recovers.'
                      : 'Battery ≥ 20% and temperatures normal — this device serves the chain at full power. Below 20% or above 43°C the agent rests it automatically.',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 11, height: 1.45),
                ),
                const SizedBox(height: 12),
                Text('SMART AI FIREWALL',
                    style: TextStyle(
                        color: RzColors.textSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _agentStat('BANS', '${guard.bannedIds.length}'),
                    const SizedBox(width: 18),
                    _agentStat('QUARANTINE', '${guard.quarantinedCount}'),
                    const SizedBox(width: 18),
                    _agentStat('LOOP DROPS', '${mesh.loopDrops}'),
                  ],
                ),
                const SizedBox(height: 8),
                if (guard.decisions.isEmpty)
                  Text(
                    'The firewall drops banned/quarantined nodes on sight, counts strikes against flooders and verifies reports — 2 distinct reporters (or 1 severe) ban instantly, chain-wide.',
                    style: TextStyle(
                        color: RzColors.textTertiary,
                        fontSize: 11, height: 1.45),
                  )
                else
                  ...guard.decisions.take(3).map((d) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(d,
                            style: TextStyle(
                                color: RzColors.textTertiary,
                                fontSize: 10.5,
                                height: 1.4,
                                fontFamily: 'monospace')),
                      )),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── FLAREX STORAGE GRID ─────────────────────────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.dns_outlined,
                        color: RzColors.accent, size: 19),
                    const SizedBox(width: 8),
                    const Text('FLAREX STORAGE GRID',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                    const Spacer(),
                    Text('${mesh.gridDevices} DEVICES',
                        style: const TextStyle(
                            color: RzColors.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1)),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  _fmtGb(mesh.poolQuotaBytes),
                  style: const TextStyle(
                      color: RzColors.textPrimary,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5),
                ),
                Text(
                  'combined pool · ${_fmtGb(mesh.poolUsedBytes)} in use. Every device contributes its own vault (yours: ${(vault.quotaBytes / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB) — the more users join, the bigger the network becomes.',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 11, height: 1.45),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _agentStat('LIVE SPEED',
                        '${(mesh.throughputBps / (1024 * 1024)).toStringAsFixed(1)} MB/s'),
                    const SizedBox(width: 18),
                    _agentStat('SENT', _fmtSize(mesh.bytesOut)),
                    const SizedBox(width: 18),
                    _agentStat('RECEIVED', _fmtSize(mesh.bytesIn)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── 3GB VAULT ───────────────────────────────────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.inventory_2_outlined,
                        color: RzColors.accent, size: 19),
                    const SizedBox(width: 8),
                    const Text('MEDIA VAULT',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                    const Spacer(),
                    Text(
                        '${(vault.usedBytes / (1024 * 1024)).toStringAsFixed(1)}MB / ${(vault.quotaBytes / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB',
                        style: TextStyle(
                            color: RzColors.textTertiary, fontSize: 10.5)),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: vault.fill.clamp(0.0, 1.0),
                    minHeight: 9,
                    backgroundColor: RzColors.surfaceHigh,
                    valueColor:
                        const AlwaysStoppedAnimation(RzColors.accent),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${vault.chunkCount} chunks · ${vault.manifestCount} media manifests · 1MB SHA-256 verified pieces. Reels you publish are split into chunks here; peers pull the exact chunks they are missing over the mesh.',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 11, height: 1.45),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () async {
                        await RzChunkVault.I.clearCache();
                        if (mounted) {
                          snackbar(context, 'Playback cache cleared');
                        }
                      },
                      child: const Text('Clear cache',
                          style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: () => _quotaDialog(context),
                      child: const Text('Vault size',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'FLAREX NET v4.2 — no Firebase, no servers, no internet. '
            'Your database, your vault, your mesh, your AI agent.',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: RzColors.textTertiary,
                fontSize: 10.5,
                fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }

  // ── v4.2.0 panel helpers ────────────────────────────────────────────
  Widget _agentStat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: const TextStyle(
                  color: RzColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w900)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(
                  color: RzColors.textTertiary,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1)),
        ],
      );

  String _fmtGb(int bytes) {
    final gb = bytes / (1024 * 1024 * 1024);
    if (gb >= 100) return '${gb.toStringAsFixed(0)} GB';
    if (gb >= 1) return '${gb.toStringAsFixed(1)} GB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
  }

  String _fmtSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)}KB';
    return '${bytes}B';
  }

  // ── v4.6.0 formatting helpers ──────────────────────────────────────────
  String _fmtSpeed(double bps) {
    if (bps <= 0) return '—';
    if (bps < 1024) return '${bps.round()} B/s';
    if (bps < 1024 * 1024) return '${(bps / 1024).toStringAsFixed(1)} KB/s';
    return '${(bps / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }

  String _fmtBytes(int b) {
    if (b < 1024 * 1024) return '${(b / 1024).round()} KB';
    if (b < 1024 * 1024 * 1024) return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  Future<void> _addPeerDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14121F),
        title: const Text('Add peer by IP',
            style: TextStyle(
                color: RzColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w900)),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: RzColors.textPrimary),
          decoration: const InputDecoration(
              hintText: '192.168.0.42',
              hintStyle: TextStyle(color: RzColors.textTertiary)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child:
                  const Text('Cancel', style: TextStyle(color: RzColors.textTertiary))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: RzColors.accent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Connect',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await RzMesh.I.addManualPeer(ctrl.text.trim());
      if (mounted) snackbar(context, 'Connecting to ${ctrl.text.trim()}…');
    }
  }

  Future<void> _quotaDialog(BuildContext context) async {
    final ok = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: const Color(0xFF14121F),
        title: const Text('Vault size',
            style: TextStyle(
                color: RzColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w900)),
        children: [
          for (final gb in [1, 2, 3, 4, 6, 8])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, gb),
              child: Text('$gb GB',
                  style: TextStyle(
                      color: gb == (RzChunkVault.I.quotaBytes /
                              (1024 * 1024 * 1024)).round()
                          ? RzColors.accent
                          : RzColors.textPrimary,
                      fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
    if (ok != null) {
      await RzChunkVault.I.setQuota(ok * 1024 * 1024 * 1024);
      if (mounted) snackbar(context, 'Vault set to $ok GB');
    }
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: RzColors.stroke),
      ),
      child: child,
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          color: RzColors.surfaceHigh,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(
                    color: RzColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    color: RzColors.textTertiary, fontSize: 9)),
          ],
        ),
      ),
    );
  }
}
