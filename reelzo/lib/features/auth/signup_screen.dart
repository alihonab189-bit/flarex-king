import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/rz_avatar_setup.dart';
import '../../data/services/rz_id.dart';
import '../../data/services/rz_vault.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import '../../widgets/gradient_button.dart';
import '../settings/terms_screen.dart';
import 'splash_screen.dart';

/// Signup — name, username, email/password + PROFILE PICTURE setup
/// (defect #14: the photo is chosen right here on the auth flow).
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _referral = TextEditingController();
  File? _avatar; // picked on this screen, applied after the account exists
  bool _busy = false;
  bool _agree = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _referral.dispose();
    super.dispose();
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _username.text.trim().length >= 3 &&
      _email.text.contains('@') &&
      _password.text.length >= 6;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).signup(
            name: _name.text.trim(),
            username: _username.text.trim().toLowerCase(),
            email: _email.text.trim(),
            password: _password.text,
            referralCode: _referral.text.trim().isEmpty
                ? null
                : _referral.text.trim(),
          );
      // signup() throws on invalid/taken usernames — AsyncValue.guard
      // routes that into the session state, so read it back and surface
      // the readable message in _error instead of navigating.
      final st = ref.read(sessionProvider);
      if (st.hasError) {
        setState(() =>
            _error = '${st.error}'.replaceFirst('Exception: ', ''));
        return;
      }
      if (mounted) {
        // FLAREX NET: reveal the permanent 16-digit address + the one-time
        // recovery code BEFORE entering the app. Written down once = safe.
        final nodeId = RzVault.I.nodeId ?? '';
        final code = RzVault.lastRecoveryCode ?? '';
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF14121F),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20)),
            title: const Text('Your FLAREX address is live 🛰️',
                style: TextStyle(
                    color: RzColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w900)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                    'This 16-digit address is your permanent identity on FLAREX NET — peers reach you by it, fully offline.',
                    style: TextStyle(
                        color: RzColors.textSecondary, fontSize: 12.5)),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1D1A2B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: RzColors.accent.withValues(alpha: 0.35)),
                  ),
                  child: Text(RzId.pretty(nodeId),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: RzColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2)),
                ),
                const SizedBox(height: 14),
                const Text(
                    'RECOVERY CODE — shown only once. Save it to reset your password offline:',
                    style: TextStyle(
                        color: RzColors.textSecondary, fontSize: 11.5)),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2B1A1A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: RzColors.danger.withValues(alpha: 0.4)),
                  ),
                  child: GestureDetector(
                    onTap: () =>
                        Clipboard.setData(ClipboardData(text: code)),
                    child: Text(code.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: RzColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5)),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: '$nodeId\n$code'));
                },
                child: const Text('Copy both',
                    style: TextStyle(color: RzColors.accent)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: RzColors.accent),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('I saved it',
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
      }
      if (mounted) {
        // Defect #14: the photo picked on THIS screen becomes the account's
        // first avatar — vault upload + user node + profile push.
        if (_avatar != null) {
          await RzAvatarSetup.applyToCurrentUser(_avatar!);
          if (mounted) ref.read(usersVersionProvider.notifier).state++;
        }
      }
      if (mounted) {
        context.go('/home');
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Welcome to FLAREX KING! ✨ Set up your profile next')));
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const RzLogo(size: 56),
                  const SizedBox(height: 18),
                  const Text(
                    'Create your account',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                        color: RzColors.textPrimary,
                        letterSpacing: -0.9),
                  ),
                  const SizedBox(height: 20),
                  // PROFILE PICTURE — picked right here on the signup flow.
                  Center(
                    child: GestureDetector(
                      onTap: _busy
                          ? null
                          : () async {
                              final f = await RzAvatarSetup.pick(context);
                              if (f != null) setState(() => _avatar = f);
                            },
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          AppAvatar(
                              src: _avatar?.path ?? '', size: 84),
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(
                                color: RzColors.accent,
                                shape: BoxShape.circle),
                            child: const Icon(Icons.add_a_photo_outlined,
                                size: 16, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Center(
                    child: Text('Add profile photo (optional)',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 11.5,
                            color: RzColors.textSecondary)),
                  ),
                  const SizedBox(height: 20),
                  AppTextField(
                    controller: _name,
                    hint: 'Full name',
                    prefix: Icons.person_outline_rounded,
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _username,
                    hint: 'Username (unique)',
                    prefix: Icons.alternate_email_rounded,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _email,
                    hint: 'Email',
                    prefix: Icons.mail_outline_rounded,
                    keyboard: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _password,
                    hint: 'Password (min 6 chars)',
                    prefix: Icons.lock_outline_rounded,
                    obscure: true,
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _referral,
                    hint: 'Referral code (optional) — friend\'s FLAREX Number',
                    prefix: Icons.card_giftcard_rounded,
                    keyboard: TextInputType.number,
                  ),
                  const SizedBox(height: 14),
                  GestureDetector(
                    // The REAL reader — same document as Settings → Terms.
                    onTap: () => openTermsReader(context),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          value: _agree,
                          onChanged: (v) => setState(() => _agree = v ?? false),
                        ),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: 'I agree to the ',
                              style: const TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 12,
                                  color: RzColors.textSecondary),
                              children: const [
                                TextSpan(
                                    text: 'Terms of Service',
                                    style: TextStyle(
                                        color: RzColors.accent,
                                        fontWeight: FontWeight.w700)),
                                TextSpan(text: ' and '),
                                TextSpan(
                                    text: 'Privacy Policy',
                                    style: TextStyle(
                                        color: RzColors.accent,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(_error!,
                          style: const TextStyle(
                              color: RzColors.danger, fontSize: 12.5)),
                    ),
                  const SizedBox(height: 16),
                  GradientButton(
                    label: 'Create account',
                    loading: _busy,
                    onPressed: _valid && _agree ? _submit : null,
                  ),
                  const SizedBox(height: 22),
                  GestureDetector(
                    onTap: () => context.go('/login'),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      children: const [
                        Text('Already have an account? ',
                            style: TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 13,
                                color: RzColors.textSecondary)),
                        Text('Log in',
                            style: TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: RzColors.accent)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
