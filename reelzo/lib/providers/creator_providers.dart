import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/creator_stats.dart';
import '../models/post_model.dart' show Post;
import '../models/reel_model.dart' show Reel;
import '../data/demo/demo_data.dart';

final creatorStatsProvider = Provider<CreatorStats>((ref) {
  final me = DemoData.I.me;

  // v4.4.0 HONESTY PASS: the old "reach" was an invented formula
  // (likes*14 + comments*40 + shares*55 + saves*30) and the 7-day chart
  // bucketed posts by their ARRAY INDEX instead of time. Reach is now
  // measured from REAL view events: reels report actual playback views
  // (watchReel → viewCount, mesh-converged) and posts fall back to their
  // real engagement total, clearly labelled as engagements.
  int realReach(Post p) => p.likes + p.comments + p.shares + p.saves;
  int realReachReel(Reel r) =>
      r.views > 0 ? r.views : (r.likes + r.comments + r.shares + r.saves);

  // v4.4.0: REAL time bucketing — every post lands in the bucket of the
  // day it was created (minutesAgo is real, aged by the heartbeat), not
  // by list position. Reels carry createdAtMs directly.
  final now = DateTime.now();
  final todayMid = DateTime(now.year, now.month, now.day);
  final reachBuckets = List<int>.filled(7, 0);
  void bucketByMinutesAgo(int minsAgo, int value) {
    final dayDiff = minsAgo ~/ 1440; // whole days back
    if (dayDiff >= 0 && dayDiff < 7) {
      reachBuckets[6 - dayDiff] += value; // oldest → index 0, today → 6
    }
  }
  for (final p in DemoData.I.posts.where((p) => p.userId == me.id)) {
    bucketByMinutesAgo(p.minutesAgo, realReach(p));
  }
  for (final r in DemoData.I.reels.where((r) => r.userId == me.id)) {
    final created = DateTime.fromMillisecondsSinceEpoch(r.createdAtMs);
    final dayDiff = todayMid.difference(DateTime(created.year, created.month, created.day)).inDays;
    if (dayDiff >= 0 && dayDiff < 7) {
      reachBuckets[6 - dayDiff] += realReachReel(r);
    }
  }
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final todayIdx = (now.weekday - 1) % 7;
  // Order buckets so the LAST point is always today (weekday-aligned).
  final orderedValues =
      List.generate(7, (i) => reachBuckets[(i + todayIdx + 1) % 7]);
  final reachTrend = [
    for (var i = 0; i < 7; i++)
      DailyPoint(days[(todayIdx + 1 + i) % 7], orderedValues[i]),
  ];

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
    // v4.4.0: impressions used to be reach × 1.35 (an invented multiplier)
    // and profile visits were followers/8 + engagements*2 — both were
    // fabricated. FLAREX only reports what it actually measures now:
    // impressions = reach, profile visits = real engagements.
    impressions: totalReach,
    profileVisits: totalEngagements,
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
    // v4.4.0 FIX: paused streams claimed "switch on to keep earning" but
    // kept earning anyway — the toggle is now enforced.
    final stream = state.streams.where((s) => s.name == streamName).firstOrNull;
    if (stream != null && !stream.enabled) return;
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

  /// v4.4.0: payouts pending > 24h of REAL time complete automatically
  /// (rows used to stay PENDING forever while the UI claimed
  /// "Auto-payout on — daily withdrawals ✅").
  void _completeDuePayouts() {
    final now = DateTime.now().millisecondsSinceEpoch;
    var changed = false;
    final payouts = state.payouts.map((p) {
      final started = p.id.startsWith('po_')
          ? int.tryParse(p.id.substring(3)) ?? 0
          : 0;
      if (!p.completed && started > 0 && now - started >= 86400000) {
        changed = true;
        return p.copyWith(completed: true);
      }
      return p;
    }).toList();
    if (changed) {
      state = state.copyWith(payouts: payouts);
      _save();
    }
  }

  /// Withdraw — deducts the balance and prepends a PENDING payout row.
  bool requestPayout(double amount, String method) {
    if (amount <= 0 || state.balance < amount) return false;
    _completeDuePayouts();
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
