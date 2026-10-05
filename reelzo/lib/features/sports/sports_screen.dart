import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/sports_model.dart';
import '../../models/live_model.dart';
import '../../providers/sports_providers.dart';
import '../../providers/reminders_provider.dart';
import '../../core/router/app_router.dart';

/// Sports hub — LIVE now, upcoming & results across the FLAREX LEAGUE,
/// kabaddi and hockey. ALL matches FREE (ad-supported) — the paid tier
/// returns once a merchant account is wired up.
class SportsScreen extends ConsumerWidget {
  const SportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(sportsProvider);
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
                      const Text(
                        'All matches FREE — supported by ads 📺',
                        style: TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Every live match, HD quality — you may see an ad break',
                        style: TextStyle(
                            color: RzColors.textTertiary, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // REAL sports live streams published on FLAREX right now
          if (ref.watch(sportsLiveProvider).isNotEmpty) ...[
            const _SectionTitle('📺 Sports live streams'),
            const SizedBox(height: 10),
            for (final l in ref.watch(sportsLiveProvider)) ...[
              _LiveStreamCard(l: l),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 12),
          ],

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
    // Subscription is OFF for now — every match plays free (with ads).
    const locked = false;

    return GestureDetector(
      onTap: () {
        // v4.4.0: "Set reminder & watch live" now actually SETS a real
        // reminder — it fires as a notification when kickoff is due (the
        // old button just navigated and promised nothing).
        if (m.status == MatchStatus.upcoming && m.startsInMins > 0) {
          ref.read(remindersProvider.notifier).schedule(
                id: 'match_${m.id}',
                delayMs: m.startsInMins * 60 * 1000,
                title: '${m.teamA.short} vs ${m.teamB.short}',
                body: 'Kick-off! Watch live now',
              );
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Reminder set — ${m.teamA.short} vs ${m.teamB.short} in ${m.startsInMins} min'),
            behavior: SnackBarBehavior.floating,
          ));
        }
        context.push('/match/${m.id}');
      },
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
                    m.premium ? 'HD · ADS' : 'FREE · ADS',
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
                            // v4.4.0: fake viewer counts removed — the
                            // real social layer is the match chat room.
                            Text(m.status == MatchStatus.live
                                ? 'Match chat open'
                                : m.status == MatchStatus.upcoming
                                    ? 'Set a reminder'
                                    : 'Full time',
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
                Icon(locked
                        ? Icons.lock_rounded
                        : Icons.play_circle_fill_rounded,
                    size: 15,
                    color: locked
                        ? RzColors.brandAmber
                        : RzColors.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    m.status == MatchStatus.upcoming
                        ? 'Set reminder & watch live'
                        : 'Watch free (with ads)',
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

/// A REAL live stream card (from actual FLAREX users broadcasting now).
class _LiveStreamCard extends StatelessWidget {
  final LiveSession l;
  const _LiveStreamCard({required this.l});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(RzTheme.rLg),
      onTap: () => context.go('/live/${l.id}'),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(RzTheme.rLg),
          border: Border.all(color: RzColors.surfaceHigh),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                gradient: RzColors.brandGradient,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.sports_cricket_rounded,
                  color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: RzColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900)),
                  const SizedBox(height: 3),
                  Text('${l.category} · ' + RzFormatters.compact(l.viewers) + ' watching',
                      style: const TextStyle(
                          color: RzColors.textTertiary, fontSize: 11)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: RzColors.danger.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text('LIVE',
                  style: const TextStyle(
                      color: RzColors.danger,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6)),
            ),
          ],
        ),
      ),
    );
  }
}
