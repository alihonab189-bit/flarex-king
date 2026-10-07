import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../../data/services/rz_node_db.dart';

/// ── RAZORPAY GATEWAY (v4.6.5) ─────────────────────────────────────────
/// The real Razorpay Standard Checkout, in-app: cards, UPI, wallets,
/// netbanking — everything the user already trusts, without leaving
/// FLAREX KING. No Firebase, no backend of ours: the owner's Razorpay
/// KEY ID drives the checkout, so money lands in the OWNER's Razorpay
/// account (their dashboard reconciles every payment).
///
/// Honesty model (mirrors RzUpi — nothing is credited without proof):
///   • EVENT_PAYMENT_SUCCESS fires only after Razorpay's servers confirm
///     the payment — far stronger proof than a "I've paid" self-confirm.
///   • signature verification: when the owner also stores their KEY
///     SECRET, the `order_id|payment_id` HMAC-SHA256 signature is
///     verified locally (crypto package). Verified → receipt says so.
///   • signature present but MISMATCH → the result is refused: caller
///     credits NOTHING and the receipt records 'signature_mismatch'.
///   • no signature (checkout without a pre-created order) → still
///     credited on the SDK success callback, but the receipt honestly
///     records 'client_confirmed'.
///   • cancel / error / external-wallet handoff / timeout → success=false,
///     nothing credited, no receipt (nothing happened).
///
/// Config lives in the node DB (Owner Setup sheet, About → version ×5):
///   payments/razorpayKeyId    rzp_live_… / rzp_test_…
///   payments/razorpaySecret   optional, for signature verification
/// The secret never leaves the owner's device — FLAREX KING has no
/// servers to leak it to.
enum RzRazorpaySig { verified, unverified, mismatch }

class RzRazorpayResult {
  final bool success;
  final String paymentId;
  final String orderId;
  final RzRazorpaySig sig;
  final bool userCancelled;
  final String? failureReason;

  const RzRazorpayResult({
    required this.success,
    this.paymentId = '',
    this.orderId = '',
    this.sig = RzRazorpaySig.unverified,
    this.userCancelled = false,
    this.failureReason,
  });

  /// Honest ledger label for the receipt.
  String get sigLabel {
    switch (sig) {
      case RzRazorpaySig.verified:
        return 'verified';
      case RzRazorpaySig.unverified:
        return 'client_confirmed';
      case RzRazorpaySig.mismatch:
        return 'signature_mismatch';
    }
  }
}

class RzRazorpayException implements Exception {
  final String message;
  RzRazorpayException(this.message);
  @override
  String toString() => message;
}

class RzRazorpay {
  RzRazorpay._();

  static const _keyIdKey = 'payments/razorpayKeyId';
  static const _secretKey = 'payments/razorpaySecret';
  static const merchantName = 'FLAREX KING';

  static bool _inFlight = false;

  /// The owner-configured Razorpay Key ID. '' when unconfigured.
  static Future<String> keyId() async {
    try {
      final v = await RzNodeDB.I.get(_keyIdKey);
      if (v is String) return v.trim();
    } catch (_) {}
    return '';
  }

  /// The owner-configured Razorpay Key SECRET ('' when absent — signature
  /// verification then degrades honestly to 'client_confirmed').
  static Future<String> secret() async {
    try {
      final v = await RzNodeDB.I.get(_secretKey);
      if (v is String) return v.trim();
    } catch (_) {}
    return '';
  }

  /// Razorpay live/test keys both look like `rzp_live_…` / `rzp_test_…`.
  static bool isValidKeyId(String raw) {
    final k = raw.trim();
    return k.startsWith('rzp_live_') || k.startsWith('rzp_test_');
  }

  /// Owner setup — persist gateway keys (validated). The secret is
  /// optional; pass it to enable real HMAC signature verification.
  /// Throws [RzRazorpayException] on a malformed Key ID.
  static Future<void> setKeys({required String keyId, String secret = ''}) async {
    final k = keyId.trim();
    final s = secret.trim();
    if (!isValidKeyId(k)) {
      throw RzRazorpayException(
          'Enter a valid Razorpay Key ID — it starts with rzp_live_ or rzp_test_');
    }
    await RzNodeDB.I.put(_keyIdKey, k);
    if (s.isEmpty) {
      await RzNodeDB.I.remove(_secretKey);
    } else {
      await RzNodeDB.I.put(_secretKey, s);
    }
  }

