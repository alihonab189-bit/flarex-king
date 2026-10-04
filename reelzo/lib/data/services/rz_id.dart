import 'dart:math';

/// FLAREX NET — the 17-digit node address.
///
/// Every FLAREX user is minted a unique 17-digit address at signup. It is
/// the user's permanent identity across the mesh (like an IP, but human-
/// owned and offline-stable): chats, follows, posts and call signalling all
/// route to this number. The number encodes a time component (so two
/// offline devices rarely collide) plus a random tail, and is checked
/// against the local vault + every peer the device has ever gossiped with.
class RzId {
  RzId._();

  static final Random _rng = Random.secure();

  /// Mint a fresh 17-digit address. First digit is 1–9 so the address never
  /// loses a leading zero, digits 2–7 carry a compact time bucket, the rest
  /// are cryptographically random.
  static String mint() {
    final minutes = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    // 6 digits of base-36-ish entropy from time (always digits here).
    final tb = (minutes % 1000000).toString().padLeft(6, '0');
    final tail = List.generate(10, (_) => _rng.nextInt(10)).join();
    final head = 1 + _rng.nextInt(9); // 1..9
    return '$head$tb$tail';
  }

  static bool valid(String? s) =>
      s != null && s.length == 17 && RegExp(r'^\d{17}$').hasMatch(s);

  /// Pretty grouping for the UI: 4-4-4-4-1.
  static String pretty(String id) {
    if (!valid(id)) return id;
    return '${id.substring(0, 4)} ${id.substring(4, 8)} '
        '${id.substring(8, 12)} ${id.substring(12, 16)} ${id.substring(16)}';
  }
}
