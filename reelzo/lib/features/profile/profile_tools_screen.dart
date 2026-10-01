import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../core/router/app_router.dart';

/// Profile "⋯" tools — FULL SCREEN page (was a bottom sheet whose rows
/// ended up behind the floating nav bar on many devices).
class ProfileToolsScreen extends ConsumerStatefulWidget {
  const ProfileToolsScreen({super.key});

  @override
  ConsumerState<ProfileToolsScreen> createState() =>
      _ProfileToolsScreenState();
}

class _ProfileToolsScreenState extends ConsumerState<ProfileToolsScreen> {
  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider);
    ref.watch(usersVersionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tools & activity',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 17,
                fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // Account header card
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: RzColors.surface,
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(color: RzColors.stroke),
            ),
            child: Row(
              children: [
                AppAvatar(src: me.avatar, size: 52, ring: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(me.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 2),
                      Text(me.handle,
                          style: const TextStyle(
                              fontSize: 12,
                              color: RzColors.textSecondary)),
                    ],
                  ),
                ),
                if (me.isPrivate)
                  const Icon(Icons.lock_rounded,
                      size: 16, color: RzColors.textSecondary),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const _SectionLabel('CREATE & INSIGHTS'),
          _Tool(
            icon: Icons.insights_rounded,
            iconColor: RzColors.accent,
            title: 'Creator dashboard',
            subtitle: 'Views, reach, followers & monetization',
            onTap: () => context.push('/creator'),
          ),
          _Tool(
            icon: Icons.schedule_rounded,
            iconColor: RzColors.brandAmber,
            title: 'Scheduled posts',
            subtitle: 'Queued content & drafts',
            onTap: () => context.push('/creator/scheduled'),
          ),
          const SizedBox(height: 6),
          const _SectionLabel('YOUR CONTENT'),
          _Tool(
            icon: Icons.bookmark_border_rounded,
            iconColor: RzColors.brandAmber,
            title: 'Saved',
            subtitle: 'Posts you bookmarked for later',
            onTap: () => context.push('/saved'),
          ),
          _Tool(
            icon: Icons.archive_outlined,
            iconColor: RzColors.textPrimary,
            title: 'Archive',
            subtitle: 'Hidden stories & posts — only you see them',
            onTap: () => context.push('/archive'),
          ),
          _Tool(
            icon: Icons.storefront_outlined,
            iconColor: RzColors.success,
            title: 'Marketplace',
            subtitle: 'Your listings & saved items',
            onTap: () => context.push('/marketplace'),
          ),
          const SizedBox(height: 6),
          const _SectionLabel('SOCIAL'),
          _Tool(
            icon: Icons.group_add_rounded,
            iconColor: RzColors.brandPink,
            title: 'New group chat',
            subtitle: 'Start a group with your close friends',
            onTap: () => context.push('/group-create'),
          ),
          _Tool(
            icon: Icons.graphic_eq_rounded,
            iconColor: RzColors.brandViolet,
            title: 'Audio rooms',
            subtitle: 'Live voice conversations',
            onTap: () => context.push('/audio-rooms'),
          ),
          _Tool(
            icon: Icons.qr_code_rounded,
            iconColor: RzColors.textPrimary,
            title: 'QR code',
            subtitle: 'Share your profile with a scan',
            onTap: () => context.push('/qr-code'),
          ),
          const SizedBox(height: 6),
          const _SectionLabel('ACCOUNT'),
          _Tool(
            icon: Icons.swap_horiz_rounded,
            iconColor: RzColors.textPrimary,
            title: 'Switch account',
            subtitle: 'Signed in as @${me.username}',
            onTap: () => _switchAccount(context),
          ),
          _Tool(
            icon: Icons.settings_outlined,
            iconColor: RzColors.textPrimary,
            title: 'Settings & privacy',
            subtitle: 'Notifications, privacy, security, help',
            chevron: true,
            onTap: () => context.push('/settings'),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text('FLAREX KING · v2.2.0',
                style: const TextStyle(
                    fontSize: 11,
                    color: RzColors.textTertiary,
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  void _switchAccount(BuildContext context) {
    final users = DemoData.I.users.where((u) => u.id != 'u11').take(4).toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (c2) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Switch account',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
            ),
            ...users.map((u) => ListTile(
                  leading: AppAvatar(src: u.avatar, size: 40),
                  title: Text(u.username),
                  subtitle: Text(u.name),
                  trailing: u.id == DemoData.I.currentUserId
                      ? const Icon(Icons.check_circle_rounded,
                          color: RzColors.accent, size: 20)
                      : null,
                  onTap: () async {
                    await ref
                        .read(sessionProvider.notifier)
                        .switchAccount(u.id);
                    if (c2.mounted) Navigator.pop(c2);
                    if (mounted) setState(() {});
                    if (mounted) {
                      snackbar(context, 'Switched to @${u.username}');
                    }
                  },
                )),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Text(text,
          style: const TextStyle(
              fontFamily: ReelzoTheme.fontFamily,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: RzColors.textTertiary)),
    );
  }
}

class _Tool extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool chevron;

  const _Tool({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.chevron = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: RzColors.stroke),
        ),
        child: Icon(icon, size: 21, color: iconColor),
      ),
      title: Text(title,
          style: const TextStyle(
              fontFamily: ReelzoTheme.fontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: RzColors.textPrimary)),
      subtitle: Text(subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, color: RzColors.textSecondary)),
      trailing: chevron
          ? const Icon(Icons.chevron_right_rounded,
              size: 20, color: RzColors.textTertiary)
          : null,
    );
  }
}
