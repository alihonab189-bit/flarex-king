import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

import 'rz_toast.dart';

/// Runtime permission gates. Android declares CAMERA / RECORD_AUDIO in the
/// manifest, so the OS blocks those hardware APIs until the user grants
/// them at runtime — without these gates every camera/mic flow throws a
/// SecurityException that used to die silently. Gallery on Android 13+ uses
/// the system photo picker (no permission needed); Android ≤ 12 OEM
/// galleries need storage permission, requested with a graceful fallback.
class RzPermissions {
  RzPermissions._();

  /// Camera (+ optional mic for video). Returns true when usable.
  static Future<bool> ensureCamera({bool withMic = false}) async {
    final cam = await Permission.camera.request();
    if (cam.isGranted || cam.isLimited) {
      if (withMic) {
        final mic = await Permission.microphone.request();
        return mic.isGranted || mic.isLimited;
      }
      return true;
    }
    if (cam.isPermanentlyDenied) {
      rzToast('Camera blocked — enable it in Settings', error: true);
      openAppSettings();
    } else {
      rzToast('Camera permission is required to record', error: true);
    }
    return false;
  }

  /// Microphone — voice notes, live audio, reel recording.
  static Future<bool> ensureMicrophone() async {
    final mic = await Permission.microphone.request();
    if (mic.isGranted || mic.isLimited) return true;
    if (mic.isPermanentlyDenied) {
      rzToast('Microphone blocked — enable it in Settings', error: true);
      openAppSettings();
    } else {
      rzToast('Microphone permission is required', error: true);
    }
    return false;
  }

  /// Gallery pick gate. Returns true when it is safe to open the picker.
  /// Android 13+ system photo picker needs NO permission — when storage is
  /// permanently denied we still return true and let the picker try; a
  /// failure inside the picker toasts visibly instead of dying silently.
  static Future<bool> ensurePhotos() async {
    if (Platform.isAndroid) {
      final media = await Permission.videos.request();
      final photos = await Permission.photos.request();
      final storage = await Permission.storage.request();
      if (storage.isGranted ||
          photos.isGranted ||
          media.isGranted ||
          photos.isLimited ||
          media.isLimited) {
        return true;
      }
      // Permanently denied on Android 13+ → system picker path, allowed.
      final modern = storage.isPermanentlyDenied &&
          photos.isPermanentlyDenied &&
          media.isPermanentlyDenied;
      if (modern) return true;
      if (storage.isPermanentlyDenied || photos.isPermanentlyDenied) {
        rzToast('Photo access blocked — enable it in Settings', error: true);
        openAppSettings();
        return false;
      }
      // Denied (not permanent): one more chance for OEM ROMs.
      final again = await Permission.storage.request();
      if (again.isGranted) return true;
      rzToast('Allow photo access to pick from gallery', error: true);
      return false;
    }
    if (Platform.isIOS) {
      final p = await Permission.photos.request();
      if (p.isGranted || p.isLimited) return true;
      rzToast('Allow photo access in Settings to pick from gallery',
          error: true);
      return false;
    }
    return true;
  }
}
