import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_notification.dart';
import '../../models/live_model.dart';
import '../../models/message_model.dart';
import '../../models/post_model.dart';
import '../../models/reel_model.dart';
import '../../models/story_model.dart';
import '../../models/user_model.dart';
import '../demo/demo_data.dart';
import '../demo/demo_social.dart' show MarketItem;

/// App-wide persistence. Serializes the whole DemoData state to
/// SharedPreferences every 6s (plus flush on app hide/pause), and
/// restores it on next launch — so nothing the user does is ever lost.
class RzStore {
  RzStore._();
  static final RzStore I = RzStore._();

  static const _key = 'rz_state_v2'; // v2 = REAL Firebase cloud cache (v1 was the legacy demo store)
  SharedPreferences? _prefs;
  Timer? _timer;
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      _prefs = null;
    }
    // Autosave loop — cheap (~30KB JSON) and guarantees durability.
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => save());
  }

  Map<String, dynamic>? read() {
    final raw = _prefs?.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> save() async {
    try {
      if (DemoData.I.users.isEmpty) return; // nothing loaded yet
      await _prefs?.setString(_key, jsonEncode(_encode()));
    } catch (_) {
      // storage full / prefs unavailable — ignore, next tick retries
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  // ── ENCODE ────────────────────────────────────────────────────────────
  Map<String, dynamic> _encode() {
    final d = DemoData.I;
    return {
      'v': 1,
      'me': d.currentUserId,
      'users': d.users.map(_user).toList(),
      'posts': d.posts.map(_post).toList(),
      'reels': d.reels.map(_reel).toList(),
      'stories': d.stories.map(_story).toList(),
      'highlights': d.highlights
          .map((h) => {
                'id': h.id,
                'userId': h.userId,
                'title': h.title,
                'cover': h.cover,
                'itemIds': h.itemIds,
              })
          .toList(),
      'conversations': d.conversations.map(_conv).toList(),
      'lives': d.lives.map(_live).toList(),
      'notifications': d.notifications.map(_notif).toList(),
      'trendingTags': d.trendingTags,
      'trendingAudio': d.trendingAudio,
      'suggestedSearches': d.suggestedSearches,
      'comments': d.commentsByPost.map((k, v) =>
          MapEntry(k, v.map((c) => c.toJson()).toList())),
      'marketItems': d.userMarketItems.map(_market).toList(),
      'followGraph':
          d.followGraph.map((k, v) => MapEntry(k, v.toList())),
      'followRequests': d.followRequests,
      'savedCollections': d.savedCollections,
      'reelDrafts': d.reelDrafts,
      'activityLog': d.activityLog,
      'paymentHistory': d.paymentHistory,
      'coinLedger': d.coinLedger,
      'verificationRequest': d.verificationRequest,
    };
  }

  Map<String, dynamic> _market(MarketItem m) => {
        'id': m.id, 'title': m.title, 'price': m.price,
        'condition': m.condition, 'category': m.category,
        'sellerId': m.sellerId, 'images': m.images, 'location': m.location,
        'likes': m.likes, 'negotiable': m.negotiable,
        'description': m.description,
      };

  Map<String, dynamic> _user(RzUser u) => {
        'id': u.id, 'username': u.username, 'name': u.name, 'avatar': u.avatar,
        'bio': u.bio, 'links': u.links, 'pronouns': u.pronouns,
        'verified': u.verified, 'accountType': u.accountType.name,
        'isPrivate': u.isPrivate, 'isCloseFriend': u.isCloseFriend,
        'isFollowing': u.isFollowing, 'isFavorite': u.isFavorite,
        'followers': u.followers,
        'following': u.following, 'postsCount': u.postsCount,
        'isOnline': u.isOnline, 'category': u.category,
        'email': u.email, 'phone': u.phone, 'birthday': u.birthday,
      };

  Map<String, dynamic> _post(Post p) => {
        'id': p.id, 'userId': p.userId,
        'media': p.media.map((m) => {'type': m.type, 'src': m.src, 'aspect': m.aspect}).toList(),
        'caption': p.caption, 'hashtags': p.hashtags, 'mentions': p.mentions,
        'location': p.location, 'music': p.music, 'audioPath': p.audioPath, 'altText': p.altText,
        'likes': p.likes, 'comments': p.comments, 'shares': p.shares,
        'saves': p.saves, 'liked': p.liked, 'saved': p.saved,
        'reposted': p.reposted, 'minutesAgo': p.minutesAgo, 'pinned': p.pinned,
        'hideLikeCount': p.hideLikeCount, 'commentsDisabled': p.commentsDisabled,
        'allowRemix': p.allowRemix, 'archived': p.archived, 'collabUserId': p.collabUserId,
      };

  Map<String, dynamic> _reel(Reel r) => {
        'id': r.id, 'userId': r.userId, 'cover': r.cover, 'videoUrl': r.videoUrl, 'audioPath': r.audioPath,
        'caption': r.caption, 'hashtags': r.hashtags,
        'audio': {'name': r.audio.name, 'artist': r.audio.artist, 'original': r.audio.original},
        'likes': r.likes, 'comments': r.comments, 'shares': r.shares,
        'saves': r.saves, 'views': r.views, 'liked': r.liked, 'saved': r.saved,
        'location': r.location, 'collabUserId': r.collabUserId, 'isRemix': r.isRemix,
        'filter': r.filter, 'createdAtMs': r.createdAtMs,
        'trimStartMs': r.trimStartMs, 'trimEndMs': r.trimEndMs,
      };

  Map<String, dynamic> _story(StoryGroup g) => {
        'userId': g.userId, 'allSeen': g.allSeen, 'closeFriendsOnly': g.closeFriendsOnly,
        'items': g.items.map((it) => {
              'id': it.id, 'type': it.type.name, 'media': it.media,
              'text': it.text, 'color': it.color.name, 'music': it.music, 'audioPath': it.audioPath,
              'minutesAgo': it.minutesAgo, 'seen': it.seen, 'views': it.views,
              'archived': it.archived, 'viewers': it.viewers,
              'mediaScale': it.mediaScale, 'mediaDx': it.mediaDx, 'mediaDy': it.mediaDy,
              'stickers': it.stickers.map(_sticker).toList(),
            }).toList(),
      };

  Map<String, dynamic> _sticker(StorySticker s) => {
        'type': s.type.name, 'question': s.question, 'options': s.options,
        'votes': s.votes, 'sliderValue': s.sliderValue, 'emoji': s.emoji,
        'countdownEnds': s.countdownEnds?.toIso8601String(),
        'link': s.link, 'location': s.location, 'mention': s.mention,
      };

  Map<String, dynamic> _conv(Conversation c) => {
        'id': c.id, 'participantIds': c.participantIds, 'isGroup': c.isGroup,
        'groupName': c.groupName, 'groupAvatar': c.groupAvatar,
        'adminId': c.adminId, 'theme': c.theme, 'isRequest': c.isRequest,
        'pinned': c.pinned, 'muted': c.muted,
        'archived': c.archived, 'hiddenForMe': c.hiddenForMe,
        'adminIds': c.adminIds, 'defaultDisappear': c.defaultDisappear.name,
        'messages': c.messages.map(_msg).toList(),
      };

  Map<String, dynamic> _msg(Message m) => {
        'id': m.id, 'senderId': m.senderId, 'type': m.type.name, 'text': m.text,
        'media': m.media, 'voiceSecs': m.voiceSecs, 'minutesAgo': m.minutesAgo,
        'status': m.status.name, 'reactions': m.reactions, 'replyToId': m.replyToId,
        'pinned': m.pinned, 'disappear': m.disappear.name, 'editedText': m.editedText,
      };

  Map<String, dynamic> _live(LiveSession l) => {
        'id': l.id, 'hostId': l.hostId, 'title': l.title, 'category': l.category,
        'thumbnail': l.thumbnail, 'viewers': l.viewers, 'live': l.live,
        'replayAvailable': l.replayAvailable, 'guestIds': l.guestIds,
        'followsHost': l.followsHost, 'totalHearts': l.totalHearts,
        'allowComments': l.allowComments, 'allowGuests': l.allowGuests,
        'moderatorIds': l.moderatorIds, 'giftEarnings': l.giftEarnings,
        'comments': l.comments
            .map((c) => {'userId': c.userId, 'text': c.text, 'isHost': c.isHost})
            .toList(),
      };

  Map<String, dynamic> _notif(RzNotification n) => {
        'id': n.id, 'type': n.type.name, 'actorId': n.actorId,
        'targetId': n.targetId, 'targetPreview': n.targetPreview,
        'text': n.text, 'minutesAgo': n.minutesAgo, 'read': n.read,
      };

  // ── DECODE (rebuilds DemoData in place) ───────────────────────────────
  bool restore() {
    final j = read();
    if (j == null) return false;
    try {
      final d = DemoData.I;
      d.currentUserId = (j['me'] as String?) ?? d.currentUserId;

      d.users = (j['users'] as List)
          .map((u) => RzUser.fromJson(u as Map<String, dynamic>))
          .toList();
      d.posts = (j['posts'] as List)
          .map((p) => Post.fromJson(p as Map<String, dynamic>))
          .toList();
      d.reels = (j['reels'] as List)
          .map((r) => Reel.fromJson(r as Map<String, dynamic>))
          .toList();

      d.stories = (j['stories'] as List).map((s) {
        final m = s as Map<String, dynamic>;
        return StoryGroup(
          userId: m['userId'] as String,
          allSeen: m['allSeen'] as bool? ?? false,
          closeFriendsOnly: m['closeFriendsOnly'] as bool? ?? false,
          items: (m['items'] as List?)
                  ?.map((e) => _storyItem(e as Map<String, dynamic>))
                  .toList() ??
              [],
        );
      }).toList();

      d.highlights = (j['highlights'] as List?)
              ?.map((h) => Highlight(
                    id: h['id'] as String,
                    userId: h['userId'] as String,
                    title: h['title'] as String,
                    cover: h['cover'] as String,
                    itemIds: (h['itemIds'] as List?)?.cast<String>() ?? const [],
                  ))
              .toList() ??
          [];

      d.conversations = (j['conversations'] as List).map((c) {
        final m = c as Map<String, dynamic>;
        return Conversation(
          id: m['id'] as String,
          participantIds: (m['participantIds'] as List).cast<String>(),
          isGroup: m['isGroup'] as bool? ?? false,
          groupName: m['groupName'] as String? ?? '',
          groupAvatar: m['groupAvatar'] as String? ?? '',
          adminId: m['adminId'] as String? ?? '',
          theme: m['theme'] as String? ?? 'aurora',
          isRequest: m['isRequest'] as bool? ?? false,
          pinned: m['pinned'] as bool? ?? false,
          muted: m['muted'] as bool? ?? false,
          archived: m['archived'] as bool? ?? false,
          hiddenForMe: (m['hiddenForMe'] as List?)?.cast<String>() ?? const [],
          adminIds: (m['adminIds'] as List?)?.cast<String>() ?? const [],
          defaultDisappear: DisappearAfter.values.firstWhere(
              (d) => d.name == m['defaultDisappear'],
              orElse: () => DisappearAfter.off),
          messages: (m['messages'] as List?)
                  ?.map((e) => _message(e as Map<String, dynamic>))
                  .toList() ??
              [],
        );
      }).toList();

      d.lives = (j['lives'] as List).map((l) {
        final m = l as Map<String, dynamic>;
        return LiveSession(
          id: m['id'] as String,
          hostId: m['hostId'] as String,
          title: m['title'] as String,
          category: m['category'] as String? ?? 'Chat',
          thumbnail: m['thumbnail'] as String,
          viewers: m['viewers'] as int? ?? 0,
          live: m['live'] as bool? ?? true,
          replayAvailable: m['replayAvailable'] as bool? ?? false,
          guestIds: (m['guestIds'] as List?)?.cast<String>() ?? const [],
          followsHost: m['followsHost'] as bool? ?? false,
          totalHearts: m['totalHearts'] as int? ?? 0,
          allowComments: m['allowComments'] as bool? ?? true,
          allowGuests: m['allowGuests'] as bool? ?? true,
          moderatorIds: (m['moderatorIds'] as List?)?.cast<String>() ?? const [],
          giftEarnings: m['giftEarnings'] as int? ?? 0,
          comments: (m['comments'] as List?)
                  ?.map((c) => LiveComment(
                        userId: c['userId'] as String,
                        text: c['text'] as String,
                        isHost: c['isHost'] as bool? ?? false,
                      ))
                  .toList() ??
              [],
        );
      }).toList();

      d.notifications = (j['notifications'] as List).map((n) {
        final m = n as Map<String, dynamic>;
        return RzNotification(
          id: m['id'] as String,
          type: NotificationType.values
              .firstWhere((t) => t.name == m['type'], orElse: () => NotificationType.like),
          actorId: m['actorId'] as String,
          targetId: m['targetId'] as String?,
          targetPreview: m['targetPreview'] as String?,
          text: m['text'] as String?,
          minutesAgo: m['minutesAgo'] as int? ?? 0,
          read: m['read'] as bool? ?? false,
        );
      }).toList();

      d.trendingTags = (j['trendingTags'] as List?)?.cast<String>() ?? [];
      d.trendingAudio = (j['trendingAudio'] as List?)?.cast<String>() ?? [];
      d.suggestedSearches = (j['suggestedSearches'] as List?)?.cast<String>() ?? [];

      d.commentsByPost.clear();
      (j['comments'] as Map<String, dynamic>?)?.forEach((k, v) {
        d.commentsByPost[k] = (v as List)
            .map((c) => Comment.fromJson(c as Map<String, dynamic>))
            .toList();
      });

      d.userMarketItems
        ..clear()
        ..addAll(((j['marketItems'] as List?) ?? const [])
            .map((m) => m as Map<String, dynamic>)
            .map(MarketItem.fromJson));

      // Collections / drafts / logs / ledger / verification.
      d.savedCollections.clear();
      (j['savedCollections'] as Map<String, dynamic>?)?.forEach((k, v) {
        d.savedCollections[k] =
            ((v as List?) ?? const []).cast<String>().toList();
      });
      d.reelDrafts
        ..clear()
        ..addAll(((j['reelDrafts'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map)));
      d.activityLog
        ..clear()
        ..addAll(((j['activityLog'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map)));
      d.paymentHistory
        ..clear()
        ..addAll(((j['paymentHistory'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map)));
      d.coinLedger
        ..clear()
        ..addAll(((j['coinLedger'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map)));
      d.verificationRequest = j['verificationRequest'] == null
          ? null
          : Map<String, dynamic>.from(j['verificationRequest'] as Map);

      // Follow graph + requests (legacy snapshots without them get seeded
      // from the isFollowing flags below).
      d.followGraph.clear();
      (j['followGraph'] as Map<String, dynamic>?)?.forEach((k, v) {
        d.followGraph[k] =
            ((v as List?) ?? const []).cast<String>().toSet();
      });
      d.followRequests
        ..clear()
        ..addAll(((j['followRequests'] as List?) ?? const [])
            .map((e) => Map<String, String>.from(e as Map)))
            ;
      if (d.followGraph.isEmpty) d.syncFromFlags();

      // Sanity: a state without users is unusable → fall back to assets.
      return d.users.isNotEmpty;
    } catch (_) {
      return false; // corrupt snapshot → caller falls back to demo assets
    }
  }

  StoryItem _storyItem(Map<String, dynamic> im) => StoryItem(
        id: im['id'] as String,
        type: StoryType.values
            .firstWhere((t) => t.name == im['type'], orElse: () => StoryType.photo),
        media: im['media'] as String?,
        text: im['text'] as String?,
        color: ColorToken.values
            .firstWhere((c) => c.name == (im['color'] as String?), orElse: () => ColorToken.violet),
        music: im['music'] as String?,
        audioPath: im['audioPath'] as String?,
        minutesAgo: im['minutesAgo'] as int? ?? 0,
        seen: im['seen'] as bool? ?? false,
        views: im['views'] as int? ?? 0,
        archived: im['archived'] as bool? ?? false,
        viewers: (im['viewers'] as List?)?.cast<String>() ?? const [],
        mediaScale: (im['mediaScale'] as num?)?.toDouble() ?? 1.0,
        mediaDx: (im['mediaDx'] as num?)?.toDouble() ?? 0,
        mediaDy: (im['mediaDy'] as num?)?.toDouble() ?? 0,
        stickers: (im['stickers'] as List?)
                ?.map((e) => _storySticker(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );

  StorySticker _storySticker(Map<String, dynamic> s) => StorySticker(
        type: StoryStickerType.values
            .firstWhere((t) => t.name == s['type'], orElse: () => StoryStickerType.poll),
        question: s['question'] as String? ?? '',
        options: (s['options'] as List?)?.cast<String>() ?? const [],
        votes: ((s['votes'] as Map?)?.cast<String, dynamic>() ?? {})
            .map((k, v) => MapEntry(k, (v as num).toInt())),
        sliderValue: s['sliderValue'] as int? ?? 50,
        emoji: s['emoji'] as String? ?? '🔥',
        countdownEnds:
            s['countdownEnds'] != null ? DateTime.tryParse(s['countdownEnds'] as String) : null,
        link: s['link'] as String? ?? '',
        location: s['location'] as String? ?? '',
        mention: s['mention'] as String? ?? '',
      );

  Message _message(Map<String, dynamic> m) => Message(
        id: m['id'] as String,
        senderId: m['senderId'] as String,
        type: MessageType.values
            .firstWhere((t) => t.name == m['type'], orElse: () => MessageType.text),
        text: m['text'] as String? ?? '',
        media: m['media'] as String?,
        voiceSecs: m['voiceSecs'] as int? ?? 0,
        minutesAgo: m['minutesAgo'] as int? ?? 0,
        status: MessageStatus.values
            .firstWhere((s) => s.name == m['status'], orElse: () => MessageStatus.read),
        reactions: (m['reactions'] as List?)?.cast<String>() ?? const [],
        replyToId: m['replyToId'] as String?,
        pinned: m['pinned'] as bool? ?? false,
        disappear: DisappearAfter.values
            .firstWhere((d) => d.name == m['disappear'], orElse: () => DisappearAfter.off),
        editedText: m['editedText'] as String?,
      );
}
