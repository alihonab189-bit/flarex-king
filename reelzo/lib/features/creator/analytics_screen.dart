import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/creator_providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/rz_media.dart';

/// Full analytics — follower growth, audience breakdown, active hours.
class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(creatorStatsProvider);
    final a = stats.audience;
    // Empty-safe maxima — real audience data starts empty and fills as
    // followers actually set birthdays / engage. No invented numbers.
    final maxAge = a.ageGroups.isEmpty
        ? 1.0
        : a.ageGroups.values.reduce((x, y) => x > y ? x : y).toDouble();
    final maxCity = a.topCities.isEmpty
        ? 1.0
        : a.topCities.values.reduce((x, y) => x > y ? x : y).toDouble();
    final maxHour = a.activeHours.isEmpty
        ? 1.0
        : a.activeHours.values.reduce((x, y) => x > y ? x : y).toDouble();
    Widget emptyChart(String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(text,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 12.5,
                  color: RzColors.textSecondary)),
        );

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Analytics',
              style: TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 18,
                  fontWeight: FontWeight.w900)),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Content'),
              Tab(text: 'Audience'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // ── Content tab ──
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
              children: [
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Follower growth',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(RzFormatters.compact(stats.followers),
                              style: const TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 27,
                                  fontWeight: FontWeight.w900,
                                  color: RzColors.textPrimary,
                                  letterSpacing: -0.8)),
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                                '+${RzFormatters.compact(stats.followersGained7d)} this week',
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: RzColors.success)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      AreaChart(
                        points: stats.followerTrend
                            .map((p) => (p.label, p.value.toDouble()))
                            .toList(),
                        height: 120,
                        showLabels: false,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Top performing content',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 10),
                ...stats.topContent.map((c) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: RzColors.surface,
                        borderRadius: BorderRadius.circular(RzTheme.rMd),
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: RzMediaImage(src: c.thumbnail,
                                  fit: BoxFit.cover),
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${RzFormatters.compact(c.reach)} reach · ${c.engagement.toStringAsFixed(1)}%',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: RzColors.textPrimary)),
                                const SizedBox(height: 3),
                                Text(
                                  '❤️ ${RzFormatters.compact(c.likes)}  💬 ${RzFormatters.compact(c.comments)}  ↗ ${RzFormatters.compact(c.shares)}  🔖 ${RzFormatters.compact(c.saves)}',
                                  style: const TextStyle(
                                      fontSize: 10.5,
                                      color: RzColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),

            // ── Audience tab ──
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
              children: [
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Age groups',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 10),
                      if (a.ageGroups.isEmpty)
                        emptyChart(
                            'No age data yet — it appears as followers set birthdays on their profiles.')
                      else
                        for (final e in a.ageGroups.entries)
                          BarRow(
                            label: e.key,
                            value: e.value / maxAge,
                            valueLabel: '${e.value}',
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Gender',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 10),
                      if (a.gender.isEmpty)
                        emptyChart(
                            'FLAREX does not collect gender — this chart stays empty unless that changes.')
                      else
                        Row(
                          children: [
                            for (final e in a.gender.entries)
                              Expanded(
                                child: Column(
                                  children: [
                                    Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        SizedBox(
                                          width: 52,
                                          height: 52,
                                          child: CircularProgressIndicator(
                                            value: e.value / 100,
                                            strokeWidth: 6,
                                            strokeCap: StrokeCap.round,
                                            color: RzColors.brandPink,
                                            backgroundColor:
                                                RzColors.surfaceHigh,
                                          ),
                                        ),
                                        Text('${e.value}%',
                                            style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w900,
                                                color:
                                                    RzColors.textPrimary)),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(e.key,
                                        style: const TextStyle(
                                            fontSize: 10.5,
                                            color: RzColors.textSecondary)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Top cities',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 10),
                      if (a.topCities.isEmpty)
                        emptyChart(
                            "No city data yet — follower locations are not collected.")
                      else
                        for (final e in a.topCities.entries)
                          BarRow(
                            label: e.key,
                            value: e.value / maxCity,
                            valueLabel: '${e.value}',
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Text('Most active hours',
                              style: TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: RzColors.textPrimary)),
                          Spacer(),
                          Icon(Icons.schedule_rounded,
                              size: 15, color: RzColors.accent),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (a.activeHours.isEmpty)
                        emptyChart(
                            'Hour-by-hour activity needs real engagement history — it fills up as your content is seen.')
                      else
                        for (final e in a.activeHours.entries)
                          BarRow(
                            label: e.key,
                            value: e.value / maxHour,
                            valueLabel: '${e.value}',
                          ),
                      const SizedBox(height: 6),
                      Text(
                        'Tip: post 1-2h before peak activity for best reach 📈',
                        style: const TextStyle(
                            fontSize: 11, color: RzColors.textTertiary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
