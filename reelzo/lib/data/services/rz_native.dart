import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// FLAREX NET — native bridge (Android) for the FLAREX Direct chain.
///
/// Three responsibilities, all requested ONCE at login with a clear
/// explanation (Play-Store friendly):
///   1. NEARBY DEVICES / LOCATION — service discovery for FLAREX Direct.
///   2. STORAGE (photos/media)   — the 3GB vault + media import.
///   3. BATTERY OPTIMIZATION IGNORE — the chain must not be killed.
///
/// It also owns the persistent "FLAREX DIRECT is running" foreground
/// service — the chain lives under that notification and therefore
/// survives aggressive OEM background killers (Xiaomi/Oppo style).
class RzNative {
  RzNative._();
  static const MethodChannel _ch = MethodChannel('flarex/native');

  static bool _started = false;

  /// Full login-time setup: runtime permissions → battery exemption →
  /// foreground chain service. Safe to call repeatedly; the heavy parts
  /// run only once per install (persisted flag).
  static Future<void> ensureChainRuntime({bool firstLogin = false}) async {
    try {
      final p = await SharedPreferences.getInstance();
      final done = p.getBool('rz_chain_runtime_ok') ?? false;
      await _requestRuntimePermissions(ask: firstLogin || !done);
      await requestBatteryExemption(ask: firstLogin || !done);
      await startDirect();
      if (!done) await p.setBool('rz_chain_runtime_ok', true);
    } catch (e) {
      debugPrint('RzNative.ensureChainRuntime: $e');
    }
  }

  /// Nearby devices + storage + notifications. Never throws.
  static Future<void> _requestRuntimePermissions({required bool ask}) async {
    if (!ask) return;
    try {
      // 1) NEARBY — discovery for FLAREX Direct. Android 12+ exposes the
      // dedicated nearbyWifiDevices permission; older needs location.
      if (await Permission.nearbyWifiDevices.isGranted == false) {
        await [
          Permission.locationWhenInUse,
          Permission.location,
        ].request();
        await Permission.nearbyWifiDevices.request();
      }
      // 2) STORAGE — the 3GB vault + media import.
      await [
        Permission.videos,
        Permission.photos,
        Permission.mediaLibrary,
        Permission.storage,
      ].request();
      // 3) NOTIFICATIONS — the persistent chain notification itself.
      await [Permission.notification].request();
    } catch (e) {
      debugPrint('RzNative.permissions: $e');
    }
  }

  /// Ask the system to exempt the chain from battery optimization
  /// ("Allow FLAREX KING to always run in the background?").
  static Future<void> requestBatteryExemption({required bool ask}) async {
    if (!ask || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _ch.invokeMethod('batteryIgnore');
    } catch (e) {
      debugPrint('RzNative.batteryIgnore: $e');
    }
  }

  /// Real free bytes on the app storage volume (StatFs). Returns -1 when
  /// the platform cannot answer — callers must then fail safe.
  static Future<int> freeBytes() async {
    try {
      if (defaultTargetPlatform != TargetPlatform.android) return -1;
      final v = await _ch.invokeMethod('freeBytes');
      return (v is num) ? v.toInt() : -1;
    } catch (e) {
      debugPrint('RzNative.freeBytes: $e');
      return -1;
    }
  }

  /// Start the persistent "FLAREX DIRECT is running" foreground service.
  static Future<void> startDirect() async {
    if (_started) return;
    try {
      if (defaultTargetPlatform != TargetPlatform.android) return;
      await _ch.invokeMethod('startDirect');
      _started = true;
    } catch (e) {
      debugPrint('RzNative.startDirect: $e');
    }
  }

  /// Stop the foreground service (logout only).
  static Future<void> stopDirect() async {
    try {
      if (defaultTargetPlatform != TargetPlatform.android) return;
      await _ch.invokeMethod('stopDirect');
      _started = false;
    } catch (e) {
      debugPrint('RzNative.stopDirect: $e');
    }
  }
}
