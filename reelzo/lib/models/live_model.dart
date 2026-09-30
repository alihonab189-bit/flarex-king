/// Live streaming model — sessions, guests, moderation.
class LiveSession {
  final String id;
  final String hostId;
  final String title;
  final String category; // Music, Gaming, Chat, Sports…
  final String thumbnail;
  final int viewers;
  final bool live;
  final bool replayAvailable;
  final List<String> guestIds; // co-hosts in the room
  final List<LiveComment> comments;
  final bool followsHost; // viewer relationship
  final int totalHearts;
  final bool allowComments; // host can lock the chat
  final bool allowGuests; // co-host requests allowed
  final List<String> moderatorIds; // can pin/remove comments
  final int giftEarnings; // coins received as gifts this session

  const LiveSession({
    required this.id,
    required this.hostId,
    required this.title,
    required this.category,
    required this.thumbnail,
    required this.viewers,
    this.live = true,
    this.replayAvailable = false,
    this.guestIds = const [],
    this.comments = const [],
    this.followsHost = false,
    this.totalHearts = 0,
    this.allowComments = true,
    this.allowGuests = true,
    this.moderatorIds = const [],
    this.giftEarnings = 0,
  });

  LiveSession copyWith({
    String? id,
    String? hostId,
    String? title,
    String? category,
    String? thumbnail,
    int? viewers,
    bool? live,
    bool? replayAvailable,
    List<String>? guestIds,
    List<LiveComment>? comments,
    bool? followsHost,
    int? totalHearts,
    bool? allowComments,
    bool? allowGuests,
    List<String>? moderatorIds,
    int? giftEarnings,
  }) {
    return LiveSession(
      id: id ?? this.id,
      hostId: hostId ?? this.hostId,
      title: title ?? this.title,
      category: category ?? this.category,
      thumbnail: thumbnail ?? this.thumbnail,
      viewers: viewers ?? this.viewers,
      live: live ?? this.live,
      replayAvailable: replayAvailable ?? this.replayAvailable,
      guestIds: guestIds ?? this.guestIds,
      comments: comments ?? this.comments,
      followsHost: followsHost ?? this.followsHost,
      totalHearts: totalHearts ?? this.totalHearts,
      allowComments: allowComments ?? this.allowComments,
      allowGuests: allowGuests ?? this.allowGuests,
      moderatorIds: moderatorIds ?? this.moderatorIds,
      giftEarnings: giftEarnings ?? this.giftEarnings,
    );
  }
}

class LiveComment {
  final String userId;
  final String text;
  final bool isHost;
  final bool isPinned;

  const LiveComment({
    required this.userId,
    required this.text,
    this.isHost = false,
    this.isPinned = false,
  });
}
