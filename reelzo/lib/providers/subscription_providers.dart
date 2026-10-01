import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// FLAREX KING Sports subscription — Free (ad-supported) / Pro ₹99 per month /
/// Season Pass ₹499 for 3 months. Purchases open the REAL UPI/payment-app
/// intent (Paytm, Google Pay, Navi, UPI, Card) and the user attests the
/// payment; the activation persists locally, so the plan survives restarts.
enum PlanTier { free, pro, season }

enum PaymentMethod { paytm, gpay, navi, upi, card }

extension PaymentMethodX on PaymentMethod {
  String get label => switch (this) {
        PaymentMethod.paytm => 'Paytm',
        PaymentMethod.gpay => 'Google Pay',
        PaymentMethod.navi => 'Navi',
        PaymentMethod.upi => 'UPI / PhonePe',
        PaymentMethod.card => 'Card',
      };

  String get emoji => switch (this) {
        PaymentMethod.paytm => '💙',
        PaymentMethod.gpay => 'multi',
        PaymentMethod.navi => '💚',
        PaymentMethod.upi => '🟣',
        PaymentMethod.card => '💳',
      };

  String get tagline => switch (this) {
        PaymentMethod.paytm => 'Paytm Wallet · UPI',
        PaymentMethod.gpay => 'Google Pay UPI',
        PaymentMethod.navi => 'Navi UPI · Loans',
        PaymentMethod.upi => 'PhonePe · BHIM · Any UPI',
        PaymentMethod.card => 'Visa · Mastercard · RuPay',
      };
}

class SubscriptionState {
  final PlanTier tier;
  final DateTime? expiresAt;
  final PaymentMethod? method;
  final bool autoRenew;

  const SubscriptionState({
    this.tier = PlanTier.free,
    this.expiresAt,
    this.method,
    this.autoRenew = true,
  });

  bool get isPremium =>
      tier != PlanTier.free &&
      (expiresAt == null || expiresAt!.isAfter(DateTime.now()));

  String get planLabel => switch (tier) {
        PlanTier.free => 'Free plan',
        PlanTier.pro => 'FLAREX KING Pro',
        PlanTier.season => 'Season Pass',
      };

  SubscriptionState copyWith({
    PlanTier? tier,
    DateTime? expiresAt,
    PaymentMethod? method,
    bool? autoRenew,
    bool clearExpiry = false,
    bool clearMethod = false,
  }) {
    return SubscriptionState(
      tier: tier ?? this.tier,
      expiresAt: clearExpiry ? null : (expiresAt ?? this.expiresAt),
      method: clearMethod ? null : (method ?? this.method),
      autoRenew: autoRenew ?? this.autoRenew,
    );
  }

  Map<String, dynamic> toMap() => {
        'tier': tier.name,
        'expiresAt': expiresAt?.toIso8601String(),
        'method': method?.name,
        'autoRenew': autoRenew,
      };

  static SubscriptionState fromMap(Map<String, dynamic> j) =>
      SubscriptionState(
        tier: PlanTier.values
            .firstWhere((t) => t.name == j['tier'], orElse: () => PlanTier.free),
        expiresAt: j['expiresAt'] != null
            ? DateTime.tryParse(j['expiresAt'] as String)
            : null,
        method: PaymentMethod.values.firstWhere(
            (m) => m.name == j['method'],
            orElse: () => PaymentMethod.upi),
        autoRenew: j['autoRenew'] as bool? ?? true,
      );
}

final subscriptionProvider =
    NotifierProvider<SubscriptionNotifier, SubscriptionState>(
        SubscriptionNotifier.new);

/// Convenience gate used by match cards & the viewer.
final isPremiumProvider = Provider<bool>(
    (ref) => ref.watch(subscriptionProvider).isPremium);

class SubscriptionNotifier extends Notifier<SubscriptionState> {
  static const _key = 'rz_subscription';

  @override
  SubscriptionState build() {
    _restore();
    return const SubscriptionState();
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return;
      state = SubscriptionState.fromMap(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(state.toMap()));
    } catch (_) {}
  }

  Future<void> purchase(PlanTier tier, PaymentMethod method) async {
    final now = DateTime.now();
    state = SubscriptionState(
      tier: tier,
      method: method,
      autoRenew: true,
      expiresAt: switch (tier) {
        PlanTier.pro => now.add(const Duration(days: 30)),
        PlanTier.season => now.add(const Duration(days: 90)),
        PlanTier.free => null,
      },
    );
    await _persist();
  }

  Future<void> cancel() async {
    state = state.copyWith(autoRenew: false);
    await _persist();
  }

  Future<void> downgradeToFree() async {
    state = const SubscriptionState();
    await _persist();
  }
}
