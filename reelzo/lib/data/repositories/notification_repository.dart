import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../models/app_notification.dart';
import '../../models/story_model.dart';
import '../demo/demo_data.dart';
import '../services/rz_paths.dart';
import '../services/rz_node_db.dart';
import '../services/rz_sync.dart';
import '../services/rz_status.dart';
import 'auth_repository.dart' show AppLatency;
import 'content_repository.dart' show SocialRepository;
import '../../providers/settings_providers.dart';
import '../../widgets/rz_media.dart' show RzMediaImage;

/// Fire-and-forget cloud write.
void _cloudN(Future<void> f) {
  f.catchError((_) {});
}

/// Notifications repository.
class NotificationRepository {
  NotificationRepository(this._ref);
  final Ref _ref;

  bool get _demo => true;

  List<RzNotification> all() {
    if (!_demo) return [];
    final list = [...DemoData.I.notifications];
    list.sort((a, b) => a.minutesAgo.compareTo(b.minutesAgo));
    return list;
  }

  int unreadCount() => _demo
      ? DemoData.I.notifications.where((n) => !n.read).length
      : 0;

  void markAllRead() {
    if (!_demo) return;
    for (final n in DemoData.I.notifications) {
      if (!n.read && RzSync.I.attached) {
        _cloudN(RzNodeDB.I.put(
            '${RzDbPaths.nNotifications}/${DemoData.I.currentUserId}/${n.id}/read',
            true));
      }
    }
    DemoData.I.notifications = DemoData.I.notifications
        .map((n) => n.copyWith(read: true))
        .toList();
  }

  void markRead(String id) {
    if (!_demo) return;
    final i = DemoData.I.notifications.indexWhere((n) => n.id == id);
    if (i >= 0) {
      DemoData.I.notifications[i] =
          DemoData.I.notifications[i].copyWith(read: true);
      if (RzSync.I.attached) {
        _cloudN(RzNodeDB.I
            .put('${RzDbPaths.nNotifications}/${DemoData.I.currentUserId}/$id/read', true));
      }
    }
  }

  /// Swipe-to-delete — removes the row for real (locally AND on the cloud).
  void delete(String id) {
    if (!_demo) return;
    DemoData.I.notifications.removeWhere((n) => n.id == id);
    if (RzSync.I.attached) {
      _cloudN(RzNodeDB.I
          .remove('${RzDbPaths.nNotifications}/${DemoData.I.currentUserId}/$id'));
    }
  }

  /// Push a notification row for a real on-device event.
  void push({
    required NotificationType type,
    required String actorId,
    String? targetId,
    String? targetPreview,
    String? text,
  }) {
    final n = RzNotification(
      id: 'n_${const Uuid().v4().substring(0, 8)}',
      type: type,
      actorId: actorId,
      targetId: targetId,
      targetPreview: targetPreview,
      text: text,
      minutesAgo: 0,
    );
    DemoData.I.notifications.insert(0, n);
    // v4.4.0 FIX: locally generated notifications (schedulers, reminders,
    // invites) now persist like mesh-delivered ones — they used to vanish
    // if the RzStore snapshot missed the in-memory list.
    if (RzSync.I.attached) {
      _cloudN(RzNodeDB.I.put(
          '${RzDbPaths.nNotifications}/${DemoData.I.currentUserId}/${n.id}',
          {
            'type': type.name,
            'from': actorId,
            'fromName': '',
            'targetId': targetId,
            'preview': targetPreview,
            'text': text,
            'ts': DateTime.now().millisecondsSinceEpoch,
            'read': false,
          }));
    }
  }

  /// Follow-request accept — adds the REAL follower edge + marks handled.
  void acceptFollowRequest(String notificationId) {
    if (!_demo) return;
    final i = DemoData.I.notifications
        .indexWhere((x) => x.id == notificationId);
    if (i < 0) return;
    SocialRepository(_ref).acceptFollowRequest(
        DemoData.I.notifications[i].actorId);
    markRead(notificationId);
  }

