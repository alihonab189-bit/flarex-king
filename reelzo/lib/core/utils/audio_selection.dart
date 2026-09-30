import 'dart:convert';

/// A music/sound selection that carries the REAL audio file path when one
/// exists (user uploads). Demo tracks have no file — path is null.
///
/// Encoded as a short JSON string so it can travel through go_router
/// `pop<T>(String)` results and StateProviders unchanged.
class PickedAudio {
  final String title; // display name (may include the 🎵 prefix)
  final String? path; // absolute file path of the REAL audio, or null

  const PickedAudio({required this.title, this.path});

  String encode() => jsonEncode({'t': title, 'p': path});

  /// Accepts the new JSON format OR a legacy plain title (older flows).
  static PickedAudio decode(String raw) {
    try {
      if (raw.startsWith('{')) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        return PickedAudio(title: (j['t'] as String?) ?? '', path: j['p'] as String?);
      }
    } catch (_) {}
    return PickedAudio(title: raw);
  }

  bool get hasFile => path != null && path!.isNotEmpty;
}
