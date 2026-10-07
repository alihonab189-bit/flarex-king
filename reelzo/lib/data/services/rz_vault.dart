import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rz_crypto.dart';
import 'rz_id.dart';
import 'rz_node_db.dart';
import 'rz_paths.dart';

/// FLAREX NET — the device-local identity vault.
///
/// Accounts are minted and verified ON THE DEVICE inside RzNodeDB. There is
/// no server: passwords are stored as salted, iterated SHA-256 chains and
/// never in plain text; a one-time recovery code (minted at signup) is the
/// only way back into an account whose password is lost. Every account owns
/// a permanent FLAREX address ([RzId]) which the mesh uses as its
/// routing destination.
class RzVault {
  RzVault._();
  static final RzVault I = RzVault._();

  static const _kIter = 4096;

  String? _uid;
  String? _email;
  String? _nodeId;

  /// One-time recovery code from the most recent createAccount() — the
  /// signup screen MUST show it once, then it is never available again.
  static String? lastRecoveryCode;

  String? get uid => _uid;
  String? get email => _email;
  String? get nodeId => _nodeId;
  bool get isSignedIn => _uid != null;

  final _rng = Random.secure();

  // ── CREATE ─────────────────────────────────────────────────────────────
  /// Mint a REAL local account. Returns the recovery code — the caller MUST
  /// show it once; it is stored only as a hash.
  Future<({String uid, String email, String nodeId, String recoveryCode})>
      createAccount(String email, String password) async {
    final em = email.trim().toLowerCase();
    if (em.isEmpty || !em.contains('@')) {
      throw RzAuthException('invalid-email', 'Enter a valid email address.');
    }
    if (password.length < 6) {
      throw RzAuthException(
          'weak', 'Password must be at least 6 characters.');
    }
    final key = _accountKey(em);
    final existing = await RzNodeDB.I.get('${RzDbPaths.nVaultAccounts}/$key');
    if (existing != null) {
      throw RzAuthException('EMAIL_EXISTS',
          'This email already has a vault on this device — sign in instead.');
    }
    final salt = _randHex(16);
    final nodeId = await _mintUniqueNodeId();
    final recovery = _randHex(10); // 20 hex chars
    await RzNodeDB.I.put('${RzDbPaths.nVaultAccounts}/$key', {
      'email': em,
      'salt': salt,
      'hash': _chainHash(password, salt),
      'nodeId': nodeId,
      'uid': nodeId, // the FLAREX address IS the user id
      'recoveryHash': _chainHash(recovery, salt),
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    });
    _absorb(nodeId, em);
    await persist();
    return (uid: nodeId, email: em, nodeId: nodeId, recoveryCode: recovery);
  }

  // ── VERIFY ─────────────────────────────────────────────────────────────
  /// Verify credentials against the on-device vault — the REAL login.
  Future<({String uid, String email})> signIn(
      String email, String password) async {
    final em = email.trim().toLowerCase();
    final rec = await _accountRecord(em);
    if (rec == null) {
      throw RzAuthException('EMAIL_NOT_FOUND',
          'No FLAREX vault for this email on this device.');
    }
    final salt = rec['salt'] as String? ?? '';
    if (_chainHash(password, salt) != rec['hash']) {
      throw RzAuthException('INVALID_PASSWORD', 'Wrong email or password.');
    }
    final nodeId = '${rec['nodeId'] ?? rec['uid']}';
    _absorb(nodeId, em);
    await persist();
    return (uid: nodeId, email: em);
  }

