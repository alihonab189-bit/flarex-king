import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/settings_providers.dart';
import 'settings_hub_screen.dart';
import '../../core/theme/reelzo_theme.dart';

/// Notification preferences — pause all, per-type toggles.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: RzColors.brandTint(0.14),
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border:
                  Border.all(color: RzColors.brandViolet.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(
                  s.pauseAll
                      ? Icons.notifications_off_rounded
                      : Icons.notifications_active_rounded,
                  color: s.pauseAll ? RzColors.danger : RzColors.accent,
                  size: 22,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Pause all notifications',
                          style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      Text(
                        s.pauseAll
                            ? 'You won\u2019t receive any push alerts'
                            : 'Get alerts in real time',
                        style: const TextStyle(
                            fontSize: 11, color: RzColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: s.pauseAll,
                  onChanged: (v) => ref
                      .read(settingsProvider.notifier)
                      .update((s) => s.copyWith(pauseAll: v)),
                ),
              ],
            ),
          ),

          _Group('Engagement'),
          SwitchTile(
            icon: Icons.favorite_outline_rounded,
            label: 'Likes',
            value: s.notifLikes && !s.pauseAll,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(notifLikes: v)),
          ),
          SwitchTile(
            icon: Icons.chat_bubble_outline_rounded,
            label: 'Comments & replies',
            value: s.notifComments && !s.pauseAll,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(notifComments: v)),
          ),
          SwitchTile(
            icon: Icons.person_add_alt_outlined,
            label: 'New followers & requests',
            value: s.notifFollows && !s.pauseAll,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(notifFollows: v)),
          ),

          _Group('Messages & live'),
          SwitchTile(
            icon: Icons.send_outlined,
            label: 'Direct messages',
            value: s.notifMessages && !s.pauseAll,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(notifMessages: v)),
          ),
          SwitchTile(
            icon: Icons.podcasts_outlined,
            label: 'Live streams',
            value: s.notifLives && !s.pauseAll,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(notifLives: v)),
          ),

          _Group('Account'),
          ListTile(
            leading: const Icon(Icons.shield_outlined,
                size: 22, color: RzColors.textPrimary),
            title: const Text('Security & login alerts'),
            subtitle: const Text('Always on — recommended'),
            trailing: const Icon(Icons.lock_rounded,
                size: 18, color: RzColors.textTertiary),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final String label;
  const _Group(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
      child: Text(label.toUpperCase(),
          style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: RzColors.textTertiary)),
    );
  }
}
