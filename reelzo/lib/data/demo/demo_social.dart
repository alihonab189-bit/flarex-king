/// Demo data for the social ecosystem features — Audio Rooms (Spaces),
/// Marketplace, Events & Fundraisers, Music, Saved Collections, DM Notes,
/// Scheduled posts & drafts. On FLAREX NET these collections map to
/// Firestore documents; demo lists are bundled for zero-config offline use.
class AudioRoom {
  final String id;
  final String title;
  final String topic;
  final String hostId;
  final List<String> speakerIds;
  final Set<String> raisedHands; // v4.4.0 — REAL hand-raise stage control
  final int listeners;
  final bool live;
  final int startsInMins; // for scheduled rooms
  final List<String> tags;

  const AudioRoom({
    required this.id,
    required this.title,
    required this.topic,
    required this.hostId,
    this.speakerIds = const [],
    this.raisedHands = const {},
    this.listeners = 0,
    this.live = true,
    this.startsInMins = 0,
    this.tags = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'topic': topic,
        'hostId': hostId,
        'speakerIds': speakerIds,
        'raisedHands': raisedHands.toList(),
        'listeners': listeners,
        'live': live,
        'startsInMins': startsInMins,
        'tags': tags,
      };

  factory AudioRoom.fromJson(Map<String, dynamic> j) => AudioRoom(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Untitled room',
        topic: j['topic'] as String? ?? '',
        hostId: j['hostId'] as String? ?? '',
        speakerIds: (j['speakerIds'] as List?)?.cast<String>() ?? const [],
        raisedHands:
            (j['raisedHands'] as List?)?.cast<String>().toSet() ?? const {},
        listeners: j['listeners'] as int? ?? 0,
        live: (j['live'] as bool?) ?? true,
        startsInMins: j['startsInMins'] as int? ?? 0,
        tags: (j['tags'] as List?)?.cast<String>() ?? const [],
      );

  AudioRoom copyWith({
    String? title,
    String? topic,
    List<String>? speakerIds,
    Set<String>? raisedHands,
    int? listeners,
    bool? live,
    int? startsInMins,
    List<String>? tags,
  }) =>
      AudioRoom(
        id: id,
        title: title ?? this.title,
        topic: topic ?? this.topic,
        hostId: hostId,
        speakerIds: speakerIds ?? this.speakerIds,
        raisedHands: raisedHands ?? this.raisedHands,
        listeners: listeners ?? this.listeners,
        live: live ?? this.live,
        startsInMins: startsInMins ?? this.startsInMins,
        tags: tags ?? this.tags,
      );
}

class MarketItem {
  final String id;
  final String title;
  final int price;
  final String condition; // New / Like new / Used
  final String category;
  final String sellerId;
  final List<String> images; // 1..4 photos (bundled art or local files)
  final String location;
  final int likes;
  final bool negotiable;
  final String description;

  MarketItem({
    required this.id,
    required this.title,
    required this.price,
    required this.condition,
    required this.category,
    required this.sellerId,
    List<String>? images,
    String? image, // legacy single-photo form
    required this.location,
    this.likes = 0,
    this.negotiable = true,
    this.description = '',
  }) : images = (images != null && images.isNotEmpty)
            ? images
            : (image != null ? [image] : const ['']);

  /// Primary photo (cards, grids).
  String get image => images.first;

  factory MarketItem.fromJson(Map<String, dynamic> j) => MarketItem(
        id: j['id'] as String,
        title: j['title'] as String? ?? 'Untitled',
        price: j['price'] as int? ?? 0,
        condition: j['condition'] as String? ?? 'Used',
        category: j['category'] as String? ?? 'Other',
        sellerId: j['sellerId'] as String? ?? 'u01',
        images: (j['images'] as List?)?.cast<String>(),
        image: j['image'] as String?,
        location: j['location'] as String? ?? '',
        likes: j['likes'] as int? ?? 0,
        negotiable: (j['negotiable'] as bool?) ?? true,
        description: j['description'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'price': price,
        'condition': condition,
        'category': category,
        'sellerId': sellerId,
        'images': images,
        'location': location,
        'likes': likes,
        'negotiable': negotiable,
        'description': description,
      };
}

class RzEvent {
  final String id;
  final String title;
  final String hostId;
  final String venue;
  final String dateLabel;
  final String timeLabel;
  final int going;
  /// v4.4.0: the REAL RSVP roster (uid → true) — counts now converge
  /// across the mesh instead of freezing at the host's creation value.
  final Map<String, bool> goingBy;
  final bool online;
  final bool free;
  final int price;
  final String category;
  final String cover;
  final String description;

