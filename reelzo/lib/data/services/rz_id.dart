import 'dart:math';

/// FLAREX NET — the 16-digit node address.
///
/// Every FLAREX user is minted a unique 16-digit address at signup. It is
/// the user's permanent identity across the mesh (like a phone number, but
/// offline-stable): chats, follows, posts and call signalling all route to
/// this number. The number encodes a time component (so two offline devices
/// rarely collide) plus a random tail, and is checked against the local
/// vault + every peer the device has ever gossiped with.
class RzId {
  RzId._();

  static final Random _rng = Random.secure();

  /// Mint a fresh 16-digit address. First digit is 1–9 so the address never
  /// loses a leading zero, digits 2–6 carry a compact time bucket, the rest
  /// are cryptographically random.
  static String mint() {
    final minutes = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    // 5 digits of time entropy (always digits here).
    final tb = (minutes % 100000).toString().padLeft(5, '0');
    final tail = List.generate(10, (_) => _rng.nextInt(10)).join();
    final head = 1 + _rng.nextInt(9); // 1..9
    return '$head$tb$tail'; // 1 + 5 + 10 = 16 digits
  }

  /// Valid addresses: 16 digits (current) or 17 digits (v4.0.x accounts —
  /// their identity is permanent and keeps working).
  static bool valid(String? s) =>
      s != null &&
      ((s.length == 16 || s.length == 17) && RegExp(r'^\d{16,17}$').hasMatch(s));

  /// Pretty grouping: 4-4-4-4 (+1 trailing digit for legacy 17-digit ids).
  static String pretty(String id) {
    if (!valid(id)) return id;
    final g = [
      id.substring(0, 4),
      id.substring(4, 8),
      id.substring(8, 12),
      id.substring(12, 16),
      if (id.length == 17) id.substring(16),
    ];
    return g.join(' ');
  }
}
