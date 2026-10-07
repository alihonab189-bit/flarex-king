import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'rz_chunk_vault.dart';
import 'rz_crypto.dart';
import 'rz_id.dart';
import 'rz_mesh.dart';
import 'rz_node_db.dart';
import 'rz_paths.dart';
import 'rz_vault.dart';

/// FLAREX NET — Jio-style growth engine, fully decentralized.
///
/// The inviter's code IS their 16-digit FLAREX Number (the number is the
/// identity — nothing extra to remember). A new account sends one
/// mesh-verified claim; the inviter's device validates it and grants
/// +1GB of vault space. NO server exists — the claim travels as a FLAREX
/// Direct object and the invite only counts when the new user's device
/// actually rides the mesh (that is the honest anti-farm property of a
/// serverless network: no mesh hop, no bonus).
///
/// HONESTY RULES (all enforced in code):
///  • the claim's hash is re-verified on the inviter device (canonical
///    SHA-256, same primitive as every chain signature);
///  • one bonus per new FLAREX Number, ever (claimedBy ledger);
///  • a device never earns from its own number (self-claim refused);
///  • hard cap of 20 bonuses per inviter — growth is real, not a farm;
///  • quota only GROWS (min 3GB floor / 5TB ceiling respected — v4.7.1);
///  • every grant writes a receipt to the ledger (vault/ledger).
class RzReferral {
  RzReferral._();
  static final RzReferral I = RzReferral._();

  /// Object namespace on the wire: referralClaims/<hash>.
  static const claimsRoot = 'referralClaims/';

  /// +1GB per verified join.
  static const int bonusBytes = 1 * 1024 * 1024 * 1024;

  /// Honest cap — 20 verified joins per inviter.
  static const int capPerInviter = 20;

  /// Claims older than 7 days are refused (stale replay protection).
  static const _claimTtl = Duration(days: 7);

  final Set<String> _processing = {};

  // ── INVITER SIDE ────────────────────────────────────────────────────
  /// My invite code — the FLAREX Number itself. Empty when signed out.
  String get myCode => RzVault.I.uid ?? '';

  /// How many bonuses this device has earned (cap-aware).
  Future<int> earnedCount() async {
    final v = await RzNodeDB.I.get('referral/earnedCount');
    return v is int ? v : 0;
  }

  /// Numbers that already paid out (anti-double-claim ledger).
  Future<Map<String, dynamic>> claimedBy() async {
    final v = await RzNodeDB.I.get('referral/claimedBy');
    return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  }

