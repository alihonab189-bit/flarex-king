/// Reelzo user account model — covers personal / creator / business types,
/// privacy, verification, pronouns, links & professional flags.
class RzUser {
  final String id;
  final String username;
  final String name;
  final String avatar; // asset path or network url
  final String bio;
  final List<String> links;
  final String pronouns;
  final bool verified;
  final AccountType accountType;
  final bool isPrivate;
  final bool isCloseFriend; // close-friends flag relative to current user
  final bool isFollowing; // current user follows this account
  final bool isFavorite;
  final int followers;
  final int following;
  final int postsCount;
  final bool isOnline;
  final String category; // creator/business category label
  final String email; // account contact (local profile)
  final String phone;
  final String birthday;

  const RzUser({
    required this.id,
    required this.username,
    required this.name,
    required this.avatar,
    this.bio = '',
    this.email = '',
    this.phone = '',
    this.birthday = '',
    this.links = const [],
    this.pronouns = '',
    this.verified = false,
    this.accountType = AccountType.personal,
    this.isPrivate = false,
    this.isCloseFriend = false,
    this.isFollowing = false,
    this.isFavorite = false,
    this.followers = 0,
    this.following = 0,
    this.postsCount = 0,
    this.isOnline = false,
    this.category = '',
  });

  bool get isProfessional =>
      accountType == AccountType.creator || accountType == AccountType.business;

  String get handle => '@$username';

  RzUser copyWith({
    String? id,
    String? username,
    String? name,
    String? avatar,
    String? bio,
    String? email,
    String? phone,
    String? birthday,
    List<String>? links,
    String? pronouns,
    bool? verified,
    AccountType? accountType,
    bool? isPrivate,
    bool? isCloseFriend,
    bool? isFollowing,
    bool? isFavorite,
    int? followers,
    int? following,
    int? postsCount,
    bool? isOnline,
    String? category,
  }) {
    return RzUser(
      id: id ?? this.id,
      username: username ?? this.username,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      bio: bio ?? this.bio,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      birthday: birthday ?? this.birthday,
      links: links ?? this.links,
      pronouns: pronouns ?? this.pronouns,
      verified: verified ?? this.verified,
      accountType: accountType ?? this.accountType,
      isPrivate: isPrivate ?? this.isPrivate,
      isCloseFriend: isCloseFriend ?? this.isCloseFriend,
      isFollowing: isFollowing ?? this.isFollowing,
      isFavorite: isFavorite ?? this.isFavorite,
      followers: followers ?? this.followers,
      following: following ?? this.following,
      postsCount: postsCount ?? this.postsCount,
      isOnline: isOnline ?? this.isOnline,
      category: category ?? this.category,
    );
  }

  factory RzUser.fromJson(Map<String, dynamic> j) => RzUser(
        id: j['id'] as String,
        username: j['username'] as String,
        name: j['name'] as String,
        avatar: j['avatar'] as String,
        bio: j['bio'] as String? ?? '',
        email: j['email'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        birthday: j['birthday'] as String? ?? '',
        links: (j['links'] as List?)?.cast<String>() ?? const [],
        pronouns: j['pronouns'] as String? ?? '',
        verified: j['verified'] as bool? ?? false,
        accountType: AccountType.values.firstWhere(
          (e) => e.name == (j['accountType'] as String?),
          orElse: () => AccountType.personal,
        ),
        isPrivate: j['isPrivate'] as bool? ?? false,
        isCloseFriend: j['isCloseFriend'] as bool? ?? false,
        isFollowing: j['isFollowing'] as bool? ?? false,
        isFavorite: j['isFavorite'] as bool? ?? false,
        followers: j['followers'] as int? ?? 0,
        following: j['following'] as int? ?? 0,
        postsCount: j['postsCount'] as int? ?? 0,
        isOnline: j['isOnline'] as bool? ?? false,
        category: j['category'] as String? ?? '',
      );
}

enum AccountType { personal, creator, business }
