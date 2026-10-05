import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/creator_providers.dart';
import '../../core/router/app_router.dart';

/// Monetization hub — REAL wallet: live balance from monetizationProvider,
/// withdrawals, auto-payout, income stream toggles and creator
/// subscription pricing. Everything here mutates the persisted wallet.
class MonetizationScreen extends ConsumerStatefulWidget {
  const MonetizationScreen({super.key});

  @override
  ConsumerState<MonetizationScreen> createState() =>
      _MonetizationScreenState();
}

class _MonetizationScreenState extends ConsumerState<MonetizationScreen> {
  static const _subTierKey = 'rz_sub_tier';
  bool _subLaunched = false;
  String _subTier = '₹99';

  @override
  void initState() {
    super.initState();
    _restoreSubTier();
  }

  Future<void> _restoreSubTier() async {
    try {
      final p = await SharedPreferences.getInstance();
      final tier = p.getString(_subTierKey);
      if (tier != null && mounted) {
        setState(() {
          _subLaunched = true;
          _subTier = tier;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveSubTier(String tier) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_subTierKey, tier);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(monetizationProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monetization',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          // Wallet card — balance / this month / lifetime update LIVE from
          // the wallet notifier (gifts, payouts).
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: RzColors.brandTriGradient,
              borderRadius: BorderRadius.circular(RzTheme.rXl),
              boxShadow: [
                BoxShadow(
                  color: RzColors.brandPink.withValues(alpha: 0.3),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.account_balance_wallet_outlined,
                        color: Colors.white, size: 19),
                    SizedBox(width: 8),
                    Text('Available balance',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 8),
                Text('₹${RzFormatters.compact(wallet.balance)}',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -1)),
                const SizedBox(height: 6),
                Text(
                    'This month ₹${RzFormatters.compact(wallet.thisMonth)} · Lifetime ₹${RzFormatters.compact(wallet.lifetime)}',
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 11.5)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _WalletBtn(
                          label: 'Withdraw',
                          onTap: () => _withdrawSheet(context)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text('Auto-payout',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800)),
                            ),
                            SizedBox(
                              height: 26,
                              width: 42,
                              child: Transform.scale(
                                scale: 0.7,
                                child: Switch(
                                  value: wallet.autoPayout,
                                  activeColor: Colors.white,
                                  activeTrackColor: RzColors.brandPink,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (v) {
                                    ref
                                        .read(monetizationProvider.notifier)
                                        .setAutoPayout(v);
                                    snackbar(
                                        context,
                                        v
                                            ? 'Auto-payout on — payouts complete within 24 hours'
                                            : 'Auto-payout off — request withdrawals manually');
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Income streams — real enable/pause toggles.
          const Text('Income streams',
              style: TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: RzColors.textPrimary)),
          const SizedBox(height: 10),
          ...wallet.streams.map((s) => Container(
                margin: const EdgeInsets.only(bottom: 9),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: RzColors.surface,
                  borderRadius: BorderRadius.circular(RzTheme.rMd),
                  border: Border.all(color: RzColors.stroke),
                ),
                child: Row(
                  children: [
                    Text(s.icon, style: const TextStyle(fontSize: 21)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name,
                              style: const TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: RzColors.textPrimary)),
                          const SizedBox(height: 2),
                          Text(
                              s.enabled
                                  ? 'Earned ₹${RzFormatters.compact(s.earned)}'
                                  : 'Paused — switch on to keep earning',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: s.enabled
                                      ? RzColors.success
                                      : RzColors.textTertiary,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    Transform.scale(
                      scale: 0.8,
                      child: Switch(
                        value: s.enabled,
                        activeColor: RzColors.accent,
                        materialTapTargetSize:
                            MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) {
                          ref
                              .read(monetizationProvider.notifier)
                              .toggleStream(s.name);
                          snackbar(
                              context,
                              v
                                  ? '${s.name} enabled 🎉'
                                  : '${s.name} paused');
                        },
                      ),
                    ),
                  ],
                ),
              )),

          const SizedBox(height: 12),

          // Subscriptions setup — REAL pricing picker, persisted tier.
          GestureDetector(
            onTap: () => _subsSetupSheet(context),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(RzTheme.rLg),
                border: Border.all(
                    color: RzColors.brandAmber.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: RzColors.goldGradient,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.workspace_premium_rounded,
                        color: Colors.black87, size: 23),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Flexible(
                              child: Text('Creator subscriptions',
                                  style: TextStyle(
                                      fontFamily: ReelzoTheme.fontFamily,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: RzColors.textPrimary)),
                            ),
                            if (_subLaunched) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: RzColors.success
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(100),
                                ),
                                child: Text('Launched · $_subTier/mo',
                                    style: const TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: RzColors.success)),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                            _subLaunched
                                ? 'Tap to change your monthly price'
                                : 'Pick a monthly price — subscriptions launch with the next update',
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: RzColors.textSecondary,
                                height: 1.4)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      color: RzColors.textTertiary),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),
          const Text('Payout history',
              style: TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: RzColors.textPrimary)),
          const SizedBox(height: 10),
          if (wallet.payouts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No payouts yet — withdraw above.',
                  style: TextStyle(fontSize: 12.5, color: RzColors.textTertiary)),
            ),
          ...wallet.payouts.map((p) => Container(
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
                        color: (p.completed
                                ? RzColors.success
                                : RzColors.brandAmber)
                            .withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                          p.completed
                              ? Icons.check_rounded
                              : Icons.schedule_rounded,
                          size: 18,
                          color: p.completed
                              ? RzColors.success
                              : RzColors.brandAmber),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('₹${RzFormatters.compact(p.amount)}',
                              style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: RzColors.textPrimary)),
                          Text('${p.method} · ${p.date}',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: RzColors.textSecondary)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: (p.completed
                                ? RzColors.success
                                : RzColors.brandAmber)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(p.completed ? 'Paid' : 'Pending',
                          style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: p.completed
                                  ? RzColors.success
                                  : RzColors.brandAmber,
                              letterSpacing: 0.4)),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  /// Withdraw — amount + method + UPI/Paytm id → requestPayout. The new
  /// PENDING row appears in the payout list immediately (provider state).
  void _withdrawSheet(BuildContext context) {
    final wallet = ref.read(monetizationProvider);
    final amountCtl = TextEditingController();
    final idCtl = TextEditingController();
    var method = 'UPI';
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                20 + MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Withdraw',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 4),
                Text(
                    'Available ₹${RzFormatters.compact(wallet.balance)}',
                    style: const TextStyle(
                        fontSize: 11.5, color: RzColors.textSecondary)),
                const SizedBox(height: 16),
                TextField(
                  controller: amountCtl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(
                      color: RzColors.textPrimary, fontSize: 15),
                  decoration: const InputDecoration(
                      hintText: 'Amount', prefixText: '₹ '),
                ),
                const SizedBox(height: 14),
                const Text('TO',
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: RzColors.textTertiary)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final m in const ['UPI', 'Paytm', 'Bank'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => setSheet(() => method = m),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 9),
                            decoration: BoxDecoration(
                              color: method == m
                                  ? RzColors.brandViolet
                                      .withValues(alpha: 0.14)
                                  : RzColors.surface,
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(
                                  color: method == m
                                      ? RzColors.accent
                                      : RzColors.stroke,
                                  width: method == m ? 1.6 : 1),
                            ),
                            child: Text(m,
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: method == m
                                        ? RzColors.accent
                                        : RzColors.textSecondary)),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (method == 'UPI' || method == 'Paytm')
                  TextField(
                    controller: idCtl,
                    style: const TextStyle(
                        color: RzColors.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                        hintText: method == 'UPI'
                            ? 'Your UPI ID (name@upi)'
                            : 'Paytm number or UPI ID'),
                  )
                else
                  const Text('Arrives to your linked bank account ····4821',
                      style: TextStyle(
                          fontSize: 11.5, color: RzColors.textTertiary)),
                const SizedBox(height: 18),
                GestureDetector(
                  onTap: () {
                    final amount =
                        double.tryParse(amountCtl.text.trim()) ?? 0;
                    if (amount <= 0) {
                      snackbar(context, 'Enter an amount', error: true);
                      return;
                    }
                    if (amount > wallet.balance) {
                      snackbar(
                          context,
                          'Not enough balance — you have '
                          '₹${RzFormatters.compact(wallet.balance)}',
                          error: true);
                      return;
                    }
                    if ((method == 'UPI' || method == 'Paytm') &&
                        idCtl.text.trim().isEmpty) {
                      snackbar(context,
                          'Enter your ${method == 'UPI' ? 'UPI ID' : 'Paytm ID'}',
                          error: true);
                      return;
                    }
                    final methodLabel = switch (method) {
                      'UPI' => 'UPI · ${idCtl.text.trim()}',
                      'Paytm' => 'Paytm · ${idCtl.text.trim()}',
                      _ => 'Bank ····4821',
                    };
                    final ok = ref
                        .read(monetizationProvider.notifier)
                        .requestPayout(amount, methodLabel);
                    if (!ok) {
                      snackbar(context, 'Payout failed — check the amount',
                          error: true);
                      return;
                    }
                    Navigator.pop(ctx);
                    snackbar(
                        context,
                        '₹${RzFormatters.compact(amount)} payout requested — '
                        'arrives in 24h 💸');
                  },
                  child: Container(
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: RzColors.brandGradient,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text('Request payout',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 14)),
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Creator subscriptions setup — pick a price tier (₹29/₹99/₹299),
  /// persisted under 'rz_sub_tier'; the card then shows a Launched chip.
  void _subsSetupSheet(BuildContext context) {
    var tier = _subTier;
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Creator subscriptions',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 4),
                Text(
                    _subLaunched
                        ? 'Live at $_subTier/mo — pick a new price any time'
                        : 'Set your price now so it is live the moment subscriptions switch on.',
                    style: const TextStyle(
                        fontSize: 11.5, color: RzColors.textSecondary)),
                const SizedBox(height: 16),
                for (final t in const ['₹29', '₹99', '₹299'])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GestureDetector(
                      onTap: () => setSheet(() => tier = t),
                      child: Container(
                        height: 52,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: tier == t
                              ? RzColors.brandViolet.withValues(alpha: 0.14)
                              : RzColors.surface,
                          borderRadius: BorderRadius.circular(RzTheme.rMd),
                          border: Border.all(
                              color:
                                  tier == t ? RzColors.accent : RzColors.stroke,
                              width: tier == t ? 1.6 : 1),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text('$t / month',
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: RzColors.textPrimary)),
                            ),
                            if (tier == t)
                              const Icon(Icons.check_circle_rounded,
                                  color: RzColors.accent, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _subTier = tier;
                      _subLaunched = true;
                    });
                    _saveSubTier(tier);
                    Navigator.pop(ctx);
                    snackbar(context, 'Subscriptions live at $tier/mo ⭐');
                  },
                  child: Container(
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: RzColors.brandGradient,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(_subLaunched ? 'Update price' : 'Launch',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 14)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _WalletBtn({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(label,
            style: const TextStyle(
                color: Colors.black87,
                fontSize: 12.5,
                fontWeight: FontWeight.w800)),
      ),
    );
  }
}
