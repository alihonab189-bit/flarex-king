
/// Creator / professional-account analytics & monetization models.
class CreatorStats {
  final int reach;
  final int impressions;
  final int profileVisits;
  final double engagementRate;
  final int followers;
  final int followersGained7d;
  final List<DailyPoint> reachTrend; // 7 days
  final List<DailyPoint> followerTrend; // 30 days
  final List<ContentInsight> topContent;
  final AudienceBreakdown audience;

  const CreatorStats({
    required this.reach,
    required this.impressions,
    required this.profileVisits,
    required this.engagementRate,
    required this.followers,
    required this.followersGained7d,
    required this.reachTrend,
    required this.followerTrend,
    required this.topContent,
    required this.audience,
  });
}

class DailyPoint {
  final String label; // Mon…Sun or 1…30
  final int value;

  const DailyPoint(this.label, this.value);
}

class ContentInsight {
  final String id;
  final String kind; // post | reel | story | live
  final String thumbnail;
  final int reach;
  final int likes;
  final int saves;
  final int shares;
  final int comments;

  const ContentInsight({
    required this.id,
    required this.kind,
    required this.thumbnail,
    required this.reach,
    required this.likes,
    required this.saves,
    required this.shares,
    required this.comments,
  });

  double get engagement =>
      reach == 0 ? 0 : (likes + comments + saves + shares) * 100 / reach;
}

class AudienceBreakdown {
  final Map<String, int> ageGroups; // "13-17", "18-24", …
  final Map<String, int> gender; // Men / Women
  final Map<String, int> topCities;
  final Map<String, int> activeHours; // "18:00" → activity

  const AudienceBreakdown({
    required this.ageGroups,
    required this.gender,
    required this.topCities,
    required this.activeHours,
  });
}

/// Monetization wallet — persisted & mutable (gifts add, payouts deduct).
class MonetizationWallet {
  final double balance;
  final double lifetime;
  final double thisMonth;
  final bool autoPayout;
  final List<Payout> payouts;
  final List<IncomeStream> streams;

  const MonetizationWallet({
    required this.balance,
    required this.lifetime,
    required this.thisMonth,
    this.autoPayout = false,
    required this.payouts,
    required this.streams,
  });

  Map<String, dynamic> toJson() => {
        'balance': balance,
        'lifetime': lifetime,
        'thisMonth': thisMonth,
        'autoPayout': autoPayout,
        'payouts': payouts.map((p) => p.toJson()).toList(),
        'streams': streams.map((s) => s.toJson()).toList(),
      };

  factory MonetizationWallet.fromJson(Map<String, dynamic> j) =>
      MonetizationWallet(
        balance: (j['balance'] as num?)?.toDouble() ?? 0,
        lifetime: (j['lifetime'] as num?)?.toDouble() ?? 0,
        thisMonth: (j['thisMonth'] as num?)?.toDouble() ?? 0,
        autoPayout: j['autoPayout'] as bool? ?? false,
        payouts: ((j['payouts'] as List?) ?? const [])
            .map((p) => Payout.fromJson(p as Map<String, dynamic>))
            .toList(),
        streams: ((j['streams'] as List?) ?? const [])
            .map((s) => IncomeStream.fromJson(s as Map<String, dynamic>))
            .toList(),
      );
}

class Payout {
  final String id;
  final double amount;
  final String method; // UPI / Bank / Paytm / GPay
  final String date;
  final bool completed;

  const Payout({
    required this.id,
    required this.amount,
    required this.method,
    required this.date,
    required this.completed,
  });

  Map<String, dynamic> toJson() => {
        'id': id, 'amount': amount, 'method': method,
        'date': date, 'completed': completed,
      };

  factory Payout.fromJson(Map<String, dynamic> j) => Payout(
        id: j['id'] as String,
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        method: j['method'] as String? ?? 'UPI',
        date: j['date'] as String? ?? '',
        completed: j['completed'] as bool? ?? false,
      );

  Payout copyWith({bool? completed}) => Payout(
        id: id,
        amount: amount,
        method: method,
        date: date,
        completed: completed ?? this.completed,
      );
}

  MonetizationWallet copyWith({
    double? balance,
    double? lifetime,
    double? thisMonth,
    bool? autoPayout,
    List<Payout>? payouts,
    List<IncomeStream>? streams,
  }) {
    return MonetizationWallet(
      balance: balance ?? this.balance,
      lifetime: lifetime ?? this.lifetime,
      thisMonth: thisMonth ?? this.thisMonth,
      autoPayout: autoPayout ?? this.autoPayout,
      payouts: payouts ?? this.payouts,
      streams: streams ?? this.streams,
    );
  }
}

class IncomeStream {
  final String name;
  final String icon;
  final double earned;
  final bool enabled;

  const IncomeStream({
    required this.name,
    required this.icon,
    required this.earned,
    required this.enabled,
  });

  IncomeStream copyWith({double? earned, bool? enabled}) => IncomeStream(
        name: name, icon: icon,
        earned: earned ?? this.earned,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'name': name, 'icon': icon, 'earned': earned, 'enabled': enabled,
      };

  factory IncomeStream.fromJson(Map<String, dynamic> j) => IncomeStream(
        name: j['name'] as String,
        icon: j['icon'] as String? ?? '⭐',
        earned: (j['earned'] as num?)?.toDouble() ?? 0,
        enabled: j['enabled'] as bool? ?? false,
      );
}
