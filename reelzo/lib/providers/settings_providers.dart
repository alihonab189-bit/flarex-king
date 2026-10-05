import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo/demo_data.dart';

/// Privacy, security, notifications & content preferences.
/// All persisted via SharedPreferences; mirrors would live in Firestore.
final settingsProvider =
    NotifierProvider<SettingsNotifier, RzSettings>(SettingsNotifier.new);

class RzSettings {
  // Privacy
  final bool privateAccount;
  final bool showActivityStatus;
  final bool allowStoryReshares;
  final bool allowTagging; // everyone → friends → off
  final String mentionControl; // everyone / peopleYouFollow / off
  final String commentControl; // everyone / followers / off
  final bool hideStoryFromCloseFriends;

  // Security
  final bool twoFactor;
  final bool loginAlerts;

  // Notifications
  final bool notifLikes;
  final bool notifComments;
  final bool notifFollows;
  final bool notifMessages;
  final bool notifLives;
  final bool pauseAll;

  // Content & data
  final bool hiddenWords;
  final bool sensitiveContent; // allow sensitive
  final bool dataSaver;
  final bool highQualityUploads;
  final String language;

  // Accessibility
  final bool reduceMotion;
  final bool boldText;

  const RzSettings({
    this.privateAccount = false,
    this.showActivityStatus = true,
    this.allowStoryReshares = true,
    this.allowTagging = true,
    this.mentionControl = 'everyone',
    this.commentControl = 'everyone',
    this.hideStoryFromCloseFriends = false,
    this.twoFactor = false,
    this.loginAlerts = true,
    this.notifLikes = true,
    this.notifComments = true,
    this.notifFollows = true,
    this.notifMessages = true,
    this.notifLives = true,
    this.pauseAll = false,
    this.hiddenWords = false,
    this.sensitiveContent = false,
    this.dataSaver = false,
    this.highQualityUploads = true,
    this.language = 'English',
    this.reduceMotion = false,
    this.boldText = false,
  });

  RzSettings copyWith({
    bool? privateAccount,
    bool? showActivityStatus,
    bool? allowStoryReshares,
    bool? allowTagging,
    String? mentionControl,
    String? commentControl,
    bool? hideStoryFromCloseFriends,
    bool? twoFactor,
    bool? loginAlerts,
    bool? notifLikes,
    bool? notifComments,
    bool? notifFollows,
    bool? notifMessages,
    bool? notifLives,
    bool? pauseAll,
    bool? hiddenWords,
    bool? sensitiveContent,
    bool? dataSaver,
    bool? highQualityUploads,
    String? language,
    bool? reduceMotion,
    bool? boldText,
  }) {
    return RzSettings(
      privateAccount: privateAccount ?? this.privateAccount,
      showActivityStatus: showActivityStatus ?? this.showActivityStatus,
      allowStoryReshares: allowStoryReshares ?? this.allowStoryReshares,
      allowTagging: allowTagging ?? this.allowTagging,
      mentionControl: mentionControl ?? this.mentionControl,
      commentControl: commentControl ?? this.commentControl,
      hideStoryFromCloseFriends:
          hideStoryFromCloseFriends ?? this.hideStoryFromCloseFriends,
      twoFactor: twoFactor ?? this.twoFactor,
      loginAlerts: loginAlerts ?? this.loginAlerts,
      notifLikes: notifLikes ?? this.notifLikes,
      notifComments: notifComments ?? this.notifComments,
      notifFollows: notifFollows ?? this.notifFollows,
      notifMessages: notifMessages ?? this.notifMessages,
      notifLives: notifLives ?? this.notifLives,
      pauseAll: pauseAll ?? this.pauseAll,
      hiddenWords: hiddenWords ?? this.hiddenWords,
      sensitiveContent: sensitiveContent ?? this.sensitiveContent,
      dataSaver: dataSaver ?? this.dataSaver,
      highQualityUploads: highQualityUploads ?? this.highQualityUploads,
      language: language ?? this.language,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      boldText: boldText ?? this.boldText,
    );
  }

