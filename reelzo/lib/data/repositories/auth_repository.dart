import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../models/user_model.dart';
import '../demo/demo_data.dart';
import '../services/firebase_service.dart';

/// Abstract auth contract — same surface for Firebase & Demo backends.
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
  /// REAL local credential change (device-local accounts).
  Future<void> changePassword(String newPassword);
  /// True when [email] + [password] match the stored local credential.
  Future<bool> verifyCredentials(String email, String password);
}

enum OAuthProvider { google, apple }

class AuthRepositoryImpl implements AuthRepository {
  final Ref _ref;
  RzUser? _current;
  AuthRepositoryImpl(this._ref);

  bool get _demo => FirebaseService.instance.demoMode;
  RzUser? get _demoMe => _demo ? DemoData.I.me : null;

  @override
  RzUser? get currentUser => _current;

  @override
  Future<RzUser?> restoreSession() async {
    if (_demo) {
      final prefs = await SharedPreferences.getInstance();
      final loggedIn = prefs.getBool('rz_demo_logged_in') ?? false;
      final uid = prefs.getString('rz_demo_uid') ?? DemoData.I.currentUserId;
      DemoData.I.currentUserId = uid;
      _current = loggedIn ? _demoMe : null;
      return _current;
    }
    // ── Firebase mode ──────────────────────────────────────────────────
    // final fbUser = FirebaseAuth.instance.currentUser;
    // if (fbUser == null) return null;
    // final doc = await FirebaseFirestore.instance
    //     .collection('users').doc(fbUser.uid).get();
    // _current = RzUser.fromFirestore(doc);
    // return _current;
    return null;
  }

  @override
  Future<RzUser> loginWithEmail(String email, String password) async {
    if (_demo) {
      await Future.delayed(AppLatency.medium);
      final me = _demoMe!;
      // Local accounts validate their stored credential (real check).
      final stored = await _credentialFor(email);
      if (stored != null && stored != password) {
        throw Exception('Incorrect password for this account');
      }
      // Remember the credential for future logins.
      await _storeCredential(email, password);
      // Keep the profile's email in sync.
      final i = DemoData.I.users.indexWhere((u) => u.id == me.id);
      if (i >= 0 && DemoData.I.users[i].email != email) {
        DemoData.I.users[i] = DemoData.I.users[i].copyWith(email: email);
      }
      await _persist(uid: me.id);
      _current = _demoMe;
      return _current!;
    }
    // FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password)
    throw UnimplementedError('Wire FirebaseAuth here');
  }

  @override
  Future<RzUser> loginWithPhone(String phone, String otp) async {
    if (_demo) {
      await Future.delayed(AppLatency.fast);
      final me = _demoMe!;
      await _persist(uid: me.id);
      _current = me;
      return me;
    }
    // ConfirmationResult → confirm(otp) → load profile
    throw UnimplementedError('Wire phone auth here');
  }

  @override
  Future<RzUser> loginWithOAuth(OAuthProvider provider) async {
    if (_demo) {
      await Future.delayed(AppLatency.medium);
      final me = _demoMe!;
      await _persist(uid: me.id);
      _current = me;
      return me;
    }
    // google_sign_in / sign_in_with_apple → credential → signInWithCredential
    throw UnimplementedError('Wire OAuth here');
  }

  @override
  Future<RzUser> signup({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    if (_demo) {
      await Future.delayed(AppLatency.medium);
      // Username must be unique + well-formed (Edit Profile enforces the
      // same rules later — keep them consistent from day one).
      final uname = username.trim().toLowerCase();
      if (uname.length < 3 || uname.length > 30) {
        throw Exception('Username must be 3–30 characters');
      }
      if (!RegExp(r'^[a-z0-9._]+$').hasMatch(uname)) {
        throw Exception('Only letters, numbers, dots & underscores allowed');
      }
      if (DemoData.I.users.any((u) => u.username.toLowerCase() == uname)) {
        throw Exception('Username @$uname is already taken');
      }
      final nu = RzUser(
        id: 'me_${const Uuid().v4().substring(0, 6)}',
        username: uname,
        name: name,
        avatar: 'assets/demo/avatars/user_01.png',
        email: email,
        followers: 0,
        following: 0,
        postsCount: 0,
      );
      DemoData.I.users.add(nu);
      DemoData.I.currentUserId = nu.id;
      await _storeCredential(email, password);
      await _persist(uid: nu.id);
      _current = nu;
      return nu;
    }
    // createUserWithEmailAndPassword → write profile doc
    throw UnimplementedError('Wire signup here');
  }

  @override
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('rz_demo_logged_in', false);
    _current = null;
  }

  @override
  Future<void> updateAccountType(AccountType type) async {
    if (_demo) {
      final i = DemoData.I.users.indexWhere((u) => u.id == DemoData.I.currentUserId);
      DemoData.I.users[i] = DemoData.I.users[i].copyWith(accountType: type);
      _current = DemoData.I.users[i];
    }
    // Firestore update
  }

  @override
  Future<void> switchAccount(String userId) async {
    if (_demo) {
      await _persist(uid: userId, loggedIn: true);
      DemoData.I.currentUserId = userId;
      _current = DemoData.I.userById(userId);
    }
  }

  @override
  Future<void> deactivate() async {
    if (_demo) {
      // REAL local deactivation: clear the persisted session + autosaved
      // state so the next launch starts fresh (like a signed-out device).
      await logout();
      final p = await SharedPreferences.getInstance();
      await p.remove('rz_state_v1');
    }
  }

  @override
  Future<void> deleteAccount() async {
    if (_demo) {
      // REAL delete: wipe autosaved world + session, then sign out.
      await logout();
      final p = await SharedPreferences.getInstance();
      await p.clear();
    }
  }

  @override
  Future<void> setPrivate(bool value) async {
    if (_demo) {
      final i = DemoData.I.users.indexWhere((u) => u.id == DemoData.I.currentUserId);
      DemoData.I.users[i] = DemoData.I.users[i].copyWith(isPrivate: value);
      _current = DemoData.I.users[i];
    }
  }

  // ── REAL local credential store (email → password) ────────────────────
  static const _credKey = 'rz_credentials_v1';

  Future<Map<String, String>> _credentials() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_credKey);
      if (raw == null) return {};
      return Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<String?> _credentialFor(String email) async =>
      (await _credentials())[email.trim().toLowerCase()];

  Future<void> _storeCredential(String email, String password) async {
    try {
      final p = await SharedPreferences.getInstance();
      final map = await _credentials();
      map[email.trim().toLowerCase()] = password;
      await p.setString(_credKey, jsonEncode(map));
    } catch (_) {}
  }

  @override
  Future<bool> verifyCredentials(String email, String password) async =>
      await _credentialFor(email) == password;

  @override
  Future<void> changePassword(String newPassword) async {
    final me = _current ?? _demoMe;
    if (me == null) return;
    final email = me.email.isNotEmpty ? me.email : 'me@flarex.app';
    await _storeCredential(email, newPassword);
  }

  Future<void> _persist({required String uid, bool loggedIn = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('rz_demo_logged_in', loggedIn);
    await prefs.setString('rz_demo_uid', uid);
  }
}

/// Convenience latency holder (avoids importing constants everywhere).
class AppLatency {
  static const fast = Duration(milliseconds: 350);
  static const medium = Duration(milliseconds: 700);
  static final rng = Random();
}
