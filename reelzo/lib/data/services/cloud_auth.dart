import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_config.dart';

/// REAL Firebase Authentication client (Identity Toolkit REST).
///
/// Accounts live on Google's servers — sign-ups create real users, sign-ins
/// verify the password server-side, sessions auto-rotate the 1-hour token.
/// Nothing here is simulated; failures surface as [CloudAuthException] with
/// human-readable messages.
class CloudAuth {
  CloudAuth._();
  static final CloudAuth instance = CloudAuth._();

  String? _idToken;
  String? _refreshToken;
  String? _uid;
  String? _email;
  DateTime _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);
  final _client = http.Client();

  String? get uid => _uid;
  String? get email => _email;
  bool get isSignedIn => _uid != null && _idToken != null;

  /// Valid id token — refreshes transparently when < 2 min of life left.
  Future<String?> token() async {
    if (!isSignedIn) return null;
    final safeUntil = _expiresAt.subtract(const Duration(minutes: 2));
    if (DateTime.now().isAfter(safeUntil)) {
      try {
        await refresh().timeout(CloudConfig.opTimeout);
      } catch (_) {
        return _idToken; // stale token is often still accepted briefly
      }
    }
    return _idToken;
  }

  // ── Persisted session (survives restarts) ──────────────────────────────
  static const _kRefresh = 'rz_fb_refresh';
  static const _kUid = 'rz_fb_uid';
  static const _kEmail = 'rz_fb_email';

  Future<void> persist() async {
    final p = await SharedPreferences.getInstance();
    if (_refreshToken == null) return;
    await p.setString(_kRefresh, _refreshToken!);
    if (_uid != null) await p.setString(_kUid, _uid!);
    if (_email != null) await p.setString(_kEmail, _email!);
  }

  Future<void> clearPersisted() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kRefresh);
    await p.remove(_kUid);
    await p.remove(_kEmail);
  }

  /// Restore + verify the saved session (refresh round-trip = REAL check).
  Future<bool> restore() async {
    final p = await SharedPreferences.getInstance();
    final rt = p.getString(_kRefresh);
    if (rt == null || rt.isEmpty) return false;
    _refreshToken = rt;
    _uid = p.getString(_kUid);
    _email = p.getString(_kEmail);
    try {
      await refresh().timeout(CloudConfig.opTimeout);
      return isSignedIn;
    } catch (_) {
      await clearPersisted();
      _uid = _idToken = _refreshToken = null;
      return false;
    }
  }

  // ── Core REST calls ────────────────────────────────────────────────────
  Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body,
      {bool formEncoded = false}) async {
    late http.Response r;
    try {
      r = await _client
          .post(Uri.parse(url),
              headers: {
                'Content-Type': formEncoded
                    ? 'application/x-www-form-urlencoded'
                    : 'application/json'
              },
              body: formEncoded
                  ? body.entries
                      .map((e) =>
                          '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent('${e.value}')}')
                      .join('&')
                  : jsonEncode(body))
          .timeout(CloudConfig.opTimeout);
    } on TimeoutException {
      throw CloudAuthException('network-slow',
          'Connection too slow — check internet and try again.');
    } catch (_) {
      throw CloudAuthException('network',
          'No internet connection — FLAREX needs internet to sign in.');
    }
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {
      throw CloudAuthException('bad-response',
          'Server returned an unexpected response (${r.statusCode}).');
    }
    if (r.statusCode >= 400 || j['error'] != null) {
      final err = j['error'];
      final code =
          err is Map ? '${err['message']}' : '${err ?? r.statusCode}';
      throw CloudAuthException(code, friendly(code));
    }
    return j;
  }

  /// Create a REAL account on Google's Identity platform.
  Future<({String uid, String email})> signUp(
      String email, String password) async {
    final j = await _post('${CloudConfig.idpBase}/accounts:signUp?key='
        '${CloudConfig.apiKey}', {
      'email': email.trim(),
      'password': password,
      'returnSecureToken': true,
    });
    _absorb(j, fallbackEmail: email.trim());
    await persist();
    return (uid: _uid!, email: _email!);
  }

  /// Verify credentials against Google — the REAL login.
  Future<({String uid, String email})> signIn(
      String email, String password) async {
    final j = await _post(
        '${CloudConfig.idpBase}/accounts:signInWithPassword?key='
        '${CloudConfig.apiKey}',
        {'email': email.trim(), 'password': password, 'returnSecureToken': true});
    _absorb(j, fallbackEmail: email.trim());
    await persist();
    return (uid: _uid!, email: _email!);
  }

  Future<void> refresh() async {
    if (_refreshToken == null) throw CloudAuthException('no-session', '');
    final j = await _post('${CloudConfig.tokenBase}/token?key='
        '${CloudConfig.apiKey}',
        {'grant_type': 'refresh_token', 'refresh_token': _refreshToken},
        formEncoded: true);
    _idToken = j['id_token'] as String?;
    _refreshToken = (j['refresh_token'] ?? _refreshToken) as String?;
    final expiresIn = int.tryParse('${j['expires_in']}' ?? '') ?? 3600;
    _expiresAt = DateTime.now().add(Duration(seconds: expiresIn));
    _uid ??= j['user_id'] as String?;
    await persist();
  }

  /// Send the REAL password-reset email.
  Future<void> sendPasswordReset(String email) async {
    await _post('${CloudConfig.idpBase}/accounts:sendOobCode?key='
        '${CloudConfig.apiKey}', {
      'requestType': 'PASSWORD_RESET',
      'email': email.trim(),
    });
  }

  /// Change password (server-side; requires fresh-enough session).
  Future<void> changePassword(String newPassword) async {
    final t = await token();
    if (t == null) throw CloudAuthException('no-session', 'Not signed in.');
    await _post('${CloudConfig.idpBase}/accounts:update?key='
        '${CloudConfig.apiKey}', {'idToken': t, 'password': newPassword});
  }

  /// Re-verify credentials before sensitive ops (delete account…).
  Future<void> reverify(String email, String password) async {
    await signIn(email, password);
  }

  /// REAL account removal on Google's identity platform.
  Future<void> deleteAccount() async {
    final t = await token();
    if (t == null) return;
    try {
      await _post('${CloudConfig.idpBase}/accounts:delete?key='
          '${CloudConfig.apiKey}', {'idToken': t});
    } finally {
      signOutLocal();
    }
  }

  void signOutLocal() {
    _uid = _idToken = _refreshToken = _email = null;
    _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  Future<void> signOutLocal2() async {
    signOutLocal();
    await clearPersisted();
  }

  //  Public alias so repositories read one obvious API.
  Future<void> signOut() => signOutLocal2();

  void _absorb(Map<String, dynamic> j, {String? fallbackEmail}) {
    _idToken = j['idToken'] as String?;
    _refreshToken = j['refreshToken'] as String?;
    _uid = (j['localId'] ?? _uid) as String?;
    _email = (j['email'] ?? fallbackEmail) as String?;
    final expiresIn = int.tryParse('${j['expiresIn']}' ?? '') ?? 3600;
    _expiresAt = DateTime.now().add(Duration(seconds: expiresIn));
  }

  static String friendly(String code) {
    switch (code) {
      case 'EMAIL_EXISTS':
        return 'This email already has an account — sign in instead.';
      case 'EMAIL_NOT_FOUND':
      case 'INVALID_LOGIN_CREDENTIALS':
      case 'INVALID_PASSWORD':
        return 'Wrong email or password.';
      case 'TOO_MANY_ATTEMPTS_TRY_LATER':
        return 'Too many attempts — wait a minute and try again.';
      case 'WEAK_PASSWORD':
        return 'Password must be at least 6 characters.';
      case 'INVALID_EMAIL':
        return 'That email address looks invalid.';
      case 'USER_DISABLED':
        return 'This account has been disabled.';
      case 'NETWORK_UNAVAILABLE':
      case 'network':
      case 'network-slow':
        return 'No/stable internet — please check your connection.';
      case 'OPERATION_NOT_ALLOWED':
        return 'Email sign-in is disabled for this project.';
      default:
        if (code.contains('PERMISSION')) {
          return 'Permission denied by server rules.';
        }
        return 'Sign-in failed ($code). Please try again.';
    }
  }
}

class CloudAuthException implements Exception {
  final String code;
  final String message;
  CloudAuthException(this.code, this.message);
  @override
  String toString() => message.isEmpty ? code : message;
}

/// Dev-only diagnostic (stripped in release).
void dbgCloud(String msg) {
  if (kDebugMode) debugPrint('☁️ $msg');
}
