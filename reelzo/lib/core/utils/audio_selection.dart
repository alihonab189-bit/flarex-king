import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';

import '../../data/services/rz_chunk_vault.dart';

/// A music/sound selection that carries the REAL audio file path when one
/// exists (user uploads or bundled FLAREX KING tracks). Demo tracks ship with
/// REAL bundled audio — every sound in the picker actually plays.
///
/// Encoded as a short JSON string so it can travel through go_router
/// `pop<T>(String)` results and StateProviders unchanged.
class PickedAudio {
  final String title; // display name (may include the 🎵 prefix)
  final String? path; // absolute file path OR 'asset:<bundle path>'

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

/// Source factory for EVERY attached-track player in the app.
/// - 'asset:<path>' → bundled audio shipped inside the APK (FLAREX KING tracks)
/// - 'vault://…'   → reassembles the chunk manifest from the 3GB vault
/// - anything else  → a real file on disk (user uploads, recordings)
Source rzAudioSource(String path) {
  if (path.startsWith('asset:')) {
    return AssetSource(path.substring(6)); // audioplayers expects no 'assets/' prefix
  }
  if (path.startsWith('vault://')) {
    // FLAREX NET: resolve the manifest synchronously from the hot cache —
    // chunks are local for anything this device authored or already pulled.
    final p = RzChunkVault.I.peekPathSync(path.substring(8));
    return DeviceFileSource(p ?? path);
  }
  return DeviceFileSource(path);
}
