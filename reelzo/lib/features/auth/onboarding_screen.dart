import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import 'splash_screen.dart';

/// 3-page onboarding shown for brand-new installs.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pc = PageController();
  int _page = 0;

  static const _pages = [
    (
      Icons.movie_creation_rounded,
      'Reels that hit different',
      'Scroll a cinematic vertical feed, remix your favorites and collab with friends — all in ultra-smooth 60fps.',
    ),
    (
      Icons.podcasts_rounded,
      'Go live with your crew',
      'Stream to thousands, add guests on stage, collect hearts and gifts, and moderate your room like a pro.',
    ),
    (
      Icons.workspace_premium_rounded,
      'Grow & earn as a creator',
      'Insights, monetization, subscriptions, brand deals and shopping — your entire creator business in one dashboard.',
    ),
  ];

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('Skip',
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          color: RzColors.textSecondary,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pc,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  final (icon, title, body) = _pages[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 130,
                          height: 130,
                          decoration: BoxDecoration(
                            gradient: RzColors.brandTint(0.18),
                            borderRadius:
                                BorderRadius.circular(RzTheme.rXl + 8),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          child: ShaderMask(
                            shaderCallback: (b) =>
                                RzColors.brandTriGradient.createShader(b),
                            child: Icon(icon, size: 62, color: Colors.white),
                          ),
                        ),
                        const SizedBox(height: 38),
                        Text(title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 25,
                                fontWeight: FontWeight.w900,
                                color: RzColors.textPrimary,
                                letterSpacing: -0.8)),
                        const SizedBox(height: 14),
                        Text(body,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 14,
                                color: RzColors.textSecondary,
                                height: 1.65)),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  AnimatedContainer(
                    duration: RzTheme.fast,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 26 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      gradient: i == _page ? RzColors.brandGradient : null,
                      color: i == _page ? null : RzColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  if (_page > 0)
                    _NavBtn(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => _pc.previousPage(
                          duration: RzTheme.normal, curve: Curves.easeOutCubic),
                    ),
                  const Spacer(),
                  _NavBtn(
                    icon: Icons.arrow_forward_rounded,
                    gradient: true,
                    onTap: () {
                      if (_page == _pages.length - 1) {
                        context.go('/login');
                      } else {
                        _pc.nextPage(
                            duration: RzTheme.normal,
                            curve: Curves.easeOutCubic);
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool gradient;

  const _NavBtn({required this.icon, required this.onTap, this.gradient = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          gradient: gradient ? RzColors.brandGradient : null,
          color: gradient ? null : RzColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: gradient ? null : Border.all(color: RzColors.stroke),
        ),
        child: Icon(icon,
            color: gradient ? Colors.white : RzColors.textPrimary, size: 26),
      ),
    );
  }
}
