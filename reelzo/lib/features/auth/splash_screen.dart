import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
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
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
    // Give the session itself its own settling window (it resolves fast —
    // identity is fully offline in the device vault).
    RzUser? session;
    try {
      session = await ref
          .read(sessionProvider.future)
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      session = ref.read(sessionProvider).valueOrNull;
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

/// The Reelzo "R" play-mark logo.
class _Logo extends StatelessWidget {
  final double size;

  const _Logo({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: RzColors.brandGradient,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: RzColors.brandPink.withValues(alpha: 0.5),
            blurRadius: 40,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text('R',
              style: TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: size * 0.55,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1)),
          Positioned(
            right: size * 0.16,
            bottom: size * 0.16,
            child: Icon(Icons.play_arrow_rounded,
                size: size * 0.3, color: Colors.white.withValues(alpha: 0.9)),
          ),
        ],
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
