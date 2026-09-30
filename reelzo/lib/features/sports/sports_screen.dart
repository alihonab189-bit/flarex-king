import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/sports_model.dart';
import '../../providers/sports_providers.dart';
import '../../providers/subscription_providers.dart';
import '../../core/router/app_router.dart';

/// Sports hub — LIVE now, upcoming & results across IPL, football,
/// kabaddi and hockey. Free (ad-supported) + Pro/Season premium tiers.
class SportsScreen extends ConsumerWidget {
  const SportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(sportsProvider);
    final sub = ref.watch(subscriptionProvider);
    final live = matches.where((m) => m.status == MatchStatus.live).toList();
    final upcoming = matches
        .where((m) => m.status == MatchStatus.upcoming)
        .toList()
      ..sort((a, b) => a.startsInMins.compareTo(b.startsInMins));
    final results =
        matches.where((m) => m.status == MatchStatus.finished).toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Text('Sports',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 19,
                fontWeight: FontWeight.w900)),
        actions: [
          GestureDetector(
            onTap: () => context.push('/subscription'),
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                gradient:
                    sub.isPremium ? null : RzColors.brandGradient,
                color: sub.isPremium ? RzColors.brandViolet.withValues(alpha: 0.2) : null,
                borderRadius: BorderRadius.circular(100),
                border: sub.isPremium
                    ? Border.all(color: RzColors.accent)
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.workspace_premium_rounded,
                      size: 14,
                      color: sub.isPremium ? RzColors.accent : Colors.white),
                  const SizedBox(width: 5),
                  Text(sub.isPremium ? sub.planLabel : 'Get Pro ₹99',
                      style: TextStyle(
                          color: sub.isPremium ? RzColors.accent : Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
        children: [
          // Free-plan banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: RzColors.brandTint(0.12),
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(color: RzColors.brandViolet.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.sports_cricket_rounded,
                    color: RzColors.accent, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sub.isPremium
                            ? '${sub.planLabel} active — zero ads 🎉'
                            : 'Free plan — watch FREE matches (with ads)',
                        style: const TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sub.isPremium
                            ? 'All premium matches unlocked · HD · no ad breaks'
                            : 'Pro ₹99/mo unlocks ALL matches, HD & zero ads',
                        style: const TextStyle(
                            color: RzColors.textTertiary, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
                if (!sub.isPremium)
                  GestureDetector(
                    onTap: () => context.push('/subscription'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text('Upgrade',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // LIVE NOW
          const _SectionTitle('🔴 Live now'),
          const SizedBox(height: 10),
          if (live.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No matches live right now — check upcoming ⏰',
                  style: TextStyle(color: RzColors.textTertiary, fontSize: 12.5)),
            )
          else
            for (final m in live) ...[
              _MatchCard(m: m),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 12),

          // UPCOMING
          const _SectionTitle('⏰ Upcoming'),
          const SizedBox(height: 10),
          for (final m in upcoming) ...[
            _MatchCard(m: m),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 12),

          // RESULTS
          const _SectionTitle('✅ Results'),
          const SizedBox(height: 10),
          for (final m in results) ...[
            _MatchCard(m: m),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(
            fontFamily: ReelzoTheme.fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: RzColors.textPrimary));
  }
}

class _MatchCard extends ConsumerWidget {
  final SportsMatch m;
  const _MatchCard({required this.m});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPremium = ref.watch(isPremiumProvider);
    final locked = m.premium && !isPremium;

    return GestureDetector(
      onTap: () => context.push('/match/${m.id}'),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(RzTheme.rLg),
          border: Border.all(
              color: m.status == MatchStatus.live
                  ? RzColors.danger.withValues(alpha: 0.4)
                  : RzColors.stroke),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(m.league,
                    style: const TextStyle(
                        color: RzColors.textTertiary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                if (m.status == MatchStatus.live)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      gradient: RzColors.liveGradient,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.podcasts_rounded,
                            size: 9, color: Colors.white),
                        SizedBox(width: 3),
                        Text('LIVE',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900)),
                      ],
                    ),
                  )
                else if (m.status == MatchStatus.upcoming)
                  Text('starts in ${m.startsInMins} min',
                      style: const TextStyle(
                          color: RzColors.brandAmber,
                          fontSize: 10,
                          fontWeight: FontWeight.w800))
                else
                  const Text('FINISHED',
                      style: TextStyle(
                          color: RzColors.textTertiary,
                          fontSize: 10,
                          fontWeight: FontWeight.w800)),
                const Spacer(),
                // Tier chip
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: m.premium
                        ? RzColors.brandAmber.withValues(alpha: 0.15)
                        : RzColors.success.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    m.premium
                        ? (isPremium ? 'PREMIUM ✓' : 'PRO 🔒')
                        : 'FREE · ADS',
                    style: TextStyle(
                        color: m.premium ? RzColors.brandAmber : RzColors.success,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.3),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _teamCol(m.teamA, m.scoreA),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        m.status == MatchStatus.live
                            ? m.note
                            : m.status == MatchStatus.upcoming
                                ? 'vs'
                                : m.note,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: RzColors.textTertiary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700),
                      ),
                      if (m.status == MatchStatus.live) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.visibility_rounded,
                                size: 11, color: RzColors.textTertiary),
                            const SizedBox(width: 3),
                            Text('${RzFormatters.compact(m.viewers)} watching',
                                style: const TextStyle(
                                    color: RzColors.textTertiary,
                                    fontSize: 9.5)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                _teamCol(m.teamB, m.scoreB),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(m.premium && !isPremium
                        ? Icons.lock_rounded
                        : Icons.play_circle_fill_rounded,
                    size: 15,
                    color: m.premium && !isPremium
                        ? RzColors.brandAmber
                        : RzColors.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    m.status == MatchStatus.upcoming
                        ? 'Set reminder & watch live'
                        : m.premium && !isPremium
                            ? 'Subscribe to watch — Paytm · GPay · Navi'
                            : 'Watch ${m.premium ? 'in HD, no ads' : 'free (with ads)'}',
                    style: const TextStyle(
                        color: RzColors.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    size: 16, color: RzColors.textTertiary),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _teamCol(SportsTeam t, String score) {
    return SizedBox(
      width: 92,
      child: Column(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Color(t.color).withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(color: Color(t.color), width: 1.4),
            ),
            child: Center(child: Text(t.flag, style: const TextStyle(fontSize: 16))),
          ),
          const SizedBox(height: 5),
          Text(t.short,
              style: const TextStyle(
                  color: RzColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w900)),
          if (score != '0' && score != '—')
            Text(score,
                style: const TextStyle(
                    color: RzColors.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}