  /// Restore the persisted session (instant, fully offline).
  ///
  /// SELF-HEALING: a persisted identity (uid+email on this device) is the
  /// source of truth for "was I signed in". The vault record lookup is only
  /// used to refresh the nodeId — if it misses (DB still opening, first-run
  /// compaction, etc.) we KEEP the session instead of destroying it. The
  /// profile node is re-created automatically by the auth bootstrap, so the
  /// user never bounces back to the login screen.
  ///
  /// v4.7.0 DUAL PERSISTENCE — the identity is ALSO written into RzNodeDB
  /// (vault/session). If SharedPreferences ever loses the keys (full-disk
  /// write failure, aggressive cleaner), the session restores from the DB
  /// copy — a signed-in user can NEVER fall back to the login screen.
  Future<bool> restore() async {
    final p = await SharedPreferences.getInstance();
    var uid = p.getString('rz_vault_uid');
    var email = p.getString('rz_vault_email');
    // v4.7.0 — DB fallback when the SharedPreferences copy is gone.
    if (uid == null || email == null) {
      try {
        final s = await _latestDbSession();
        if (s != null) {
          uid = s.$1;
          email = s.$2;
          await p.setString('rz_vault_uid', uid);
          await p.setString('rz_vault_email', email);
        }
      } catch (_) {/* DB still opening — prefs may still carry the id */}
    }
    if (uid == null || email == null) return false;
    // 16-digit (current) or 17-digit (legacy v4.0.x) addresses are valid.
    if (!RzId.valid(uid)) return false;
    Map<String, dynamic>? rec;
    try {
      rec = await _accountRecord(email);
    } catch (_) {
      rec = null; // transient DB state — keep the session anyway
    }
    if (rec == null) {
      // Record miss: adopt the persisted identity as-is (self-heal).
      _absorb(uid, email);
      return isSignedIn;
    }
    final nodeId = '${rec['nodeId'] ?? rec['uid']}';
    if (RzId.valid(nodeId) && nodeId != uid) {
      uid = nodeId; // follow the vault's canonical nodeId
      await p.setString('rz_vault_uid', uid);
    }
    _absorb(uid, email);
    return isSignedIn;
  }

  /// v4.7.0 — TRUE when this device holds a persisted identity (either
  /// persistence layer). The splash uses it as a never-bounce gate: a
  /// signed-in user is NEVER routed to the login screen while this is
  /// true, no matter how slow the restore pipeline is.
  Future<bool> hasPersistedIdentity() async {
    try {
      final p = await SharedPreferences.getInstance();
      final uid = p.getString('rz_vault_uid');
      final email = p.getString('rz_vault_email');
      if (uid != null && email != null && RzId.valid(uid)) return true;
    } catch (_) {}
    try {
      final s = await _latestDbSession();
      if (s != null) return true;
    } catch (_) {}
    return false;
  }

  /// (uid, email) of the newest DB-recorded session, or null.
  Future<(String, String)?> _latestDbSession() async {
    final s = await savedAccounts();
    if (s.isEmpty) return null;
    return (s.first.uid, s.first.email);
  }

  /// v4.7.1 ALADA ALADA PROFILE — every account holding a session record
  /// on this device, newest first. These are the switchable profiles: each
  /// was fully authenticated here at some point (the record is only written
  /// by [persist] after a real signIn/createAccount), so the device has
  /// earned the right to switch between them without re-asking the password.
  Future<List<({String uid, String email, int ts})>> savedAccounts() async {
    final out = <({String uid, String email, int ts})>[];
    try {
      final v = await RzNodeDB.I.get('vault/session');
      if (v is Map) {
        v.forEach((key, raw) {
          if (raw is! Map) return;
          final uid = '${raw['uid'] ?? key}';
          final email = '${raw['email'] ?? ''}';
          final ts = (raw['ts'] as num?)?.toInt() ?? 0;
          if (RzId.valid(uid) && email.isNotEmpty) {
            out.add((uid: uid, email: email, ts: ts));
          }
        });
      }
    } catch (_) {}
    out.sort((a, b) => b.ts.compareTo(a.ts));
    return out;
  }

  /// v4.7.1 ALADA ALADA PROFILE — switch the active session to an account
  /// this device already holds a session record for. The session record IS
  /// the device's proof of a prior successful authentication (written only
  /// by [persist] after a real credential check), so switching is instant
  /// and offline — the same trust model as restoring a session on boot.
  /// The vault record must still exist (a deleted account cannot be
  /// switched into).
  Future<void> switchToSession(String uid, String email) async {
    final u = uid.trim();
    final em = email.trim().toLowerCase();
    if (!RzId.valid(u) || em.isEmpty) {
      throw RzAuthException('switch', 'Unknown account.');
    }
    final rec = await _accountRecord(em);
    if (rec == null) {
      throw RzAuthException('EMAIL_NOT_FOUND',
          'That account is no longer on this device — sign in again.');
    }
    final nodeId = '${rec['nodeId'] ?? rec['uid']}';
    _absorb(RzId.valid(nodeId) ? nodeId : u, em);
    await persist();
  }