  Map<String, Object> toMap() => {
        'privateAccount': privateAccount,
        'showActivityStatus': showActivityStatus,
        'allowStoryReshares': allowStoryReshares,
        'allowTagging': allowTagging,
        'mentionControl': mentionControl,
        'commentControl': commentControl,
        'hideStoryFromCloseFriends': hideStoryFromCloseFriends,
        'twoFactor': twoFactor,
        'loginAlerts': loginAlerts,
        'notifLikes': notifLikes,
        'notifComments': notifComments,
        'notifFollows': notifFollows,
        'notifMessages': notifMessages,
        'notifLives': notifLives,
        'pauseAll': pauseAll,
        'hiddenWords': hiddenWords,
        'sensitiveContent': sensitiveContent,
        'dataSaver': dataSaver,
        'highQualityUploads': highQualityUploads,
        'language': language,
        'reduceMotion': reduceMotion,
        'boldText': boldText,
      };
}

class SettingsNotifier extends Notifier<RzSettings> {
  @override
  RzSettings build() {
    _restore();
    return const RzSettings();
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = const RzSettings().copyWith(
        privateAccount: p.getBool('s_privateAccount'),
        showActivityStatus: p.getBool('s_showActivityStatus'),
        allowStoryReshares: p.getBool('s_allowStoryReshares'),
        allowTagging: p.getBool('s_allowTagging'),
        mentionControl: p.getString('s_mentionControl'),
        commentControl: p.getString('s_commentControl'),
        hideStoryFromCloseFriends:
            p.getBool('s_hideStoryFromCloseFriends'),
        twoFactor: p.getBool('s_twoFactor'),
        loginAlerts: p.getBool('s_loginAlerts'),
        notifLikes: p.getBool('s_notifLikes'),
        notifComments: p.getBool('s_notifComments'),
        notifFollows: p.getBool('s_notifFollows'),
        notifMessages: p.getBool('s_notifMessages'),
        notifLives: p.getBool('s_notifLives'),
        hiddenWords: p.getBool('s_hiddenWords'),
        sensitiveContent: p.getBool('s_sensitiveContent'),
        dataSaver: p.getBool('s_dataSaver'),
        highQualityUploads: p.getBool('s_highQualityUploads'),
        language: p.getString('s_language'),
        reduceMotion: p.getBool('s_reduceMotion'),
        boldText: p.getBool('s_boldText'),
        pauseAll: p.getBool('s_pauseAll'),
      );
      state = s;
    } catch (_) {}
  }

  Future<void> update(RzSettings Function(RzSettings) fn) async {
    state = fn(state);
    try {
      final p = await SharedPreferences.getInstance();
      final m = state.toMap();
      m.forEach((k, v) {
        if (v is bool) p.setBool('s_$k', v);
        if (v is String) p.setString('s_$k', v);
      });
    } catch (_) {}
  }

  /// Private / Public account — persists the pref AND syncs the live
  /// user object so profile gates (lock icon, follow-to-see) apply now.
  // v4.4.0 — data usage controls (the settings hub sheet).
  Future<void> setDataSaver(bool value) async {
    await update((s) => s.copyWith(dataSaver: value));
  }

  Future<void> setHighQualityUploads(bool value) async {
    await update((s) => s.copyWith(highQualityUploads: value));
  }

  Future<void> setPrivateAccount(bool value) async {
    await update((s) => s.copyWith(privateAccount: value));
    final i = DemoData.I.users
        .indexWhere((u) => u.id == DemoData.I.currentUserId);
    if (i >= 0) {
      DemoData.I.users[i] =
          DemoData.I.users[i].copyWith(isPrivate: value);
    }
  }
}