  const RzEvent({
    required this.id,
    required this.title,
    required this.hostId,
    required this.venue,
    required this.dateLabel,
    required this.timeLabel,
    this.going = 0,
    this.online = false,
    this.free = true,
    this.price = 0,
    this.category = 'Meetup',
    this.cover = '',
    this.description = '',
    this.goingBy = const {},
  });

  bool isGoing(String uid) => goingBy.containsKey(uid);

  RzEvent copyWith({
    String? title,
    String? venue,
    String? dateLabel,
    String? timeLabel,
    int? going,
    Map<String, bool>? goingBy,
    String? category,
    String? cover,
    String? description,
  }) {
    return RzEvent(
      id: id,
      title: title ?? this.title,
      hostId: hostId,
      venue: venue ?? this.venue,
      dateLabel: dateLabel ?? this.dateLabel,
      timeLabel: timeLabel ?? this.timeLabel,
      going: going ?? this.going,
      goingBy: goingBy ?? this.goingBy,
      online: online,
      free: free,
      price: price,
      category: category ?? this.category,
      cover: cover ?? this.cover,
      description: description ?? this.description,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'hostId': hostId,
        'venue': venue,
        'dateLabel': dateLabel,
        'timeLabel': timeLabel,
        'going': goingBy.isNotEmpty ? goingBy.length : going,
        'goingBy': goingBy,
        'online': online,
        'free': free,
        'price': price,
        'category': category,
        'cover': cover,
        'description': description,
      };

  factory RzEvent.fromJson(Map<String, dynamic> j) => RzEvent(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Untitled event',
        hostId: j['hostId'] as String? ?? '',
        venue: j['venue'] as String? ?? '',
        dateLabel: j['dateLabel'] as String? ?? '',
        timeLabel: j['timeLabel'] as String? ?? '',
        going: j['going'] as int? ?? 0,
        goingBy: ((j['goingBy'] as Map?)?.cast<String, dynamic>() ?? {})
            .map((k, v) => MapEntry(k, true)),
        online: (j['online'] as bool?) ?? false,
        free: (j['free'] as bool?) ?? true,
        price: j['price'] as int? ?? 0,
        category: j['category'] as String? ?? 'Meetup',
        cover: j['cover'] as String? ?? '',
        description: j['description'] as String? ?? '',
      );
}

class Fundraiser {
  final String id;
  final String title;
  final String org;
  final int raised;
  final int goal;
  final int donors;
  final String cover;
  final String category;

  const Fundraiser({
    required this.id,
    required this.title,
    required this.org,
    required this.raised,
    required this.goal,
    required this.donors,
    required this.cover,
    this.category = 'Community',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'org': org,
        'raised': raised,
        'goal': goal,
        'donors': donors,
        'cover': cover,
        'category': category,
      };

  factory Fundraiser.fromJson(Map<String, dynamic> j) => Fundraiser(
        id: j['id'] as String? ?? '',
        title: j['title'] as String? ?? 'Untitled cause',
        org: j['org'] as String? ?? '',
        raised: j['raised'] as int? ?? 0,
        goal: j['goal'] as int? ?? 0,
        donors: j['donors'] as int? ?? 0,
        cover: j['cover'] as String? ?? '',
        category: j['category'] as String? ?? 'Community',
      );
}

class MusicTrack {
  final String id;
  final String title;
  final String artist;
  final int uses;
  final int secs;
  final bool trending;
  final List<double> waves; // normalized 0..1 waveform bars
  final String asset; // REAL bundled audio ('music/xxx.wav') — every track plays

