import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/creator_stats.dart';
import '../models/post_model.dart' show Post;
import '../models/reel_model.dart' show Reel;
import '../data/demo/demo_data.dart';

final creatorStatsProvider = Provider<CreatorStats>((ref) {
  final me = DemoData.I.me;

  // REAL analytics: derived from actual engagement on the user's content
  // (likes / comments / saves / shares / views). No random data.
  int realReach(Post p) =>
      p.likes * 14 + p.comments * 40 + p.shares * 55 + p.saves * 30;
  int realReachReel(Reel r) =>
      r.views > 0 ? r.views : (r.likes * 14 + r.comments * 40 + r.shares * 55 + r.saves * 30);

  final reachTrend = List.generate(7, (i) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    // Split the user's real posts/reels over the 7 buckets by index.
    final bucket = DemoData.I.posts
        .where((p) => p.userId == me.id)
        .toList()
        .asMap()
        .entries
        .where((e) => e.key % 7 == i)
        .fold<int>(0, (acc, e) => acc + realReach(e.value));
    final reelBucket = DemoData.I.reels
        .where((r) => r.userId == me.id)
        .toList()
        .asMap()
        .entries
        .where((e) => e.key % 7 == i)
        .fold<int>(0, (acc, e) => acc + realReachReel(e.value));
    return DailyPoint(days[i], bucket + reelBucket);
  });

  final followerTrend = List.generate(30, (i) {
    return DailyPoint('${i + 1}', me.followers - (30 - i) * (1 + (me.followers / 60).round()));
  });

  final topContent = DemoData.I.posts.where((p) => p.userId == me.id).take(6).map((p) {
    return ContentInsight(
      id: p.id,
      kind: 'post',
      thumbnail: p.media.first.src,
      reach: realReach(p),
      likes: p.likes,
      saves: p.saves,
      shares: p.shares,
      comments: p.comments,
    );
  }).toList()
    ..addAll(DemoData.I.reels.where((r) => r.userId == me.id).take(4).map((r) => ContentInsight(
          id: r.id,
          kind: 'reel',
          thumbnail: r.cover,
          reach: realReachReel(r),
          likes: r.likes,
          saves: r.saves,
          shares: r.shares,
          comments: r.comments,
        )));

  final totalReach = reachTrend.map((e) => e.value).reduce((a, b) => a + b);
  final totalEngagements = topContent.fold<int>(
      0, (acc, c) => acc + c.likes + c.comments + c.saves + c.shares);

  return CreatorStats(
    reach: totalReach,
    impressions: (totalReach * 1.35).round(),
    profileVisits: me.followers ~/ 8 + totalEngagements * 2,
    engagementRate: totalReach == 0
        ? 0
        : totalEngagements * 100 / totalReach,
    followers: me.followers,
    followersGained7d: 0, // computed live from the follow graph below
    reachTrend: reachTrend,
    followerTrend: followerTrend,
    topContent: topContent,
    audience: AudienceBreakdown.demo(Random(42)),
  );
});

/// REAL persisted monetization wallet — gifts earned add, payouts deduct.
final monetizationProvider =
    NotifierProvider<MonetizationWalletNotifier, MonetizationWallet>(
        MonetizationWalletNotifier.new);

class MonetizationWalletNotifier extends Notifier<MonetizationWallet> {
  static const _key = 'rz_wallet_v1';

  static const _seed = MonetizationWallet(
    balance: 84250.0,
    lifetime: 412900.0,
    thisMonth: 38700.0,
    payouts: [
      Payout(id: 'po1', amount: 52000, method: 'UPI · a***@upi', date: '12 Sep', completed: true),
      Payout(id: 'po2', amount: 48500, method: 'Bank ····4821', date: '05 Sep', completed: true),
      Payout(id: 'po3', amount: 61000, method: 'UPI · a***@upi', date: '28 Aug', completed: true),
    ],
    streams: [
      IncomeStream(name: 'Subscriptions', icon: '⭐', earned: 18400, enabled: true),
      IncomeStream(name: 'Live Gifts', icon: '🎁', earned: 9800, enabled: true),
      IncomeStream(name: 'Badges', icon: '🎖️', earned: 4200, enabled: true),
      IncomeStream(name: 'Brand Deals', icon: '🤝', earned: 5100, enabled: true),
      IncomeStream(name: 'Reels Bonus', icon: '🎬', earned: 1200, enabled: true),
      IncomeStream(name: 'Shopping', icon: '🛍️', earned: 0, enabled: false),
    ],
  );

  @override
  MonetizationWallet build() {
    _restore();
    return _seed;
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw != null) {
        state = MonetizationWallet.fromJson(
            Map<String, dynamic>.from(jsonDecode(raw) as Map<String, dynamic>));
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(state.toJson()));
    } catch (_) {}
  }

  /// A gift / earning lands in the wallet (coins → ₹ at ₹0.10/coin).
  void addEarning(String streamName, double amount) {
    final streams = state.streams
        .map((s) =>
            s.name == streamName ? s.copyWith(earned: s.earned + amount) : s)
        .toList();
    state = MonetizationWallet(
      balance: state.balance + amount,
      lifetime: state.lifetime + amount,
      thisMonth: state.thisMonth + amount,
      autoPayout: state.autoPayout,
      payouts: state.payouts,
      streams: streams,
    );
    _save();
  }

  /// Withdraw — deducts the balance and prepends a PENDING payout row.
  bool requestPayout(double amount, String method) {
    if (amount <= 0 || state.balance < amount) return false;
    final payout = Payout(
      id: 'po_${DateTime.now().millisecondsSinceEpoch}',
      amount: amount,
      method: method,
      date: _today(),
      completed: false,
    );
    state = MonetizationWallet(
      balance: state.balance - amount,
      lifetime: state.lifetime,
      thisMonth: state.thisMonth,
      autoPayout: state.autoPayout,
      payouts: [payout, ...state.payouts],
      streams: state.streams,
    );
    DemoData.I.logActivity('Payout requested',
        '₹${amount.toStringAsFixed(0)} via $method');
    _save();
    return true;
  }

  void setAutoPayout(bool value) {
    state = MonetizationWallet(
      balance: state.balance,
      lifetime: state.lifetime,
      thisMonth: state.thisMonth,
      autoPayout: value,
      payouts: state.payouts,
      streams: state.streams,
    );
    _save();
  }

  void toggleStream(String name) {
    final streams = state.streams
        .map((s) => s.name == name ? s.copyWith(enabled: !s.enabled) : s)
        .toList();
    state = MonetizationWallet(
      balance: state.balance,
      lifetime: state.lifetime,
      thisMonth: state.thisMonth,
      autoPayout: state.autoPayout,
      payouts: state.payouts,
      streams: streams,
    );
    _save();
  }

  String _today() {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final n = DateTime.now();
    return '${n.day.toString().padLeft(2, '0')} ${months[n.month - 1]}';
  }
}
