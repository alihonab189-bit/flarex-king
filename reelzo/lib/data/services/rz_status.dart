import 'dart:async';

import 'rz_node_db.dart';
import 'rz_paths.dart';

/// FLAREX NET — network status + presence.
///
/// v4 has no cloud to probe: the app IS the network. Status reflects the
/// local engine + mesh reality, and presence is a heartbeat inside the
/// device's own database that gossips to peers (other devices see you
/// online while your beacons keep arriving).
class RzStatus {
  RzStatus._();
  static final RzStatus I = RzStatus._();

  final StreamController<NetStatus> _statusCtrl =
      StreamController<NetStatus>.broadcast();
  Stream<NetStatus> get statusStream => _statusCtrl.stream;

  NetStatus _status = NetStatus.local;
  NetStatus get status => _status;

  /// Compatibility gate for old call sites: v4 is ALWAYS the real local
  /// network mode — there is no demo mode in FLAREX NET.
  bool get demoMode => false;
  bool get connected => _started;
  bool get localMode => true;

  Timer? _presenceTimer;
  String? _presenceUid;
  bool _started = false;

  Future<void> initialize() async {
    if (!_started) {
      await RzNodeDB.I.open();
      _started = true;
      _setStatus(NetStatus.local);
    }
  }

  void startPresence(String uid) {
    _presenceUid = uid;
    _presenceTimer?.cancel();
    _beat();
    _presenceTimer = Timer.periodic(const Duration(seconds: 45), (_) => _beat());
  }

  Future<void> _beat() async {
    final uid = _presenceUid;
    if (uid == null || uid.isEmpty) return;
    await RzNodeDB.I.put('${RzDbPaths.nPresence}/$uid', {
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  void stopPresence() {
    _presenceTimer?.cancel();
    _presenceTimer = null;
    _presenceUid = null;
  }

  /// Kept for API parity with the old cloud service — in v4 "degrading" is
  /// a no-op because the local engine never fails to open.
  void degradeToOffline() => _setStatus(NetStatus.local);

  void _setStatus(NetStatus s) {
    _status = s;
    if (!_statusCtrl.isClosed) _statusCtrl.add(s);
  }

  String get statusText => switch (_status) {
        NetStatus.local => 'FLAREX NET active',
        NetStatus.offline => 'Local vault only',
        NetStatus.online => 'FLAREX NET active',
      };
}

enum NetStatus { local, offline, online }