  const MusicTrack({
    required this.id,
    required this.title,
    required this.artist,
    this.uses = 0,
    this.secs = 30,
    this.trending = false,
    this.waves = const [],
    this.asset = '',
  });
}

class SavedCollection {
  final String id;
  final String name;
  final int count;
  final List<String> covers; // up to 3 bundled images

  const SavedCollection({
    required this.id,
    required this.name,
    required this.count,
    required this.covers,
  });
}

class DmNote {
  final String userId;
  final String text;
  final int minutesAgo;

  const DmNote(this.userId, this.text, {this.minutesAgo = 12});
}

class ScheduledPost {
  final String id;
  final String kind; // post / reel / story
  final String caption;
  final String image;
  final String publishAt;
  final bool isDraft;

  /// REAL scheduling — epoch ms when this item should auto-publish.
  /// 0 = legacy seed (display label only; never auto-published).
  final int publishAtMs;

  /// 'scheduled' | 'published' | 'draft' — tracked by SchedulerNotifier.
  final String status;

  const ScheduledPost({
    required this.id,
    required this.kind,
    required this.caption,
    required this.image,
    required this.publishAt,
    this.isDraft = false,
    this.publishAtMs = 0,
    this.status = 'scheduled',
  });

  ScheduledPost copyWith({
    String? id,
    String? kind,
    String? caption,
    String? image,
    String? publishAt,
    bool? isDraft,
    int? publishAtMs,
    String? status,
  }) =>
      ScheduledPost(
        id: id ?? this.id,
        kind: kind ?? this.kind,
        caption: caption ?? this.caption,
        image: image ?? this.image,
        publishAt: publishAt ?? this.publishAt,
        isDraft: isDraft ?? this.isDraft,
        publishAtMs: publishAtMs ?? this.publishAtMs,
        status: status ?? this.status,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'caption': caption,
        'image': image,
        'publishAt': publishAt,
        'isDraft': isDraft,
        'publishAtMs': publishAtMs,
        'status': status,
      };

  static ScheduledPost fromJson(Map<String, dynamic> j) => ScheduledPost(
        id: j['id'] as String? ?? '',
        kind: j['kind'] as String? ?? 'Post',
        caption: j['caption'] as String? ?? '',
        image: j['image'] as String? ?? '',
        publishAt: j['publishAt'] as String? ?? '',
        isDraft: j['isDraft'] as bool? ?? false,
        publishAtMs: (j['publishAtMs'] as num?)?.toInt() ?? 0,
        status: j['status'] as String? ?? 'scheduled',
      );
}

class DemoSocial {
  DemoSocial._();

  static const _img = [
    'assets/demo/posts/post_01.png',
    'assets/demo/posts/post_02.png',
    'assets/demo/posts/post_03.png',
    'assets/demo/posts/post_04.png',
    'assets/demo/posts/post_05.png',
    'assets/demo/posts/post_06.png',
    'assets/demo/posts/post_07.png',
    'assets/demo/posts/post_08.png',
    'assets/demo/posts/post_09.png',
    'assets/demo/posts/post_10.png',
    'assets/demo/posts/post_11.png',
    'assets/demo/posts/post_12.png',
  ];

  // ------------------------------------------------------------- Audio rooms

  // -------------------------------------------------------------- Marketplace

  static const marketCategories = [
    'All',
    'Electronics',
    'Fashion',
    'Furniture',
    'Hobbies',
    'Books',
  ];

  // ------------------------------------------------------------------- Events


