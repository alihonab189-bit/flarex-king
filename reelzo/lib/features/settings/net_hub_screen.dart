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
import '../../data/services/rz_node_db.dart';
import '../../data/services/rz_paths.dart';
import '../../data/services/rz_referral.dart';
import '../../data/services/rz_router.dart';
import '../../data/services/rz_status.dart';
import '../../data/services/rz_vault.dart';
import '../../core/router/app_router.dart';
import '../../core/utils/rz_razorpay.dart';
import '../../core/utils/rz_toast.dart';
import '../../core/utils/rz_upi.dart';
import 'package:share_plus/share_plus.dart';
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
  String _gateway = '…';
  int _earned = 0; // v4.7.2 — referral bonuses paid to this account

  @override
  void initState() {
    super.initState();
    _loadGateway();
    _loadEarned();
    _tick = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadEarned() async {
    final n = await RzReferral.I.earnedCount();
    if (mounted) setState(() => _earned = n);
  }

  /// v4.6.5 — the payment surface tells the truth about which gateway is
  /// live: Razorpay when the owner configured keys, UPI intent otherwise.
  Future<void> _loadGateway() async {
    final k = await RzRazorpay.keyId();
    if (!mounted) return;
    setState(() {
      _gateway = RzRazorpay.isValidKeyId(k) ? 'Razorpay' : 'UPI intent';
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
                // v4.6.3 REAL RESERVE state — the 3GB claim is only shown
                // when the pool file actually holds the bytes on disk.
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: vault.isProvisioned
                        ? RzColors.success.withValues(alpha: 0.08)
                        : RzColors.surfaceHigh.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        vault.isProvisioned
                            ? Icons.verified_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 16,
                        color: vault.isProvisioned
                            ? RzColors.success
                            : RzColors.textTertiary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          vault.isProvisioned
                              ? 'RESERVED — ${(vault.provisionedBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)}GB committed to this device for the FLAREX grid (verified bytes on disk)'
                              : 'Reserve not provisioned — vault grows only as you use it. Provision the full quota so the grid always has room.',
                          style: TextStyle(
                              color: vault.isProvisioned
                                  ? RzColors.success
                                  : RzColors.textTertiary,
                              fontSize: 10.5,
                              height: 1.4,
                              fontWeight: vault.isProvisioned
                                  ? FontWeight.w700
                                  : FontWeight.w400),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    // v4.7.1 — the "Clear cache" button is REMOVED (user
                    // directive: it must not exist here). Playback cache
                    // is managed by the engine; nothing here deletes media.
                    OutlinedButton(
                      onPressed: () => _quotaDialog(context),
                      child: const Text('Vault size',
                          style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 10),
                    if (!vault.isProvisioned)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: RzColors.accent,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 14)),
                        onPressed:
                            vault.provisioning ? null : _provisionVault,
                        icon: const Icon(Icons.sd_card_rounded, size: 15),
                        label: Text(
                            vault.provisioning
                                ? 'Reserving…'
                                : 'Reserve ${(vault.quotaBytes / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB',
                            style: const TextStyle(fontSize: 12)),
                      )
                    else
                      OutlinedButton(
                        onPressed: _releaseVault,
                        child: const Text('Release reserve',
                            style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── STORAGE PLAN (₹60/3GB — the FLAREX rate card) ───────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.savings_outlined,
                        color: RzColors.accent, size: 19),
                    const SizedBox(width: 8),
                    const Text('STORAGE PLAN',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: RzColors.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text('₹60 / 3GB',
                          style: TextStyle(
                              color: RzColors.accent,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Every user gets 3GB FREE — that is your vault and your contribution to the storage grid. Need more? Top up in ₹60 blocks of 3GB, Jio style: no contract, no hidden fee, the space stays yours until you release it.',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 11, height: 1.45),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _agentStat('YOUR QUOTA',
                        '${(vault.quotaBytes / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB'),
                    const SizedBox(width: 18),
                    _agentStat('FREE BASE', '3GB'),
                    const SizedBox(width: 18),
                    _agentStat('TOP-UP', '₹60 / +3GB'),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: RzColors.accent,
                      padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: _topUpPlan,
                  icon: const Icon(Icons.add_card_rounded, size: 16),
                  label: const Text('Top up +3GB · ₹60',
                      style: TextStyle(fontSize: 12.5)),
                ),
                const SizedBox(height: 8),
                Text(
                  'Gateway: $_gateway — Razorpay checkout runs cards, UPI, '
                  'wallets and netbanking inside the app; UPI intent hands '
                  'over to your UPI app.',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 10.5, height: 1.4),
                ),
                const SizedBox(height: 8),
                Text(
                  'আপনার প্রথম 3GB সবসময় ফ্রি — FLAREX Direct কখনো আপনার storage ছাড়া কাজ করে না।',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 10.5, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── INVITE & EARN (v4.7.2 — Jio-style growth, mesh-verified) ──
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: RzColors.success.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.card_giftcard_rounded,
                          color: RzColors.success, size: 18),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text('INVITE & EARN +1GB',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: RzColors.textPrimary)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: RzColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text('$_earned / ${RzReferral.capPerInviter} claimed',
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: RzColors.textSecondary)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // MY CODE — the FLAREX Number IS the invite code.
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: RzColors.surface,
                    borderRadius: BorderRadius.circular(RzTheme.rMd),
                    border: Border.all(color: RzColors.stroke),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('MY INVITE CODE',
                                style: TextStyle(
                                    fontFamily: ReelzoTheme.fontFamily,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1,
                                    color: RzColors.textTertiary)),
                            const SizedBox(height: 3),
                            Text(
                              nodeId.length >= 16
                                  ? RzId.pretty(nodeId)
                                  : (nodeId.isEmpty ? '—' : nodeId),
                              style: const TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.2,
                                  color: RzColors.textPrimary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: nodeId));
                          rzToast('Invite code copied — bondhu ke pathan');
                        },
                        icon: const Icon(Icons.copy_rounded,
                            size: 18, color: RzColors.accent),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: RzColors.success,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(RzTheme.rMd)),
                    ),
                    onPressed: nodeId.isEmpty
                        ? null
                        : () async {
                            await Clipboard.setData(
                                ClipboardData(text: nodeId));
                            await Share.share(
                              'FLAREX KING e join koro — $nodeId eta amar '
                              'invite code. Signup e code ta dile amar '
                              '+1GB vault space pabo, app ta tomando '
                              'FLAREX Direct mesh e cholbe — na net lagbe, '
                              'na server.',
                              subject: 'FLAREX KING invite',
                            );
                            _loadEarned();
                          },
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: const Text('Share invite — bondhu join korle +1GB',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Bondhu apnar code diye signup korle tar device theke '
                  'mesh-verified claim ashbe — tokhoni apnar vault +1GB '
                  'bere jabe (5TB ceiling porjonto). Claim chain-hash diye '
                  'verify hoy; ek number ekbar-i pay kore, 20 jon cap — '
                  'kono server nai, tai claim ashle-i SHOTHO bonus.',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 10.5, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── FLAREX BOX NETWORK (solar mini-towers) ───────────────────
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.cell_tower_rounded,
                        color: RzColors.accent, size: 19),
                    const SizedBox(width: 8),
                    const Text('FLAREX BOX NETWORK',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                    const Spacer(),
                    Text(
                        '${mesh.peerList.where((p) => p.isBox).length} boxes live',
                        style: TextStyle(
                            color: RzColors.textTertiary, fontSize: 10.5)),
                  ],
                ),
                const SizedBox(height: 12),
                _boxPhase(
                  '1',
                  'Phone-to-phone chain',
                  'LIVE',
                  'Your phone IS the network — every linked device relays for the others.',
                  live: true,
                ),
                const SizedBox(height: 8),
                _boxPhase(
                  '2',
                  'Solar FLAREX Boxes',
                  'ROLLING OUT',
                  'Solar-powered mini-towers in villages & towns — the chain stays alive while phones sleep. Boxes announced on the mesh become preferred relays automatically.',
                ),
                const SizedBox(height: 8),
                _boxPhase(
                  '3',
                  'Full coverage',
                  'PLANNED',
                  'Every union, every district — one grid, no third-party server, gradually like Jio built its towers.',
                ),
                const SizedBox(height: 10),
                Text(
                  mesh.thisDeviceIsBox
                      ? 'This device runs as a FLAREX Box — preferred relay of your chain.'
                      : 'FLAREX Box solar tower — current nei, tobuo chain cholte thakbe. Phone-gulo ekta arekta relays.',
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 10.5,
                      fontStyle: FontStyle.italic,
                      height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // v4.7.0 REAL TRANSPORT SPLIT — proof of where the bytes travel:
          // FLAREX Direct is a LOCAL mesh first; the internet is the
          // fallback door. Counters are measured on the real sockets.
          _transportStrip(mesh),
          const SizedBox(height: 20),
          Text(
            'FLAREX NET v4.7 — no Firebase, no servers. '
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

  /// v4.7.0 — LAN mesh vs internet fallback, live from the link layer.
  Widget _transportStrip(RzMesh mesh) {
    String mb(int b) => b >= 1024 * 1024
        ? '${(b / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(b / 1024).toStringAsFixed(0)} KB';
    final lanLinks = mesh.linkCount - mesh.internetLinkCount;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RzColors.surfaceHigh),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.lan_rounded,
                size: 15, color: RzColors.accent),
            const SizedBox(width: 6),
            Text('TRANSPORT — LAN FIRST',
                style: TextStyle(
                    color: RzColors.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1)),
          ]),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _agentStat('LAN MESH',
                    '$lanLinks links · ${mb(mesh.bytesLanOut)}'),
              ),
              Expanded(
                child: _agentStat('INTERNET FALLBACK',
                    '${mesh.internetLinkCount} links · ${mb(mesh.bytesWanOut)}'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Heavy media (reels, songs, stories) rides same-room WiFi links '
            'first; the internet carries traffic only when no local link exists.',
            style: TextStyle(
                color: RzColors.textTertiary, fontSize: 10, height: 1.35),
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

  // ── v4.6.3 REAL RESERVE helpers ─────────────────────────────────────
  /// Reserve the full vault quota with a live progress dialog. The pool
  /// write is verified byte-for-byte before success is claimed.
  Future<void> _provisionVault() async {
    final vault = RzChunkVault.I;
    final progress = ValueNotifier<double>(
        vault.quotaBytes > 0 ? vault.provisionedBytes / vault.quotaBytes : 0);
    final dialogCtx = context;
    unawaited(showDialog(
      context: dialogCtx,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: const Color(0xFF14121F),
          title: const Text('Reserving vault',
              style: TextStyle(
                  color: RzColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w900)),
          content: ValueListenableBuilder<double>(
            valueListenable: progress,
            builder: (_, p, __) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: p.clamp(0.0, 1.0),
                    minHeight: 9,
                    backgroundColor: RzColors.surfaceHigh,
                    valueColor:
                        const AlwaysStoppedAnimation(RzColors.accent),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${(p * (vault.quotaBytes / (1024 * 1024 * 1024))).toStringAsFixed(2)} / ${(vault.quotaBytes / (1024 * 1024 * 1024)).toStringAsFixed(0)} GB committed — real bytes on your device, verified when it lands.',
                  style: const TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 11.5,
                      height: 1.45),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    try {
      await vault.provision(onProgress: (p) => progress.value = p);
      if (mounted) {
        Navigator.of(dialogCtx, rootNavigator: true).pop();
        snackbar(dialogCtx,
            'Vault reserved — ${(vault.provisionedBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)}GB committed on this device');
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(dialogCtx, rootNavigator: true).pop();
        snackbar(dialogCtx,
            RzChunkVault.lastProvisionError ?? 'Reserve failed — try again',
            error: true);
      }
    }
    progress.dispose();
  }

  /// Give the reserved space back, with an honest confirmation.
  Future<void> _releaseVault() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14121F),
        title: const Text('Release vault reserve?',
            style: TextStyle(
                color: RzColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w900)),
        content: const Text(
          'The reserved space goes back to your phone. Your chunks and media stay — but the grid can no longer count this device for the full quota, and future reels from peers may not have room.',
          style: TextStyle(
              color: RzColors.textTertiary, fontSize: 12.5, height: 1.5),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep reserve',
                  style: TextStyle(color: RzColors.textTertiary))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: RzColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Release'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await RzChunkVault.I.releasePool();
      if (mounted) snackbar(context, 'Reserve released — space returned');
    }
  }

  // ── v4.6.3 STORAGE PLAN helpers ─────────────────────────────────────
  /// ₹60 → +3GB quota. v4.6.5: Razorpay checkout FIRST (real in-app
  /// gateway — cards/UPI/wallets/netbanking), the UPI intent path stays
  /// as the fallback. Honest at every step: a signature-mismatch result
  /// credits NOTHING, and no receipt is written unless the gateway
  /// actually confirmed a payment.
  Future<void> _topUpPlan() async {
    final vault = RzChunkVault.I;
    if (vault.quotaBytes >= RzChunkVault.maxQuota) {
      snackbar(context, 'Vault already at the 5TB maximum', error: true);
      return;
    }
    final rzKey = await RzRazorpay.keyId();
    if (RzRazorpay.isValidKeyId(rzKey)) {
      final res = await RzRazorpay.pay(
          amountInRupees: 60, note: 'FLAREX storage top-up +3GB');
      if (!mounted) return;
      if (!res.success) {
        if (!res.userCancelled && res.failureReason != null) {
          snackbar(context, res.failureReason!, error: true);
        }
        return; // nothing happened — nothing credited, no receipt
      }
      if (res.sig == RzRazorpaySig.mismatch) {
        // Tamper-evident guard: the HMAC does not match the owner's
        // secret — refuse to credit, record the honest receipt.
        await RzNodeDB.I.put(
            '${RzDbPaths.nLedger}/rzp_${DateTime.now().millisecondsSinceEpoch}',
            {
              'kind': 'storage_topup',
              'gateway': 'razorpay',
              'amountRupees': 60,
              'grantedBytes': 0,
              'paymentId': res.paymentId,
              'orderId': res.orderId,
              'status': res.sigLabel,
              'at': DateTime.now().millisecondsSinceEpoch,
            });
        snackbar(context,
            'Payment signature mismatch — quota NOT credited. Check the '
            'Razorpay Key Secret in Owner Setup.',
            error: true);
        return;
      }
      // v4.7.1 — the grant is what the plan honestly received (the 5TB
      // ceiling can clamp the last top-up; the ledger records the truth).
      final before = vault.quotaBytes;
      await vault.setQuota(before + 3 * 1024 * 1024 * 1024);
      final granted = vault.quotaBytes - before;
      await RzNodeDB.I.put(
          '${RzDbPaths.nLedger}/rzp_${DateTime.now().millisecondsSinceEpoch}',
          {
            'kind': 'storage_topup',
            'gateway': 'razorpay',
            'amountRupees': 60,
            'grantedBytes': granted,
            'quota': vault.quotaBytes,
            'paymentId': res.paymentId,
            'orderId': res.orderId,
            'status': res.sigLabel,
            'at': DateTime.now().millisecondsSinceEpoch,
          });
      if (mounted) {
        snackbar(context,
            'Vault top-up active — now ${(vault.quotaBytes / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB'
            '${res.sig == RzRazorpaySig.verified ? ' (signature verified)' : ''}');
      }
      return;
    }
    // Fallback: the v4.6.4 UPI intent path (owner VPA required).
    final launched = await RzUpi.pay(
      amountInRupees: 60,
      note: 'FLAREX storage top-up +3GB',
      context: context,
    );
    if (!launched) return; // honest refusal already shown by RzUpi
    final paid = await RzUpi.confirmPaid(context, amountLabel: '₹60');
    if (!paid) return; // nothing credited without confirmation
    final before = vault.quotaBytes;
    await vault.setQuota(before + 3 * 1024 * 1024 * 1024);
    final granted = vault.quotaBytes - before;
    await RzNodeDB.I.put('${RzDbPaths.nLedger}/upi_${DateTime.now().millisecondsSinceEpoch}', {
      'kind': 'storage_topup',
      'amountRupees': 60,
      'grantedBytes': granted,
      'quota': vault.quotaBytes,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
    if (mounted) {
      snackbar(context,
          'Vault top-up active — now ${(vault.quotaBytes / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB');
    }
  }

  // ── v4.6.3 FLAREX BOX helpers ───────────────────────────────────────
  Widget _boxPhase(String n, String title, String badge, String body,
      {bool live = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: live
                ? RzColors.accent
                : RzColors.accent.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Text(n,
              style: TextStyle(
                  color: live ? Colors.white : RzColors.accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w900)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: RzColors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(width: 8),
                  Text(badge,
                      style: TextStyle(
                          color: live ? RzColors.success : RzColors.textTertiary,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8)),
                ],
              ),
              const SizedBox(height: 2),
              Text(body,
                  style: TextStyle(
                      color: RzColors.textTertiary,
                      fontSize: 10.5,
                      height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }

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

  /// v4.7.1 VAULT SIZE — the plan ladder: MINIMUM 3GB (1GB and 2GB are
  /// GONE — they starved the mesh), top of the ladder 5TB. The current
  /// plan is checked; picking one applies it live to this account.
  Future<void> _quotaDialog(BuildContext context) async {
    final opts = <(int, String)>[
      (3, '3 GB — minimum'),
      (5, '5 GB'),
      (10, '10 GB'),
      (20, '20 GB'),
      (50, '50 GB'),
      (100, '100 GB'),
      (200, '200 GB'),
      (500, '500 GB'),
      (1024, '1 TB'),
      (2048, '2 TB'),
      (5120, '5 TB — maximum'),
    ];
    final curGb = (RzChunkVault.I.quotaBytes / (1024 * 1024 * 1024)).round();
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
            child: Text(
                'Minimum 3GB · maximum 5TB — 1GB/2GB plans are no longer available.',
                style: TextStyle(
                    color: RzColors.textTertiary,
                    fontSize: 11,
                    height: 1.4)),
          ),
          for (final (gb, label) in opts)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, gb),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label,
                        style: TextStyle(
                            color: gb == curGb
                                ? RzColors.accent
                                : RzColors.textPrimary,
                            fontWeight: FontWeight.w700)),
                  ),
                  if (gb == curGb)
                    const Icon(Icons.check_circle_rounded,
                        size: 16, color: RzColors.accent),
                ],
              ),
            ),
        ],
      ),
    );
    if (ok != null) {
      await RzChunkVault.I.setQuota(ok * 1024 * 1024 * 1024);
      if (mounted) {
        snackbar(context,
            ok >= 1024 ? 'Vault set to ${ok ~/ 1024} TB' : 'Vault set to $ok GB');
      }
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
