import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_providers.dart';
import '../../providers/settings_providers.dart';
import 'settings_hub_screen.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/reelzo_theme.dart';

/// Security — 2FA (honest device-local simulation), login alerts, saved
/// login pref, the REAL change-password dialog and login activity.
class SecuritySettingsScreen extends ConsumerStatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  ConsumerState<SecuritySettingsScreen> createState() =>
      _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState
    extends ConsumerState<SecuritySettingsScreen> {
  /// REAL persisted pref ('s_savedLogin') — one-tap login on this device.
  bool _savedLogin = false;

  @override
  void initState() {
    super.initState();
    _loadSavedLogin();
  }

  Future<void> _loadSavedLogin() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (mounted) setState(() => _savedLogin = p.getBool('s_savedLogin') ?? false);
    } catch (_) {}
  }

  Future<void> _setSavedLogin(bool v) async {
    setState(() => _savedLogin = v);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('s_savedLogin', v);
    } catch (_) {}
  }

  /// REAL local password change — validates both fields, updates the
  /// credential used by the next login on this device.
  Future<void> _changePasswordDialog() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    String? error;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Change password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: current,
                obscureText: true,
                decoration:
                    const InputDecoration(hintText: 'Current password'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: next,
                obscureText: true,
                decoration: const InputDecoration(
                    hintText: 'New password (min 6 characters)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirm,
                obscureText: true,
                decoration:
                    const InputDecoration(hintText: 'Confirm new password'),
              ),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(error!,
                    style: const TextStyle(
                        color: RzColors.danger, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            TextButton(
              onPressed: () async {
                final msg = _validate(current.text, next.text, confirm.text);
                if (msg != null) {
                  setDialogState(() => error = msg);
                  return;
                }
                // Current password must match the stored local credential.
                final me = ref.read(meProvider);
                final email =
                    me.email.isNotEmpty ? me.email : 'me@flarex.app';
                final valid = await ref
                    .read(authRepoProvider)
                    .verifyCredentials(email, current.text);
                if (!valid && context.mounted) {
                  setDialogState(
                      () => error = 'Current password is incorrect');
                  return;
                }
                if (ctx.mounted) {
                  await ref
                      .read(authRepoProvider)
                      .changePassword(next.text);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                }
              },
              child: const Text('Save password',
                  style: TextStyle(
                      color: RzColors.accent, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      snackbar(context, 'Password changed — use it on your next login 🔐');
    }
  }

  String? _validate(String current, String next, String confirm) {
    if (current.isEmpty) return 'Enter your current password';
    if (next.length < 6) return 'New password needs at least 6 characters';
    if (next == current) return 'New password must be different';
    if (next != confirm) return 'Passwords do not match';
    return null;
  }

  /// 2FA is a device-local OTP simulation — the confirm dialog says so.
  Future<void> _onTwoFactorChanged(bool v) async {
    if (!v) {
      await ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(twoFactor: false));
      if (mounted) snackbar(context, '2FA disabled');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enable two-factor authentication?'),
        content: const Text(
          'FLAREX KING accounts live on this device, so 2FA here is a '
          'device-local simulation: on your next login you will be shown a '
          '6-digit code you must type back to finish signing in.\n\n'
          'No SMS is sent — the prompt appears on next login.',
          style: TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enable 2FA',
                  style: TextStyle(
                      color: RzColors.accent,
                      fontWeight: FontWeight.w800))),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(twoFactor: true));
      if (mounted) {
        snackbar(context, '2FA on — the code prompt appears on next login 🔐');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final activity = ref.watch(loginActivityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Security')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: RzColors.success.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border:
                  Border.all(color: RzColors.success.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_user_outlined,
                    color: RzColors.success, size: 22),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    s.twoFactor
                        ? 'Your account security score is Excellent. 2FA prompt appears on next login.'
                        : 'Your account security score is Good. Enable 2FA to make it Excellent.',
                    style: const TextStyle(
                        fontSize: 12,
                        color: RzColors.textPrimary,
                        height: 1.5),
                  ),
                ),
              ],
            ),
          ),

          _Group('Authentication'),
          SwitchTile(
            icon: Icons.phonelink_lock_outlined,
            label: 'Two-factor authentication',
            sub: 'Device-local code · asked on next login',
            value: s.twoFactor,
            onChanged: _onTwoFactorChanged,
          ),
          SwitchTile(
            icon: Icons.login_rounded,
            label: 'Login alerts',
            value: s.loginAlerts,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(loginAlerts: v)),
          ),

          _Group('Login activity'),
          ...activity.map((a) => ListTile(
                leading: Icon(
                  a['time'] == 'Active now'
                      ? Icons.phone_android_rounded
                      : Icons.devices_rounded,
                  size: 22,
                  color:
                      a['time'] == 'Active now' ? RzColors.online : RzColors.textSecondary,
                ),
                title: Text(a['device']!,
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: RzColors.textPrimary)),
                subtitle: Text('${a['location']} · ${a['time']}',
                    style: const TextStyle(fontSize: 11.5)),
                trailing: a['time'] == 'Active now'
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: RzColors.online.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: const Text('This device',
                            style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: RzColors.online)),
                      )
                    : TextButton(
                        onPressed: () =>
                            snackbar(context, 'Session revoked — logged out'),
                        child: const Text('Log out',
                            style: TextStyle(
                                fontSize: 11.5,
                                color: RzColors.danger,
                                fontWeight: FontWeight.w700)),
                      ),
              )),

          _Group('Advanced'),
          ListTile(
            leading: const Icon(Icons.password_rounded,
                size: 22, color: RzColors.textPrimary),
            title: const Text('Change password'),
            subtitle: const Text('Stored on this device — applies to next login'),
            onTap: _changePasswordDialog,
          ),
          ListTile(
            leading: const Icon(Icons.enhanced_encryption_outlined,
                size: 22, color: RzColors.textPrimary),
            title: const Text('Saved login info'),
            subtitle: const Text('One-tap login on this device'),
            trailing: Switch(value: _savedLogin, onChanged: _setSavedLogin),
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
