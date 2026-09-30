import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../widgets/gradient_button.dart';
import '../../core/router/app_router.dart';

/// Ads & promotions — boost a post, budget & duration, target audience.
class PromotionsScreen extends StatefulWidget {
  const PromotionsScreen({super.key});

  @override
  State<PromotionsScreen> createState() => _PromotionsScreenState();
}

class _PromotionsScreenState extends State<PromotionsScreen> {
  String? _selectedPost = 'p01';
  int _budget = 500;
  int _days = 3;
  String _goal = 'More profile visits';
  String _audience = 'Automatic';

  static const _goals = [
    'More profile visits',
    'More website visits',
    'More messages',
    'More reel plays',
  ];
  static const _audiences = ['Automatic', 'India', '18-34 · Urban', 'Custom'];

  static const _posts = [
    'assets/demo/posts/post_16.png',
    'assets/demo/posts/post_01.png',
    'assets/demo/posts/post_08.png',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Promotions',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                RzColors.brandViolet.withValues(alpha: 0.16),
                RzColors.brandPink.withValues(alpha: 0.1),
              ]),
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(
                  color: RzColors.brandViolet.withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.campaign_rounded, color: RzColors.accent, size: 26),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Turn any post into an ad in seconds. Pay only for real results.',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: RzColors.textPrimary,
                        height: 1.5,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 1. Pick post
          _StepLabel('1 · Choose a post'),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < _posts.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _selectedPost = 'post$i'),
                  child: Container(
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _selectedPost == 'post$i'
                            ? RzColors.brandPink
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(_posts[i],
                          width: 72, height: 72, fit: BoxFit.cover),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),

          // 2. Goal
          _StepLabel('2 · Goal'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in _goals)
                GestureDetector(
                  onTap: () => setState(() => _goal = g),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 8),
                    decoration: BoxDecoration(
                      color: _goal == g
                          ? RzColors.brandViolet.withValues(alpha: 0.2)
                          : RzColors.surface,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                          color: _goal == g
                              ? RzColors.brandViolet
                              : RzColors.stroke),
                    ),
                    child: Text(g,
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _goal == g
                                ? RzColors.accent
                                : RzColors.textSecondary)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),

          // 3. Audience
          _StepLabel('3 · Audience'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in _audiences)
                GestureDetector(
                  onTap: () => setState(() => _audience = a),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 8),
                    decoration: BoxDecoration(
                      color: _audience == a
                          ? RzColors.brandPink.withValues(alpha: 0.16)
                          : RzColors.surface,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                          color: _audience == a
                              ? RzColors.brandPink
                              : RzColors.stroke),
                    ),
                    child: Text(a,
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _audience == a
                                ? RzColors.accentPink
                                : RzColors.textSecondary)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),

          // 4. Budget & duration
          _StepLabel('4 · Budget & duration'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('₹$_budget',
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: RzColors.textPrimary)),
                    Slider(
                      min: 100,
                      max: 5000,
                      divisions: 49,
                      value: _budget.toDouble(),
                      onChanged: (v) => setState(() => _budget = v.round()),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$_days days',
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            color: RzColors.textPrimary)),
                    Slider(
                      min: 1,
                      max: 30,
                      divisions: 29,
                      value: _days.toDouble(),
                      onChanged: (v) => setState(() => _days = v.round()),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Summary
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: RzColors.surface,
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(color: RzColors.stroke),
            ),
            child: Row(
              children: [
                const Icon(Icons.trending_up_rounded,
                    color: RzColors.success, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Estimated reach: ${(_budget * _days * 6.5).round()} accounts',
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: RzColors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GradientButton(
            label: 'Boost post · ₹$_budget',
            onPressed: () {
              snackbar(context, 'Promotion submitted for review 🚀');
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

class _StepLabel extends StatelessWidget {
  final String text;

  const _StepLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(
            fontFamily: ReelzoTheme.fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: RzColors.textSecondary,
            letterSpacing: 0.2));
  }
}
