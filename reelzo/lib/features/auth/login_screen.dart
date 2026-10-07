import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/rz_avatar_setup.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/services/rz_vault.dart';
import '../../providers/auth_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/gradient_button.dart';
import 'splash_screen.dart';
import '../../core/router/app_router.dart';

/// Login — Email/Password, Phone/OTP, Google & Apple OAuth.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  bool _usePhone = false;
  bool _otpSent = false;
  bool _busy = false;
  String? _error;
  String? _expectedOtp; // the generated verification code

  // v4.7.1 ALADA ALADA PROFILE — profiles already authenticated on this
  // device. One tap prefills the email (the password is STILL required —
  // the chip is a shortcut, never a bypass).
  List<({String uid, String email, int ts})> _saved = [];

  // ── FLAREX DIRECT AGREEMENT ─────────────────────────────────────────
  // FLAREX KING reserves 3GB of device storage for its media vault. Every
  // user ticks this agreement once at login — it is PERMANENT (persisted
  // on this device, no way to switch it off, no passwords involved).
  static const _directKey = 'rz_flarex_direct_v1';
  bool _direct = false;
  bool _directLocked = false; // already agreed on this device before

  @override
  void initState() {
    super.initState();
    _loadDirect();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    try {
      final s = await RzVault.I.savedAccounts();
      if (mounted) setState(() => _saved = s);
    } catch (_) {}
  }

  Future<void> _loadDirect() async {
    final p = await SharedPreferences.getInstance();
    final agreed = p.getBool(_directKey) ?? false;
    if (!mounted) return;
    setState(() {
      _directLocked = agreed;
      _direct = agreed; // once agreed, it can never be unticked
    });
  }

  Future<void> _agreeDirect(bool v) async {
    if (_directLocked && !v) return; // permanent agreement
    setState(() => _direct = v);
    if (v) {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_directKey, true);
      _directLocked = true;
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_direct) {
      setState(() =>
          _error = 'Agree to FLAREX Direct to continue');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final notifier = ref.read(sessionProvider.notifier);
    try {
      // v4.4.0: the PHONE tab is removed — it generated a fake "SMS" and
      // then loginWithPhone threw anyway (never completable, pure theatre).
      // Only the email/username path remains (username resolves for real).
      {
        if (_email.text.trim().isEmpty || _password.text.isEmpty) {
          throw 'Fill in email and password';
        }
        // v4.4.0 REAL two-factor: when enabled in Settings → Security,
        // sign-in requires the recovery code (possession factor, shown
        // once at signup). The old toggle promised a challenge that
        // never appeared.
        if (ref.read(settingsProvider).twoFactor) {
          final code = await _askTwofaCode();
          if (code == null) {
            setState(() => _busy = false);
            return; // user cancelled
          }
          await RzVault.I.verifyTwoFactor(_email.text.trim(), code);
        }
        await notifier.loginWithEmail(_email.text.trim(), _password.text);
      }
      // loginWithEmail throws on a wrong password — AsyncValue.guard
      // stores that in the session state, so read it back and show the
      // message instead of silently navigating with no user.
      final st = ref.read(sessionProvider);
      if (st.hasError) {
        setState(() =>
            _error = '${st.error}'.replaceFirst('Exception: ', ''));
        return;
      }
      if (st.value == null) {
        setState(() => _error = 'Could not sign in — try again');
        return;
      }
      if (mounted) {
        // Defect #14: profile picture setup ON the login flow — a first-
        // time account (no photo yet) gets a skippable setup sheet here.
        await RzAvatarSetup.promptIfMissing(context);
      }
      if (mounted) context.go('/home');
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// v4.4.0 — recovery-code challenge for 2FA-protected accounts.
  Future<String?> _askTwofaCode() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1D1A2E),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Two-factor check',
            style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'Two-factor is ON for this account. Enter your recovery '
                'code (shown once when you created the account).',
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Recovery code',
                hintStyle: TextStyle(color: Colors.white38),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dctx, ctrl.text.trim()),
              child: const Text('Verify',
                  style: TextStyle(fontWeight: FontWeight.w800))),
        ],
      ),
    );
  }

  Future<void> _oauth(OAuthProvider p) async {
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).loginWithOAuth(p);
      if (mounted) context.go('/home');
    } catch (e) {
      // v4.4.0 FIX: OAuth buttons used to throw an UNHANDLED exception
      // and silently do nothing — the honest 'coming next update' message
      // is surfaced instead.
      if (mounted) {
        setState(() =>
            _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// FLAREX NET offline password reset — email + recovery code + new
  /// password, verified against the device vault. No email, no internet.
  Future<void> _openRecoveryReset(BuildContext context) async {
    final emailCtrl = TextEditingController(text: _email.text.trim());
    final codeCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14121F),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset with recovery code',
            style: TextStyle(
                color: RzColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w900)),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                  'FLAREX NET has no servers — your vault resets locally using the recovery code shown at signup.',
                  style: TextStyle(
                      color: RzColors.textSecondary, fontSize: 12)),
              const SizedBox(height: 14),
              TextFormField(
                controller: emailCtrl,
                style: const TextStyle(color: RzColors.textPrimary),
                decoration: const InputDecoration(
                    labelText: 'Email',
                    labelStyle: TextStyle(color: RzColors.textTertiary)),
                validator: (v) =>
                    (v ?? '').contains('@') ? null : 'Enter your email',
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: codeCtrl,
                style: const TextStyle(color: RzColors.textPrimary),
                decoration: const InputDecoration(
                    labelText: 'Recovery code',
                    labelStyle: TextStyle(color: RzColors.textTertiary)),
                validator: (v) =>
                    (v ?? '').trim().length >= 8 ? null : '20-character code',
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: passCtrl,
                obscureText: true,
                style: const TextStyle(color: RzColors.textPrimary),
                decoration: const InputDecoration(
                    labelText: 'New password (min 6)',
                    labelStyle: TextStyle(color: RzColors.textTertiary)),
                validator: (v) =>
                    (v ?? '').length >= 6 ? null : 'At least 6 characters',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel',
                  style: TextStyle(color: RzColors.textTertiary))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: RzColors.accent),
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Reset',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await RzVault.I.resetWithRecoveryCode(
          emailCtrl.text, codeCtrl.text, passCtrl.text);
      if (mounted) {
        snackbar(context, 'Password reset — log in with your new password ✅');
      }
    } on RzAuthException catch (e) {
      if (mounted) snackbar(context, e.message, error: true);
    } catch (e) {
      if (mounted) {
        snackbar(context, '$e'.replaceFirst('Exception: ', ''), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const RzLogo(size: 64),
                  const SizedBox(height: 20),
                  ShaderMask(
                    shaderCallback: (b) =>
                        RzColors.brandTriGradient.createShader(b),
                    child: const Text(
                      'Welcome back',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -1),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Log in to FLAREX KING to keep the vibes flowing',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 13.5,
                        color: RzColors.textSecondary),
                  ),
                  const SizedBox(height: 28),

                  // Method toggle
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: RzColors.surface,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Row(
                      children: [
                        // v4.4.0: single honest method — Phone/OTP was a
                        // dead-end theatre (a fake SMS dialog followed by a
                        // guaranteed error). Username login works for real.
                        _MethodPill(
                          label: 'Email / Username',
                          icon: Icons.alternate_email_rounded,
                          active: true,
                          onTap: () {},
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // v4.7.1 — saved profiles on this device: one tap fills
                  // the email, the password still protects the account.
                  if (_saved.isNotEmpty) ...[
                    SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _saved.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (ctx, i) {
                          final acc = _saved[i];
                          return ActionChip(
                            backgroundColor: RzColors.surface,
                            side: BorderSide(
                                color: RzColors.accent.withValues(alpha: 0.35)),
                            avatar: CircleAvatar(
                              radius: 11,
                              backgroundColor:
                                  RzColors.accent.withValues(alpha: 0.16),
                              child: Text(
                                  acc.email.isEmpty
                                      ? '?'
                                      : acc.email[0].toUpperCase(),
                                  style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: RzColors.accent)),
                            ),
                            label: Text(acc.email.split('@').first,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: RzColors.textPrimary)),
                            onPressed: _busy
                                ? null
                                : () => setState(() {
                                      _email.text = acc.email;
                                      _error = null;
                                    }),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  ...[
                    AppTextField(
                      controller: _email,
                      hint: 'Email or username',
                      prefix: Icons.alternate_email_rounded,
                      keyboard: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: _password,
                      hint: 'Password',
                      prefix: Icons.lock_outline_rounded,
                      obscure: true,
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _busy
                            ? null
                            : () => _openRecoveryReset(context),
                        child: const Text('Forgot password?',
                            style: TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 12.5,
                                color: RzColors.accent)),
                      ),
                    ),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 6),
                    Text(_error!,
                        style: const TextStyle(
                            color: RzColors.danger, fontSize: 12.5)),
                  ],
                  const SizedBox(height: 14),

                  // ── FLAREX DIRECT AGREEMENT (permanent, no passwords) ──
                  GestureDetector(
                    onTap: () => _agreeDirect(!_direct),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _direct
                            ? RzColors.success.withValues(alpha: 0.08)
                            : RzColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: _direct
                                ? RzColors.success.withValues(alpha: 0.45)
                                : RzColors.stroke),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            _direct
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 20,
                            color: _direct
                                ? RzColors.success
                                : RzColors.textTertiary,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'FLAREX Direct — I agree that FLAREX KING '
                              'reserves 3GB of my device storage for its '
                              'secure media vault. This agreement is '
                              'permanent and cannot be turned off.',
                              style: TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  color: RzColors.textSecondary,
                                  fontSize: 11.5,
                                  height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  GradientButton(
                    label: _usePhone && !_otpSent ? 'Send OTP' : 'Log in',
                    loading: _busy,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 22),

                  Row(children: [
                    const Expanded(child: Divider(color: RzColors.stroke)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Text('or continue with',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 11.5,
                              color: RzColors.textTertiary)),
                    ),
                    const Expanded(child: Divider(color: RzColors.stroke)),
                  ]),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _OAuthButton(
                          label: 'Google',
                          icon: Icons.g_mobiledata_rounded,
                          iconColor: const Color(0xFF60A5FA),
                          onTap: () => _oauth(OAuthProvider.google),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _OAuthButton(
                          label: 'Apple',
                          icon: Icons.apple_rounded,
                          iconColor: Colors.white,
                          onTap: () => _oauth(OAuthProvider.apple),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 30),
                  GestureDetector(
                    onTap: () => context.go('/signup'),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      children: const [
                        Text("Don't have an account? ",
                            style: TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 13,
                                color: RzColors.textSecondary)),
                        Text('Sign up',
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

class _MethodPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _MethodPill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: RzTheme.fast,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: active ? RzColors.brandGradient : null,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 17,
                  color: active ? Colors.white : RzColors.textSecondary),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : RzColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _OAuthButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _OAuthButton({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: RzColors.stroke),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: iconColor),
            const SizedBox(width: 8),
            Text(label,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: RzColors.textPrimary)),
          ],
        ),
      ),
    );
  }
}
