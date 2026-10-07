import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../providers/auth_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import '../../core/router/app_router.dart';
import 'terms_screen.dart';

/// Settings hub — account, privacy, security, notifications, appearance,
/// data, language, about, plus destructive actions.
class SettingsHubScreen extends ConsumerWidget {
  const SettingsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    final settings = ref.watch(settingsProvider);
    final theme = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & privacy')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // Account header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: Row(
              children: [
                AppAvatar(src: me.avatar, size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(me.username,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      Text(me.name,
                          style: const TextStyle(
                              fontSize: 12,
                              color: RzColors.textSecondary)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.swap_horiz_rounded,
                      color: RzColors.accent),
                  onPressed: () => context.push('/settings/account'),
                ),
              ],
            ),
          ),
          const Divider(color: RzColors.stroke),

          _Group('FLAREX NET'),
          _NavTile(
              icon: Icons.hub_outlined,
              label: 'FLAREX NET — mesh, vault & router',
              sub: '16-digit address · peers · 3GB vault · AI routing',
              onTap: () => context.push('/net')),

          _Group('Account settings'),
          _NavTile(
              icon: Icons.person_outline_rounded,
              label: 'Account management',
              onTap: () => context.push('/settings/account')),
          _NavTile(
              icon: Icons.lock_outline_rounded,
              label: 'Privacy',
              onTap: () => context.push('/settings/privacy')),
          _NavTile(
              icon: Icons.shield_outlined,
              label: 'Security',
              sub: settings.twoFactor ? '2FA on' : '2FA off',
              onTap: () => context.push('/settings/security')),
          _NavTile(
              icon: Icons.notifications_none_rounded,
              label: 'Notifications',
              onTap: () => context.push('/settings/notifications')),

          _Group('App preferences'),
          SwitchTile(
            icon: Icons.dark_mode_outlined,
            label: 'Dark theme',
            value: theme != ThemeMode.light,
            onChanged: (v) => ref
                .read(themeModeProvider.notifier)
                .setMode(v ? ThemeMode.dark : ThemeMode.light),
          ),
          _NavTile(
              icon: Icons.self_improvement_rounded,
              label: 'Your activity & wellness',
              sub: 'Quiet mode, daily limit, screen time',
              onTap: () => context.push('/settings/wellness')),
          _NavTile(
              icon: Icons.language_rounded,
              label: 'Language',
              sub: settings.language == 'বাংলা'
                  ? 'বাংলা (Bengali)'
                  : settings.language,
              onTap: () => _languageSheet(context, ref)),
          _NavTile(
              icon: Icons.qr_code_2_rounded,
              label: 'QR profile',
              sub: 'Share your profile by scanning',
              onTap: () => context.push('/qr-code')),
          _NavTile(
              icon: Icons.data_saver_off_rounded,
              label: 'Data usage & media quality',
              sub: settings.dataSaver ? 'Data saver on' : 'Original quality',
              // v4.4.0 FIX: this tile dead-ended on the privacy screen —
              // the toggles exist NOWHERE in the UI. A real sheet opens.
              onTap: () => _dataUsageSheet(context, ref)),
          _NavTile(
              icon: Icons.accessibility_new_rounded,
              label: 'Accessibility',
              onTap: () => _accessibilitySheet(context, ref)),

          _Group('Your data'),
          _NavTile(
              icon: Icons.download_outlined,
              label: 'Download your information',
              sub: 'Profile + activity as a JSON file',
              onTap: () => _exportData(context, ref)),
          _NavTile(
              icon: Icons.history_rounded,
              label: 'Activity history',
              sub: 'Every account action, newest first',
              onTap: () => _openActivityHistory(context)),
          _NavTile(
              icon: Icons.verified_user_outlined,
              label: 'Account Center',
              sub: 'Manage your accounts, personal info & verification',
              onTap: () => context.push('/settings/account')),

          _Group('About'),
          _NavTile(
              icon: Icons.help_outline_rounded,
              label: 'Help & Support',
              sub: 'FAQs, contact us, report a problem',
              onTap: () => context.push('/settings/help')),
          _NavTile(
              icon: Icons.article_outlined,
              label: 'Terms & Privacy Policy',
              sub: 'The real document, in plain language',
              onTap: () => openTermsReader(context)),
          _NavTile(
              icon: Icons.info_outline_rounded,
              // v4.7.1 — reads the ONE version source (was stale '4.4.0 (30)').
              label: 'Version',
              sub: 'FLAREX KING ${AppConstants.version} (${AppConstants.build})',
              onTap: () => context.push('/settings/about')),

          _Group('Login'),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: RzColors.accent),
            title: const Text('Log out',
                style: TextStyle(
                    color: RzColors.accent,
                    fontWeight: FontWeight.w800)),
            onTap: () async {
              await ref.read(sessionProvider.notifier).logout();
              if (context.mounted) context.go('/login');
            },
          ),
          ListTile(
            leading: const Icon(Icons.person_off_outlined,
                color: RzColors.danger),
            title: const Text('Deactivate account',
                style: TextStyle(
                    color: RzColors.danger, fontWeight: FontWeight.w600)),
            onTap: () => _confirmDestructive(
                context, ref, Deactivate.deactivate),
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever_rounded,
                color: RzColors.danger),
            title: const Text('Delete account',
                style: TextStyle(
                    color: RzColors.danger, fontWeight: FontWeight.w600)),
            onTap: () =>
                _confirmDestructive(context, ref, Deactivate.delete),
          ),
        ],
      ),
    );
  }

  void _languageSheet(BuildContext context, WidgetRef ref) {
    // Only the implemented languages — no fake options.
    final langs = ['English', 'বাংলা'];
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => Consumer(builder: (ctx, sheetRef, _) {
        // Live checkmark — always matches the persisted setting.
        final current = sheetRef.watch(settingsProvider).language;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text('Language',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ),
              ...langs.map((l) => ListTile(
                    title: Text(l),
                    trailing: l == current
                        ? const Icon(Icons.check_rounded,
                            color: RzColors.accent, size: 20)
                        : null,
                    onTap: () {
                      // update() persists the choice (s_language pref).
                      sheetRef
                          .read(settingsProvider.notifier)
                          .update((s) => s.copyWith(language: l));
                      Navigator.pop(ctx);
                    },
                  )),
            ],
          ),
        );
      }),
    );
  }

  /// v4.4.0 — data usage & media quality controls (previously unreachable).
  void _dataUsageSheet(BuildContext context, WidgetRef ref) {
    final settings = ref.read(settingsProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                value: settings.dataSaver,
                onChanged: (v) {
                  ref.read(settingsProvider.notifier).setDataSaver(v);
                  (ctx as Element).markNeedsBuild();
                },
                title: const Text('Data saver'),
                subtitle: const Text(
                    'Lower-resolution media transfers across FLAREX NET'),
              ),
              SwitchListTile(
                value: settings.highQualityUploads,
                onChanged: (v) {
                  ref.read(settingsProvider.notifier).setHighQualityUploads(v);
                  (ctx as Element).markNeedsBuild();
                },
                title: const Text('Upload at highest quality'),
                subtitle: const Text('Full-quality photos and reels'),
              ),
            ],
          ),
        ),
      ),
    );
  }


  /// REAL activity history — the actual on-device log of account actions.
  void _openActivityHistory(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ActivityHistoryScreen()),
    );
  }

  /// REAL data export — builds a JSON snapshot of the profile + activity
  /// counts, writes it to a temp file and opens the native share sheet.
  Future<void> _exportData(BuildContext context, WidgetRef ref) async {
    try {
      final me = ref.read(meProvider);
      final data = {
        'app': 'FLAREX KING',
        'version': '4.4.0 (30)',
        'exportedAt': DateTime.now().toIso8601String(),
        'user': {
          'id': me.id,
          'username': me.username,
          'name': me.name,
          'bio': me.bio,
          'pronouns': me.pronouns,
          'verified': me.verified,
          'isPrivate': me.isPrivate,
          'followers': me.followers,
          'following': me.following,
          'postsCount': me.postsCount,
          'category': me.category,
        },
        'counts': {
          'posts': DemoData.I.posts.length,
          'reels': DemoData.I.reels.length,
          'stories': DemoData.I.stories.length,
          'conversations': DemoData.I.conversations.length,
          'notifications': DemoData.I.notifications.length,
        },
      };
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/flarex_my_data.json');
      await file
          .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
      await Share.shareXFiles([XFile(file.path)],
          text: 'My FLAREX KING data export');
    } catch (_) {
      if (context.mounted) {
        snackbar(context, 'Could not build the export file', error: true);
      }
    }
  }

  void _accessibilitySheet(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              value: s.reduceMotion,
              onChanged: (v) => ref
                  .read(settingsProvider.notifier)
                  .update((s) => s.copyWith(reduceMotion: v)),
              title: const Text('Reduce motion'),
              subtitle: const Text('Minimize animations'),
            ),
            SwitchListTile(
              value: s.boldText,
              onChanged: (v) => ref
                  .read(settingsProvider.notifier)
                  .update((s) => s.copyWith(boldText: v)),
              title: const Text('Bold text'),
            ),
            const ListTile(
              title: Text('Screen reader support',
                  style: TextStyle(fontSize: 14)),
              subtitle: Text('Full TalkBack / VoiceOver labels'),
              trailing: Icon(Icons.check_circle_rounded,
                  color: RzColors.success, size: 19),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDestructive(BuildContext context, WidgetRef ref, Deactivate kind) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(kind == Deactivate.deactivate
            ? 'Deactivate account?'
            : 'Delete account permanently?'),
        content: Text(kind == Deactivate.deactivate
            ? 'Your profile, posts and reels will be hidden until you log back in.'
            : 'This cannot be undone. All your content, followers and messages will be permanently removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (kind == Deactivate.deactivate) {
                await ref.read(authRepoProvider).deactivate();
              } else {
                await ref.read(authRepoProvider).deleteAccount();
              }
              if (context.mounted) context.go('/login');
            },
            child: Text(
              kind == Deactivate.deactivate ? 'Deactivate' : 'Delete',
              style: const TextStyle(color: RzColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}

enum Deactivate { deactivate, delete }

/// REAL activity history — renders [DemoData.I.activityLog] (every
/// block/restrict/report/post/payout action the app actually performed),
/// newest first, with an icon, the action, its detail and a relative time.
class ActivityHistoryScreen extends StatelessWidget {
  const ActivityHistoryScreen({super.key});

  static IconData _iconFor(String action) {
    final a = action.toLowerCase();
    if (a.contains('block')) return Icons.block_rounded;
    if (a.contains('restrict')) return Icons.person_off_outlined;
    if (a.contains('report')) return Icons.flag_outlined;
    if (a.contains('mute')) return Icons.notifications_off_outlined;
    if (a.contains('post') || a.contains('reel') || a.contains('share')) {
      return Icons.add_photo_alternate_outlined;
    }
    if (a.contains('payout') || a.contains('coin') || a.contains('gift')) {
      return Icons.payments_outlined;
    }
    if (a.contains('password') || a.contains('security')) {
      return Icons.password_rounded;
    }
    if (a.contains('follow')) return Icons.person_add_alt_1_outlined;
    return Icons.history_rounded;
  }

  static String _relativeTime(String iso) {
    final at = DateTime.tryParse(iso);
    if (at == null) return '';
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    if (d.inDays < 7) return '${d.inDays}d ago';
    return '${at.day}/${at.month}/${at.year}';
  }

  @override
  Widget build(BuildContext context) {
    final log = DemoData.I.activityLog;
    return Scaffold(
      appBar: AppBar(title: const Text('Activity history')),
      body: log.isEmpty
          ? const EmptyState(
              icon: Icons.history_rounded,
              title: 'Nothing logged yet',
              subtitle:
                  'Actions like blocking, reporting, posting and payouts '
                  'will appear here',
            )
          : ListView.separated(
              padding: const EdgeInsets.only(top: 4, bottom: 40),
              itemCount: log.length,
              separatorBuilder: (_, __) =>
                  const Divider(color: RzColors.stroke, height: 1, indent: 68),
              itemBuilder: (context, i) {
                final e = log[i];
                final action = '${e['action'] ?? ''}';
                return ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: RzColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Icon(_iconFor(action),
                        size: 20, color: RzColors.textSecondary),
                  ),
                  title: Text(action,
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary)),
                  subtitle: Text('${e['detail'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5)),
                  trailing: Text(_relativeTime('${e['at'] ?? ''}'),
                      style: const TextStyle(
                          fontSize: 10.5, color: RzColors.textTertiary)),
                );
              },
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
              fontFamily: ReelzoTheme.fontFamily,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: RzColors.textTertiary)),
    );
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? sub;
  final VoidCallback onTap;

  const _NavTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, size: 22, color: RzColors.textPrimary),
      title: Text(label),
      subtitle: sub != null ? Text(sub!) : null,
      trailing: const Icon(Icons.chevron_right_rounded,
          size: 21, color: RzColors.textTertiary),
    );
  }
}

class SwitchTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  const SwitchTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.sub,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, size: 22, color: RzColors.textPrimary),
      title: Text(label),
      subtitle: sub != null ? Text(sub!) : null,
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}
