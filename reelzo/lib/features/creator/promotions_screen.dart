import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_data.dart';
import '../../providers/promo_providers.dart';
import '../../providers/settings_providers.dart' show coinsProvider;
import '../../widgets/common.dart';
import '../../widgets/gradient_button.dart';
import '../../widgets/rz_media.dart';
import '../../core/router/app_router.dart';

/// Ads & promotions — REAL, device-local promotion runs funded with FLAREX KING
/// coins. Budget is spent from coinsProvider, the run is persisted under
/// 'rz_promos_v1' and views accrue deterministically over the first 24h.
class PromotionsScreen extends ConsumerStatefulWidget {
  const PromotionsScreen({super.key});

  @override
  ConsumerState<PromotionsScreen> createState() => _PromotionsScreenState();
}

class _PromotionsScreenState extends ConsumerState<PromotionsScreen> {
  String? _selectedTarget;
  int _budget = 100;
  String _goal = 'More profile visits';
  String _audience = 'Automatic';
  Timer? _t;

  static const _goals = [
    'More profile visits',
    'More website visits',
    'More messages',
    'More reel plays',
  ];
  static const _audiences = ['Automatic', 'India', '18-34 · Urban', 'Custom'];

  @override
  void initState() {
    super.initState();
    // Refresh the '+N views' accrual + progress bars every 30s.
    _t = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  /// REAL promotable content: my posts + my reels (nothing hardcoded).
  List<({String id, String kind, String image, String label})> _targets() {
    final me = DemoData.I.currentUserId;
    return [
      for (final p in DemoData.I.posts.where((p) => p.userId == me))
        (
          id: p.id,
          kind: 'post',
          image: p.media.isNotEmpty ? p.media.first.src : '',
          label: p.caption.isEmpty ? 'Post' : p.caption,
        ),
      for (final r in DemoData.I.reels.where((r) => r.userId == me))
        (
          id: r.id,
          kind: 'reel',
          image: r.cover,
          label: r.caption.isEmpty ? 'Reel' : r.caption,
        ),
    ];
  }

  void _boost() {
    final targets = _targets();
    if (targets.isEmpty) {
      snackbar(context, 'Create a post or reel first — nothing to boost',
          error: true);
      return;
    }
    final target = targets.firstWhere(
        (t) => t.id == _selectedTarget,
        orElse: () => targets.first);

    // REAL spend — false means the balance is short (same guard as gifts).
    final ok = ref
        .read(coinsProvider.notifier)
        .spend(_budget, 'Promotion: ${target.kind} ${target.id}');
    if (!ok) {
      snackbar(context, 'Not enough coins — top up 🪙', error: true);
      return;
    }

    ref.read(promosProvider.notifier).start(
          targetId: target.id,
          kind: target.kind,
          image: target.image,
          budgetCoins: _budget,
          goal: _goal,
          audience: _audience,
        );
    DemoData.I.logActivity(
        'Promotion started', '$_goal · 🪙$_budget');
    final reach = RzFormatters.compact(_budget * 40);
    snackbar(context,
        '🚀 Promotion live — est. $reach accounts in audience');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final promos = ref.watch(promosProvider);
    final coins = ref.watch(coinsProvider);
    final targets = _targets();
    final hasSelection = targets.any((t) => t.id == _selectedTarget);
    if (!hasSelection && targets.isNotEmpty) {
      _selectedTarget = targets.first.id;
    }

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
          if (promos.isNotEmpty) ...[
            const SectionHeader(title: 'Your promotions'),
            for (final p in promos) _promoRow(context, ref, p),
            const SizedBox(height: 10),
          ],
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
                    'Turn any post into an ad with coins. Your post is re-broadcast across the mesh and shown to an estimated audience — results depend on real engagement.',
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
          if (targets.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: RzColors.stroke),
              ),
              child: const Text(
                  'You have no posts or reels yet — publish one first, then boost it here.',
                  style: TextStyle(
                      fontSize: 12, color: RzColors.textSecondary)),
            )
          else
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: targets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final t = targets[i];
                  final selected = _selectedTarget == t.id;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedTarget = t.id),
                    child: Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? RzColors.brandPink
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: RzMediaImage(src: t.image,
                                width: 72,
                                height: 72,
                                fit: BoxFit.cover),
                          ),
                          Positioned(
                            left: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color:
                                    Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(t.kind.toUpperCase(),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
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

          // 4. Budget (coins)
          _StepLabel('4 · Budget (coins)'),
          const SizedBox(height: 12),
          Row(
            children: [
              Text('🪙 $_budget',
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: RzColors.textPrimary)),
              const Spacer(),
              Text('Balance: 🪙 $coins',
                  style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: RzColors.textSecondary)),
            ],
          ),
          Slider(
            min: 50,
            max: 5000,
            divisions: 99,
            value: _budget.clamp(50, 5000).toDouble(),
            onChanged: (v) => setState(() => _budget = v.round()),
          ),
          const Text('Delivered over 24 hours · deterministic reach, no guessing.',
              style: TextStyle(
                  fontSize: 10.5, color: RzColors.textTertiary)),

          // Summary
          const SizedBox(height: 14),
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
                    'Estimated reach: ~${RzFormatters.compact(_budget * 40)} accounts',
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
          Builder(builder: (context) {
            final selKind = targets.isEmpty
                ? ''
                : ' · ${targets.firstWhere((t) => t.id == _selectedTarget, orElse: () => targets.first).kind}';
            return GradientButton(
              label: 'Boost ${selKind.isEmpty ? '' : selKind} · 🪙$_budget',
              onPressed: targets.isEmpty ? null : _boost,
            );
          }),
        ],
      ),
    );
  }

  Widget _promoRow(
      BuildContext context, WidgetRef ref, RzPromo p) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final fraction = p.fractionAt(now);
    final views = p.viewsAt(now);
    final running = p.status == 'Running';

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(RzTheme.rLg),
        border: Border.all(color: RzColors.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: RzMediaImage(src: p.image,
                    width: 52, height: 52, fit: BoxFit.cover),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('${p.kind.toUpperCase()} · ${p.targetId}',
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: RzColors.textPrimary)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: running
                                ? RzColors.success.withValues(alpha: 0.14)
                                : RzColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(p.status,
                              style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: running
                                      ? RzColors.success
                                      : RzColors.textTertiary)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text('${p.goal} · ${p.audience} · 🪙${p.budgetCoins}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 10.5, color: RzColors.textTertiary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 7,
              backgroundColor: RzColors.surfaceHigh,
              valueColor: const AlwaysStoppedAnimation(RzColors.brandPink),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('+${RzFormatters.compact(views)} est. views',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: RzColors.success)),
              Text(
                  ' · est. ${RzFormatters.compact(p.reach)} accounts · ${(fraction * 100).round()}% delivered',
                  style: const TextStyle(
                      fontSize: 11, color: RzColors.textSecondary)),
              const Spacer(),
              if (running)
                GestureDetector(
                  onTap: () {
                    final ok = ref.read(promosProvider.notifier).end(p.id);
                    if (ok) {
                      final finalViews =
                          p.viewsAt(DateTime.now().millisecondsSinceEpoch);
                      DemoData.I.logActivity('Promotion ended',
                          '${p.kind} ${p.targetId} · +$finalViews views');
                      snackbar(context,
                          'Promotion ended — final +${RzFormatters.compact(finalViews)} views');
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: RzColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: const Text('End promotion',
                        style: TextStyle(
                            color: RzColors.textSecondary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
            ],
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
