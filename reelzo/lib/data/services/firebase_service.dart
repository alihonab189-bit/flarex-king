import 'dart:async';

import 'package:flutter/foundation.dart';

import 'cloud_auth.dart';
import 'cloud_config.dart';
import 'cloud_db.dart';

/// Cloud runtime status of the REAL Firebase backend.
enum CloudStatus {
  connecting, // booting / verifying session
  online, // auth OK + database reachable
  locked, // auth OK but RTDB rules not applied yet (permission denied)
  offline, // no/lost connectivity — running on the local cache
}

/// FLAREX KING cloud coordinator — REAL Firebase backend (flarex-be4af).
///
/// Startup contract (v3.0.1+ architecture — the app NEVER waits on network):
///  • [initialize] runs in the BACKGROUND after runApp with a hard ceiling.
///  • Every operation is time-boxed; failures degrade gracefully to the
///    device cache and keep retrying with backoff.
///  • Presence = 45 s heartbeat to presence/{uid} (online = seen < 2 min).
class FirebaseService {
  FirebaseService._();
  static final FirebaseService instance = FirebaseService._();

  CloudStatus _status = CloudStatus.connecting;
  CloudStatus get status => _status;

  final _statusCtrl = StreamController<CloudStatus>.broadcast();
  Stream<CloudStatus> get statusStream => _statusCtrl.stream;

  /// Legacy compatibility flag — the app now ALWAYS runs the real backend.
  /// (Repositories are local-first; cloud pushes are queued when offline.)
  bool get demoMode => false;
  bool get connected => _status == CloudStatus.online;

  Timer? _presenceTimer;
  Timer? _retryTimer;
  int _misses = 0;

  Future<void> initialize() async {
    _setStatus(CloudStatus.connecting);

    // 1) Restore + verify the REAL saved session (token refresh round-trip).
    var signedIn = CloudAuth.instance.isSignedIn;
    if (!signedIn) {
      try {
        signedIn = await CloudAuth.instance
            .restore()
            .timeout(CloudConfig.opTimeout);
      } catch (_) {
        signedIn = false;
      }
    }

    // 2) Probe the database reachability (rules state).
    if (signedIn) {
      await _probe();
    } else {
      _setStatus(CloudStatus.offline);
    }

    // 3) Keep retrying in the background until the cloud is live.
    _startRetryLoop();
    dbgCloud('init done — status=$_status signedIn=$signedIn');
  }

  /// One reachability probe → online / locked.
  Future<void> _probe() async {
    try {
      await CloudDb.instance
          .get('_meta/health', timeout: CloudConfig.opTimeout)
          .timeout(CloudConfig.opTimeout);
      _setStatus(CloudStatus.online);
      _misses = 0;
    } on CloudDbLockedException {
      _setStatus(CloudStatus.locked);
    } catch (_) {
      _setStatus(CloudStatus.offline);
    }
  }

  void _startRetryLoop() {
    _retryTimer?.cancel();
    _retryTimer = Timer.periodic(const Duration(seconds: 25), (_) async {
      if (_status == CloudStatus.online) return;
      if (!CloudAuth.instance.isSignedIn) return;
      await _probe();
    });
  }

  /// REAL presence heartbeat — presence/{uid} = {ts}; also refreshes the
  /// users/{uid}/lastSeen field for "active X ago" labels.
  void startPresence(String uid) {
    _presenceTimer?.cancel();
    unawaited(_beat(uid));
    _presenceTimer = Timer.periodic(CloudConfig.presenceEvery, (_) {
      if (_status == CloudStatus.online || _status == CloudStatus.locked) {
        unawaited(_beat(uid));
      }
    });
  }

  Future<void> _beat(String uid) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final ok = await CloudDb.instance.patch({
      '${CloudConfig.nPresence}/$uid': {'ts': now},
      '${CloudConfig.nUsers}/$uid/lastSeen': now,
    }, timeout: const Duration(seconds: 8));
    if (!ok) {
      _misses++;
      if (_misses >= 3 && _status == CloudStatus.online) {
        degradeToOffline();
      }
    } else {
      _misses = 0;
      if (_status == CloudStatus.offline) unawaited(_probe());
    }
  }

  void stopPresence() {
    _presenceTimer?.cancel();
    _presenceTimer = null;
  }

  void degradeToOffline() {
    _setStatus(CloudStatus.offline);
    _startRetryLoop();
  }

  void _setStatus(CloudStatus s) {
    if (_status == s) return;
    _status = s;
    if (!_statusCtrl.isClosed) _statusCtrl.add(s);
    debugPrint('☁️ FLAREX cloud: $s');
  }

  /// Human-readable line for the settings "Cloud" tile.
  String get statusText => switch (_status) {
        CloudStatus.connecting => 'Connecting to FLAREX Cloud…',
        CloudStatus.online => 'Cloud connected — everything synced',
        CloudStatus.locked => 'Cloud locked — database rules pending',
        CloudStatus.offline => 'Offline — data will sync automatically',
      };
}
