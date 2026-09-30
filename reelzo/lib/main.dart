import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'data/local/rz_store.dart';
import 'data/services/firebase_service.dart';
import 'providers/settings_providers.dart' show preloadStringSets;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF07070D),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Persistence first — DemoData restores from the saved session before
  // any provider reads it; autosave ticks every 6s afterwards.
  await RzStore.I.init();

  // Synchronous caches (followed tags, muted stories) before the first frame.
  await preloadStringSets();

  // Bootstrap Firebase when configured; otherwise Reelzo runs in Demo Mode
  // with the full in-memory data layer (zero-config instant run).
  await FirebaseService.instance.initialize();

  // Flush state to disk the moment the app leaves the foreground.
  AppLifecycleListener(
    onHide: () => RzStore.I.save(),
    onPause: () => RzStore.I.save(),
  );

  runApp(const ProviderScope(child: ReelzoApp()));
}
