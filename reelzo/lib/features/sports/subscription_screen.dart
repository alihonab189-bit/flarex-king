import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../providers/subscription_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/utils/rz_upi.dart';

/// FLAREX KING Sports subscription — plans + REAL UPI deep-link checkout:
/// Pay opens the device's UPI chooser (GPay, PhonePe, Paytm, Navi…), the
/// user pays inside their own UPI app, then confirms back in FLAREX KING →
/// plan activated & persisted.
class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  PlanTier _selected = PlanTier.pro;
  PaymentMethod _method = PaymentMethod.paytm;
  bool _processing = false;
  String _statusText = '';

  static const _plans = [
    (
      PlanTier.free,
      'Free',
      '₹0',
      'Ad-supported · FREE matches only · SD quality',
      Icons.sports_cricket_outlined
    ),
    (
      PlanTier.pro,
      'FLAREX KING Pro',
      '₹99',
      'Every match LIVE · zero ads · HD · monthly',
      Icons.workspace_premium_outlined
    ),
    (
      PlanTier.season,
      'Season Pass',
      '₹499',
      '3 months · all matches · zero ads · replays',
      Icons.emoji_events_outlined
    ),
  ];

  /// REAL UPI checkout. The Pay button fires a genuine upi://pay intent;
  /// after the user comes back from their UPI app, they confirm here and
  /// ONLY THEN the existing activation path runs (purchase + persisted
  /// receipt). Cancelling credits nothing. (Card in the grid also routes
  /// through the UPI chooser — UPI is the only on-device payment rail.)
  Future<void> _pay() async {
    setState(() => _processing = true);
    final planName = _plans.firstWhere((p) => p.$1 == _selected).$2;

    if (_selected != PlanTier.free) {
      final amount = _selected == PlanTier.pro ? 99.0 : 499.0;
      setState(() => _statusText = 'Opening your UPI app…');
      final launched = await RzUpi.pay(
        amountInRupees: amount,
        note: 'FLAREX KING $planName',
        context: context,
      );
      if (!mounted) return;
      if (!launched) {
        setState(() {
          _processing = false;
          _statusText = '';
        });
        return;
      }
      setState(() => _statusText = 'Complete the payment in your UPI app…');
      final paid = await RzUpi.confirmPaid(
        context,
        amountLabel: '₹${amount.toStringAsFixed(2)}',
      );
      if (!mounted) return;
      if (!paid) {
        setState(() {
          _processing = false;
          _statusText = '';
        });
        return;
      }
    }

    // Existing activation path — persists the plan locally.
    await ref.read(subscriptionProvider.notifier).purchase(_selected, _method);
    if (!mounted) return;
    // REAL receipt — persisted payment history (plans + coin top-ups).
    if (_selected != PlanTier.free) {
      DemoData.I.paymentHistory.insert(0, {
        'plan': planName,
        'amount': _selected == PlanTier.pro ? 99 : 499,
        'method': _method.label,
        'at': DateTime.now().toIso8601String(),
      });
    }
    setState(() {
      _processing = false;
      _statusText = '';
    });
    snackbar(
        context,
        _selected == PlanTier.free
            ? 'Free plan active'
            : '🎉 Payment confirmed — plan activated!');
  }

  String _fmtDate(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null) return '—';
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  String _price(PlanTier t) => switch (t) {
        PlanTier.pro => '₹99.00',
        PlanTier.season => '₹499.00',
        PlanTier.free => '₹0.00',
      };

  @override
  Widget build(BuildContext context) {
    final sub = ref.watch(subscriptionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sports subscription',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 17,
                fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
        children: [
          // Current plan card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: sub.isPremium
                  ? RzColors.brandTriGradient
                  : RzColors.brandTint(0.12),
              borderRadius: BorderRadius.circular(RzTheme.rXl),
              border: sub.isPremium
                  ? null
                  : Border.all(
                      color: RzColors.brandViolet.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(
                    sub.isPremium
                        ? Icons.verified_rounded
                        : Icons.sports_score_rounded,
                    color: sub.isPremium ? Colors.white : RzColors.accent,
                    size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sub.isPremium
                            ? '${sub.planLabel} · ACTIVE'
                            : 'Current plan: Free',
                        style: TextStyle(
                            color: sub.isPremium
                                ? Colors.white
                                : RzColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w900),
                      ),
                      if (sub.isPremium && sub.expiresAt != null)
                        Text(
                          'Renews ${sub.expiresAt!.day}/${sub.expiresAt!.month}/${sub.expiresAt!.year} · via ${sub.method?.label ?? '—'}',
                          style: TextStyle(
                              color: sub.isPremium
                                  ? Colors.white70
                                  : RzColors.textTertiary,
                              fontSize: 11),
                        ),
                      if (!sub.isPremium)
                        const Text(
                          'Free matches with ad breaks · upgrade for everything',
                          style: TextStyle(
                              color: RzColors.textTertiary, fontSize: 11),
                        ),
                    ],
                  ),
                ),
                if (sub.isPremium)
                  TextButton(
                    onPressed: () async {
                      await ref
                          .read(subscriptionProvider.notifier)
                          .downgradeToFree();
                      if (context.mounted) {
                        snackbar(context, 'Moved to Free plan');
                      }
                    },
                    child: const Text('Downgrade',
                        style: TextStyle(color: Colors.white70, fontSize: 11)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Plans
          const Text('CHOOSE A PLAN',
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                  color: RzColors.textTertiary)),
          const SizedBox(height: 10),
          for (final p in _plans) ...[
            _PlanCard(
              tier: p.$1,
              name: p.$2,
              price: p.$3,
              perks: p.$4,
              icon: p.$5,
              selected: _selected == p.$1,
              onTap: () => setState(() => _selected = p.$1),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 14),

          // Payment methods
          const Text('PAY WITH',
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                  color: RzColors.textTertiary)),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.6,
            children: [
              for (final m in PaymentMethod.values)
                _MethodCard(
                  method: m,
                  selected: _method == m,
                  onTap: () => setState(() => _method = m),
                ),
            ],
          ),
          const SizedBox(height: 20),

          // Pay button
          if (_processing)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 18),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: RzColors.stroke),
              ),
              child: Column(
                children: [
                  const CircularProgressIndicator(
                      color: RzColors.accent, strokeWidth: 2.4),
                  const SizedBox(height: 12),
                  Text(_statusText,
                      style: const TextStyle(
                          color: RzColors.textSecondary, fontSize: 12.5)),
                ],
              ),
            )
          else
            GestureDetector(
              onTap: _pay,
              child: Container(
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: RzColors.brandPink.withValues(alpha: 0.4),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Text(
                  'Pay ${_price(_selected)} with ${_method.label}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5),
                ),
              ),
            ),
          const SizedBox(height: 12),
          const Center(
            child: Text(
              'Secured by UPI · GPay · PhonePe · Paytm · Navi',
              style: TextStyle(color: RzColors.textTertiary, fontSize: 10.5),
            ),
          ),
          const SizedBox(height: 26),

          // Payment history — real receipts from this device (plans and
          // coin-pack top-ups all land in the persisted history).
          const Text('PAYMENT HISTORY',
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                  color: RzColors.textTertiary)),
          const SizedBox(height: 10),
          if (DemoData.I.paymentHistory.isEmpty)
            const Text('No payments yet.',
                style: TextStyle(
                    fontSize: 12.5, color: RzColors.textTertiary))
          else
            for (final e in DemoData.I.paymentHistory.take(12))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: RzColors.surface,
                  borderRadius: BorderRadius.circular(RzTheme.rMd),
                  border: Border.all(color: RzColors.stroke),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: RzColors.success.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.receipt_long_rounded,
                          size: 17, color: RzColors.success),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${e['plan'] ?? 'Purchase'} · ₹${e['amount'] ?? 0}',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: RzColors.textPrimary)),
                          Text(
                              '${e['method'] ?? '—'} · ${_fmtDate(e['at'] as String?)}',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: RzColors.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final PlanTier tier;
  final String name;
  final String price;
  final String perks;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _PlanCard({
    required this.tier,
    required this.name,
    required this.price,
    required this.perks,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? RzColors.brandViolet.withValues(alpha: 0.14)
              : RzColors.surface,
          borderRadius: BorderRadius.circular(RzTheme.rLg),
          border: Border.all(
              color: selected ? RzColors.accent : RzColors.stroke,
              width: selected ? 1.6 : 1),
        ),
        child: Row(
          children: [
            Icon(icon,
                color: selected ? RzColors.accent : RzColors.textSecondary,
                size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(
                          color: RzColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(perks,
                      style: const TextStyle(
                          color: RzColors.textTertiary, fontSize: 10.5)),
                ],
              ),
            ),
            Text(price,
                style: TextStyle(
                    color: selected ? RzColors.accent : RzColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w900)),
            const SizedBox(width: 10),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: selected ? RzColors.brandGradient : null,
                border: selected
                    ? null
                    : Border.all(color: RzColors.stroke, width: 1.6),
              ),
              child: selected
                  ? const Icon(Icons.check_rounded,
                      size: 14, color: Colors.white)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _MethodCard extends StatelessWidget {
  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  const _MethodCard({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = switch (method) {
      PaymentMethod.paytm => const Color(0xFF00BAF2),
      PaymentMethod.gpay => const Color(0xFF4285F4),
      PaymentMethod.navi => const Color(0xFF00D09C),
      PaymentMethod.upi => const Color(0xFF7C4DFF),
      PaymentMethod.card => const Color(0xFFFFB300),
    };
    final glyph = switch (method) {
      PaymentMethod.paytm => 'paytm',
      PaymentMethod.gpay => 'G Pay',
      PaymentMethod.navi => 'navi',
      PaymentMethod.upi => 'UPI',
      PaymentMethod.card => 'CARD',
    };
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.14)
              : RzColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? color : RzColors.stroke,
              width: selected ? 1.6 : 1),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: Text(glyph,
                  style: TextStyle(
                      color: color,
                      fontSize: method == PaymentMethod.card ||
                              method == PaymentMethod.upi
                          ? 7.5
                          : 9.5,
                      fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(method.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: RzColors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800)),
                  Text(method.tagline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: RzColors.textTertiary, fontSize: 8.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
