import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/rz_node_db.dart';
import '../theme/app_colors.dart';
import '../theme/reelzo_theme.dart';
import 'rz_toast.dart';

class RzUpiException implements Exception {
  final String message;
  RzUpiException(this.message);
  @override
  String toString() => message;
}

/// ── REAL UPI DEEP-LINK PAYMENTS ────────────────────────────────────────
/// No payment SDK, no backend: checkout builds a standard UPI intent
/// (`upi://pay?…`) and hands it to the device, so the user pays inside the
/// REAL app they already trust — Google Pay, PhonePe, Paytm, Navi, BHIM.
/// FLAREX KING never sees or stores bank/card details; the UPI app handles
/// everything (amount, PIN, confirmation).
///
/// v4.4.0 CRITICAL FIX: the payee VPA (`pa=`) used to be set to the
/// PAYER'S OWN UPI ID — any payment would have been sent to the payer
/// themselves. Payments now go to the FLAREX KING merchant VPA
/// (RzUpi.merchantVpa). Until the owner configures a real VPA there,
/// every payment surface shows an honest "payments not configured"
/// message instead of pretending to collect money.
///
/// Flow:
///   1. pay()          → verifies the merchant VPA is configured → the
///                       device's UPI chooser opens over FLAREX KING.
///   2. User pays (or cancels) in their UPI app and comes back.
///   3. confirmPaid()  → "Paid via UPI?" sheet; on confirm the CALLER runs
///                       the real activation path (plan purchase / coin
///                       credit + receipt). Nothing is credited on cancel.
class RzUpi {
  RzUpi._();

  /// v4.4.0 — THE FLAREX KING payee. Compile-time FALLBACK; when left
  /// empty the app refuses payments honestly. v4.6.4: the owner can set
  /// the real payee at runtime (About → tap the version row ×5 → Owner
  /// Setup) — it is stored in the node DB and read on every payment.
  static const String merchantVpa = '';
  static const String merchantName = 'FLAREX KING';

  /// Node DB key for the owner-configured payee VPA.
  static const _merchantKey = 'payments/merchantVpa';

  /// The ACTIVE merchant payee: owner-configured VPA from the node DB,
  /// falling back to the compile-time [merchantVpa]. '' when unconfigured.
  static Future<String> merchantPayee() async {
    try {
      final v = await RzNodeDB.I.get(_merchantKey);
      if (v is String && _isValidVpa(v)) return v.trim();
    } catch (_) {}
    return merchantVpa;
  }

  /// Owner setup — persist the merchant payee VPA (validated). Throws
  /// [RzUpiException] when the VPA is not a valid `name@bank` handle.
  static Future<void> setMerchantPayee(String vpa) async {
    final v = vpa.trim();
    if (!_isValidVpa(v)) {
      throw RzUpiException('Enter a valid UPI ID — name@bank');
    }
    await RzNodeDB.I.put(_merchantKey, v);
  }

  /// Owner setup — remove the configured payee; payments refuse again.
  static Future<void> clearMerchantPayee() async {
    await RzNodeDB.I.remove(_merchantKey);
  }

  static const _prefsKey = 'rz_upi_v1';

