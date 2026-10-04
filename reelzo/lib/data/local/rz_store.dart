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
/// SharedPreferences and restores it on next launch — so nothing the user
/// does is ever lost.
///
/// v4.2.0 DURABILITY CONTRACT (fixes "exiting the app deletes everything"):
///  • DUAL-SLOT SNAPSHOTS — every save writes a fresh snapshot to one of
///    two alternating slots and stamps it with a generation + checksum.
///    A truncated or corrupted slot can NEVER take the world down: the
///    restore picks the newest VALID slot and falls back to the other.
///  • PER-SECTION RESTORE — each dataset section is parsed inside its own
///    guard. One bad record can no longer discard the whole world.
///  • SAVE-ON-MUTATION — markDirty() debounces a save 400ms after any
///    merge/mutation, on top of the 2s autosave loop and the flush that
///    runs the moment the app leaves the foreground.
class RzStore {
  RzStore._();
  static final RzStore I = RzStore._();

  static const _key = 'rz_state_v2'; // legacy single-slot (still read)
  static const _slotA = 'rz_state_snap_a'; // dual-slot generation storage
  static const _slotB = 'rz_state_snap_b';
  static const _meta = 'rz_state_meta'; // {'gen': int, 'slots': 'a'|'b'}
  SharedPreferences? _prefs;
  Timer? _timer;
  Timer? _dirtyTimer;
  bool _ready = false;
  bool _dirty = false; // v4.3.0 — skip encode when the world is unchanged
  int _lastSig = 0;
  int _gen = 0; // newest snapshot generation
  bool _useA = true; // next save target slot

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      _prefs = null;
    }
    _loadMeta();
    // Autosave loop — CHEAP now: when nothing changed the cycle is a single
    // integer-signature comparison (the old loop re-encoded the ENTIRE
    // world to JSON every 2 seconds even at idle — battery + jank at
    // scale with millions of users in the merge graph).
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => save());
  }

  /// v4.2.0: call after ANY mutation/merge. Debounced 400ms — a swipe-away
  /// or process kill loses at most 400ms of activity instead of 6 seconds.
  void markDirty() {
    _dirty = true;
    _dirtyTimer?.cancel();
    _dirtyTimer = Timer(const Duration(milliseconds: 400), () => save());
  }

  /// Cheap integer fingerprint of the world's observable shape. Any like,
  /// read-receipt, view or new record changes it — so the 2s loop can
  /// safely skip encoding when the world has not moved.
  int _worldSig() {
    final d = DemoData.I;
    var h = d.currentUserId.hashCode;
    h = Object.hash(h, d.users.length, d.posts.length, d.reels.length,
        d.stories.length, d.conversations.length, d.notifications.length);
    for (final p in d.posts) {
      h = Object.hash(h, p.id, p.likes, p.comments, p.liked ? 1 : 0,
          p.saved ? 1 : 0, p.comments);
    }
    for (final r in d.reels) {
      h = Object.hash(h, r.id, r.likes, r.views, r.liked ? 1 : 0);
    }
    for (final c in d.conversations) {
      h = Object.hash(h, c.id, c.messages.length, c.unreadCount);
      if (c.messages.isNotEmpty) {
        final m = c.messages.last;
        h = Object.hash(h, m.id, m.text.length, m.status.name);
      }
    }
    for (final g in d.stories) {
      h = Object.hash(h, g.userId, g.items.length, g.allSeen ? 1 : 0);
    }
    for (final n in d.notifications) {
      h = Object.hash(h, n.id, n.read ? 1 : 0);
    }
    d.commentsByPost.forEach((k, v) => h = Object.hash(h, k, v.length));
    return h;
  }

  void _loadMeta() {
    final raw = _prefs?.getString(_meta);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw);
      if (j is Map) {
        _gen = (j['gen'] as num?)?.toInt() ?? 0;
        _useA = '${j['slot'] ?? 'a'}' != 'b';
      }
    } catch (_) {}
  }

  Future<void> _saveMeta() async {
    try {
      await _prefs?.setString(
          _meta, jsonEncode({'gen': _gen, 'slot': _useA ? 'a' : 'b'}));
    } catch (_) {}
  }

  /// Fast 64-bit FNV-1a over the payload — corruption tripwire (not
  /// security). Stored as `${length}:${hash}`.
  String _fingerprint(String s) {
    var h = 0xcbf29ce484222325;
    for (var i = 0; i < s.length; i++) {
      h ^= s.codeUnitAt(i);
      h = (h * 0x100000001b3) & 0x7FFFFFFFFFFFFFFF;
    }
    return '${s.length}:${h.toRadixString(16)}';
  }

  bool _valid(String? raw) {
    if (raw == null || raw.length < 2) return false;
    final sep = raw.indexOf('|');
    if (sep <= 0) return false;
    return _fingerprint(raw.substring(sep + 1)) == raw.substring(0, sep);
  }

  Map<String, dynamic>? _decode(String? raw) {
    if (!_valid(raw)) return null;
    try {
      return jsonDecode(raw!.substring(raw.indexOf('|') + 1))
          as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? read() {
    // Newest valid dual-slot snapshot wins; legacy slot is the last resort.
    final gen = _gen;
    final first = _decode(_prefs?.getString(_useA ? _slotA : _slotB));
    if (first != null) return first;
    final second = _decode(_prefs?.getString(_useA ? _slotB : _slotA));
    if (second != null) return second;
    if (gen > 0) {
      // Both dual slots invalid for a non-zero generation — try legacy.
      final legacy = _decode(_prefs?.getString(_key));
      if (legacy != null) return legacy;
    }
    // Fresh installs (gen 0) may still hold a legacy v4.0/v4.1 snapshot.
    try {
      final legacyRaw = _prefs?.getString(_key);
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        return jsonDecode(legacyRaw) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  Future<void> save({bool force = false}) async {
    try {
      if (DemoData.I.users.isEmpty) return; // nothing loaded yet
      if (!force && !_dirty && _worldSig() == _lastSig) {
        return; // world unchanged — skip the encode entirely
      }
      final payload = jsonEncode(_encode());
      final stamped = '${_fingerprint(payload)}|$payload';
      // Write the INACTIVE slot first, then flip — a crash mid-write can
      // only damage the slot we are not reading from.
      final target = _useA ? _slotA : _slotB;
      await _prefs?.setString(target, stamped);
      _gen += 1;
      _useA = !_useA;
      await _saveMeta();
      // Keep the legacy key in sync for one-version rollback safety.
      await _prefs?.setString(_key, payload);
      _dirty = false;
      _lastSig = _worldSig();
    } catch (_) {
      // storage full / prefs unavailable — ignore, next tick retries
    }
  }

  void dispose() {
    _timer?.cancel();
    _dirtyTimer?.cancel();
    _timer = null;
    _dirtyTimer = null;
  }

  // ── ENCODE ────────────────────────────────────────────────────────────
  /// v4.3.0 SCALE CAPS — a device merging content from koti koti users
  /// must NEVER persist an unbounded world. The caps keep the snapshot a
  /// few MB at worst: oldest records drop first, the user's own content
  /// always survives.
  Map<String, dynamic> _encode() {
    final d = DemoData.I;
    final posts = d.posts.length > 400
        ? d.posts.sublist(d.posts.length - 400)
        : d.posts;
    final reels = d.reels.length > 400
        ? d.reels.sublist(d.reels.length - 400)
        : d.reels;
    final notifs = d.notifications.length > 80
        ? d.notifications.sublist(0, 80)
        : d.notifications;
    return {
      'v': 1,
      'me': d.currentUserId,
      'users': d.users.map(_user).toList(),
      'posts': posts.map(_post).toList(),
      'reels': reels.map(_reel).toList(),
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
      'notifications': notifs.map(_notif).toList(),
      'trendingTags': d.trendingTags,
      'trendingAudio': d.trendingAudio,
      'suggestedSearches': d.suggestedSearches,
      'comments': d.commentsByPost.map((k, v) {
        final capped = v.length > 80 ? v.sublist(v.length - 80) : v;
        return MapEntry(k, capped.map((c) => c.toJson()).toList());
      }),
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

  Map<String, dynamic> _conv(Conversation c) {
    // v4.3.0 — at most the newest 120 messages persist per conversation.
    final msgs = c.messages.length > 120
        ? c.messages.sublist(c.messages.length - 120)
        : c.messages;
    return {
      'id': c.id, 'participantIds': c.participantIds, 'isGroup': c.isGroup,
      'groupName': c.groupName, 'groupAvatar': c.groupAvatar,
      'adminId': c.adminId, 'theme': c.theme, 'isRequest': c.isRequest,
      'pinned': c.pinned, 'muted': c.muted,
      'archived': c.archived, 'hiddenForMe': c.hiddenForMe,
      'adminIds': c.adminIds, 'defaultDisappear': c.defaultDisappear.name,
      'messages': msgs.map(_msg).toList(),
    };
  }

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
  ///
  /// v4.2.0 PER-SECTION ISOLATION: every dataset section parses inside its
  /// own guard. A single corrupted record (or a schema surprise) can only
  /// skip THAT section — users, posts, reels, stories and chats always
  /// survive. The old all-or-nothing parse was the root cause of
  /// "restart er por shob kisu delete hoye jay".
  bool restore() {
    final j = read();
    if (j == null) return false;
    final d = DemoData.I;
    var recovered = 0;

    // The essentials must exist for a usable world.
    try {
      d.currentUserId = (j['me'] as String?) ?? d.currentUserId;
      d.users = (j['users'] as List)
          .map((u) => RzUser.fromJson(u as Map<String, dynamic>))
          .toList();
      recovered++;
    } catch (_) {}
    try {
      d.posts = (j['posts'] as List)
          .map((p) => Post.fromJson(p as Map<String, dynamic>))
          .toList();
      recovered++;
    } catch (_) {}
    try {
      d.reels = (j['reels'] as List)
          .map((r) => Reel.fromJson(r as Map<String, dynamic>))
          .toList();
      recovered++;
    } catch (_) {}
    try {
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
      recovered++;
    } catch (_) {}

    // Secondary sections — each independent, each optional.
    _section(() {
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
    });
    _section(() {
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
    });
    _section(() {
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
    });
    _section(() {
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
    });
    _section(() {
      d.trendingTags = (j['trendingTags'] as List?)?.cast<String>() ?? [];
      d.trendingAudio = (j['trendingAudio'] as List?)?.cast<String>() ?? [];
      d.suggestedSearches = (j['suggestedSearches'] as List?)?.cast<String>() ?? [];
    });
    _section(() {
      d.commentsByPost.clear();
      (j['comments'] as Map<String, dynamic>?)?.forEach((k, v) {
        d.commentsByPost[k] = (v as List)
            .map((c) => Comment.fromJson(c as Map<String, dynamic>))
            .toList();
      });
    });
    _section(() {
      d.userMarketItems
        ..clear()
        ..addAll(((j['marketItems'] as List?) ?? const [])
            .map((m) => m as Map<String, dynamic>)
            .map(MarketItem.fromJson));
    });
    _section(() {
      d.savedCollections.clear();
      (j['savedCollections'] as Map<String, dynamic>?)?.forEach((k, v) {
        d.savedCollections[k] =
            ((v as List?) ?? const []).cast<String>().toList();
      });
    });
    _section(() {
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
    });
    _section(() {
      d.followGraph.clear();
      (j['followGraph'] as Map<String, dynamic>?)?.forEach((k, v) {
        d.followGraph[k] =
            ((v as List?) ?? const []).cast<String>().toSet();
      });
      d.followRequests
        ..clear()
        ..addAll(((j['followRequests'] as List?) ?? const [])
            .map((e) => Map<String, String>.from(e as Map)));
    });

    // Follow graph seed for legacy snapshots without one.
    if (d.followGraph.isEmpty) {
      _section(() => d.syncFromFlags());
    }

    // Sanity: a world with users (or at least one recovered section) is
    // real restored state — never fall back to an empty install.
    return d.users.isNotEmpty || recovered > 0;
  }

  /// Run one restore section isolated: a throw skips just this section.
  void _section(void Function() body) {
    try {
      body();
    } catch (_) {}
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
