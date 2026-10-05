import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/media_picker.dart';

import '../models/reel_model.dart';
import 'auth_providers.dart';

/// Reels vertical feed.
final reelsProvider =
    NotifierProvider<ReelsNotifier, List<Reel>>(ReelsNotifier.new);

class ReelsNotifier extends Notifier<List<Reel>> {
  @override
  List<Reel> build() {
    // v4.4.0: reactive to mesh deliveries (was build-once, 60s stale).
    ref.watch(usersVersionProvider);
    return ref.read(contentRepoProvider).reelsFeed();
  }

  void refresh() => state = ref.read(contentRepoProvider).reelsFeed();

  void toggleLike(String id) {
    final updated = ref.read(contentRepoProvider).toggleReelLike(id);
    // Replace the reel object in-place — keeps order, updates the UI.
    state = [for (final r in state) if (r.id == id) updated else r];
  }

  void toggleSave(String id) {
    final updated = ref.read(contentRepoProvider).toggleReelSave(id);
    state = [for (final r in state) if (r.id == id) updated else r];
  }

  /// A reel actually played — bump its real view count.
  void watch(String id) {
    ref.read(contentRepoProvider).watchReel(id);
    state = [
      for (final r in state)
        if (r.id == id) ref.read(contentRepoProvider).reelById(id) ?? r else r
    ];
  }

  void addReel(Reel r) => state = [r, ...state];
}

/// Music picked on the camera screen — flows into the reel editor.
final cameraMusicProvider = StateProvider<String?>((ref) => null);

/// Draft media (captured video / gallery pick) handed to the reel editor.
final reelDraftProvider = StateProvider<MediaPick?>((ref) => null);

/// Post being remixed (set from post options / reel options) — the editor
/// credits the original author in the caption on publish.
final remixOfProvider = StateProvider<String?>((ref) => null);

/// Live camera controller shared between Go-live setup and the live room.
final liveCameraProvider = StateProvider<CameraController?>((ref) => null);

final userReelsProvider =
    Provider.family<List<Reel>, String>((ref, userId) {
  ref.watch(reelsProvider); // reactive
  return ref.read(contentRepoProvider).reelsByUser(userId);
});

/// Global mute for reel audio (survives navigation).
final reelMutedProvider = StateProvider<bool>((ref) => false);

/// Currently playing reel index (pause offscreen players).
final activeReelIndexProvider = StateProvider<int>((ref) => 0);