  /// Follow-request decline — removes the request itself + marks handled.
  void declineFollowRequest(String notificationId) {
    if (!_demo) return;
    final i = DemoData.I.notifications
        .indexWhere((x) => x.id == notificationId);
    if (i >= 0) {
      SocialRepository(_ref).declineFollowRequest(
          DemoData.I.notifications[i].actorId);
    }
    markRead(notificationId);
  }

  // FCM wiring for production mode:
  // Future<void> registerToken(String fcmToken) async {
  //   await FirebaseFirestore.instance
  //       .collection('users').doc(DemoData.I.currentUserId)
  //       .update({'fcmTokens': FieldValue.arrayUnion([fcmToken])});
  // }
}

/// Stories repository — create, view, archive, highlights, REAL stickers.
class StoriesRepository {
  StoriesRepository(this._ref);
  final Ref _ref;

  bool get _demo => true;

  static const _expireMinutes = 24 * 60; // 24h

  /// 24h expiry pass — auto-archives stories past their window. Called by
  /// every read so the tray/viewer/profile always tell the truth.
  void _expireOld() {
    for (var i = 0; i < DemoData.I.stories.length; i++) {
      final g = DemoData.I.stories[i];
      final changed = g.items
          .map((s) =>
              !s.archived && s.minutesAgo >= _expireMinutes
                  ? s.copyWith(archived: true)
                  : s)
          .toList();
      final didChange = changed.any((s) => s.archived);
      if (didChange) DemoData.I.stories[i] = g.copyWith(items: changed);
    }
  }

  List<StoryGroup> tray() {
    if (!_demo) return [];
    _expireOld();
    final me = DemoData.I.currentUserId;
    final social = SocialRepository(_ref);
    final blocked = _ref.read(blockedUsersProvider);
    final mutedStories = _ref.read(mutedStoryUsersProvider);
    final groups = DemoData.I.stories
        .where((s) =>
            s.userId != me &&
            !blocked.contains(s.userId) &&
            !mutedStories.contains(s.userId))
        // Private accounts' stories only for their followers.
        .where((s) => social.canView(s.userId))
        // Close-friends-only stories only for close friends (or the owner).
        .where((s) =>
            !s.closeFriendsOnly ||
            s.userId == me ||
            DemoData.I.userById(s.userId).isCloseFriend)
        .map((g) => g.copyWith(
            items: g.items.where((s) => !s.archived).toList()))
        .where((g) => g.items.isNotEmpty)
        .toList();
    groups.sort((a, b) {
      if (a.hasUnseen != b.hasUnseen) return a.hasUnseen ? -1 : 1;
      return 0;
    });
    return groups;
  }

  StoryGroup? groupOf(String userId) {
    if (!_demo) return null;
    _expireOld();
    for (final g in DemoData.I.stories) {
      if (g.userId == userId) {
        final live = g.copyWith(
            items: g.items.where((s) => !s.archived).toList());
        return live.items.isEmpty ? null : live;
      }
    }
    return null;
  }

  List<Highlight> highlightsOf(String userId) => _demo
      ? DemoData.I.highlights.where((h) => h.userId == userId).toList()
      : [];

  void markSeen(String userId, String storyItemId) {
    if (!_demo) return;
    final i = DemoData.I.stories.indexWhere((g) => g.userId == userId);
    if (i < 0) return;
    final me = DemoData.I.currentUserId;
    final g = DemoData.I.stories[i];
    DemoData.I.stories[i] = g.copyWith(
      items: g.items.map((s) {
        if (s.id != storyItemId) return s;
        if (s.seen) return s; // count each view once
        return s.copyWith(
          seen: true,
          views: s.views + 1,
          viewers:
              s.viewers.contains(me) ? s.viewers : [...s.viewers, me],
        );
      }).toList(),
      allSeen: g.items.every((s) => s.id == storyItemId || s.seen),
    );
    // REAL seen receipt — the owner sees their view count grow live.
    if (RzSync.I.attached && userId != me) {
      _cloudN(RzSync.I.pushStorySeen(userId, storyItemId));
    }
  }

