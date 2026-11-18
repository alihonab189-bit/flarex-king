import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/utils/audio_selection.dart' show RzNodeDbMediaHook;
import 'data/local/rz_store.dart';
import 'data/services/rz_chunk_vault.dart';
import 'data/services/rz_node_db.dart';
import 'data/services/rz_paths.dart';
import 'data/services/rz_status.dart';
import 'data/services/rz_sync.dart';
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

  // Persistence first — restores the device vault (warm start).
  await RzStore.I.init();
  await preloadStringSets();

  // Flush state to disk the moment the app leaves the foreground.
  // v4.3.0 — force=true: a backgrounded app MUST hit disk even if the
  // 2s signature loop has not fired yet (swipe-away safety).
  AppLifecycleListener(
    onHide: () => RzStore.I.save(force: true),
    onPause: () => RzStore.I.save(force: true),
  );

  // v4.0.0 STARTUP CONTRACT — UI FIRST, ALWAYS.
  // v4.8.0 — the mesh radios are gone entirely: the device database and
  // the local chunk vault boot in the background in milliseconds.
  unawaited(_bootNet());
  runApp(ProviderScope(child: const ReelzoApp()));
}

Future<void> _bootNet() async {
  try {
    await RzNodeDB.I.open(); // own embedded database engine
    await RzChunkVault.I.open(); // local chunked media vault
    await RzStatus.I.initialize();
  } catch (e) {
    debugPrint('bootNet: $e');
  }
  // Hook the sync engine's dataset merges into riverpod lookups — and
  // every merge marks the store dirty so content is flushed to disk
  // within 400ms of ANY change (survives swipe-away / process kill).
  RzSync.onDatasetChanged = () {
    bumpDatasetVersion();
    RzStore.I.markDirty();
  };
  // v4.8.0 — media hooks resolve from the LOCAL vault only. The mesh
  // chunk-puller is gone; a missing chunk stays missing (nothing to pull).
  RzNodeDbMediaHook.manifestImpl = (id) {
    final v = RzNodeDB.I.peek('${RzDbPaths.nVaultManifests}/$id');
    return v is Map ? v : null;
  };
}