/// Blocked / restricted / muted accounts — REAL state (starts empty;
/// blocking via profile/post options fills it; persisted by SocialRepository).
final blockedUsersProvider = StateProvider<Set<String>>((ref) => {});
final restrictedUsersProvider = StateProvider<Set<String>>((ref) => {});
final mutedUsersProvider = StateProvider<Set<String>>((ref) => {});

/// Reports submitted (kept locally so the user sees what they reported).
final reportsProvider = StateProvider<List<Map<String, String>>>((ref) => []);

/// Hidden words list — enforced by comment rendering (comments containing
/// these words are hidden unless they are your own).
final hiddenWordsProvider = StateProvider<List<String>>(
    (ref) => ['scam', 'crypto giveaway', 'follow4follow']);

/// REAL login activity — only the actual device session of this install.
final loginActivityProvider = Provider<List<Map<String, String>>>((ref) => [
      {
        'device': 'This device · FLAREX KING Android',
        'location': 'This device',
        'time': 'Active now',
      },
    ]);

/// FLAREX KING coins — REAL persisted balance (gifts deduct, top-ups add).
final coinsProvider =
    NotifierProvider<CoinsNotifier, int>(CoinsNotifier.new);

class CoinsNotifier extends Notifier<int> {
  static const _key = 'rz_coins';

  @override
  int build() {
    _restore();
    return 250; // starter balance for a fresh install
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getInt(_key);
      if (v != null) state = v;
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_key, state);
    } catch (_) {}
  }

  void add(int amount, String reason) {
    if (amount <= 0) return;
    state += amount;
    _ledger('topup', amount, reason);
    _save();
  }

  bool spend(int amount, String reason) {
    if (amount <= 0) return true;
    if (state < amount) return false;
    state -= amount;
    _ledger('gift', -amount, reason);
    _save();
    return true;
  }

  void _ledger(String type, int amount, String reason) {
    DemoData.I.coinLedger.insert(0, {
      'type': type,
      'amount': amount,
      'reason': reason,
      'at': DateTime.now().toIso8601String(),
    });
    if (DemoData.I.coinLedger.length > 300) {
      DemoData.I.coinLedger.removeLast();
    }
  }
}

/// Stories from these users are hidden from the tray (mute story).
final mutedStoryUsersProvider = StateProvider<Set<String>>((ref) => {
      ..._stringSet('rz_muted_stories'),
    });

Set<String> _stringSet(String key) {
  // Synchronous restore is impossible with SharedPreferences; the async
  // bootstrap in main() fills it via restoreStringSet(). Starts empty.
  return _preloaded[key] ?? {};
}

final _preloaded = <String, Set<String>>{};

/// Pause-all-feeds (Wellness "Take a break") — persisted, enforced by the
/// home screen (shows a paused panel instead of the feed when true).
final pauseFeedsProvider =
    NotifierProvider<PauseFeedsNotifier, bool>(PauseFeedsNotifier.new);

class PauseFeedsNotifier extends Notifier<bool> {
  static const _key = 'rz_pause_feeds';

  @override
  bool build() {
    _restore();
    return false;
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = p.getBool(_key) ?? false;
    } catch (_) {}
  }

  Future<void> set(bool value) async {
    state = value;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_key, value);
    } catch (_) {}
  }

  /// Auto-resume after [minutes].
  void pauseFor(int minutes) {
    set(true);
    Future.delayed(Duration(minutes: minutes), () => set(false));
  }
}

/// Followed hashtags — synchronous cache read by the feed repository.
final Set<String> followedTagsCache = {};

/// Pre-load persisted string sets before the UI builds (called in main).
Future<void> preloadStringSets() async {
  try {
    final p = await SharedPreferences.getInstance();
    _preloaded['rz_muted_stories'] =
        (p.getStringList('rz_muted_stories') ?? const []).toSet();
    followedTagsCache
      ..clear()
      ..addAll(p.getStringList('rz_followed_tags') ?? const []);
  } catch (_) {}
}

Future<void> persistStringSet(String key, Set<String> value) async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(key, value.toList());
  } catch (_) {}
}
