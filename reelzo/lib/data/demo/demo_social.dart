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
        listeners: j['listeners'] as int? ?? 0,
        live: (j['live'] as bool?) ?? true,
        startsInMins: j['startsInMins'] as int? ?? 0,
        tags: (j['tags'] as List?)?.cast<String>() ?? const [],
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
  static const audioRooms = [
    AudioRoom(
      id: 'ar1',
      title: 'Midnight Coding Club — shipping side projects',
      topic: 'Tech',
      hostId: 'u02',
      speakerIds: ['u02', 'u05', 'u08', 'u11'],
      listeners: 2841,
      tags: ['dev', 'startups', 'late night'],
    ),
    AudioRoom(
      id: 'ar2',
      title: 'Bengali indie music listening party 🎧',
      topic: 'Music',
      hostId: 'u07',
      speakerIds: ['u07', 'u09'],
      listeners: 1187,
      tags: ['bangla', 'indie'],
    ),
    AudioRoom(
      id: 'ar3',
      title: 'Creator economy AMA — ask anything about monetization',
      topic: 'Creators',
      hostId: 'u03',
      speakerIds: ['u03', 'u04'],
      listeners: 5302,
      tags: ['creators', 'money'],
    ),
    AudioRoom(
      id: 'ar4',
      title: 'Cricket World Cup wrap-up & hot takes',
      topic: 'Sports',
      hostId: 'u06',
      speakerIds: ['u06', 'u10', 'u13'],
      listeners: 8734,
      tags: ['cricket'],
    ),
    AudioRoom(
      id: 'ar5',
      title: 'Study-with-us: deep focus hours (lo-fi)',
      topic: 'Focus',
      hostId: 'u12',
      speakerIds: ['u12'],
      listeners: 442,
      tags: ['study', 'lofi'],
      live: false,
      startsInMins: 45,
    ),
    AudioRoom(
      id: 'ar6',
      title: 'Sunday morning poetry & chai ☕',
      topic: 'Culture',
      hostId: 'u09',
      speakerIds: ['u09', 'u14'],
      listeners: 0,
      tags: ['poetry'],
      live: false,
      startsInMins: 720,
    ),
  ];

  // -------------------------------------------------------------- Marketplace
  static final marketItems = [
    MarketItem(
      id: 'mk1',
      title: 'Sony WH-1000XM5 headphones',
      price: 21500,
      condition: 'Like new',
      category: 'Electronics',
      sellerId: 'u04',
      image: _img[0],
      location: 'Dhaka · Banani',
      likes: 132,
      description:
          'Barely used, box + receipt included. Amazing noise cancelling, selling because I got the B&W as a gift.',
    ),
    MarketItem(
      id: 'mk2',
      title: 'Vintage film camera — Canon AE-1',
      price: 15000,
      condition: 'Used',
      category: 'Hobbies',
      sellerId: 'u08',
      image: _img[1],
      location: 'Kolkata · Salt Lake',
      likes: 87,
      description:
          'Classic 35mm SLR, light seals replaced last year. Comes with 50mm f/1.8 lens and strap.',
    ),
    MarketItem(
      id: 'mk3',
      title: 'Study desk with drawer (solid wood)',
      price: 6800,
      condition: 'Used',
      category: 'Furniture',
      sellerId: 'u11',
      image: _img[2],
      location: 'Chattogram · Khulshi',
      likes: 23,
      negotiable: false,
      description: 'Sturdy desk, 4 years old but well maintained. Pickup only.',
    ),
    MarketItem(
      id: 'mk4',
      title: 'Sneakers — limited edition, size 42',
      price: 9200,
      condition: 'New',
      category: 'Fashion',
      sellerId: 'u13',
      image: _img[3],
      location: 'Dhaka · Gulshan',
      likes: 210,
      description: 'Bought wrong size online, never worn. Tags attached.',
    ),
    MarketItem(
      id: 'mk5',
      title: 'Mechanical keyboard — hot-swappable',
      price: 5400,
      condition: 'Like new',
      category: 'Electronics',
      sellerId: 'u02',
      image: _img[4],
      location: 'Dhaka · Mirpur',
      likes: 64,
      description: 'Gasket mount, south-facing RGB. Brown switches installed, extra reds included.',
    ),
    MarketItem(
      id: 'mk6',
      title: 'Acoustic guitar with bag',
      price: 7900,
      condition: 'Used',
      category: 'Hobbies',
      sellerId: 'u07',
      image: _img[5],
      location: 'Sylhet · Zindabazar',
      likes: 45,
      description: 'Great starter guitar, fresh strings. Sounds warm and bright.',
    ),
    MarketItem(
      id: 'mk7',
      title: 'Gaming chair — ergonomic, lumbar support',
      price: 12800,
      condition: 'Like new',
      category: 'Furniture',
      sellerId: 'u05',
      image: _img[6],
      location: 'Kolkata · Park Street',
      likes: 51,
    ),
    MarketItem(
      id: 'mk8',
      title: 'Camera drone 4K — 2 batteries',
      price: 32000,
      condition: 'Used',
      category: 'Electronics',
      sellerId: 'u10',
      image: _img[7],
      location: 'Dhaka · Uttara',
      likes: 178,
      negotiable: false,
    ),
    MarketItem(
      id: 'mk9',
      title: 'Book bundle — Bengali literature classics',
      price: 1200,
      condition: 'Used',
      category: 'Books',
      sellerId: 'u09',
      image: _img[8],
      location: 'Dhaka · TSC',
      likes: 39,
      description: '12 novels incl. Rabindranath, Nazrul, Manik Bandopadhyay. Light pencil marks.',
    ),
  ];

  static const marketCategories = [
    'All',
    'Electronics',
    'Fashion',
    'Furniture',
    'Hobbies',
    'Books',
  ];

  // ------------------------------------------------------------------- Events
  static final events = [
    RzEvent(
      id: 'ev1',
      title: 'FLAREX KING Creator Meetup — Dhaka',
      hostId: 'u03',
      venue: 'Gulshan Society Rooftop, Dhaka',
      dateLabel: 'Sat, Oct 4',
      timeLabel: '5:00 PM',
      going: 342,
      free: true,
      category: 'Meetup',
      cover: _img[9],
      description:
          'An evening with 300+ creators — panels on growth, gear swap table, and live podcast recording. Free entry, RSVP required.',
    ),
    RzEvent(
      id: 'ev2',
      title: 'Indie Music Night ft. local bands',
      hostId: 'u07',
      venue: 'TSC Auditorium, Dhaka University',
      dateLabel: 'Fri, Oct 10',
      timeLabel: '7:30 PM',
      going: 890,
      free: false,
      price: 500,
      category: 'Music',
      cover: _img[10],
      description: 'Four indie bands, one stage. Food stalls from 6 PM.',
    ),
    RzEvent(
      id: 'ev3',
      title: 'Photography walk — Old Dhaka heritage',
      hostId: 'u08',
      venue: 'Bahadur Shah Park, Old Dhaka',
      dateLabel: 'Sun, Sep 28',
      timeLabel: '6:30 AM',
      going: 126,
      free: true,
      category: 'Photography',
      cover: _img[11],
      description:
          'Golden-hour heritage walk. Any camera welcome — phones included. Ends with breakfast + photo review.',
    ),
    RzEvent(
      id: 'ev4',
      title: 'Startup pitch night — audience vote',
      hostId: 'u02',
      venue: 'Online · FLAREX KING Live',
      dateLabel: 'Wed, Oct 1',
      timeLabel: '8:00 PM',
      going: 2310,
      online: true,
      free: true,
      category: 'Business',
      cover: _img[0],
      description: 'Eight startups, five minutes each. You vote for the winner.',
    ),
    RzEvent(
      id: 'ev5',
      title: 'Book club: Bengali sci-fi special',
      hostId: 'u09',
      venue: 'Coffee Adda, Banani',
      dateLabel: 'Thu, Oct 9',
      timeLabel: '6:00 PM',
      going: 45,
      free: true,
      category: 'Books',
      cover: _img[1],
    ),
  ];

  static final fundraisers = [
    Fundraiser(
      id: 'fr1',
      title: 'Flood relief for Sylhet families',
      org: 'FLAREX KING Cares x Red Crescent',
      raised: 1245000,
      goal: 2000000,
      donors: 8432,
      cover: _img[2],
      category: 'Relief',
    ),
    Fundraiser(
      id: 'fr2',
      title: 'Laptops for rural school computer lab',
      org: 'Shikho Foundation',
      raised: 310000,
      goal: 800000,
      donors: 1204,
      cover: _img[3],
      category: 'Education',
    ),
    Fundraiser(
      id: 'fr3',
      title: 'Street animal winter shelter',
      org: 'PawPrints Dhaka',
      raised: 89500,
      goal: 150000,
      donors: 671,
      cover: _img[4],
      category: 'Animals',
    ),
  ];

  // -------------------------------------------------------------------- Music
  static List<MusicTrack> get musicTracks => [
        const MusicTrack(
          id: 'mu1',
          title: 'Dhaka Nights',
          artist: 'Aurthohin Beats',
          uses: 128400,
          trending: true,
          secs: 35,
          asset: 'music/track_01_neon_drive.wav',
          waves: [0.2, 0.5, 0.8, 0.4, 0.9, 0.6, 0.3, 0.7, 0.95, 0.5, 0.4, 0.8, 0.35, 0.65, 0.9, 0.45],
        ),
        const MusicTrack(
          id: 'mu2',
          title: 'Lo-fi Adda',
          artist: 'Chai Beats',
          uses: 88210,
          trending: true,
          secs: 47,
          asset: 'music/track_02_mumbai_nights.wav',
          waves: [0.4, 0.35, 0.5, 0.45, 0.6, 0.4, 0.55, 0.5, 0.45, 0.6, 0.4, 0.5, 0.45, 0.55, 0.4, 0.5],
        ),
        const MusicTrack(
          id: 'mu3',
          title: 'Brishti Hote Chai',
          artist: 'Nodi Rhymes',
          uses: 64120,
          secs: 40,
          asset: 'music/track_09_rainy_lofi.wav',
          waves: [0.7, 0.3, 0.85, 0.4, 0.6, 0.95, 0.35, 0.75, 0.5, 0.9, 0.45, 0.7, 0.3, 0.8, 0.55, 0.65],
        ),
        const MusicTrack(
          id: 'mu4',
          title: 'Cricket Fever Anthem',
          artist: 'Stadium Crew',
          uses: 201900,
          trending: true,
          secs: 30,
          asset: 'music/track_05_stadium_anthem.wav',
          waves: [0.9, 0.6, 0.95, 0.7, 0.85, 0.5, 0.9, 0.75, 0.95, 0.6, 0.85, 0.7, 0.9, 0.65, 0.8, 0.95],
        ),
        const MusicTrack(
          id: 'mu5',
          title: 'Campus Diary (slowed)',
          artist: 'Notebook Tapes',
          uses: 42870,
          secs: 40,
          asset: 'music/track_04_chandni_melody.wav',
          waves: [0.3, 0.45, 0.35, 0.55, 0.4, 0.3, 0.5, 0.42, 0.38, 0.5, 0.35, 0.45, 0.4, 0.52, 0.36, 0.48],
        ),
        const MusicTrack(
          id: 'mu6',
          title: 'Wedding Season Bhangra',
          artist: 'DJ Biye',
          uses: 156300,
          trending: true,
          secs: 38,
          asset: 'music/track_07_desi_bass.wav',
          waves: [0.8, 0.9, 0.7, 0.95, 0.8, 0.9, 0.75, 0.85, 0.9, 0.7, 0.95, 0.8, 0.85, 0.9, 0.75, 0.9],
        ),
        const MusicTrack(
          id: 'mu7',
          title: 'Rainy Window ASMR',
          artist: 'Ambient BD',
          uses: 22100,
          secs: 38,
          asset: 'music/track_10_rainy_asmr.wav',
          waves: [0.2, 0.3, 0.25, 0.35, 0.22, 0.3, 0.28, 0.33, 0.25, 0.3, 0.24, 0.32, 0.26, 0.3, 0.28, 0.3],
        ),
        const MusicTrack(
          id: 'mu8',
          title: 'Metro Ride Synthwave',
          artist: 'MRT Lines',
          uses: 38440,
          secs: 37,
          asset: 'music/track_06_retro_radio.wav',
          waves: [0.5, 0.7, 0.55, 0.8, 0.6, 0.75, 0.5, 0.7, 0.65, 0.8, 0.55, 0.7, 0.6, 0.75, 0.5, 0.7],
        ),
        const MusicTrack(
          id: 'mu9',
          title: 'Dhoom Beat',
          artist: 'Trap Adda',
          uses: 76500,
          trending: true,
          secs: 27,
          asset: 'music/track_03_dhoom_beat.wav',
          waves: [0.6, 0.95, 0.4, 0.9, 0.55, 0.85, 0.35, 0.95, 0.6, 0.8, 0.45, 0.9, 0.5, 0.85, 0.4, 0.95],
        ),
        const MusicTrack(
          id: 'mu10',
          title: 'Cloud Chill',
          artist: 'Skyroom',
          uses: 31050,
          secs: 50,
          asset: 'music/track_08_cloud_chill.wav',
          waves: [0.3, 0.4, 0.3, 0.5, 0.35, 0.45, 0.3, 0.4, 0.32, 0.48, 0.36, 0.42, 0.3, 0.46, 0.34, 0.4],
        ),
      ];

  // -------------------------------------------------------------- Collections
  static final collections = [
    SavedCollection(
      id: 'col1',
      name: '🎥 Reel ideas',
      count: 24,
      covers: [_img[5], _img[6], _img[7]],
    ),
    SavedCollection(
      id: 'col2',
      name: '🍛 Recipes to try',
      count: 11,
      covers: [_img[8], _img[9], _img[10]],
    ),
    SavedCollection(
      id: 'col3',
      name: '✈️ Travel inspo',
      count: 37,
      covers: [_img[11], _img[0], _img[1]],
    ),
    SavedCollection(
      id: 'col4',
      name: '🛍️ Wishlist',
      count: 8,
      covers: [_img[2], _img[3]],
    ),
  ];

  // ---------------------------------------------------------------- DM notes
  static const notes = [
    DmNote('u02', 'new reel drops 8pm 🎬', minutesAgo: 22),
    DmNote('u05', 'bhai ekta call dibi?', minutesAgo: 51),
    DmNote('u07', 'cha khawbo? ☕', minutesAgo: 5),
    DmNote('u13', 'exam over!! 🎉', minutesAgo: 130),
  ];

  // ------------------------------------------------------------- Scheduled
  static final scheduled = [
    ScheduledPost(
      id: 'sp1',
      kind: 'Reel',
      caption: 'POV: you finally understand riverpn 🧵 #devlife #flutter',
      image: _img[4],
      publishAt: 'Tomorrow · 7:00 PM',
    ),
    ScheduledPost(
      id: 'sp2',
      kind: 'Post',
      caption: 'Behind the scenes of tomorrow\u2019s studio setup 📸',
      image: _img[5],
      publishAt: 'Fri · 12:30 PM',
    ),
    ScheduledPost(
      id: 'sp3',
      kind: 'Story',
      caption: 'New video drop countdown sticker ⏰',
      image: _img[6],
      publishAt: 'Sat · 9:00 AM',
    ),
  ];

  static final drafts = [
    ScheduledPost(
      id: 'dr1',
      kind: 'Reel',
      caption: 'Things nobody tells you about freelancing (draft — need better hook)',
      image: _img[7],
      publishAt: 'Edited 2h ago',
      isDraft: true,
    ),
    ScheduledPost(
      id: 'dr2',
      kind: 'Post',
      caption: 'Coffee shop aesthetic dump ☕ #photography',
      image: _img[8],
      publishAt: 'Edited yesterday',
      isDraft: true,
    ),
  ];
}
