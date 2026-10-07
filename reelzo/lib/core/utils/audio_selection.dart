import 'dart:convert';
import 'dart:io';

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

/// v4.7.0 — resolve an audio ref to something that can REALLY play here:
///  • 'asset:…'      → returned as-is (bundled, always available)
///  • 'vault://…'    → hot-cache assembly; when chunks are still missing the
///                     mesh is asked for them and we WAIT (poll) briefly —
///                     the old code failed instantly with "file not found"
///                     even though the chunks were seconds away.
///  • device path    → returned when the file exists, null otherwise
/// Returns null only when the track is genuinely unavailable — callers
/// show their honest fallback (clip audio takes over, never silence).
Future<String?> resolveAudioToDevicePath(
  String path, {
  Duration wait = const Duration(seconds: 8),
}) async {
  if (path.startsWith('asset:')) return path;
  if (path.startsWith('vault://')) {
    final id = path.substring(8);
    var local = RzChunkVault.I.peekPathSync(id);
    if (local != null) return local;
    // Ask the mesh for the missing chunks, then poll the hot cache.
    final man = RzNodeDbMediaHook.manifest(id);
    if (man != null) {
      RzMeshMediaHook.requestChunks(man);
      final deadline = DateTime.now().add(wait);
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        local = RzChunkVault.I.peekPathSync(id);
        if (local != null) return local;
      }
    }
    return null;
  }
  final f = File(path);
  return f.existsSync() ? path : null;
}

/// Indirection hooks so this UI-layer helper can talk to the mesh/DB
/// without importing the full service graph here (wired once at boot).
class RzMeshMediaHook {
  static void Function(Map manifest)? requestChunksImpl;
  static void requestChunks(Map manifest) => requestChunksImpl?.call(manifest);
}

class RzNodeDbMediaHook {
  static Map? Function(String manifestId)? manifestImpl;
  static Map? manifest(String manifestId) => manifestImpl?.call(manifestId);
}