  /// Owner setup — remove the gateway; top-ups fall back to UPI intent.
  static Future<void> clearKeys() async {
    await RzNodeDB.I.remove(_keyIdKey);
    await RzNodeDB.I.remove(_secretKey);
  }

  /// Opens the REAL Razorpay Standard Checkout for [amountInRupees].
  /// Resolves with a [RzRazorpayResult]; the CALLER decides what to credit
  /// (and MUST refuse a [RzRazorpaySig.mismatch] result).
  static Future<RzRazorpayResult> pay({
    required int amountInRupees,
    required String note,
  }) async {
    if (_inFlight) {
      return const RzRazorpayResult(
          success: false, failureReason: 'A payment is already in progress');
    }
    final key = await keyId();
    if (!isValidKeyId(key)) {
      return const RzRazorpayResult(
          success: false,
          failureReason: 'Razorpay gateway is not configured yet');
    }
    _inFlight = true;
    final rz = Razorpay();
    final done = Completer<RzRazorpayResult>();

    Future<void> onSuccess(dynamic raw) async {
      if (done.isCompleted) return;
      final r = raw as PaymentSuccessResponse;
      done.complete(await _confirm(r));
    }

    void onError(dynamic raw) {
      if (done.isCompleted) return;
      final r = raw as PaymentFailureResponse;
      final msg = r.message is Map
          ? ((r.message as Map)['description']?.toString() ?? 'Payment failed')
          : (r.message?.toString() ?? 'Payment failed');
      done.complete(RzRazorpayResult(
          success: false, failureReason: msg, userCancelled: r.code == 2));
    }

    void onWallet(dynamic raw) {
      // External wallet selected (e.g. an intent wallet): the checkout is
      // handing off. The FINAL verdict still arrives via success/error —
      // we deliberately credit nothing here.
    }

    rz.on(Razorpay.EVENT_PAYMENT_SUCCESS, onSuccess);
    rz.on(Razorpay.EVENT_PAYMENT_ERROR, onError);
    rz.on(Razorpay.EVENT_EXTERNAL_WALLET, onWallet);

    final options = {
      'key': key,
      'amount': amountInRupees * 100, // paise — Razorpay speaks paise
      'currency': 'INR',
      'name': merchantName,
      'description': note,
      'theme': {'color': '#A78BFA'},
      'notes': {'product': 'flarex_storage_topup'},
    };
    try {
      rz.open(options);
    } catch (_) {
      _inFlight = false;
      rz.clear();
      return const RzRazorpayResult(
          success: false, failureReason: 'Checkout could not start');
    }
    try {
      return await done.future.timeout(
        const Duration(minutes: 15),
        onTimeout: () => const RzRazorpayResult(
            success: false,
            failureReason: 'Payment window expired — if money left your '
                'account it will show on the Razorpay receipt'),
      );
    } finally {
      _inFlight = false;
      rz.clear();
    }
  }

  /// SDK success → local HMAC verification when the owner stored a secret.
  /// A signature that FAILS verification flips the result to a refuse-
  /// credit signal (sig = mismatch) — tamper-evident by design.
  static Future<RzRazorpayResult> _confirm(PaymentSuccessResponse r) async {
    final pid = r.paymentId ?? '';
    final oid = r.orderId ?? '';
    final signature = r.signature ?? '';
    var state = RzRazorpaySig.unverified;
    final sec = await secret();
    if (sec.isNotEmpty && signature.isNotEmpty && oid.isNotEmpty) {
      final expected = Hmac(sha256, utf8.encode(sec))
          .convert(utf8.encode('$oid|$pid'))
          .toString();
      state = expected == signature.toLowerCase()
          ? RzRazorpaySig.verified
          : RzRazorpaySig.mismatch;
    }
    return RzRazorpayResult(
      success: true,
      paymentId: pid,
      orderId: oid,
      sig: state,
    );
  }
}
