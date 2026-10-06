import 'dart:async';
import 'dart:io';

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

  // v4.6.0 INTERNET TRANSPORT — FLAREX Direct rides the user's own
  // internet connection. This detects WHICH pipes are up right now
  // (WiFi, mobile data, or both) from the real network interfaces, so
  // the whole UI can say the truth: the chain runs over YOUR internet.
  String _transport = '';

  /// 'WiFi' | 'Mobile Data' | 'WiFi + Mobile Data' | '' (unknown yet).
  String get transportLabel => _transport;

  bool _isLanName(String name) =>
      name.startsWith('wlan') ||
      name.startsWith('eth') ||
      name.startsWith('ap') ||
      name.startsWith('swlan');

  bool _isDataName(String name) =>
      name.startsWith('rmnet') ||
      name.startsWith('ccmni') ||
      name.startsWith('usb') ||
      name.startsWith('wwan');

  Future<void> _detectTransport() async {
    try {
      var wifi = false, data = false;
      final ifaces = await NetworkInterface.list(
          includeLoopback: false, type: InternetAddressType.IPv4);
      for (final i in ifaces) {
        if (i.addresses.any((a) =>
            !a.isLoopback && !a.address.startsWith('169.254'))) {
          if (_isLanName(i.name)) wifi = true;
          if (_isDataName(i.name)) data = true;
        }
      }
      _transport = (wifi && data)
          ? 'WiFi + Mobile Data'
          : wifi
              ? 'WiFi'
              : data
                  ? 'Mobile Data'
                  : '';
    } catch (_) {}
  }

  Future<void> initialize() async {
    if (!_started) {
      await RzNodeDB.I.open();
      _started = true;
      _setStatus(NetStatus.local);
      unawaited(_detectTransport());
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
    unawaited(_detectTransport()); // keep the transport label live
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
        NetStatus.local => _transport.isEmpty
            ? 'FLAREX Direct active'
            : 'FLAREX Direct active — riding your $_transport',
        NetStatus.offline => 'Local vault only',
        NetStatus.online => _transport.isEmpty
            ? 'FLAREX Direct active'
            : 'FLAREX Direct active — riding your $_transport',
      };
}

enum NetStatus { local, offline, online }