  Future<StoryItem> addStory(StoryItem item, {bool closeFriendsOnly = false}) async {
    final me = DemoData.I.currentUserId;
    final idx = DemoData.I.stories.indexWhere((g) => g.userId == me);
    if (idx >= 0) {
      final g = DemoData.I.stories[idx];
      DemoData.I.stories[idx] = g.copyWith(
        items: [item, ...g.items],
        closeFriendsOnly: closeFriendsOnly,
      );
    } else {
      DemoData.I.stories.insert(
          0,
          StoryGroup(
              userId: me,
              items: [item],
              closeFriendsOnly: closeFriendsOnly));
    }
    // REAL story → the whole network sees it for 24h. The media is
    // vault-published FIRST (durable vault:// ref — temp picker paths die
    // across restarts) and the local story is upgraded in place, so the
    // story the user just shared is still visible after 100 restarts.
    if (RzSync.I.attached) {
      _cloudN(() async {
        String? media = item.media;
        if (media != null &&
            media.startsWith('/') &&
            !media.startsWith('vault://')) {
          final isVideo = item.type == StoryType.video ||
              RzMediaImage.isVideo(media);
          final ref = isVideo
              ? await RzSync.I.uploadVideoFile(media)
              : await RzSync.I.uploadImageFile(media);
          if (ref != null && ref.isNotEmpty) {
            media = ref;
            _upgradeLocalStoryMedia(me, item.id, ref);
          }
        }
        // v4.4.0 FIX: story music used to broadcast a device-local file
        // path — on every other device the audio silently failed. The
        // track now goes through the 3GB vault like every other medium.
        String? audio = item.audioPath;
        if (audio != null &&
            audio.startsWith('/') &&
            !audio.startsWith('vault://')) {
          final ref = await RzSync.I.uploadImageFile(audio,
              mime: 'audio/mp4');
          if (ref != null && ref.isNotEmpty) {
            audio = ref;
            _upgradeLocalStoryAudio(me, item.id, ref);
          }
        }
        await RzSync.I.pushStory(
          ownerId: me,
          storyId: item.id,
          item: item.copyWith(audioPath: audio),
          media: media,
          closeFriendsOnly: closeFriendsOnly,
        );
      }());
    }
    return item;
  }

  /// Swap a story's local media path for its durable vault:// ref.
  void _upgradeLocalStoryMedia(
      String ownerId, String storyItemId, String ref) {
    for (var i = 0; i < DemoData.I.stories.length; i++) {
      final g = DemoData.I.stories[i];
      if (g.userId != ownerId) continue;
      for (var k = 0; k < g.items.length; k++) {
        if (g.items[k].id == storyItemId) {
          DemoData.I.stories[i] = g.copyWith(
            items: [...g.items]..[k] = g.items[k].copyWith(media: ref),
          );
          return;
        }
      }
    }
  }

  /// v4.4.0: swap a story's local AUDIO path for its durable vault:// ref
  /// (story music failed on every other device before this).
  void _upgradeLocalStoryAudio(
      String ownerId, String storyItemId, String ref) {
    for (var i = 0; i < DemoData.I.stories.length; i++) {
      final g = DemoData.I.stories[i];
      if (g.userId != ownerId) continue;
      for (var k = 0; k < g.items.length; k++) {
        if (g.items[k].id == storyItemId) {
          DemoData.I.stories[i] = g.copyWith(
            items:
                [...g.items]..[k] = g.items[k].copyWith(audioPath: ref),
          );
          return;
        }
      }
    }
  }

  /// Toggle the whole story group between everyone / close friends.
  void setGroupCloseFriends(String userId, bool value) {
    final i = DemoData.I.stories.indexWhere((g) => g.userId == userId);
    if (i >= 0) {
      DemoData.I.stories[i] =
          DemoData.I.stories[i].copyWith(closeFriendsOnly: value);
      // v4.4.0: the privacy flag now updates on the network too —
      // re-push every story of this group with the fresh audience.
      if (RzSync.I.attached) {
        for (final it in DemoData.I.stories[i].items) {
          _cloudN(RzSync.I.pushStory(
            ownerId: userId,
            storyId: it.id,
            item: it,
            media: it.media,
            closeFriendsOnly: value,
          ));
        }
      }
    }
  }

