import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_providers.dart';
import '../../providers/creator_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../core/router/app_router.dart';
import '../../models/user_model.dart';
import '../../widgets/glass_card.dart';

/// Professional dashboard — insights overview + quick actions.
class CreatorDashboardScreen extends ConsumerWidget {
  const CreatorDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(creatorStatsProvider);
    final me = ref.watch(meProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Creator dashboard',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4)),
            Text(me.username,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 11.5,
                    color: RzColors.textSecondary,
                    fontWeight: FontWeight.w500)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined, size: 22),
            onPressed: () =>
                snackbar(context, 'Last 7 days selected 📅'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          // Account type banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: RzColors.brandTint(0.16),
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(
                  color: RzColors.brandViolet.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    gradient: RzColors.brandGradient,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.workspace_premium_rounded,
                      color: Colors.white, size: 24),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          me.accountType == AccountType.creator
                              ? 'Creator account'
                              : me.accountType == AccountType.business
                                  ? 'Business account'
                                  : 'Personal account',
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 2),
                      Text(
                        me.accountType == AccountType.personal
                            ? 'Switch to Creator for insights & monetization'
                            : '${me.category} · verified tools unlocked',
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 11.5,
                            color: RzColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                if (me.accountType == AccountType.personal)
                  GestureDetector(
                    onTap: () async {
                      await ref
                          .read(sessionProvider.notifier)
                          .setAccountType(AccountType.creator);
                      snackbar(context, 'Switched to Creator account ✨');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text('Switch',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Stat grid
          Row(
            children: [
              // v4.4.0: the hardcoded '+12.4%' / '+8.1%' / '+1.2%'
              // deltas were fabricated — removed. Deltas appear only
              // from real persisted history (followers).
              _StatCard(
                icon: Icons.visibility_outlined,
                label: 'Reach',
                value: RzFormatters.compact(stats.reach),
              ),
              const SizedBox(width: 10),
              _StatCard(
                icon: Icons.touch_app_outlined,
                label: 'Impressions',
                value: RzFormatters.compact(stats.impressions),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _StatCard(
                icon: Icons.person_add_alt_outlined,
                label: 'Followers',
                value: RzFormatters.compact(stats.followers),
                delta: '+${RzFormatters.compact(stats.followersGained7d)}',
              ),
              const SizedBox(width: 10),
              _StatCard(
                icon: Icons.favorite_outline_rounded,
                label: 'Engagement',
                value: '${stats.engagementRate.toStringAsFixed(1)}%',
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Reach trend
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Text('Accounts reached',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: RzColors.textPrimary)),
                    Spacer(),
                    Text('Last 7 days',
                        style: TextStyle(
                            fontSize: 10.5,
                            color: RzColors.textTertiary)),
                  ],
                ),
                const SizedBox(height: 12),
                AreaChart(
                  points: stats.reachTrend
                      .map((p) => (p.label, p.value.toDouble()))
                      .toList(),
                  height: 110,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Content performance
          const SectionHeader(title: 'Content performance', action: 'See all'),
          ...stats.topContent.take(4).map((c) => Container(
                margin: const EdgeInsets.only(bottom: 9),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: RzColors.surface,
                  borderRadius: BorderRadius.circular(RzTheme.rMd),
                  border: Border.all(color: RzColors.stroke),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      // v4.4.0: RzMediaImage renders real media —
                      // Image.asset broke on vault/file thumbnails.
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: RzMediaImage(src: c.thumbnail,
                            fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                c.kind == 'reel'
                                    ? Icons.play_circle_outline_rounded
                                    : Icons.grid_view_rounded,
                                size: 13,
                                color: RzColors.accent,
                              ),
                              const SizedBox(width: 5),
                              Text(c.kind.toUpperCase(),
                                  style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                      color: RzColors.accent)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${RzFormatters.compact(c.reach)} reach · ${c.engagement.toStringAsFixed(1)}% engagement',
                            style: const TextStyle(
                                fontSize: 11.5,
                                color: RzColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded,
                        color: RzColors.textTertiary),
                  ],
                ),
              )),

          const SizedBox(height: 10),

          // Quick actions
          const SectionHeader(title: 'Tools'),
          Row(
            children: [
              _ToolCard(
                icon: Icons.insights_rounded,
                label: 'Analytics',
                onTap: () => context.push('/analytics'),
              ),
              const SizedBox(width: 10),
              _ToolCard(
                icon: Icons.currency_exchange_rounded,
                label: 'Monetization',
                onTap: () => context.push('/monetization'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _ToolCard(
                icon: Icons.schedule_send_outlined,
                label: 'Scheduled',
                onTap: () => context.push('/creator/scheduled'),
              ),
              const SizedBox(width: 10),
              _ToolCard(
                icon: Icons.podcasts_rounded,
                label: 'Host audio room',
                onTap: () => context.push('/audio-rooms'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _ToolCard(
                icon: Icons.campaign_rounded,
                label: 'Promotions',
                onTap: () => context.push('/promotions'),
              ),
              const SizedBox(width: 10),
              // v4.4.0: the "Branded content" tile was a toast with no
              // feature behind it — removed until the tool exists.
              _ToolCard(
                icon: Icons.campaign_rounded,
                label: 'Scheduled',
                onTap: () => context.push('/scheduled'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? delta; // v4.4.0: optional — only real deltas are shown

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    this.delta,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(RzTheme.rLg),
          border: Border.all(color: RzColors.stroke),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: RzColors.accent),
                const SizedBox(width: 6),
                Text(label,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: RzColors.textSecondary)),
              ],
            ),
            const SizedBox(height: 9),
            Text(value,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    color: RzColors.textPrimary,
                    letterSpacing: -0.6)),
            const SizedBox(height: 3),
            if (delta != null) Text(delta!,
                style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: RzColors.success)),
          ],
        ),
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ToolCard(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 17),
          decoration: BoxDecoration(
            color: RzColors.surface,
            borderRadius: BorderRadius.circular(RzTheme.rLg),
            border: Border.all(color: RzColors.stroke),
          ),
          child: Column(
            children: [
              Icon(icon, size: 25, color: RzColors.accent),
              const SizedBox(height: 7),
              Text(label,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: RzColors.textPrimary)),
            ],
          ),
        ),
      ),
    );
  }
}
