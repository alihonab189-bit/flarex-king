import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/user_model.dart';
import '../demo/demo_data.dart';
import '../services/rz_chunk_vault.dart';
import '../services/rz_node_db.dart';
import '../services/rz_paths.dart';
import '../services/rz_referral.dart';
import '../services/rz_sync.dart';
import '../services/rz_vault.dart';

/// Abstract auth contract — the REAL FLAREX NET vault implementation below.
abstract class AuthRepository {
  RzUser? get currentUser;
  Future<RzUser?> restoreSession();
  Future<RzUser> loginWithEmail(String email, String password);
  Future<RzUser> loginWithPhone(String phone, String otp);
  Future<RzUser> loginWithOAuth(OAuthProvider provider);
  Future<RzUser> signup({
    required String name,
    required String username,
    required String email,
    required String password,
    String? referralCode,
  });
  Future<void> logout();
  Future<void> updateAccountType(AccountType type);
  /// v4.7.1 — REAL multi-account: switch to another account that already
  /// holds a session on this device (one tap, no password) and get its
  /// profile back. Throws [RzAuthException] when there is no such session.
  Future<RzUser> switchAccount(String userId);
  Future<void> deactivate();
  Future<void> deleteAccount();
  Future<void> setPrivate(bool value);
  Future<void> changePassword(String newPassword);
  Future<bool> verifyCredentials(String email, String password);
  Future<void> sendPasswordReset(String email);
}

enum OAuthProvider { google, apple }

class AuthRepositoryImpl implements AuthRepository {
  final Ref _ref;
  RzUser? _current;
  AuthRepositoryImpl(this._ref);

  @override
  RzUser? get currentUser => _current;

  // ───────────────────────────────────────────────────── RESTORE ──
  @override
  Future<RzUser?> restoreSession() async {
    // 1) REAL session inside the device vault? (instant, fully offline)
    var signedIn = RzVault.I.isSignedIn;
    if (!signedIn) {
      try {
        signedIn = await RzVault.I.restore();
      } catch (_) {
        signedIn = false;
      }
    }
    if (signedIn) {
      try {
        final me = await _loadMeOrBootstrap();
        if (me != null) return me;
      } catch (e) {
        // NEVER bounce a persisted identity to the login screen — degrade
        // to a minimal offline profile; the engine self-heals in background.
        debugPrint('restoreSession degraded: $e');
        final uid = RzVault.I.uid;
        final email = RzVault.I.email ?? '';
        if (uid != null) {
          final me = RzUser(
            id: uid,
            username: _deriveUsername(email),
            name: _deriveName(email),
            avatar: '',
            email: email,
          );
          _adoptWithoutWipe(me);
          unawaitedNet(RzSync.I.attach(uid));
          _current = me;
          return me;
        }
      }
    }
    // 2) ONE-TIME migration: v2.x/v3.x device-local account → vault account
    //    with the SAME email+password (identity preserved, zero servers).
    final migrated = await _migrateLegacyAccount();
    if (migrated != null) return migrated;
    return null;
  }

