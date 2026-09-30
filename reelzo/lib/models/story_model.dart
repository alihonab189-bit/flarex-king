/// Stories: photo/video/text + interactive stickers, close-friends privacy,
/// archive & highlights.
class StoryGroup {
  final String userId;
  final List<StoryItem> items;
  final bool allSeen;
  final bool closeFriendsOnly;

  const StoryGroup({
    required this.userId,
    required this.items,
    this.allSeen = false,
    this.closeFriendsOnly = false,
  });

  bool get hasUnseen => items.any((s) => !s.seen);

  StoryGroup copyWith({
    String? userId,
    List<StoryItem>? items,
    bool? allSeen,
    bool? closeFriendsOnly,
  }) {
    return StoryGroup(
      userId: userId ?? this.userId,
      items: items ?? this.items,
      allSeen: allSeen ?? this.allSeen,
      closeFriendsOnly: closeFriendsOnly ?? this.closeFriendsOnly,
    );
  }
}

class StoryItem {
  final String id;
  final StoryType type;
  final String? media; // image asset for photo stories
  final String? text; // text stories
  final ColorToken color; // background token for text stories
  final String? music;
  final String? audioPath; // REAL audio file behind [music] (user uploads)
  final int minutesAgo;
  final bool seen;
  final int views; // story view count (own stories)
  final bool archived;
  final List<String> viewers; // ids of users who saw it (real, once each)
  final List<StorySticker> stickers;

  const StoryItem({
    required this.id,
    required this.type,
    this.media,
    this.text,
    this.color = ColorToken.violet,
    this.music,
    this.audioPath,
    this.minutesAgo = 0,
    this.seen = false,
    this.views = 0,
    this.archived = false,
    this.viewers = const [],
    this.stickers = const [],
  });

  StoryItem copyWith({
    String? id,
    StoryType? type,
    String? media,
    String? text,
    ColorToken? color,
    String? music,
    int? minutesAgo,
    bool? seen,
    int? views,
    bool? archived,
    List<String>? viewers,
    List<StorySticker>? stickers,
    String? audioPath,
  }) {
    return StoryItem(
      id: id ?? this.id,
      type: type ?? this.type,
      media: media ?? this.media,
      text: text ?? this.text,
      color: color ?? this.color,
      music: music ?? this.music,
      audioPath: audioPath ?? this.audioPath,
      minutesAgo: minutesAgo ?? this.minutesAgo,
      seen: seen ?? this.seen,
      views: views ?? this.views,
      archived: archived ?? this.archived,
      viewers: viewers ?? this.viewers,
      stickers: stickers ?? this.stickers,
    );
  }
}

enum StoryType { photo, video, text }

enum ColorToken { violet, pink, amber, ocean, forest, midnight }

class StorySticker {
  final StoryStickerType type;
  final String question;
  final List<String> options; // poll/quiz options
  final Map<String, int> votes; // option → count
  final int sliderValue; // emoji slider 0-100
  final String emoji;
  final DateTime? countdownEnds;
  final String link; // link sticker
  final String location;
  final String mention;

  const StorySticker({
    required this.type,
    this.question = '',
    this.options = const [],
    this.votes = const {},
    this.sliderValue = 50,
    this.emoji = '🔥',
    this.countdownEnds,
    this.link = '',
    this.location = '',
    this.mention = '',
  });
}

enum StoryStickerType {
  poll,
  quiz,
  question, // question box ("Ask me anything")
  emojiSlider,
  countdown,
  link,
  location,
  mention,
  addYours,
  gif,
}

class Highlight {
  final String id;
  final String userId;
  final String title;
  final String cover;
  final List<String> itemIds; // story ids included in this highlight

  const Highlight({
    required this.id,
    required this.userId,
    required this.title,
    required this.cover,
    this.itemIds = const [],
  });
}
