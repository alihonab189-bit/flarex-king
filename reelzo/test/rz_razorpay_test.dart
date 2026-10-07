import 'package:flutter_test/flutter_test.dart';
import 'package:reelzo/core/utils/rz_razorpay.dart';

/// v4.6.5 — Razorpay gateway validation + honest-result semantics.
/// Pure logic only: no platform channels are touched here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RzRazorpay key validation', () {
    test('accepts live and test key ids', () {
      expect(RzRazorpay.isValidKeyId('rzp_live_AbCdEf123456'), isTrue);
      expect(RzRazorpay.isValidKeyId('rzp_test_AbCdEf123456'), isTrue);
      expect(RzRazorpay.isValidKeyId(' rzp_test_X1 '), isTrue);
    });

    test('refuses junk, upi handles and empty strings', () {
      expect(RzRazorpay.isValidKeyId(''), isFalse);
      expect(RzRazorpay.isValidKeyId('flarexking@okhdfcbank'), isFalse);
      expect(RzRazorpay.isValidKeyId('rzp_live'), isFalse);
      expect(RzRazorpay.isValidKeyId('AAAA_live_123'), isFalse);
      expect(RzRazorpay.isValidKeyId('rzp_testt_123'), isFalse);
    });
  });

  group('RzRazorpayResult honesty labels', () {
    test('sigLabel maps the tri-state honestly', () {
      const verified = RzRazorpayResult(
          success: true, sig: RzRazorpaySig.verified, paymentId: 'pay_1');
      const client = RzRazorpayResult(
          success: true, sig: RzRazorpaySig.unverified, paymentId: 'pay_2');
      const mismatch = RzRazorpayResult(
          success: true, sig: RzRazorpaySig.mismatch, paymentId: 'pay_3');

      expect(verified.sigLabel, 'verified');
      expect(client.sigLabel, 'client_confirmed');
      expect(mismatch.sigLabel, 'signature_mismatch');
    });

    test('failure results carry no payment proof', () {
      const cancelled = RzRazorpayResult(
          success: false, userCancelled: true, failureReason: 'cancelled');
      expect(cancelled.success, isFalse);
      expect(cancelled.paymentId, '');
      expect(cancelled.sigLabel, 'client_confirmed'); // label only, unused
    });
  });
}
