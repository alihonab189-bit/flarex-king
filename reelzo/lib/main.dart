import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/local/rz_store.dart';
import 'data/services/cloud_config.dart';
import 'data/services/cloud_sync.dart';
import 'data/services/firebase_service.dart';
import 'providers/settings_providers.dart' show preloadStringSets;
import 'providers/sync_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF07070D),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Persistence first — restores the cached cloud snapshot (warm start).
  await RzStore.I.init();
  await preloadStringSets();

  // Flush state to disk the moment the app leaves the foreground.
  AppLifecycleListener(
    onHide: () => RzStore.I.save(),
    onPause: () => RzStore.I.save(),
  );

  // v3.0.1+ STARTUP CONTRACT — UI FIRST, ALWAYS.
  // Cloud boots in the background with a hard ceiling; the splash has its
  // own watchdog so the user NEVER stares at a frozen splash screen.
  unawaited(_bootCloud());
  runApp(ProviderScope(child: const ReelzoApp()));
}

Future<void> _bootCloud() async {
  try {
    await FirebaseService.instance
        .initialize()
        .timeout(CloudConfig.bootTimeout, onTimeout: () {
      FirebaseService.instance.degradeToOffline();
    });
  } catch (_) {
    FirebaseService.instance.degradeToOffline();
  }
  // Hook the sync engine's dataset merges into riverpod lookups.
  CloudSync.onDatasetChanged = bumpDatasetVersion;
}
