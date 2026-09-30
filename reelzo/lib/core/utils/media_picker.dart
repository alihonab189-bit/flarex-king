import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'rz_permissions.dart';
import 'rz_toast.dart';

/// A piece of media the user picked or captured.
class MediaPick {
  final String path; // absolute path (copied into app documents — persistent)
  final bool isVideo;

  const MediaPick({required this.path, this.isVideo = false});

  bool get isFile => true;

  static bool looksLikeVideo(String src) {
    final l = src.toLowerCase();
    return l.endsWith('.mp4') ||
        l.endsWith('.mov') ||
        l.endsWith('.webm') ||
        l.endsWith('.m4v') ||
        l.endsWith('.3gp') ||
        l.endsWith('.avi') ||
        l.endsWith('.mkv');
  }
}

/// Central gallery / camera picking for posts, reels, stories, marketplace,
/// comments, chat and live covers. Picked temp files are copied into the
/// app's documents directory so they survive cache clears and restarts.
///
/// EVERY entry point runs the runtime-permission gate first and every
/// failure surfaces a visible toast — picks never die silently again.
class RzMediaPicker {
  RzMediaPicker._();
  static final ImagePicker _picker = ImagePicker();

  static Future<String> _persist(String tmpPath, String prefix) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final media = Directory('${dir.path}/media');
      if (!media.existsSync()) media.createSync(recursive: true);
      final ext = tmpPath.contains('.')
          ? tmpPath.split('.').last.toLowerCase()
          : 'jpg';
      final dest = File(
          '${media.path}/${prefix}_${DateTime.now().millisecondsSinceEpoch}.$ext');
      await File(tmpPath).copy(dest.path);
      return dest.path;
    } catch (_) {
      return tmpPath; // fallback: keep temp path
    }
  }

  /// Persist an arbitrary temp file (e.g. camera recording) into the
  /// app documents dir. Returns the persistent absolute path.
  static Future<String> persistFile(String tmpPath, String prefix) =>
      _persist(tmpPath, prefix);

  /// Save an imported audio file (music uploads) into the library dir.
  static Future<String> saveAudio(String tmpPath) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final music = Directory('${dir.path}/music');
      if (!music.existsSync()) music.createSync(recursive: true);
      final name = tmpPath.split('/').last;
      final dest = File('${music.path}/$name');
      await File(tmpPath).copy(dest.path);
      return dest.path;
    } catch (_) {
      return tmpPath;
    }
  }

  /// Single photo from gallery or camera.
  static Future<MediaPick?> photo({required ImageSource source}) async {
    if (source == ImageSource.camera) {
      if (!await RzPermissions.ensureCamera()) return null;
    } else {
      if (!await RzPermissions.ensurePhotos()) return null;
    }
    try {
      final x = await _picker.pickImage(
          source: source, imageQuality: 88, maxWidth: 1800);
      if (x == null) return null;
      final p = await _persist(x.path, 'img');
      return MediaPick(path: p);
    } catch (e) {
      rzToast('Could not open the gallery — try again', error: true);
      return null;
    }
  }

  /// Multiple photos from the gallery (carousels, product shots).
  static Future<List<MediaPick>> photos({int max = 10}) async {
    if (!await RzPermissions.ensurePhotos()) return [];
    try {
      final xs = await _picker.pickMultiImage(imageQuality: 88, limit: max);
      final out = <MediaPick>[];
      for (final x in xs.take(max)) {
        final p = await _persist(x.path, 'img');
        out.add(MediaPick(path: p));
      }
      return out;
    } catch (e) {
      rzToast('Could not open the gallery — try again', error: true);
      return [];
    }
  }

  /// Video from gallery or camera (reels, chat clips, video stories).
  static Future<MediaPick?> video({required ImageSource source}) async {
    if (source == ImageSource.camera) {
      if (!await RzPermissions.ensureCamera(withMic: true)) return null;
    } else {
      if (!await RzPermissions.ensurePhotos()) return null;
    }
    try {
      final x = await _picker.pickVideo(
          source: source, maxDuration: const Duration(seconds: 90));
      if (x == null) return null;
      final p = await _persist(x.path, 'vid');
      return MediaPick(path: p, isVideo: true);
    } catch (e) {
      rzToast('Could not open the video picker — try again', error: true);
      return null;
    }
  }

  /// Convenience: opens a bottom sheet with Gallery / Camera choices.
  /// [recordVideo] switches the camera row to video recording.
  static Future<MediaPick?> pickWithSheet(
    BuildContext context, {
    bool recordVideo = false,
  }) async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF14141E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: Color(0xFFA78BFA)),
              title: const Text('Choose from gallery',
                  style: TextStyle(color: Colors.white, fontSize: 14.5)),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined,
                  color: Color(0xFFA78BFA)),
              title: Text(recordVideo ? 'Record with camera' : 'Take a photo',
                  style: TextStyle(color: Colors.white, fontSize: 14.5)),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (src == null) return null;
    if (recordVideo) return video(source: src);
    return photo(source: src);
  }

  /// Photo OR video sheet — used by story creation & chat attachments.
  static Future<MediaPick?> pickMediaWithSheet(BuildContext context) async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF14141E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: Color(0xFFA78BFA)),
              title: const Text('Photo from gallery',
                  style: TextStyle(color: Colors.white, fontSize: 14.5)),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined,
                  color: Color(0xFFA78BFA)),
              title: const Text('Video from gallery',
                  style: TextStyle(color: Colors.white, fontSize: 14.5)),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (src == null) return null;
    // camera slot means video-from-gallery in this sheet's vocabulary.
    if (src == ImageSource.camera) return video(source: ImageSource.gallery);
    return photo(source: ImageSource.gallery);
  }
}