  /// The payer's saved UPI ID (VPA) — '' when none is saved yet.
  static Future<String?> upiId() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getString(_prefsKey) ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Persists the payer's UPI ID (VPA) on this device only.
  static Future<void> saveUpiId(String vpa) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_prefsKey, vpa.trim());
    } catch (_) {}
  }

  /// Loose VPA check: `something@something`, no spaces (name@okhdfcbank).
  static bool _isValidVpa(String raw) {
    final v = raw.trim();
    if (v.contains(' ') || v.isEmpty) return false;
    final at = v.indexOf('@');
    return at > 0 && at < v.length - 1;
  }

  /// Fires a REAL UPI payment intent for [amountInRupees] to the
  /// FLAREX KING merchant VPA.
  ///
  /// Returns true only when the external UPI app was actually launched —
  /// the caller MUST then confirm through [confirmPaid] before crediting
  /// anything. Returns false on cancel / no UPI app / not configured.
  static Future<bool> pay({
    required double amountInRupees,
    required String note,
    required BuildContext context,
  }) async {
    // v4.4.0: refuse honestly until the merchant VPA is configured —
    // sending money anywhere else (least of all back to the payer) is
    // illegal and was never acceptable. v4.6.4: the payee is read live
    // from the owner's DB configuration.
    final payee = await merchantPayee();
    if (!_isValidVpa(payee)) {
      rzToast(
          'Payments are not configured yet — coming in a future update',
          error: true);
      return false;
    }
    // upi://pay?pa=<payee>&pn=FLAREX KING&am=99.00&cu=INR&tn=<note>
    // Uri.queryParameters URL-encodes every value (including the note).
    final uri = Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': payee,
        'pn': merchantName,
        'am': amountInRupees.toStringAsFixed(2),
        'cu': 'INR',
        'tn': note,
      },
    );
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) {
        rzToast('No UPI app found', error: true);
        return false;
      }
      // Android shows the real UPI chooser (GPay / PhonePe / Paytm / Navi).
      return true;
    } catch (_) {
      rzToast('No UPI app found', error: true);
      return false;
    }
  }

  /// "Paid via UPI?" confirmation sheet, shown after the user returns from
  /// their UPI app. Primary button "I've paid <amount> — activate" returns
  /// true; Cancel (or dismissing) returns false — callers credit nothing.
  static Future<bool> confirmPaid(
    BuildContext context, {
    required String amountLabel,
  }) async {
    final res = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(children: [
                Icon(Icons.verified_rounded, color: RzColors.success, size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Paid via UPI?',
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: RzColors.textPrimary)),
                ),
              ]),
              const SizedBox(height: 6),
              const Text(
                'Confirm in your UPI app, then activate here. If the '
                'payment did not go through, cancel and nothing is '
                'activated.',
                style: TextStyle(
                    fontSize: 11.5,
                    color: RzColors.textSecondary,
                    height: 1.5),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: RzColors.accent,
                      foregroundColor: Colors.white),
                  onPressed: () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.check_circle_rounded, size: 18),
                  label: Text("I've paid $amountLabel — activate",
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel',
                      style: TextStyle(
                          color: RzColors.textTertiary,
                          fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return res ?? false;
  }

  /// [Pay to] sheet — collects the payer's UPI ID (VPA) once, before the
  /// first real payment. Returns the VPA, or null when cancelled.
  static Future<String?> _askUpiId(BuildContext context) {
    final ctl = TextEditingController();
    var error = '';
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20,
                16 + MediaQuery.of(ctx).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.account_balance_rounded,
                      color: RzColors.accent, size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Pay to',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: RzColors.textPrimary)),
                  ),
                ]),
                const SizedBox(height: 6),
                const Text(
                  'Enter the UPI ID you want to pay from (like '
                  'yourname@okhdfcbank). It stays on this device — FLAREX KING '
                  'never sees your UPI PIN, bank or card details.',
                  style: TextStyle(
                      fontSize: 11.5,
                      color: RzColors.textSecondary,
                      height: 1.5),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctl,
                  autofocus: true,
                  autocorrect: false,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(
                      color: RzColors.textPrimary, fontSize: 15),
                  decoration: InputDecoration(
                    hintText: 'yourname@okhdfcbank',
                    errorText: error.isEmpty ? null : error,
                  ),
                  onChanged: (_) {
                    if (error.isNotEmpty) setSheet(() => error = '');
                  },
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: RzColors.accent,
                        foregroundColor: Colors.white),
                    onPressed: () {
                      final v = ctl.text.trim();
                      if (!_isValidVpa(v)) {
                        setSheet(() =>
                            error = 'Enter a valid UPI ID — name@bank');
                        return;
                      }
                      Navigator.pop(ctx, v);
                    },
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: const Text('Save & continue',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel',
                        style: TextStyle(
                            color: RzColors.textTertiary,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