  StoryItem createTextStory(String text, ColorToken color) => StoryItem(
        id: 'st_${const Uuid().v4().substring(0, 8)}',
        type: StoryType.text,
        text: text,
        color: color,
        minutesAgo: 0,
      );

  StoryItem createPhotoStory(String media, {String? music}) => StoryItem(
        id: 'st_${const Uuid().v4().substring(0, 8)}',
        type: StoryType.photo,
        media: media,
        music: music,
        minutesAgo: 0,
      );

  /// REAL poll vote — mutates the sticker's votes map and persists.
  void votePoll(String storyItemId, int stickerIndex, String option) {
    if (!_demo) return;
    for (var i = 0; i < DemoData.I.stories.length; i++) {
      final g = DemoData.I.stories[i];
      for (var k = 0; k < g.items.length; k++) {
        final s = g.items[k];
        if (s.id != storyItemId) continue;
        final stickers = [...s.stickers];
        if (stickerIndex < 0 || stickerIndex >= stickers.length) return;
        final st = stickers[stickerIndex];
        final votes = Map<String, int>.from(st.votes);
        votes[option] = (votes[option] ?? 0) + 1;
        stickers[stickerIndex] = StorySticker(
          type: st.type,
          question: st.question,
          options: st.options,
          votes: votes,
          sliderValue: st.sliderValue,
          emoji: st.emoji,
          countdownEnds: st.countdownEnds,
          link: st.link,
          location: st.location,
          mention: st.mention,
        );
        DemoData.I.stories[i] =
            g.copyWith(items: [...g.items]..[k] = s.copyWith(stickers: stickers));
        return;
      }
    }
  }

  /// REAL highlight creation from the user's current live stories.
  bool createHighlight(String title) {
    if (!_demo) return false;
    final me = DemoData.I.currentUserId;
    final g = groupOf(me);
    if (g == null || g.items.isEmpty) return false;
    DemoData.I.highlights.add(Highlight(
      id: 'hl_${const Uuid().v4().substring(0, 8)}',
      userId: me,
      title: title,
      cover: g.items.first.media ?? 'assets/demo/posts/post_07.png',
      itemIds: g.items.map((s) => s.id).toList(),
    ));
    return true;
  }

  /// Story items included in a highlight (resolved live).
  List<StoryItem> highlightItems(Highlight h) {
    final found = <StoryItem>[];
    for (final g in DemoData.I.stories) {
      if (g.userId != h.userId) continue;
      for (final s in g.items) {
        if (h.itemIds.contains(s.id)) found.add(s);
      }
    }
    return found;
  }

  void deleteStory(String storyItemId) {
    if (!_demo) return;
    for (var i = 0; i < DemoData.I.stories.length; i++) {
      final g = DemoData.I.stories[i];
      if (g.items.any((s) => s.id == storyItemId)) {
        DemoData.I.stories[i] = g.copyWith(
            items: g.items.where((s) => s.id != storyItemId).toList());
        break;
      }
    }
    if (RzSync.I.attached) {
      // v4.3.0 — peers learn about the deletion too (obj-del broadcast
      // through the mesh, plus the real local removal now that the DB
      // delete path actually deletes).
      _cloudN(RzSync.I.deleteStoryRemote(
          DemoData.I.currentUserId, storyItemId));
    }
  }

  /// Archive a story — hides it from the tray/viewer, keeps it in Archive.
  void archiveStory(String storyItemId) {
    if (!_demo) return;
    for (var i = 0; i < DemoData.I.stories.length; i++) {
      final g = DemoData.I.stories[i];
      if (g.items.any((s) => s.id == storyItemId)) {
        DemoData.I.stories[i] = g.copyWith(
          items: g.items
              .map((s) => s.id == storyItemId ? s.copyWith(archived: true) : s)
              .toList(),
        );
        break;
      }
    }
  }

  /// My archived story items (flattened, newest first).
  List<StoryItem> archivedStoryItems() {
    if (!_demo) return [];
    final me = DemoData.I.currentUserId;
    final items = <StoryItem>[];
    for (final g in DemoData.I.stories) {
      if (g.userId == me) {
        items.addAll(g.items.where((s) => s.archived));
      }
    }
    return items;
  }
}
