/// Feed post — photos, carousels; captions with hashtags/mentions,
/// location, music, engagement state & privacy toggles.
class Post {
  final String id;
  final String userId;
  final List<MediaItem> media;
  final String caption;
  final List<String> hashtags;
  final List<String> mentions;
  final String location;
  final String? music;
  final String? audioPath; // REAL audio file behind [music] (user uploads)
  final String? altText;
  final int likes;
  final int comments;
  final int shares;
  final int saves;
  final bool liked;
  final bool saved;
  final bool reposted;
  final int minutesAgo;
  final bool pinned;
  final bool hideLikeCount;
  final bool commentsDisabled;
  final bool allowRemix;
  final bool archived; // moved to archive — hidden from profile & feeds
  final String? collabUserId; // co-authored post

  const Post({
    required this.id,
    required this.userId,
    required this.media,
    required this.caption,
    this.hashtags = const [],
    this.mentions = const [],
    this.location = '',
    this.music,
    this.audioPath,
    this.altText,
    this.likes = 0,
    this.comments = 0,
    this.shares = 0,
    this.saves = 0,
    this.liked = false,
    this.saved = false,
    this.reposted = false,
    this.minutesAgo = 0,
    this.pinned = false,
    this.hideLikeCount = false,
    this.commentsDisabled = false,
    this.allowRemix = true,
    this.archived = false,
    this.collabUserId,
  });

  bool get isCarousel => media.length > 1;

  Post copyWith({
    String? id,
    String? userId,
    List<MediaItem>? media,
    String? caption,
    List<String>? hashtags,
    List<String>? mentions,
    String? location,
    String? music,
    String? altText,
    int? likes,
    int? comments,
    int? shares,
    int? saves,
    bool? liked,
    bool? saved,
    bool? reposted,
    int? minutesAgo,
    bool? pinned,
    bool? hideLikeCount,
    bool? commentsDisabled,
    bool? allowRemix,
    bool? archived,
    String? collabUserId,
    String? audioPath,
  }) {
    return Post(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      media: media ?? this.media,
      caption: caption ?? this.caption,
      hashtags: hashtags ?? this.hashtags,
      mentions: mentions ?? this.mentions,
      location: location ?? this.location,
      music: music ?? this.music,
      altText: altText ?? this.altText,
      likes: likes ?? this.likes,
      comments: comments ?? this.comments,
      shares: shares ?? this.shares,
      saves: saves ?? this.saves,
      liked: liked ?? this.liked,
      saved: saved ?? this.saved,
      reposted: reposted ?? this.reposted,
      minutesAgo: minutesAgo ?? this.minutesAgo,
      pinned: pinned ?? this.pinned,
      hideLikeCount: hideLikeCount ?? this.hideLikeCount,
      commentsDisabled: commentsDisabled ?? this.commentsDisabled,
      allowRemix: allowRemix ?? this.allowRemix,
      archived: archived ?? this.archived,
      collabUserId: collabUserId ?? this.collabUserId,
      audioPath: audioPath ?? this.audioPath,
    );
  }

  factory Post.fromJson(Map<String, dynamic> j) => Post(
        id: j['id'] as String,
        userId: j['userId'] as String,
        media: (j['media'] as List)
            .map((m) => MediaItem.fromJson(m as Map<String, dynamic>))
            .toList(),
        caption: j['caption'] as String? ?? '',
        hashtags: (j['hashtags'] as List?)?.cast<String>() ?? const [],
        mentions: (j['mentions'] as List?)?.cast<String>() ?? const [],
        location: j['location'] as String? ?? '',
        music: j['music'] as String?,
        audioPath: j['audioPath'] as String?,
        altText: j['altText'] as String?,
        likes: j['likes'] as int? ?? 0,
        comments: j['comments'] as int? ?? 0,
        shares: j['shares'] as int? ?? 0,
        saves: j['saves'] as int? ?? 0,
        liked: j['liked'] as bool? ?? false,
        saved: j['saved'] as bool? ?? false,
        reposted: j['reposted'] as bool? ?? false,
        minutesAgo: j['minutesAgo'] as int? ?? 0,
        pinned: j['pinned'] as bool? ?? false,
        hideLikeCount: j['hideLikeCount'] as bool? ?? false,
        commentsDisabled: j['commentsDisabled'] as bool? ?? false,
        allowRemix: j['allowRemix'] as bool? ?? true,
        archived: j['archived'] as bool? ?? false,
        collabUserId: j['collabUserId'] as String?,
      );
}

class MediaItem {
  final String type; // image | video
  final String src; // asset path or url
  final double aspect; // width / height

  const MediaItem({required this.type, required this.src, this.aspect = 1.0});

  bool get isVideo => type == 'video';

  factory MediaItem.fromJson(Map<String, dynamic> j) => MediaItem(
        type: j['type'] as String? ?? 'image',
        src: j['src'] as String,
        aspect: (j['aspect'] as num?)?.toDouble() ?? 1.0,
      );
}

class Comment {
  final String id;
  final String userId;
  final String text;
  final int likes;
  final bool liked;
  final int minutesAgo;
  final String? parentId; // null = top-level
  final List<String> reactions;
  final bool pinned;
  final String? image; // attached photo (gallery/camera), local file path
  final bool pending; // restricted-user comment awaiting owner approval

  const Comment({
    required this.id,
    required this.userId,
    required this.text,
    this.likes = 0,
    this.liked = false,
    this.minutesAgo = 0,
    this.parentId,
    this.reactions = const [],
    this.pinned = false,
    this.image,
    this.pending = false,
  });

  Comment copyWith({
    String? id,
    String? userId,
    String? text,
    int? likes,
    bool? liked,
    int? minutesAgo,
    String? parentId,
    List<String>? reactions,
    bool? pinned,
    String? image,
    bool? pending,
  }) {
    return Comment(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      text: text ?? this.text,
      likes: likes ?? this.likes,
      liked: liked ?? this.liked,
      minutesAgo: minutesAgo ?? this.minutesAgo,
      parentId: parentId ?? this.parentId,
      reactions: reactions ?? this.reactions,
      pinned: pinned ?? this.pinned,
      image: image ?? this.image,
      pending: pending ?? this.pending,
    );
  }

  factory Comment.fromJson(Map<String, dynamic> j) => Comment(
        id: j['id'] as String,
        userId: j['userId'] as String,
        text: j['text'] as String,
        likes: j['likes'] as int? ?? 0,
        liked: j['liked'] as bool? ?? false,
        minutesAgo: j['minutesAgo'] as int? ?? 0,
        parentId: j['parentId'] as String?,
        reactions: (j['reactions'] as List?)?.cast<String>() ?? const [],
        pinned: j['pinned'] as bool? ?? false,
        image: j['image'] as String?,
        pending: j['pending'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'userId': userId, 'text': text, 'likes': likes,
        'liked': liked, 'minutesAgo': minutesAgo, 'parentId': parentId,
        'reactions': reactions, 'pinned': pinned, 'image': image,
        'pending': pending,
      };
}