  // ── RECOVERY CODE RESET ────────────────────────────────────────────────
  /// v4.4.0 — REAL two-factor: when 2FA is enabled, signing in requires
  /// the one-time recovery code (possession factor) in addition to the
  /// password. The code was shown exactly once at signup, so only the
  /// account owner can pass. The old toggle promised a 6-digit challenge
  /// that never existed.
  Future<void> verifyTwoFactor(String email, String code) async {
    final em = email.trim().toLowerCase();
    final rec = await _accountRecord(em);
    if (rec == null) {
      throw RzAuthException('EMAIL_NOT_FOUND',
          'No FLAREX vault for this email on this device.');
    }
    final salt = rec['salt'] as String? ?? '';
    final normalized = code.trim().toLowerCase().replaceAll(RegExp(r'\s'), '');
    if (normalized.length < 6 ||
        _chainHash(normalized, salt) != rec['recoveryHash']) {
      throw RzAuthException('bad-code', 'Recovery code does not match.');
    }
  }

  /// The offline password reset: recovery code + new password.
  Future<void> resetWithRecoveryCode(
      String email, String code, String newPassword) async {
    final em = email.trim().toLowerCase();
    final rec = await _accountRecord(em);
    if (rec == null) {
      throw RzAuthException('EMAIL_NOT_FOUND',
          'No FLAREX vault for this email on this device.');
    }
    final salt = rec['salt'] as String? ?? '';
    final normalized = code.trim().toLowerCase().replaceAll(RegExp(r'\s'), '');
    if (_chainHash(normalized, salt) != rec['recoveryHash']) {
      throw RzAuthException('bad-code', 'Recovery code does not match.');
    }
    if (newPassword.length < 6) {
      throw RzAuthException(
          'weak', 'Password must be at least 6 characters.');
    }
    await RzNodeDB.I.put('${RzDbPaths.nVaultAccounts}/${_accountKey(em)}', {
      ...rec,
      'hash': _chainHash(newPassword, salt),
    });
  }

  /// v3.x API compatibility: reset now requires the recovery code path.
  Future<void> sendPasswordReset(String email) async {
    throw RzAuthException('recovery-code',
        'FLAREX NET is offline — open "Forgot password" and use your recovery code.');
  }

  Future<void> changePassword(String newPassword) async {
    if (_email == null) {
      throw RzAuthException('no-session', 'Not signed in.');
    }
    if (newPassword.length < 6) {
      throw RzAuthException(
          'weak', 'Password must be at least 6 characters.');
    }
    final key = _accountKey(_email!);
    final rec = await _accountRecord(_email!);
    if (rec == null) throw RzAuthException('no-session', 'Not signed in.');
    await RzNodeDB.I.put('${RzDbPaths.nVaultAccounts}/$key', {
      ...rec,
      'hash': _chainHash(newPassword, rec['salt'] as String? ?? ''),
    });
  }

  Future<void> reverify(String email, String password) => signIn(email, password);

