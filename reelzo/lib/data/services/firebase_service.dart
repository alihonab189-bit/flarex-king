import 'dart:async';

import 'package:flutter/foundation.dart';

/// App runtime mode — Demo (device-local, persisted) or Firebase.
///
/// This build has no Firebase SDKs bundled: the app always runs on the REAL
/// device-local data layer (RzStore) — accounts, posts, reels, stories,
/// chats, follows and settings are genuinely created and persisted on the
/// device. Repositories check [demoMode] and route accordingly.
class FirebaseService {
  FirebaseService._();
  static final FirebaseService instance = FirebaseService._();

  static const String demoModeKey = 'rz_demo_mode';

  bool _demoMode = true;
  bool get demoMode => _demoMode;
  bool get connected => !_demoMode;

  final _modeController = StreamController<bool>.broadcast();
  Stream<bool> get modeStream => _modeController.stream;

  Future<void> initialize() async {
    _demoMode = true; // device-local mode (no backend bundled)
    debugPrint('🔵 FLAREX KING running in DEVICE-LOCAL mode (real persisted data)');
    _modeController.add(_demoMode);
  }
}