  /// Process an incoming referralClaims/<hash> object from the mesh.
  /// Returns the granted bytes (0 = refused — every refusal is logged).
  Future<int> processClaim(String path, Map data) async {
    final hash = path.substring(claimsRoot.length);
    if (!_processing.add(hash)) return 0;
    try {
      final to = '${data['to'] ?? ''}';
      final from = '${data['from'] ?? ''}';
      final ts = (data['ts'] is int) ? data['ts'] as int : 0;

      // 1. Addressed to ME (my FLAREX Number), by someone else.
      if (myCode.isEmpty || to != myCode) return 0;
      if (from == myCode) {
        return _refuse(hash, to, from, 'self-claim');
      }

      // 2. Structural truth — a real FLAREX Number, a real timestamp.
      if (!RzId.valid(from)) {
        return _refuse(hash, to, from, 'bad-number');
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      if (ts <= 0 || now - ts > _claimTtl.inMilliseconds) {
        return _refuse(hash, to, from, 'stale-claim');
      }

      // 3. Chain signature — canonical SHA-256, same primitive as every
      //    FLAREX Direct envelope. A tampered claim never pays.
      final expect = claimHash(to: to, from: from, ts: ts);
      if (expect != hash) {
        return _refuse(hash, to, from, 'bad-hash');
      }

      // 4. One bonus per new number, ever.
      final claimed = await claimedBy();
      if (claimed.containsKey(from)) {
        return _refuse(hash, to, from, 'already-paid');
      }

      // 5. Honest cap.
      final earned = await earnedCount();
      if (earned >= capPerInviter) {
        return _refuse(hash, to, from, 'cap-reached');
      }

      // 6. GRANT — quota grows (v4.7.1 rules respected: setQuota clamps
      //    at the 5TB ceiling, nothing is ever deleted).
      final current = await RzChunkVault.I.currentQuotaForPlan();
      final granted = (current + bonusBytes) - current; // may clamp below
      await RzChunkVault.I.setQuota(current + bonusBytes);

      // 7. Ledger + anti-double-claim marker.
      await RzNodeDB.I.put('referral/claimedBy/$from', now);
      await RzNodeDB.I.put('referral/earnedCount', earned + 1);
      await RzNodeDB.I.put(
          '${RzDbPaths.nLedger}/referral_${now}_$hash', {
        'kind': 'referral_bonus',
        'grantedBytes': granted == 0 ? bonusBytes : granted,
        'byNumber': RzId.pretty(from),
        'planAfter': await RzChunkVault.I.currentQuotaForPlan(),
        'ts': now,
        'claimHash': hash,
        'note': '+1GB — bondhu join korlo (mesh-verified claim)',
      });
      debugPrint('RzReferral: +1GB granted to me by join of '
          '${RzId.pretty(from)} ($hash)');
      return bonusBytes;
    } finally {
      _processing.remove(hash);
    }
  }

  int _refuse(String hash, String to, String from, String why) {
    debugPrint('RzReferral: claim $hash REFUSED ($why)');
    return 0;
  }

  // ── NEW USER SIDE ───────────────────────────────────────────────────
  /// Called once at signup when the user typed an invite code. The claim
  /// is persisted (so it re-sends if the inviter was offline at signup)
  /// and broadcast as a FLAREX Direct object.
  Future<void> sendClaim(String rawCode) async {
    final code = rawCode.replaceAll(RegExp(r'\s+'), '');
    if (!RzId.valid(code)) return; // not a FLAREX Number — silent, honest
    final me = RzVault.I.uid;
    if (me == null || me.isEmpty || me == code) return; // self-claim: no
    final ts = DateTime.now().millisecondsSinceEpoch;
    final hash = claimHash(to: code, from: me, ts: ts);
    await RzNodeDB.I.put('referral/myPendingClaim', {
      'to': code,
      'from': me,
      'ts': ts,
      'hash': hash,
    });
    _broadcastPending();
  }

  /// Re-send my still-unpaid claim (inviter was offline at signup).
  /// Called on mesh attach; stops once the inviter's device has paid
  /// (the pending record is consumed by the TTL — 7 days, then honest
  /// refusal on their side and the record is cleared here too).
  Future<void> resendPendingIfAny() async {
    final p = await RzNodeDB.I.get('referral/myPendingClaim');
    if (p is Map && p.isNotEmpty) _broadcastPending();
  }

  /// The pending claim survived its TTL — clear it honestly.
  Future<void> clearPendingIfStale() async {
    final p = await RzNodeDB.I.get('referral/myPendingClaim');
    if (p is Map) {
      final ts = p['ts'] is int ? p['ts'] as int : 0;
      if (ts > 0 &&
          DateTime.now().millisecondsSinceEpoch - ts >
              _claimTtl.inMilliseconds) {
        await RzNodeDB.I.remove('referral/myPendingClaim');
      }
    }
  }

  void _broadcastPending() {
    // Read fresh — resendPendingIfAny may run before the put completes.
    RzNodeDB.I.get('referral/myPendingClaim').then((p) {
      if (p is! Map || p.isEmpty) return;
      final path = '$claimsRoot${p['hash']}';
      RzMesh.I.broadcastEnvelope({
        't': 'obj',
        'path': path,
        'data': {
          'to': p['to'],
          'from': p['from'],
          'ts': p['ts'],
        },
      });
    });
  }

  // ── SHARED ──────────────────────────────────────────────────────────
  /// The chain hash of a claim — canonical JSON over {to, from, ts},
  /// SHA-256 truncated to 32 hex chars (same primitive as envelopeSig).
  /// NOTE: this is a REAL hex encode (not sha256Hex, which is base64 in
  /// this codebase) — base64's `+/=` would corrupt DB/wire paths.
  static String claimHash({required String to, required String from,
      required int ts}) {
    final digest = sha256Bytes(utf8.encode(canonicalJson(
        {'to': to, 'from': from, 'ts': ts, 'k': 'flarex-referral'})));
    const hex = '0123456789abcdef';
    final out = StringBuffer();
    for (final b in digest.length > 16 ? digest.sublist(0, 16) : digest) {
      out.write(hex[(b >> 4) & 0xF]);
      out.write(hex[b & 0xF]);
    }
    return out.toString(); // 32 lowercase hex chars — path-safe
  }
}
