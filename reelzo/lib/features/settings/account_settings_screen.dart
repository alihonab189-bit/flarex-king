import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../core/router/app_router.dart';
import '../profile/verification_screen.dart';

/// Account management — account switching, account type, REAL personal
/// info editing (email / phone / birthday), verification & screen time.
class AccountSettingsScreen extends ConsumerStatefulWidget {
  const AccountSettingsScreen({super.key});

  @override
  ConsumerState<AccountSettingsScreen> createState() =>
      _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends ConsumerState<AccountSettingsScreen> {
  int _dailyLimit = 90; // mirrored from the wellness pref (s_dailyLimitMin)

  @override
  void initState() {
    super.initState();
    _loadDailyLimit();
  }

  Future<void> _loadDailyLimit() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() => _dailyLimit = p.getInt('s_dailyLimitMin') ?? 90);
      }
    } catch (_) {}
  }

  /// Persist the edit into the users list (copyWith on the active index) —
  /// RzStore autosaves, userByIdProvider refreshes via usersVersion.
  void _saveField({String? email, String? phone, String? birthday}) {
    final i = DemoData.I.users
        .indexWhere((u) => u.id == DemoData.I.currentUserId);
    if (i >= 0) {
      DemoData.I.users[i] = DemoData.I.users[i].copyWith(
        email: email,
        phone: phone,
        birthday: birthday,
      );
    }
    ref.read(usersVersionProvider.notifier).state++;
  }

  Future<void> _editEmail(String current) => _editTextDialog(
        title: 'Email',
        hint: 'you@flarex.app',
        initial: current,
        keyboard: TextInputType.emailAddress,
        onSave: (v) => _saveField(email: v.trim()),
      );

  Future<void> _editPhone(String current) => _editTextDialog(
        title: 'Phone',
        hint: '+91 98765 43210',
        initial: current,
        keyboard: TextInputType.phone,
        onSave: (v) => _saveField(phone: v.trim()),
      );

  Future<void> _editBirthday(String current) async {
    DateTime? picked;
    final initial = DateTime.tryParse(current) ??
        DateTime(DateTime.now().year - 18);
    picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(DateTime(1900))
          ? DateTime(2000)
          : initial,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      helpText: 'Your birthday · only you can see this',
    );
    if (picked != null) {
      _saveField(
          birthday: '${picked.year.toString().padLeft(4, '0')}-'
              '${picked.month.toString().padLeft(2, '0')}-'
              '${picked.day.toString().padLeft(2, '0')}');
      if (mounted) snackbar(context, 'Saved');
    }
  }

  Future<void> _editTextDialog({
    required String title,
    required String hint,
    required String initial,
    required TextInputType keyboard,
    required ValueChanged<String> onSave,
  }) async {
    final ctl = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit $title'),
        content: TextField(
          controller: ctl,
          keyboardType: keyboard,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save',
                  style: TextStyle(
                      color: RzColors.accent,
                      fontWeight: FontWeight.w800))),
        ],
      ),
    );
    if (ok == true) {
      onSave(ctl.text);
      if (mounted) snackbar(context, 'Saved');
    }
  }

  void _openVerification() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const VerificationScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(usersVersionProvider); // personal-info edits refresh live
    final me = ref.watch(meProvider);
    final request = DemoData.I.verificationRequest;
    final sessions = DemoData.I.activityLog.length;

    return Scaffold(
      appBar: AppBar(title: const Text('Account management')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // Accounts
          _Group('Your accounts'),
          ...DemoData.I.users.where((u) => u.id != 'u11').take(4).map((u) {
            final active = u.id == me.id;
            return ListTile(
              onTap: () async {
                await ref.read(sessionProvider.notifier).switchAccount(u.id);
                snackbar(context, 'Switched to @${u.username}');
              },
              leading: AppAvatar(src: u.avatar, size: 44),
              title: Row(
                children: [
                  Flexible(
                    child: Text(u.username,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 14,
                            fontWeight:
                                active ? FontWeight.w800 : FontWeight.w600,
                            color: RzColors.textPrimary)),
                  ),
                  if (active) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: RzColors.accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text('ACTIVE',
                          style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: RzColors.accent,
                              letterSpacing: 0.5)),
                    ),
                  ],
                ],
              ),
              subtitle: Text(u.accountType.name),
              trailing: const Icon(Icons.swap_horiz_rounded,
                  size: 20, color: RzColors.textTertiary),
            );
          }),

          _Group('Account type'),
          ...const [
            (AccountType.personal, 'Personal', 'Share moments with friends'),
            (AccountType.creator, 'Creator', 'Insights, monetization, branded tools'),
            (AccountType.business, 'Business', 'Shop, contact buttons, ads'),
          ].map((opt) => ListTile(
                    leading: Icon(
                      opt.$1 == AccountType.creator
                          ? Icons.workspace_premium_rounded
                          : opt.$1 == AccountType.business
                              ? Icons.storefront_outlined
                              : Icons.person_outline_rounded,
                      color: me.accountType == opt.$1
                          ? RzColors.accent
                          : RzColors.textSecondary,
                    ),
                    title: Text(opt.$2),
                    subtitle: Text(opt.$3),
                    trailing: me.accountType == opt.$1
                        ? const Icon(Icons.check_circle_rounded,
                            color: RzColors.accent, size: 21)
                        : null,
                    onTap: () async {
                      await ref
                          .read(sessionProvider.notifier)
                          .setAccountType(opt.$1);
                      snackbar(context, 'Switched to ${opt.$2} account');
                    },
                  )),

          _Group('Personal information'),
          ListTile(
            leading: const Icon(Icons.mail_outline_rounded, size: 22),
            title: const Text('Email'),
            subtitle: Text(me.email.isNotEmpty
                ? me.email
                : 'Not set — tap to add one'),
            onTap: () => _editEmail(me.email),
          ),
          ListTile(
            leading: const Icon(Icons.phone_outlined, size: 22),
            title: const Text('Phone'),
            subtitle: Text(me.phone.isNotEmpty
                ? me.phone
                : 'Not set — tap to add one'),
            onTap: () => _editPhone(me.phone),
          ),
          ListTile(
            leading: const Icon(Icons.cake_outlined, size: 22),
            title: const Text('Birthday'),
            subtitle: Text(me.birthday.isNotEmpty
                ? '${me.birthday} · Only you can see this'
                : 'Not set — only you can see this'),
            onTap: () => _editBirthday(me.birthday),
          ),

          _Group('Verification'),
          ListTile(
            leading: Icon(Icons.verified_outlined,
                size: 22,
                color: me.verified ? RzColors.accent : RzColors.textPrimary),
            title: const Text('Request verification'),
            subtitle: Text(
              me.verified
                  ? 'Your account is verified ✅'
                  : request == null
                      ? 'Get the blue badge for Creator / Business / Public figure'
                      : 'Status: ${request['status']} — submitted '
                          '${_fmtDate('${request['submittedAt'] ?? ''}')}',
            ),
            trailing: request != null && !me.verified
                ? _StatusChip(label: '${request['status']}')
                : const Icon(Icons.chevron_right_rounded,
                    size: 21, color: RzColors.textTertiary),
            onTap: _openVerification,
          ),

          _Group('Family & supervision'),
          ListTile(
            leading: const Icon(Icons.family_restroom_rounded, size: 22),
            title: const Text('Supervision / parental controls'),
            subtitle: const Text('Manage a teen\u2019s experience'),
            onTap: () => snackbar(context, 'Supervision tools opened'),
          ),
          ListTile(
            leading: const Icon(Icons.timelapse_rounded, size: 22),
            title: const Text('Your activity & screen time'),
            subtitle: Text(
                'Daily limit: ${_dailyLimit >= 60 ? '${_dailyLimit ~/ 60}h${_dailyLimit % 60 == 0 ? '' : ' ${_dailyLimit % 60}m'}' : '${_dailyLimit}m'}'
                ' · $sessions actions logged'),
            onTap: () => context.push('/settings/wellness'),
          ),
        ],
      ),
    );
  }

  static String _fmtDate(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return 'recently';
    return '${d.day}/${d.month}/${d.year}';
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  const _StatusChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: RzColors.brandAmber.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(label,
          style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: RzColors.brandAmber)),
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