  // ── SESSION ────────────────────────────────────────────────────────────
  Future<void> persist() async {
    final p = await SharedPreferences.getInstance();
    if (_uid == null) return;
    await p.setString('rz_vault_uid', _uid!);
    if (_email != null) await p.setString('rz_vault_email', _email!);
    // v4.7.0 DUAL PERSISTENCE — the DB copy survives even a SharedPreferences
    // wipe (full disk / cleaner apps); restore() falls back to it.
    try {
      await RzNodeDB.I.put('vault/session/$_uid', {
        'uid': _uid,
        'email': _email ?? '',
        'ts': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {}
  }

  Future<void> clearPersisted() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('rz_vault_uid');
    await p.remove('rz_vault_email');
    try {
      final uid = _uid;
      if (uid != null) await RzNodeDB.I.remove('vault/session/$uid');
    } catch (_) {}
  }

  void signOutLocal() {
    _uid = _email = _nodeId = null;
  }

  Future<void> signOut() async {
    signOutLocal();
    await clearPersisted();
  }

  /// Remove the vault record entirely (account deletion).
  Future<void> deleteAccount() async {
    if (_email != null) {
      await RzNodeDB.I.remove(
          '${RzDbPaths.nVaultAccounts}/${_accountKey(_email!)}');
    }
    await signOut();
  }

  // ── internals ──────────────────────────────────────────────────────────
  void _absorb(String nodeId, String email) {
    _uid = nodeId;
    _nodeId = nodeId;
    _email = email;
  }

  /// v4.4.0 — username → email resolution for username login. Scans the
  /// device vault's own account records (never leaves the device).
  Future<String?> emailForUsername(String uname) async {
    final lc = uname.toLowerCase();
    final uid = await RzNodeDB.I.get('${RzDbPaths.nUsernames}/$lc');
    if (uid is! String || uid.isEmpty) return null;
    final all = await RzNodeDB.I.get(RzDbPaths.nVaultAccounts);
    if (all is Map) {
      for (final rec in all.values) {
        if (rec is Map &&
            '${rec['nodeId'] ?? rec['uid'] ?? ''}' == uid) {
          final em = '${rec['email'] ?? ''}';
          if (em.isNotEmpty) return em;
        }
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> _accountRecord(String em) async {
    final v = await RzNodeDB.I.get('${RzDbPaths.nVaultAccounts}/${_accountKey(em)}');
    if (v is Map) return Map<String, dynamic>.from(v);
    return null;
  }

  static String _accountKey(String email) {
    // Deterministic, non-reversible directory key (never the raw email).
    var h = 0x811c9dc5;
    for (final c in utf8.encode(email.toLowerCase())) {
      h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  /// Salted iterated SHA-256 chain — 4096 rounds.
  String _chainHash(String password, String salt) {
    List<int> cur = utf8.encode('$salt::${password}::flarex-net-v1');
    for (var i = 0; i < _kIter; i++) {
      cur = sha256Bytes(cur);
    }
    return base64Encode(cur);
  }

  static List<int> sha256(List<int> input) {
    // Implemented in rz_crypto.dart — kept as a thin alias.
    return sha256Bytes(input);
  }

  String _randHex(int bytes) =>
      List.generate(bytes, (_) => _rng.nextInt(256))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();

  /// Mint a FLAREX address that is unique across the local vault AND the
  /// mesh peer history.
  Future<String> _mintUniqueNodeId() async {
    for (var attempt = 0; attempt < 12; attempt++) {
      final id = RzId.mint();
      final clashUsers = RzNodeDB.I.peek(RzDbPaths.nUsers);
      if (clashUsers is Map && clashUsers.containsKey(id)) continue;
      final clashAccts = RzNodeDB.I.peek(RzDbPaths.nVaultAccounts);
      var inVault = false;
      if (clashAccts is Map) {
        clashAccts.forEach((_, v) {
          if (v is Map && '${v['nodeId'] ?? v['uid']}' == id) inVault = true;
        });
      }
      if (inVault) continue;
      final clashPeers = RzNodeDB.I.peek(RzDbPaths.nMeshPeers);
      if (clashPeers is Map && clashPeers.containsKey(id)) continue;
      return id;
    }
    return RzId.mint(); // 16 digits of space make this effectively unique
  }

  static String friendly(String code) => switch (code) {
        'EMAIL_EXISTS' =>
          'This email already has a vault on this device — sign in instead.',
        'EMAIL_NOT_FOUND' ||
        'INVALID_PASSWORD' =>
          'Wrong email or password.',
        'weak' => 'Password must be at least 6 characters.',
        'invalid-email' => 'Enter a valid email address.',
        'bad-code' => 'Recovery code does not match.',
        'recovery-code' =>
          'FLAREX NET is offline — use your recovery code to reset.',
        'no-session' => 'Not signed in.',
        _ => 'Vault error ($code). Please try again.',
      };
}

class RzAuthException implements Exception {
  final String code;
  final String message;
  RzAuthException(this.code, this.message);
  @override
  String toString() => message.isEmpty ? code : message;
}

/// Dev-only diagnostic kept for parity with the old cloud logger.
void dbgCloud(String msg) {
  if (kDebugMode) debugPrint('🛰️ $msg');
}
