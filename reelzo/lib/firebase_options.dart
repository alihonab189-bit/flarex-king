/// Reelzo/FLAREX KING Firebase configuration — backend-less build.
///
/// ── HOW TO CONNECT YOUR OWN BACKEND (future) ─────────────────────────────
/// 1. Add firebase_core back to pubspec.yaml and restore this file from
///    `flarex_source_code.zip` history (or run `flutterfire configure`).
/// 2. Provide keys via --dart-define: RZ_API_KEY, RZ_APP_ID, RZ_SENDER_ID,
///    RZ_PROJECT_ID, RZ_STORAGE_BUCKET, RZ_AUTH_DOMAIN.
/// 3. FirebaseService auto-detects valid keys and switches out of Demo Mode.
///
/// This build ships WITHOUT the Firebase Android SDKs so the whole app runs
/// on the real, persisted device-local data layer (RzStore) — every feature
/// works offline with zero configuration.
class DefaultFirebaseOptions {
  static const _apiKey = String.fromEnvironment(
    'RZ_API_KEY',
    defaultValue: '',
  );

  /// Always null in this build → FirebaseService stays in Demo Mode.
  static Object? get platformOptions =>
      _apiKey.isEmpty ? null : null;
}
