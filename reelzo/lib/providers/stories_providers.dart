import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo/demo_data.dart';
import '../models/story_model.dart';
import 'auth_providers.dart';

/// Story tray (excludes my own group — rendered separately in UI).
final storyTrayProvider =
    NotifierProvider<StoryTrayNotifier, List<StoryGroup>>(StoryTrayNotifier.new);

class StoryTrayNotifier extends Notifier<List<StoryGroup>> {
  @override
  List<StoryGroup> build() {
    // v4.4.0: reactive to mesh deliveries (was build-once, 60s stale).
    ref.watch(usersVersionProvider);
    return ref.read(storiesRepoProvider).tray();
  }

  void refresh() => state = ref.read(storiesRepoProvider).tray();

  void markSeen(String userId, String itemId) {
    ref.read(storiesRepoProvider).markSeen(userId, itemId);
    state = [
      for (final g in state)
        if (g.userId == userId)
          g.copyWith(
            items: [
              for (final s in g.items)
                if (s.id == itemId) s.copyWith(seen: true) else s
            ],
          )
        else
          g
    ];
  }
}

/// My own story group (may not exist).
final myStoryProvider = Provider<StoryGroup?>((ref) {
  ref.watch(storyTrayProvider);
  return ref.read(storiesRepoProvider).groupOf(DemoData.I.currentUserId);
});

/// Highlights of a user.
final highlightsProvider = Provider.family<List<Highlight>, String>(
    (ref, userId) => ref.read(storiesRepoProvider).highlightsOf(userId));

/// Poll / quiz / slider votes cast in-session (storyItemId+stickerIndex → choice).
final storyVotesProvider =
    StateProvider<Map<String, String>>((ref) => {});
