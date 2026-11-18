import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/services/rz_vault.dart';
import '../../models/user_model.dart' show RzUser;
import '../../providers/auth_providers.dart';

/// Animated splash — brand mark + session restore.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));
  late final Animation<double> _scale =
      CurvedAnimation(parent: _c, curve: Curves.easeOutBack);
  late final Animation<double> _fade =
      CurvedAnimation(parent: _c, curve: Curves.easeOut);

  @override
  void initState() {
    super.initState();
    _c.forward();
    _decide();
  }

  Future<void> _decide() async {
    // v4.1.0 ROUTE DECISION — the session must SETTLE before deciding.
    // (The old code read a possibly-still-loading session after a timeout
    // and bounced signed-in users back to the login screen.)
    try {
      await ref
          .read(bootstrapProvider.future)
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
    // Give the session itself its own settling window (it resolves fast —
    // identity is fully offline in the device vault).
    RzUser? session;
    try {
      session = await ref
          .read(sessionProvider.future)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      session = ref.read(sessionProvider).valueOrNull;
    }

    // v4.7.0 NEVER-BOUNCE GATE — the reported "app theke gure ashle abar
    // login screen ashse" happened when a slow cold start (big world
    // restore, DB compaction) out-ran both timeouts: the fallback read a
    // STILL-LOADING session as null and routed to /login even though a
    // valid identity sat on the device. Now: when the device HOLDS a
    // persisted identity, the splash settles the restore here (bounded,
    // then degrades offline) — /login is reachable ONLY when the device
    // genuinely has no account.
    if (session == null) {
      try {
        final persisted = await RzVault.I.hasPersistedIdentity();
        if (persisted) {
          try {
            session = await ref
                .read(authRepoProvider)
                .restoreSession()
                .timeout(const Duration(seconds: 20));
          } catch (_) {}
          if (session != null && mounted) {
            ref.read(sessionProvider.notifier).adopt(session);
          }
        }
      } catch (_) {}
    }

    // v4.8.0 FINAL DEGRADE — even if every restore path above timed out or
    // threw, a persisted identity can NEVER reach the login screen: build
    // a minimal offline profile straight from the stored identity and
    // enter the app. The sync engine re-attaches in the background.
    if (session == null) {
      try {
        final p = await SharedPreferences.getInstance();
        final uid = p.getString('rz_vault_uid');
        final email = p.getString('rz_vault_email');
        if (uid != null && uid.isNotEmpty && email != null && email.isNotEmpty) {
          final base = email.split('@').first;
          session = RzUser(
            id: uid,
            username: base.toLowerCase(),
            name: base.isEmpty ? 'FLAREX user' : base,
            avatar: '',
            email: email,
          );
          if (mounted) ref.read(sessionProvider.notifier).adopt(session);
        }
      } catch (_) {}
    }

    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    if (session != null) {
      context.go('/home');
    } else {
      context.go('/login');
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.4),
            radius: 1.4,
            colors: [Color(0xFF1A0B2E), RzColors.background],
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: _fade,
            child: ScaleTransition(
              scale: _scale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Logo(size: 92),
                  const SizedBox(height: 22),
                  ShaderMask(
                    shaderCallback: (b) =>
                        RzColors.brandTriGradient.createShader(b),
                    child: const Text(
                      'FLAREX KING',
                      style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 33,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -1.0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(AppTagline.text,
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13,
                          color: RzColors.textSecondary,
                          letterSpacing: 0.6)),
                  const SizedBox(height: 40),
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.6, color: RzColors.brandPink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AppTagline {
  static const text = 'Reel. Share. Go Viral.';
}

/// The FLAREX KING brand logo — HFV mark (v4.6.1, matches launcher + splash).
class _Logo extends StatelessWidget {
  final double size;

  const _Logo({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.24),
        boxShadow: [
          BoxShadow(
            color: RzColors.brandPink.withValues(alpha: 0.45),
            blurRadius: 40,
            offset: const Offset(0, 14),
          ),
          BoxShadow(
            color: RzColors.brandViolet.withValues(alpha: 0.30),
            blurRadius: 60,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: Image.asset(
          'assets/branding/hfv_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }
}

/// Public logo widget reused in auth screens.
class RzLogo extends StatelessWidget {
  final double size;
  const RzLogo({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) => _Logo(size: size);
}
