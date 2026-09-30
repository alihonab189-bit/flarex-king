import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../widgets/common.dart';
import '../../core/router/app_router.dart';

/// Help & Support — searchable FAQ topics, contact channels, safety.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const _topics = [
    (
      Icons.account_circle_outlined,
      'Account & profile',
      'Bio, links, username changes, account types',
    ),
    (
      Icons.movie_creation_outlined,
      'Reels & camera',
      'Recording, audio, filters, covers and trimming',
    ),
    (
      Icons.chat_bubble_outline_rounded,
      'Messages & calls',
      'Chats, groups, voice notes, voice & video calls',
    ),
    (
      Icons.podcasts_rounded,
      'Live & audio rooms',
      'Going live, guests, moderation and gifts',
    ),
    (
      Icons.storefront_outlined,
      'Marketplace & events',
      'Listings, RSVPs, fundraisers and payouts',
    ),
    (
      Icons.shield_outlined,
      'Safety & privacy',
      'Blocking, restricting, hidden words, reporting',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: RzColors.brandTint(0.10),
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(
                  color: RzColors.brandViolet.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                      gradient: RzColors.brandGradient,
                      shape: BoxShape.circle),
                  child: const Icon(Icons.support_agent_rounded,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Need a hand? Search a topic below or reach the team — we usually reply within 24 hours.',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 12.5,
                        color: RzColors.textPrimary,
                        height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionHeader(title: 'Popular topics'),
          ..._topics.map((t) => ListTile(
                onTap: () => snackbar(context,
                    '${t.$2} — articles opening in Help Center 📚'),
                leading: Icon(t.$1, color: RzColors.accent, size: 22),
                title: Text(t.$2,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                subtitle: Text(t.$3,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: RzColors.textTertiary),
              )),
          const SectionHeader(title: 'Contact us'),
          ListTile(
            onTap: () =>
                snackbar(context, 'Chat opened — avg. response 2 hrs 💬'),
            leading: const Icon(Icons.chat_outlined, color: RzColors.accent),
            title: const Text('Live support chat'),
            trailing: const Icon(Icons.chevron_right_rounded,
                color: RzColors.textTertiary),
          ),
          ListTile(
            onTap: () => snackbar(context,
                'Report a problem — logs attached automatically 🐞'),
            leading:
                const Icon(Icons.bug_report_outlined, color: RzColors.accent),
            title: const Text('Report a problem'),
            trailing: const Icon(Icons.chevron_right_rounded,
                color: RzColors.textTertiary),
          ),
          ListTile(
            onTap: () => context.push('/settings/privacy'),
            leading: const Icon(Icons.gavel_rounded, color: RzColors.accent),
            title: const Text('Terms & privacy policy'),
            trailing: const Icon(Icons.chevron_right_rounded,
                color: RzColors.textTertiary),
          ),
          ListTile(
            onTap: () => context.push('/settings/about'),
            leading:
                const Icon(Icons.info_outline_rounded, color: RzColors.accent),
            title: const Text('About FLAREX'),
            trailing: const Icon(Icons.chevron_right_rounded,
                color: RzColors.textTertiary),
          ),
        ],
      ),
    );
  }
}
