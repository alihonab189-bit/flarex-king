import 'package:flutter_test/flutter_test.dart';
import 'package:reelzo/data/services/rz_id.dart';
import 'package:reelzo/data/services/rz_referral.dart';

/// v4.7.2 — the REFERRAL honesty contract (Jio-style growth, no server).
///
/// A claim pays +1GB ONLY when: it is addressed to me, from a different
/// real FLAREX Number, fresh (7-day TTL), chain-hash-verified, not already
/// paid, and under the 20-join cap. The hash is the same canonical
/// SHA-256 primitive every FLAREX Direct envelope uses — so a tampered or
/// replayed claim can never pay.
void main() {
  test('claim hash is deterministic and 32 hex chars', () {
    final h1 = RzReferral.claimHash(to: '1234567812345678', from: '9876543298765432', ts: 1700000000000);
    final h2 = RzReferral.claimHash(to: '1234567812345678', from: '9876543298765432', ts: 1700000000000);
    expect(h1, h2);
    expect(h1.length, 32);
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(h1), isTrue);
  });

  test('any field change flips the hash (tamper-evidence)', () {
    final base = RzReferral.claimHash(to: '1234567812345678', from: '9876543298765432', ts: 1700000000000);
    final otherTo = RzReferral.claimHash(to: '1234567812345679', from: '9876543298765432', ts: 1700000000000);
    final otherFrom = RzReferral.claimHash(to: '1234567812345678', from: '9876543298765433', ts: 1700000000000);
    final otherTs = RzReferral.claimHash(to: '1234567812345678', from: '9876543298765432', ts: 1700000000001);
    expect(base, isNot(otherTo));
    expect(base, isNot(otherFrom));
    expect(base, isNot(otherTs));
  });

  test('bonus is exactly +1GB and the cap is an honest 20', () {
    expect(RzReferral.bonusBytes, 1 * 1024 * 1024 * 1024);
    expect(RzReferral.capPerInviter, 20);
  });

  test('claim namespace is the wire path the mesh dispatches on', () {
    expect(RzReferral.claimsRoot, 'referralClaims/');
    expect(
        RzReferral.claimsRoot + RzReferral.claimHash(
            to: '1234567812345678', from: '9876543298765432', ts: 1),
        startsWith('referralClaims/'));
  });

  test('RzId.valid gates codes — only 16/17-digit numbers may claim', () {
    expect(RzId.valid('1234567812345678'), isTrue);
    expect(RzId.valid('12345678123456789'), isTrue); // legacy 17-digit
    expect(RzId.valid('abcdefgh2345678'), isFalse);
    expect(RzId.valid('1234'), isFalse);
    expect(RzId.valid(''), isFalse);
    expect(RzId.valid(null), isFalse);
  });

  test('processClaim refuses everything when signed out (no crash, no pay)',
      () async {
    // No vault identity in the test env → myCode is empty → every path
    // must return 0 granted bytes without throwing.
    final granted = await RzReferral.I.processClaim(
        'referralClaims/${RzReferral.claimHash(to: '1234567812345678', from: '9876543298765432', ts: 1700000000000)}',
        {'to': '1234567812345678', 'from': '9876543298765432', 'ts': 1700000000000});
    expect(granted, 0);
  });
}
