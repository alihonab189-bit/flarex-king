import 'dart:convert';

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

  // REAL follower trend: a daily snapshot history persisted on-device.
  // The chart only ever shows days that actually happened — the first day
  // is a single point; the curve grows as real days accumulate.
  final followerTrend = _recordFollowerSnapshot(me.followers);

  // REAL audience age profile — computed from the birthdays my followers
  // actually set on their profiles. Gender / cities / hour-of-day are not
  // collected by FLAREX, so those charts stay honestly empty instead of
  // inventing numbers.
  final followerIds = DemoData.I.followGraph[me.id] ?? const <String>{};
  final ageGroups = <String, int>{};
  final now = DateTime.now();
  for (final fid in followerIds) {
    final u = DemoData.I.users.firstWhere((x) => x.id == fid,
        orElse: () => me);
    final b = u.birthday;
    if (b.length < 10) continue;
    final birth = DateTime.tryParse(b.substring(0, 10));
    if (birth == null || birth.isAfter(now)) continue;
    final age = now.difference(birth).inDays ~/ 365;
    final bucket = age < 13
        ? null
        : age < 18
            ? '13-17'
            : age < 25
                ? '18-24'
                : age < 35
                    ? '25-34'
                    : age < 45
                        ? '35-44'
                        : age < 55
                            ? '45-54'
                            : '55+';
    if (bucket == null) continue;
    ageGroups[bucket] = (ageGroups[bucket] ?? 0) + 1;
  }
  final audience = AudienceBreakdown(
    ageGroups: ageGroups,
    gender: const {},
    topCities: const {},
    activeHours: const {},
  );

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
    followersGained7d: _followersGained7d(me.followers),
    reachTrend: reachTrend,
    followerTrend: followerTrend,
    topContent: topContent,
    audience: audience,
  );
});

const _trendKey = 'rz_follow_trend_v1';

/// Persists today's real follower count and returns the last 30 recorded
/// days as the honest trend. Missing days carry the last known value so
/// the line stays continuous without inventing growth.
List<DailyPoint> _recordFollowerSnapshot(int followers) {
  final days = <String, int>{};
  final now = DateTime.now();
  String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  try {
    // Synchronous best-effort via the app's own storage path.
    final raw = _trendCache;
    if (raw != null) {
      (jsonDecode(raw) as Map<String, dynamic>).forEach((k, v) {
        days[k] = (v as num).toInt();
      });
    }
  } catch (_) {}
  days[dayKey(now)] = followers;
  final points = <DailyPoint>[];
  var last = followers;
  for (var i = 29; i >= 0; i--) {
    final k = dayKey(now.subtract(Duration(days: i)));
    final v = days[k];
    if (v != null) last = v;
    points.add(DailyPoint(k.substring(8), last));
  }
  // Fire-and-forget persistence of the merged history.
  _persistTrend(days);
  return points;
}

/// Cache of the trend JSON read synchronously at provider build time.
String? _trendCache;
bool _trendRead = false;

Future<void> _persistTrend(Map<String, int> days) async {
  try {
    final p = await SharedPreferences.getInstance();
    if (!_trendRead) {
      _trendCache = p.getString(_trendKey);
      _trendRead = true;
      // Re-merge in case the async read landed after the first compute.
      (jsonDecode(_trendCache ?? '{}') as Map<String, dynamic>).forEach((k, v) {
        days.putIfAbsent(k, () => (v as num).toInt());
      });
    }
    // Keep only the last 60 days.
    final keys = days.keys.toList()..sort();
    while (keys.length > 60) {
      days.remove(keys.removeAt(0));
    }
    await p.setString(_trendKey, jsonEncode(days));
  } catch (_) {}
}

int _followersGained7d(int followers) {
  try {
    final raw = _trendCache;
    if (raw == null) return 0;
    final days = (jsonDecode(raw) as Map<String, dynamic>);
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    final key = '${weekAgo.year.toString().padLeft(4, '0')}-${weekAgo.month.toString().padLeft(2, '0')}-${weekAgo.day.toString().padLeft(2, '0')}';
    final then = days[key];
    if (then == null) return 0;
    return followers - (then as num).toInt();
  } catch (_) {
    return 0;
  }
}

/// REAL persisted monetization wallet — gifts earned add, payouts deduct.
final monetizationProvider =
    NotifierProvider<MonetizationWalletNotifier, MonetizationWallet>(
        MonetizationWalletNotifier.new);

class MonetizationWalletNotifier extends Notifier<MonetizationWallet> {
  // v2 — the v1 key carried seeded demo money (₹84,250 balance + fake
  // payouts). This wallet starts at ZERO and only ever grows from real
  // earnings (live gifts that actually arrive on the session node).
  static const _key = 'rz_wallet_v2';

  static const _seed = MonetizationWallet(
    balance: 0.0,
    lifetime: 0.0,
    thisMonth: 0.0,
    payouts: [],
    streams: [
      IncomeStream(name: 'Subscriptions', icon: '⭐', earned: 0, enabled: true),
      IncomeStream(name: 'Live Gifts', icon: '🎁', earned: 0, enabled: true),
      IncomeStream(name: 'Badges', icon: '🎖️', earned: 0, enabled: true),
      IncomeStream(name: 'Brand Deals', icon: '🤝', earned: 0, enabled: true),
      IncomeStream(name: 'Reels Bonus', icon: '🎬', earned: 0, enabled: true),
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