  // -------------------------------------------------------------------- Music
  static List<MusicTrack> get musicTracks => [
        const MusicTrack(
          id: 'mu1',
          title: 'Dhaka Nights',
          artist: 'Aurthohin Beats',
          uses: 0,
          trending: true,
          secs: 35,
          asset: 'music/track_01_neon_drive.wav',
          waves: [0.2, 0.5, 0.8, 0.4, 0.9, 0.6, 0.3, 0.7, 0.95, 0.5, 0.4, 0.8, 0.35, 0.65, 0.9, 0.45],
        ),
        const MusicTrack(
          id: 'mu2',
          title: 'Lo-fi Adda',
          artist: 'Chai Beats',
          uses: 0,
          trending: true,
          secs: 47,
          asset: 'music/track_02_mumbai_nights.wav',
          waves: [0.4, 0.35, 0.5, 0.45, 0.6, 0.4, 0.55, 0.5, 0.45, 0.6, 0.4, 0.5, 0.45, 0.55, 0.4, 0.5],
        ),
        const MusicTrack(
          id: 'mu3',
          title: 'Brishti Hote Chai',
          artist: 'Nodi Rhymes',
          uses: 0,
          secs: 40,
          asset: 'music/track_09_rainy_lofi.wav',
          waves: [0.7, 0.3, 0.85, 0.4, 0.6, 0.95, 0.35, 0.75, 0.5, 0.9, 0.45, 0.7, 0.3, 0.8, 0.55, 0.65],
        ),
        const MusicTrack(
          id: 'mu4',
          title: 'Cricket Fever Anthem',
          artist: 'Stadium Crew',
          uses: 0,
          trending: true,
          secs: 30,
          asset: 'music/track_05_stadium_anthem.wav',
          waves: [0.9, 0.6, 0.95, 0.7, 0.85, 0.5, 0.9, 0.75, 0.95, 0.6, 0.85, 0.7, 0.9, 0.65, 0.8, 0.95],
        ),
        const MusicTrack(
          id: 'mu5',
          title: 'Campus Diary (slowed)',
          artist: 'Notebook Tapes',
          uses: 0,
          secs: 40,
          asset: 'music/track_04_chandni_melody.wav',
          waves: [0.3, 0.45, 0.35, 0.55, 0.4, 0.3, 0.5, 0.42, 0.38, 0.5, 0.35, 0.45, 0.4, 0.52, 0.36, 0.48],
        ),
        const MusicTrack(
          id: 'mu6',
          title: 'Wedding Season Bhangra',
          artist: 'DJ Biye',
          uses: 0,
          trending: true,
          secs: 38,
          asset: 'music/track_07_desi_bass.wav',
          waves: [0.8, 0.9, 0.7, 0.95, 0.8, 0.9, 0.75, 0.85, 0.9, 0.7, 0.95, 0.8, 0.85, 0.9, 0.75, 0.9],
        ),
        const MusicTrack(
          id: 'mu7',
          title: 'Rainy Window ASMR',
          artist: 'Ambient BD',
          uses: 0,
          secs: 38,
          asset: 'music/track_10_rainy_asmr.wav',
          waves: [0.2, 0.3, 0.25, 0.35, 0.22, 0.3, 0.28, 0.33, 0.25, 0.3, 0.24, 0.32, 0.26, 0.3, 0.28, 0.3],
        ),
        const MusicTrack(
          id: 'mu8',
          title: 'Metro Ride Synthwave',
          artist: 'MRT Lines',
          uses: 0,
          secs: 37,
          asset: 'music/track_06_retro_radio.wav',
          waves: [0.5, 0.7, 0.55, 0.8, 0.6, 0.75, 0.5, 0.7, 0.65, 0.8, 0.55, 0.7, 0.6, 0.75, 0.5, 0.7],
        ),
        const MusicTrack(
          id: 'mu9',
          title: 'Dhoom Beat',
          artist: 'Trap Adda',
          uses: 0,
          trending: true,
          secs: 27,
          asset: 'music/track_03_dhoom_beat.wav',
          waves: [0.6, 0.95, 0.4, 0.9, 0.55, 0.85, 0.35, 0.95, 0.6, 0.8, 0.45, 0.9, 0.5, 0.85, 0.4, 0.95],
        ),
        const MusicTrack(
          id: 'mu10',
          title: 'Cloud Chill',
          artist: 'Skyroom',
          uses: 0,
          secs: 50,
          asset: 'music/track_08_cloud_chill.wav',
          waves: [0.3, 0.4, 0.3, 0.5, 0.35, 0.45, 0.3, 0.4, 0.32, 0.48, 0.36, 0.42, 0.3, 0.46, 0.34, 0.4],
        ),
      ];

  // -------------------------------------------------------------- Collections

  // ---------------------------------------------------------------- DM notes

  // ------------------------------------------------------------- Scheduled

}
