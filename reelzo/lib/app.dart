import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/router/app_router.dart';
import 'core/theme/reelzo_theme.dart';
import 'features/chat/incoming_call_screen.dart';
import 'providers/realtime_providers.dart';
import 'providers/settings_providers.dart';

/// Root widget. Dark Premium by default with an in-app light fallback.
class ReelzoApp extends ConsumerWidget {
  const ReelzoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final mode = ref.watch(themeModeProvider);
    // Accessibility prefs (Settings → Accessibility) applied app-wide.
    final settings = ref.watch(settingsProvider);
    // Boots the realtime engine (presence, incoming DMs, live alerts)
    // for the whole app session.
    ref.watch(realtimeEngineProvider);

    return MaterialApp.router(
      title: 'FLAREX KING',
      debugShowCheckedModeBanner: false,
      theme: ReelzoTheme.light,
      darkTheme: ReelzoTheme.dark,
      themeMode: mode,
      routerConfig: router,
      builder: (context, child) {
        // Bold text → scale every text style by 1.15 (clamped per-glyph
        // by the system). Reduce motion is stored but animations are not
        // suppressed yet (see worklog).
        final mq = MediaQuery.of(context);
        final scaler = settings.boldText
            ? const TextScaler.linear(1.15)
            : mq.textScaler;
        // v4.3.0 REAL CALLS — a global incoming-call surface. When a peer
        // dials this device's 16-digit number the panel covers the app
        // with Accept / Decline, exactly like a phone.
        return MediaQuery(
          data: mq.copyWith(textScaler: scaler),
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              const IncomingCallOverlay(),
            ],
          ),
        );
      },
    );
  }
}

/// Theme mode controller (dark by default, persisted).
final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.dark) {
    _restore();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString('rz_theme_mode');
      if (v == 'light') state = ThemeMode.light;
      if (v == 'system') state = ThemeMode.system;
    } catch (_) {
      // keep dark default
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'rz_theme_mode',
          switch (mode) {
            ThemeMode.light => 'light',
            ThemeMode.system => 'system',
            _ => 'dark',
          });
    } catch (_) {}
  }

  /// Quick toggle used by settings + profile drawer.
  Future<void> toggle() async =>
      setMode(state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
}
