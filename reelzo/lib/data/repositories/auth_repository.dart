import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../models/user_model.dart';
import '../demo/demo_data.dart';
import '../services/cloud_auth.dart';
import '../services/cloud_config.dart';
import '../services/cloud_db.dart';
import '../services/cloud_sync.dart';
import '../services/firebase_service.dart';

/// Abstract auth contract — the REAL Firebase implementation below.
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
  });
  Future<void> logout();
  Future<void> updateAccountType(AccountType type);
  Future<void> switchAccount(String userId);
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
    // 1) REAL session on Google's identity platform?
    var signedIn = CloudAuth.instance.isSignedIn;
    if (!signedIn) {
      try {
        signedIn = await CloudAuth.instance.restore();
      } catch (_) {
        signedIn = false;
      }
    }
    if (signedIn) {
      final me = await _loadMeOrBootstrap();
      if (me != null) return me;
    }
    // 2) ONE-TIME migration: legacy device-local account → REAL account.
    final migrated = await _migrateLegacyAccount();
    if (migrated != null) return migrated;
    return null;
  }

  /// Load users/{uid}; if missing (login on a brand-new device) create a
  /// minimal REAL profile so the account exists on the network.
  Future<RzUser?> _loadMeOrBootstrap() async {
    final uid = CloudAuth.instance.uid;
    if (uid == null) return null;
    final node = await _safeUserNode(uid);
    final email = CloudAuth.instance.email ?? '';
    String username;
    String name;
    String avatar = '';
    if (node != null) {
      username = node['username'] as String? ?? _deriveUsername(email);
      name = node['name'] as String? ?? _deriveName(email);
      avatar = node['avatar'] as String? ?? '';
    } else {
      username = _deriveUsername(email);
      name = _deriveName(email);
      final ok = await CloudSync.I.claimUsername(username, uid);
      if (!ok) username = '${username}_${uid.substring(0, 4)}';
      await CloudDb.instance.put('${CloudConfig.nUsers}/$uid', {
        'uid': uid,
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
    DemoData.I.adoptRealUser(me);
    await CloudSync.I.attach(uid);
    _current = me;
    return me;
  }

  Map<String, dynamic>? _userNodeCache;
  Future<Map<String, dynamic>?> _safeUserNode(String uid) async {
    try {
      final v = await CloudDb.instance.get('${CloudConfig.nUsers}/$uid');
      return v is Map ? Map<String, dynamic>.from(v) : null;
    } catch (_) {
      return _userNodeCache;
    }
  }

  String _deriveUsername(String email) {
    final base = email.split('@').first.toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9._]'), '');
    final cleaned = base.length >= 3 ? base : 'flarex_\$base';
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
    await CloudAuth.instance.signIn(email, password);
    final me = await _loadMeOrBootstrap();
    if (me == null) {
      throw CloudAuthException('profile', 'Could not load your profile.');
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
  }) async {
    final uname = username.trim().toLowerCase();
    if (uname.length < 3 || uname.length > 30) {
      throw CloudAuthException('uname-len', 'Username must be 3–30 characters');
    }
    if (!RegExp(r'^[a-z0-9._]+$').hasMatch(uname)) {
      throw CloudAuthException(
          'uname-chars', 'Only letters, numbers, dots & underscores allowed');
    }
    // REAL account on Google's identity platform.
    await CloudAuth.instance.signUp(email, password);
    final uid = CloudAuth.instance.uid!;
    // REAL global username lock (fails when someone got it first).
    final claimed = await CloudSync.I.claimUsername(uname, uid);
    if (!claimed) {
      await CloudAuth.instance.deleteAccount(); // roll back the auth account
      throw CloudAuthException('uname-taken', 'Username @$uname is already taken');
    }
    final me = RzUser(
      id: uid,
      username: uname,
      name: name.trim().isEmpty ? _deriveName(email) : name.trim(),
      avatar: '',
      email: email.trim(),
    );
    await CloudDb.instance.put('${CloudConfig.nUsers}/$uid', {
      'uid': uid,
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
    await CloudSync.I.attach(uid);
    _current = me;
    return me;
  }

  // ────────────────────────────── LEGACY (v2.x) ACCOUNT MIGRATION ──
  /// Old builds stored a device-local account. This creates the REAL
  /// Firebase account with the SAME email+password so long-time users keep
  /// their identity. Runs at most once; removes the legacy flag either way.
  Future<RzUser?> _migrateLegacyAccount() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool('rz_migrated_v31') == true) return null;
      final loggedIn = p.getBool('rz_demo_logged_in') ?? false;
      final raw = p.getString('rz_credentials_v1');
      if (!loggedIn || raw == null) {
        await p.setBool('rz_migrated_v31', true);
        return null;
      }
      final creds = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (creds.isEmpty) return null;
      final email = creds.keys.last;
      final password = '${creds[email]}';
      await p.setBool('rz_migrated_v31', true);
      if (email.isEmpty || password.isEmpty) return null;

      // Create the REAL account (or sign in if it already exists).
      try {
        await CloudAuth.instance.signUp(email, password);
      } on CloudAuthException catch (e) {
        if (e.code != 'EMAIL_EXISTS') return null;
        try {
          await CloudAuth.instance.signIn(email, password);
        } on CloudAuthException {
          return null; // password differs — user logs in manually
        }
      }
      final uid = CloudAuth.instance.uid;
      if (uid == null) return null;

      // Carry over the old profile identity (username/name if present).
      final oldMe = DemoData.I.currentUserId.isNotEmpty &&
              DemoData.I.users.any((u) => u.id == DemoData.I.currentUserId)
          ? DemoData.I.userById(DemoData.I.currentUserId)
          : null;
      var uname = (oldMe?.username.isNotEmpty ?? false)
          ? oldMe!.username.toLowerCase()
          : _deriveUsername(email);
      if (uname.length < 3) uname = _deriveUsername(email);
      final claimed = await CloudSync.I.claimUsername(uname, uid);
      if (!claimed) uname = '${uname}_$uid'.substring(0, 30);
      final me = RzUser(
        id: uid,
        username: uname,
        name: oldMe?.name ?? _deriveName(email),
        avatar: (oldMe?.avatar.startsWith('http') ?? false)
            ? oldMe!.avatar
            : '',
        email: email,
      );
      await CloudDb.instance.put('${CloudConfig.nUsers}/$uid', {
        'uid': uid,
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
      // Clean cut from the fake dataset — real account, real (empty) world.
      DemoData.I.adoptRealUser(me);
      await CloudSync.I.attach(uid);
      _current = me;
      return me;
    } catch (_) {
      return null;
    }
  }

  // ────────────────────────────────────────────────────── LOGOUT ──
  @override
  Future<void> logout() async {
    await CloudAuth.instance.signOut();
    await CloudSync.I.detach();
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
    unawaitedCloud(CloudSync.I.pushProfile(nu));
  }

  @override
  Future<void> switchAccount(String userId) async {
    // REAL multi-account: the signed-out session → login screen.
    await logout();
    throw CloudAuthException(
        'switch', 'Sign in with the other account to switch.');
  }

  @override
  Future<void> deactivate() async {
    // REAL deactivation: clear the local cache, keep the cloud account.
    await logout();
    final p = await SharedPreferences.getInstance();
    await p.remove('rz_state_v2');
  }

  @override
  Future<void> deleteAccount() async {
    final uid = CloudAuth.instance.uid;
    if (uid != null) {
      final uname = _current?.username.toLowerCase();
      await CloudDb.instance.remove('${CloudConfig.nUsers}/$uid');
      if (uname != null && uname.isNotEmpty) {
        await CloudDb.instance.remove('${CloudConfig.nUsernames}/$uname');
      }
      await CloudDb.instance.remove('${CloudConfig.nFollows}/$uid');
      await CloudDb.instance.remove('${CloudConfig.nUserChats}/$uid');
      await CloudDb.instance.remove('${CloudConfig.nSaves}/$uid');
      await CloudDb.instance.remove('${CloudConfig.nStories}/$uid');
      await CloudDb.instance.remove('${CloudConfig.nLives}/$uid');
    }
    await CloudAuth.instance.deleteAccount();
    await CloudSync.I.detach();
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
    unawaitedCloud(CloudSync.I.pushProfile(nu));
  }

  @override
  Future<void> changePassword(String newPassword) async {
    if (newPassword.length < 6) {
      throw CloudAuthException('weak', 'Password must be at least 6 characters.');
    }
    await CloudAuth.instance.changePassword(newPassword);
  }

  @override
  Future<bool> verifyCredentials(String email, String password) async {
    try {
      await CloudAuth.instance.signIn(email, password);
      return true;
    } on CloudAuthException {
      return false;
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    await CloudAuth.instance.sendPasswordReset(email);
  }

  // ───────────────────────────────── HONEST FEATURE GATES ──
  @override
  Future<RzUser> loginWithPhone(String phone, String otp) async {
    throw CloudAuthException('phone',
        'Phone login activates with SMS credits — use email for now.');
  }

  @override
  Future<RzUser> loginWithOAuth(OAuthProvider provider) async {
    throw CloudAuthException(
        'oauth',
        provider == OAuthProvider.google
            ? 'Google login is coming in the next update — use email for now.'
            : 'Apple login is coming in the next update — use email for now.');
  }
}

/// Fire-and-forget with swallowed errors (cloud retries on its own loop).
void unawaitedCloud(Future<void> f) {
  f.catchError((_) {});
}

/// Convenience latency holder (kept for older call sites).
class AppLatency {
  static const fast = Duration(milliseconds: 350);
  static const medium = Duration(milliseconds: 700);
}