  /// Load users/{nodeId}; if missing create a minimal REAL profile so the
  /// account exists on the mesh.
  ///
  /// v4.1.0 SESSION CONTRACT:
  ///  • The session resolves the moment the identity is verified — the mesh
  ///    engine boots in the BACKGROUND and can never delay or break login.
  ///  • Returning to the SAME account keeps every locally restored post,
  ///    reel, story and chat (no wipe) — this is what fixed "uploads vanish
  ///    after restart" and "login screen comes back".
  Future<RzUser?> _loadMeOrBootstrap() async {
    final uid = RzVault.I.uid;
    if (uid == null) return null;
    final email = RzVault.I.email ?? '';
    String username;
    String name;
    String avatar = '';
    final node = await _safeUserNode(uid);
    if (node != null) {
      username = node['username'] as String? ?? _deriveUsername(email);
      name = node['name'] as String? ?? _deriveName(email);
      avatar = node['avatar'] as String? ?? '';
    } else {
      username = _deriveUsername(email);
      name = _deriveName(email);
      final ok = await RzSync.I.claimUsername(username, uid);
      if (!ok) username = '${username}_${uid.substring(uid.length - 4)}';
      await RzNodeDB.I.put('${RzDbPaths.nUsers}/$uid', {
        'uid': uid,
        'nodeId': uid,
        'username': username,
        'name': name,
        'avatar': '',
        'email': email,
        'followers': 0,
        'following': 0,
        'postsCount': 0,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
    }
    final me = RzUser(
      id: uid,
      username: username,
      name: name,
      avatar: avatar,
      email: email,
    );
    _adoptWithoutWipe(me);
    // Mesh attach AFTER the session is usable — and never let a bind
    // hiccup bubble into the login flow.
    try {
      await RzSync.I.attach(uid);
    } catch (e) {
      debugPrint('attach deferred: $e');
      unawaitedNet(RzSync.I.attach(uid));
    }
    _current = me;
    return me;
  }

  /// Adopt the real identity WITHOUT destroying restored local content.
  /// A wipe only happens when the identity actually CHANGED (different
  /// account) or the restored state belongs to a legacy/demo id.
  void _adoptWithoutWipe(RzUser me) {
    final d = DemoData.I;
    final sameAccount =
        d.currentUserId == me.id && d.users.any((u) => u.id == me.id);
    if (sameAccount) {
      // Refresh the profile card in place; keep posts/reels/stories/chats.
      final i = d.users.indexWhere((u) => u.id == me.id);
      if (i >= 0) {
        d.users[i] = d.users[i].copyWith(
          username: me.username,
          name: me.name,
          email: me.email,
        );
      }
      return;
    }
    d.adoptRealUser(me);
  }

  Future<Map<String, dynamic>?> _safeUserNode(String uid) async {
    try {
      final v = await RzNodeDB.I.get('${RzDbPaths.nUsers}/$uid');
      return v is Map ? Map<String, dynamic>.from(v) : null;
    } catch (_) {
      return null;
    }
  }

  String _deriveUsername(String email) {
    final base = email.split('@').first.toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9._]'), '');
    final cleaned = base.length >= 3 ? base : 'flarex_user';
    return cleaned.length > 24 ? cleaned.substring(0, 24) : cleaned;
  }

  String _deriveName(String email) {
    final raw = email.split('@').first;
    final parts = raw
        .split(RegExp(r'[._\-0-9]+'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'FLAREX user';
    return parts
        .map((p) => p[0].toUpperCase() + p.substring(1))
        .join(' ');
  }

  // ─────────────────────────────────────────────────────── LOGIN ──
  @override
  Future<RzUser> loginWithEmail(String email, String password) async {
    // v4.4.0: the field said "Email or username" but only email worked —
    // usernames now resolve through the mesh username claim table and
    // (for local accounts) the device vault's own username index.
    var identifier = email.trim().toLowerCase();
    if (!identifier.contains('@')) {
      String? resolvedEmail;
      // 1) my own vault records (works fully offline, any account on
      //    this device).
      final vaultEmail = await RzVault.I.emailForUsername(identifier);
      if (vaultEmail != null) resolvedEmail = vaultEmail;
      // 2) the network username table (other accounts that logged in here).
      resolvedEmail ??= await RzSync.I.emailForUsername(identifier);
      if (resolvedEmail == null) {
        throw RzAuthException('uname-unknown',
            'No account found for @$identifier on this device.');
      }
      identifier = resolvedEmail;
    }
    await RzVault.I.signIn(identifier, password);
    final me = await _loadMeOrBootstrap();
    if (me == null) {
      throw RzAuthException('profile', 'Could not load your profile.');
    }
    return me;
  }

  // ────────────────────────────────────────────────────── SIGNUP ──
  @override
  Future<RzUser> signup({
    required String name,
    required String username,
    required String email,
    required String password,
    String? referralCode,
  }) async {
    final uname = username.trim().toLowerCase();
    if (uname.length < 3 || uname.length > 30) {
      throw RzAuthException('uname-len', 'Username must be 3–30 characters');
    }
    if (!RegExp(r'^[a-z0-9._]+$').hasMatch(uname)) {
      throw RzAuthException(
          'uname-chars', 'Only letters, numbers, dots & underscores allowed');
    }
    // REAL account inside the device vault (offline, hashed credentials).
    final created = await RzVault.I.createAccount(email, password);
    RzVault.lastRecoveryCode = created.recoveryCode; // signup UI shows ONCE
    final uid = created.uid;
    final claimed = await RzSync.I.claimUsername(uname, uid);
    if (!claimed) {
      await RzVault.I.deleteAccount(); // roll back the vault record
      throw RzAuthException('uname-taken', 'Username @$uname is already taken');
    }
    final me = RzUser(
      id: uid,
      username: uname,
      name: name.trim().isEmpty ? _deriveName(email) : name.trim(),
      avatar: '',
      email: email.trim(),
    );
    await RzNodeDB.I.put('${RzDbPaths.nUsers}/$uid', {
      'uid': uid,
      'nodeId': uid,
      'username': uname,
      'name': me.name,
      'avatar': '',
      'email': me.email,
      'accountType': 'personal',
      'isPrivate': false,
      'followers': 0,
      'following': 0,
      'postsCount': 0,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    });
    DemoData.I.adoptRealUser(me);
    await RzSync.I.attach(uid);
    // v4.7.2 — Jio-style growth: if the new account was invited, broadcast
    // the mesh-verified +1GB claim to the inviter's FLAREX Number. Silent
    // when no code was given; re-sent automatically if the inviter was
    // offline (pending claim rides every attach until paid or stale).
    if (referralCode != null && referralCode.trim().isNotEmpty) {
      await RzReferral.I.sendClaim(referralCode);
    }
    _current = me;
    return me;
  }

  // ────────────────────────────── LEGACY (v2/v3) ACCOUNT MIGRATION ──
  /// Old builds stored a device-local account. v4 creates the vault account
  /// with the SAME email+password so long-time users keep their identity and
  /// cached data — with zero servers involved. Runs at most once.
  Future<RzUser?> _migrateLegacyAccount() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool('rz_migrated_v40') == true) return null;
      final loggedIn = p.getBool('rz_demo_logged_in') ?? false;
      final raw = p.getString('rz_credentials_v1');
      await p.setBool('rz_migrated_v40', true);
      if (!loggedIn || raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final creds = Map<String, dynamic>.from(decoded);
      if (creds.isEmpty) return null;
      final email = creds.keys.last;
      final password = '${creds[email]}';
      if (email.isEmpty || password.isEmpty) return null;

      try {
        await RzVault.I.createAccount(email, password);
      } on RzAuthException catch (e) {
        if (e.code != 'EMAIL_EXISTS') return null;
        try {
          await RzVault.I.signIn(email, password);
        } on RzAuthException {
          return null; // password differs — user logs in manually
        }
      }
      final uid = RzVault.I.uid;
      if (uid == null) return null;

      // Carry over the old profile identity.
      final oldMe = DemoData.I.currentUserId.isNotEmpty &&
              DemoData.I.users.any((u) => u.id == DemoData.I.currentUserId)
          ? DemoData.I.userById(DemoData.I.currentUserId)
          : null;
      var uname = (oldMe?.username.isNotEmpty ?? false)
          ? oldMe!.username.toLowerCase()
          : _deriveUsername(email);
      if (uname.length < 3) uname = _deriveUsername(email);
      final claimed = await RzSync.I.claimUsername(uname, uid);
      if (!claimed) uname = '${uname}_${uid.substring(12, 16)}'.substring(0, 30);
      final me = RzUser(
        id: uid,
        username: uname,
        name: oldMe?.name ?? _deriveName(email),
        avatar: (oldMe?.avatar.startsWith('http') ?? false)
            ? oldMe!.avatar
            : (oldMe?.avatar ?? ''),
        email: email,
      );
      await RzNodeDB.I.put('${RzDbPaths.nUsers}/$uid', {
        'uid': uid,
        'nodeId': uid,
        'username': uname,
        'name': me.name,
        'avatar': me.avatar,
        'email': email,
        'bio': oldMe?.bio ?? '',
        'accountType': oldMe?.accountType.name ?? 'personal',
        'isPrivate': oldMe?.isPrivate ?? false,
        'followers': 0,
        'following': 0,
        'postsCount': 0,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });
      DemoData.I.adoptRealUser(me);
      await RzSync.I.attach(uid);
      _current = me;
      return me;
    } catch (_) {
      return null;
    }
  }

  // ────────────────────────────────────────────────────── LOGOUT ──
  @override
  Future<void> logout() async {
    await RzVault.I.signOut();
    await RzSync.I.detach();
    DemoData.I.signOutLocally();
    _current = null;
  }

  @override
  Future<void> updateAccountType(AccountType type) async {
    final me = _current;
    if (me == null) return;
    final nu = me.copyWith(accountType: type);
    _current = nu;
    DemoData.I.upsertUser(nu);
    unawaitedNet(RzSync.I.pushProfile(nu));
  }

  @override
  Future<RzUser> switchAccount(String userId) async {
    // v4.7.1 ALADA ALADA PROFILE — the old stub just logged out and threw
    // ("Sign in with the other account to switch"). The REAL switcher:
    // the device already holds an authenticated session record for this
    // uid (vault/session/{uid}, written only after a real credential
    // check), so switching is instant, offline, and password-free — the
    // same trust model as boot-time session restore.
    final saved = await RzVault.I.savedAccounts();
    final hit = saved.where((s) => s.uid == userId).toList();
    if (hit.isEmpty) {
      throw RzAuthException('switch',
          'No saved session for that account on this device — sign in once.');
    }
    await RzVault.I.switchToSession(userId, hit.first.email);
    final me = await _loadMeOrBootstrap();
    if (me == null) {
      throw RzAuthException('profile', 'Could not load that account.');
    }
    // Re-arm THIS account's own storage plan (min 3GB — per-user quota).
    await RzChunkVault.I.loadQuotaFor(userId);
    return me;
  }

  @override
  Future<void> deactivate() async {
    await logout();
    final p = await SharedPreferences.getInstance();
    await p.remove('rz_state_v2');
  }

  @override
  Future<void> deleteAccount() async {
    final uid = RzVault.I.uid;
    if (uid != null) {
      final uname = _current?.username.toLowerCase();
      await RzNodeDB.I.remove('${RzDbPaths.nUsers}/$uid');
      if (uname != null && uname.isNotEmpty) {
        await RzNodeDB.I.remove('${RzDbPaths.nUsernames}/$uname');
      }
      await RzNodeDB.I.remove('${RzDbPaths.nFollows}/$uid');
      await RzNodeDB.I.remove('${RzDbPaths.nUserChats}/$uid');
      await RzNodeDB.I.remove('${RzDbPaths.nSaves}/$uid');
      await RzNodeDB.I.remove('${RzDbPaths.nStories}/$uid');
      await RzNodeDB.I.remove('${RzDbPaths.nLives}/$uid');
      await RzNodeDB.I.remove('${RzDbPaths.nNotifications}/$uid');
      await RzNodeDB.I.remove('${RzDbPaths.nPresence}/$uid');
      // Remove MY posts/reels from the database.
      final posts = RzNodeDB.I.peek(RzDbPaths.nPosts);
      if (posts is Map) {
        for (final id in posts.keys.toList()) {
          final p = posts['$id'];
          if (p is Map && '${p['author'] ?? ''}' == uid) {
            await RzNodeDB.I.remove('${RzDbPaths.nPosts}/$id');
          }
        }
      }
      // Wipe MY media vault — ONLY my manifests + my orphaned chunks.
      // v4.7.1 PER-ACCOUNT CLEANUP: other accounts on this device keep
      // their own vault intact (peer content survives on their devices).
      await RzChunkVault.I.wipeForOwner(uid);
    }
    await RzVault.I.deleteAccount();
    await RzSync.I.detach();
    DemoData.I.signOutLocally();
    final p = await SharedPreferences.getInstance();
    await p.clear();
    _current = null;
  }

  @override
  Future<void> setPrivate(bool value) async {
    final me = _current;
    if (me == null) return;
    final nu = me.copyWith(isPrivate: value);
    _current = nu;
    DemoData.I.upsertUser(nu);
    unawaitedNet(RzSync.I.pushProfile(nu));
  }

  @override
  Future<void> changePassword(String newPassword) async {
    if (newPassword.length < 6) {
      throw RzAuthException('weak', 'Password must be at least 6 characters.');
    }
    await RzVault.I.changePassword(newPassword);
  }

  @override
  Future<bool> verifyCredentials(String email, String password) async {
    try {
      await RzVault.I.signIn(email, password);
      return true;
    } on RzAuthException {
      return false;
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    await RzVault.I.sendPasswordReset(email);
  }

  // ───────────────────────────────── HONEST FEATURE GATES ──
  @override
  Future<RzUser> loginWithPhone(String phone, String otp) async {
    throw RzAuthException('phone',
        'Phone login activates with SMS credits — use email for now.');
  }

  @override
  Future<RzUser> loginWithOAuth(OAuthProvider provider) async {
    throw RzAuthException(
        'oauth',
        provider == OAuthProvider.google
            ? 'Google login is coming in the next update — use email for now.'
            : 'Apple login is coming in the next update — use email for now.');
  }
}

/// Fire-and-forget with swallowed errors (the mesh retries on its own loop).
void unawaitedNet(Future<void> f) {
  f.catchError((_) {});
}

/// Convenience latency holder (kept for older call sites).
class AppLatency {
  static const fast = Duration(milliseconds: 350);
  static const medium = Duration(milliseconds: 700);
}
