import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/utils/audio_selection.dart';
import 'data/local/rz_store.dart';
import 'data/services/rz_chunk_vault.dart';
import 'data/services/rz_guard.dart';
import 'data/services/rz_mesh.dart';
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
  // FLAREX NET is fully offline: the device database, the 3GB chunk vault
  // and the mesh radios all boot in the background in milliseconds — there
  // is no network handshake anywhere in the startup path.
  unawaited(_bootNet());
  runApp(ProviderScope(child: const ReelzoApp()));
}

Future<void> _bootNet() async {
  try {
    await RzNodeDB.I.open(); // own embedded database engine
    await RzChunkVault.I.open(); // 3GB chunked media vault
    await RzStatus.I.initialize();
    // v4.4.0 GUARD — verified bans spread through the chain via the mesh.
    RzGuard.wireBroadcast((env) => RzMesh.I.broadcastEnvelope(env));
  } catch (e) {
    debugPrint('bootNet: $e');
  }
  // Hook the sync engine's dataset merges into riverpod lookups — and
  // v4.2.0: every merge marks the store dirty so content is flushed to
  // disk within 400ms of ANY change (survives swipe-away / process kill).
  RzSync.onDatasetChanged = () {
    bumpDatasetVersion();
    RzStore.I.markDirty();
  };
  // v4.7.0 — wire the media hooks so audio players can pull missing
  // chunks from the mesh while the user is LOOKING at the content
  // (the old fail-fast path showed "file not found" for seconds-away data).
  RzMeshMediaHook.requestChunksImpl = (m) => RzMesh.I.requestManifestChunks(m);
  RzNodeDbMediaHook.manifestImpl = (id) {
    final v = RzNodeDB.I.peek('${RzDbPaths.nVaultManifests}/$id');
    return v is Map ? v : null;
  };
  // v4.7.0 — the video player pulls its own missing chunks too.
  RzChunkVault.wireMeshChunkRequester(
      (m) => RzMesh.I.requestManifestChunks(m));
}
