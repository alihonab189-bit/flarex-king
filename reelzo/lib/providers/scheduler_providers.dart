import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo/demo_data.dart';
import '../data/demo/demo_social.dart';
import '../models/app_notification.dart';
import '../models/post_model.dart';
import '../models/story_model.dart';
import 'auth_providers.dart';
import 'feed_providers.dart';
import 'reels_providers.dart';
import 'stories_providers.dart';

/// REAL scheduled posts — persisted under 'rz_schedule_v1' (JSON list of
/// ScheduledPost). The notifier owns the whole publish pipeline:
///
///  • publishDue()  → promotes every 'scheduled' item whose publishAtMs has
///    passed and ACTUALLY publishes it through the same repositories the
///    composers use (createReel / createPost / addStory), then pushes a real
///    in-app notification ("Your scheduled <kind> is live ⏰✨").
///  • publishNow()  → same pipeline, triggered by the user.
///  • cancel()      → removes the row.
///  • add()         → used by the scheduling sheet (and future composers).
///
/// Auto-publish runs while FLAREX KING is open: the Scheduled screen calls
/// publishDue() on open + every 30s while alive, and the provider runs one
/// deferred check when it is first built (mirrors the coins/pauseFeeds
/// lazy-restore pattern — main.dart stays untouched).
final schedulerProvider =
    NotifierProvider<SchedulerNotifier, List<ScheduledPost>>(
        SchedulerNotifier.new);

class SchedulerNotifier extends Notifier<List<ScheduledPost>> {
  static const _key = 'rz_schedule_v1';

  @override
  List<ScheduledPost> build() {
    // Async restore + a catch-up publishDue() once prefs arrive (state is
    // never mutated inside build itself). The Scheduled screen additionally
    // checks on open + every 30s while alive.
    _restoreThenCatchUp();
    return _seedState();
  }

  // ── Persistence ───────────────────────────────────────────────────────

  List<ScheduledPost> _seedState() {
    // First install: the bundled demo schedule rows (publishAtMs == 0 →
    // legacy display seeds; they are never auto-published).
    return [...DemoSocial.scheduled];
  }

  Future<void> _restoreThenCatchUp() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw != null) {
        final j = jsonDecode(raw) as List<dynamic>;
        state = [
          for (final e in j)
            ScheduledPost.fromJson(e as Map<String, dynamic>)
        ];
      } else {
        // Persist the seeds so the first user action has a durable base.
        await _save();
      }
    } catch (_) {
      return; // persistence unavailable — in-memory schedule still works
    }
    publishDue(); // catch up on anything due while the app was closed
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          _key, jsonEncode(state.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  // ── Public API ────────────────────────────────────────────────────────

  /// Schedule a new item (from the scheduling sheet or a future composer).
  void add(ScheduledPost post) {
    state = [post, ...state];
    _save();
  }

  /// Remove a scheduled row. Returns true when something was cancelled.
  bool cancel(String id) {
    final exists = state.any((p) => p.id == id);
    if (!exists) return false;
    state = state.where((p) => p.id != id).toList();
    _save();
    return true;
  }

  /// Publish immediately regardless of publishAtMs. Returns true when an
  /// item with status 'scheduled' was found + published.
  bool publishNow(String id) {
    final i = state.indexWhere(
        (p) => p.id == id && p.status == 'scheduled');
    if (i < 0) return false;
    final p = state[i];
    _publishContent(p);
    state = [...state]..[i] = p.copyWith(status: 'published');
    _save();
    return true;
  }

  /// Auto-publish pass — promotes every item with status 'scheduled' and a
  /// real publishAtMs (0 = legacy seed, never auto-published) that is due.
  /// Returns how many items went live.
  int publishDue() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final dueIds = <String>{
      for (final p in state)
        if (p.status == 'scheduled' &&
            p.publishAtMs > 0 &&
            p.publishAtMs <= now)
          p.id
    };
    if (dueIds.isEmpty) return 0;
    for (final p in state.where((p) => dueIds.contains(p.id)).toList()) {
      _publishContent(p);
    }
    state = [
      for (final p in state)
        dueIds.contains(p.id) ? p.copyWith(status: 'published') : p
    ];
    _save();
    return dueIds.length;
  }

  // ── The REAL publish pipeline (same paths as the composers) ──────────

  void _publishContent(ScheduledPost p) {
    final caption = p.caption.trim();
    final hashtags = RegExp(r'#\w+')
        .allMatches(caption)
        .map((m) => m.group(0)!.substring(1))
        .toList();
    final isVideo = _isVideo(p.image);
    switch (p.kind.toLowerCase()) {
      case 'reel':
        // Same path as 'Draft published 🎬' on the Scheduled screen.
        final reel = ref.read(contentRepoProvider).createReel(
              caption: caption.isEmpty ? '✨ New reel' : caption,
              cover: p.image.isNotEmpty
                  ? p.image
                  : 'assets/demo/reels/reel_01.png',
              videoUrl: isVideo ? p.image : null,
              location: '',
              hashtags: hashtags,
            );
        ref.read(reelsProvider.notifier).refresh();
        ref.read(reelsProvider.notifier).addReel(reel);
        ref.read(activeReelIndexProvider.notifier).state = 0;
        _notify('reel', p);
        DemoData.I.logActivity('Published scheduled reel', caption);
      case 'story':
        final item = StoryItem(
          id: 'st_${DateTime.now().millisecondsSinceEpoch}',
          type: isVideo ? StoryType.video : StoryType.photo,
          media: p.image,
          text: caption.isEmpty ? null : caption,
          minutesAgo: 0,
        );
        // Same path as 'Story posted — disappears in 24h ✨'.
        ref
            .read(storiesRepoProvider)
            .addStory(item)
            .then((_) => ref.read(storyTrayProvider.notifier).refresh());
        _notify('story', p);
        DemoData.I.logActivity('Published scheduled story', caption);
      default: // 'post'
        // Same path as 'Posted to your profile 🎉' in the create sheet.
        final post = ref.read(contentRepoProvider).createPost(
              caption: caption.isEmpty ? '✨ New on FLAREX KING' : caption,
              media: [
                MediaItem(
                  type: isVideo ? 'video' : 'image',
                  src: p.image,
                  aspect: isVideo ? 0.5625 : 1.0,
                ),
              ],
              hashtags: hashtags,
            );
        ref.read(feedProvider.notifier).addPost(post);
        _notify('post', p);
        DemoData.I.logActivity('Published scheduled post', caption);
    }
  }

  /// REAL in-app notification for the publish (same push used by go-live).
  /// No targetId — the tray row taps through to the profile, which is the
  /// safe landing for freshly published own content.
  void _notify(String kind, ScheduledPost p) {
    ref.read(notifRepoProvider).push(
          type: NotificationType.tag,
          actorId: DemoData.I.currentUserId,
          text: 'Your scheduled $kind is live ⏰✨',
          // Previews are rendered with Image.asset — file-picked media would
          // break, so only bundled assets get a thumbnail.
          targetPreview:
              p.image.startsWith('assets/') ? p.image : null,
        );
    ref.read(notificationsProvider.notifier).syncFromRepo();
  }

  static bool _isVideo(String src) {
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
