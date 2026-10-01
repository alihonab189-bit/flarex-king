/// Short-form vertical video (Reels).
class Reel {
  final String id;
  final String userId;
  final String cover; // thumbnail asset/url
  final String? videoUrl; // null in demo mode → animated cover player
  final String caption;
  final List<String> hashtags;
  final AudioTrack audio;
  final int likes;
  final int comments;
  final int shares;
  final int saves;
  final int views;
  final bool liked;
  final bool saved;
  final String location;
  final String? collabUserId; // collab reel
  final bool isRemix; // remix of another reel
  final String? audioPath; // REAL attached audio file (user upload)
  final int filter; // color filter preset index applied at capture+playback
  final int createdAtMs; // > 0 for user uploads → fresh-first feed ranking
  final int trimStartMs; // REAL trim window start (0 = from beginning)
  final int trimEndMs; // REAL trim window end (0 = until file end)

  // ── Sponsored placement (ads inside the reels feed) ──
  // Ad reels are synthetic (not stored in DemoData / RzStore); the ad
  // creative is rendered by [SponsoredReelPage] from these fields.
  final bool isSponsored;
  final String adBrand; // brand shown in the Sponsored chip
  final String adHeadline; // big creative headline
  final String adSub; // supporting line
  final String adCta; // CTA button label (Install Now / Shop Now …)
  final String? adLink; // opened externally on CTA tap
  final int adCreative; // catalog index → gradient/emoji palette
  final int adStarts; // static engagement seed for the ad

  const Reel({
    required this.id,
    required this.userId,
    required this.cover,
    required this.audio,
    this.videoUrl,
    this.caption = '',
    this.hashtags = const [],
    this.likes = 0,
    this.comments = 0,
    this.shares = 0,
    this.saves = 0,
    this.views = 0,
    this.liked = false,
    this.saved = false,
    this.location = '',
    this.collabUserId,
    this.isRemix = false,
    this.audioPath,
    this.filter = 0,
    this.createdAtMs = 0,
    this.trimStartMs = 0,
    this.trimEndMs = 0,
    this.isSponsored = false,
    this.adBrand = '',
    this.adHeadline = '',
    this.adSub = '',
    this.adCta = 'Learn more',
    this.adLink,
    this.adCreative = 0,
    this.adStarts = 0,
  });

  Reel copyWith({
    String? id,
    String? userId,
    String? cover,
    String? videoUrl,
    String? caption,
    List<String>? hashtags,
    AudioTrack? audio,
    int? likes,
    int? comments,
    int? shares,
    int? saves,
    int? views,
    bool? liked,
    bool? saved,
    String? location,
    String? collabUserId,
    bool? isRemix,
    String? audioPath,
    int? filter,
    int? createdAtMs,
    int? trimStartMs,
    int? trimEndMs,
    bool? isSponsored,
    String? adBrand,
    String? adHeadline,
    String? adSub,
    String? adCta,
    String? adLink,
    int? adCreative,
    int? adStarts,
  }) {
    return Reel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      cover: cover ?? this.cover,
      videoUrl: videoUrl ?? this.videoUrl,
      caption: caption ?? this.caption,
      hashtags: hashtags ?? this.hashtags,
      audio: audio ?? this.audio,
      likes: likes ?? this.likes,
      comments: comments ?? this.comments,
      shares: shares ?? this.shares,
      saves: saves ?? this.saves,
      views: views ?? this.views,
      liked: liked ?? this.liked,
      saved: saved ?? this.saved,
      location: location ?? this.location,
      collabUserId: collabUserId ?? this.collabUserId,
      isRemix: isRemix ?? this.isRemix,
      audioPath: audioPath ?? this.audioPath,
      filter: filter ?? this.filter,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      trimStartMs: trimStartMs ?? this.trimStartMs,
      trimEndMs: trimEndMs ?? this.trimEndMs,
      isSponsored: isSponsored ?? this.isSponsored,
      adBrand: adBrand ?? this.adBrand,
      adHeadline: adHeadline ?? this.adHeadline,
      adSub: adSub ?? this.adSub,
      adCta: adCta ?? this.adCta,
      adLink: adLink ?? this.adLink,
      adCreative: adCreative ?? this.adCreative,
      adStarts: adStarts ?? this.adStarts,
    );
  }

  factory Reel.fromJson(Map<String, dynamic> j) => Reel(
        id: j['id'] as String,
        userId: j['userId'] as String,
        cover: j['cover'] as String,
        videoUrl: j['videoUrl'] as String?,
        caption: j['caption'] as String? ?? '',
        hashtags: (j['hashtags'] as List?)?.cast<String>() ?? const [],
        audio: AudioTrack.fromJson(j['audio'] as Map<String, dynamic>),
        likes: j['likes'] as int? ?? 0,
        comments: j['comments'] as int? ?? 0,
        shares: j['shares'] as int? ?? 0,
        saves: j['saves'] as int? ?? 0,
        views: j['views'] as int? ?? 0,
        liked: j['liked'] as bool? ?? false,
        saved: j['saved'] as bool? ?? false,
        location: j['location'] as String? ?? '',
        collabUserId: j['collabUserId'] as String?,
        isRemix: j['isRemix'] as bool? ?? false,
        audioPath: j['audioPath'] as String?,
        filter: j['filter'] as int? ?? 0,
        createdAtMs: j['createdAtMs'] as int? ?? 0,
        trimStartMs: j['trimStartMs'] as int? ?? 0,
        trimEndMs: j['trimEndMs'] as int? ?? 0,
        isSponsored: j['isSponsored'] as bool? ?? false,
        adBrand: j['adBrand'] as String? ?? '',
        adHeadline: j['adHeadline'] as String? ?? '',
        adSub: j['adSub'] as String? ?? '',
        adCta: j['adCta'] as String? ?? 'Learn more',
        adLink: j['adLink'] as String?,
        adCreative: j['adCreative'] as int? ?? 0,
        adStarts: j['adStarts'] as int? ?? 0,
      );
}

class AudioTrack {
  final String name;
  final String artist;
  final bool original; // original audio recorded with the reel

  const AudioTrack({
    required this.name,
    required this.artist,
    this.original = false,
  });

  factory AudioTrack.fromJson(Map<String, dynamic> j) => AudioTrack(
        name: j['name'] as String? ?? 'Original audio',
        artist: j['artist'] as String? ?? 'reelzo',
        original: j['original'] as bool? ?? false,
      );
}
