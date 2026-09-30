import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo/demo_data.dart';
import '../models/live_model.dart';
import 'auth_providers.dart';
import 'creator_providers.dart' show monetizationProvider;
import 'settings_providers.dart' show coinsProvider;

/// Live now grid.
final liveNowProvider =
    NotifierProvider<LiveNowNotifier, List<LiveSession>>(LiveNowNotifier.new);

class LiveNowNotifier extends Notifier<List<LiveSession>> {
  @override
  List<LiveSession> build() => ref.read(liveRepoProvider).liveNow();

  void refresh() => state = ref.read(liveRepoProvider).liveNow();
}

final liveReplaysProvider =
    Provider<List<LiveSession>>((ref) => ref.read(liveRepoProvider).replays());

/// A joined live room: session + live viewer count + comment feed.
final liveRoomProvider = NotifierProviderFamily<LiveRoomNotifier,
    LiveRoomState, String>(LiveRoomNotifier.new);

class LiveRoomState {
  final LiveSession session;
  final int viewers;
  final List<LiveComment> comments;
  final int hearts;

  const LiveRoomState({
    required this.session,
    required this.viewers,
    required this.comments,
    required this.hearts,
  });

  LiveRoomState copyWith({
    LiveSession? session,
    int? viewers,
    List<LiveComment>? comments,
    int? hearts,
  }) =>
      LiveRoomState(
        session: session ?? this.session,
        viewers: viewers ?? this.viewers,
        comments: comments ?? this.comments,
        hearts: hearts ?? this.hearts,
      );
}

class LiveRoomNotifier extends FamilyNotifier<LiveRoomState, String> {
  Timer? _ambient;
  final _rng = Random();
  StreamSubscription? _viewSub;

  @override
  LiveRoomState build(String arg) {
    final session = ref.read(liveRepoProvider).sessionById(arg);
    ref.onDispose(() {
      _ambient?.cancel();
      _viewSub?.cancel();
    });
    return LiveRoomState(
      session: session,
      viewers: session.viewers,
      comments: [...session.comments],
      hearts: session.totalHearts,
    );
  }

  void startAmbient() {
    _ambient?.cancel();
    _ambient = Timer.periodic(const Duration(milliseconds: 2400), (t) {
      final users = DemoData.I.users;
      const texts = [
        'this stream is so smooth 🔥',
        'hii from Delhi!!',
        '😍😍',
        'play the trending audio pls',
        'who else here from reels?',
        'say hi to me!! 👋',
        'first time in a live, wow',
        'the guests are hilarious 😂',
        'greetings from Dubai ✨',
        'welcome new followers 💜',
      ];
      state = state.copyWith(
        comments: [
          ...state.comments,
          LiveComment(
            userId: users[_rng.nextInt(users.length)].id,
            text: texts[_rng.nextInt(texts.length)],
          ),
        ],
        viewers: state.viewers + _rng.nextInt(9) - 3,
        hearts: state.hearts + _rng.nextInt(14),
      );
      // keep list bounded
      if (state.comments.length > 60) {
        state = state.copyWith(
            comments: state.comments.sublist(state.comments.length - 40));
      }
    });
  }

  void sendComment(String text) {
    state = state.copyWith(comments: [
      ...state.comments,
      LiveComment(
          userId: DemoData.I.currentUserId, text: text, isHost: false),
    ]);
  }

  void sendHeart() {
    state = state.copyWith(hearts: state.hearts + 1);
    ref.read(liveRepoProvider).sendHeart(arg);
  }

  /// REAL gift economy: 1) spend coins (false → insufficient — the UI
  /// shows a top-up prompt), 2) persist via the repo (adds to the
  /// session's giftEarnings), 3) credit the HOST wallet (coins → ₹ at
  /// ₹0.10 per coin) so the monetization screen updates live.
  bool sendGift(String gift, {required int coins}) {
    final spent =
        ref.read(coinsProvider.notifier).spend(coins, 'Gift: $gift');
    if (!spent) return false;
    ref.read(liveRepoProvider).sendGift(arg, gift, coins: coins);
    ref
        .read(monetizationProvider.notifier)
        .addEarning('Live Gifts', coins * 0.10);
    state = state.copyWith(comments: [
      ...state.comments,
      LiveComment(userId: DemoData.I.currentUserId, text: 'sent a $gift 🎁'),
    ]);
    return true;
  }

  /// Viewer asks to join the stage (session.allowGuests). Returns false
  /// when guests are locked or the viewer is already on stage.
  bool requestGuest() =>
      addGuest(DemoData.I.currentUserId);

  /// Adds [userId] to the stage (viewer request OR host invite) and
  /// persists on the DemoData session entry, then refreshes.
  bool addGuest(String userId) {
    final s = ref.read(liveRepoProvider).sessionById(arg);
    if (!s.allowGuests || s.guestIds.contains(userId)) return false;
    final i = DemoData.I.lives.indexWhere((l) => l.id == arg);
    if (i >= 0) {
      final l = DemoData.I.lives[i];
      DemoData.I.lives[i] = l.copyWith(guestIds: [...l.guestIds, userId]);
    }
    refresh();
    ref.read(liveNowProvider.notifier).refresh();
    return true;
  }

  /// Host promotes a viewer to moderator (can pin/remove comments).
  bool addModerator(String userId) {
    final i = DemoData.I.lives.indexWhere((l) => l.id == arg);
    if (i < 0) return false;
    final l = DemoData.I.lives[i];
    if (l.moderatorIds.contains(userId)) return false;
    DemoData.I.lives[i] =
        l.copyWith(moderatorIds: [...l.moderatorIds, userId]);
    refresh();
    return true;
  }

  void endLive() {
    ref.read(liveRepoProvider).endLive(arg);
    final fresh = ref.read(liveRepoProvider).sessionById(arg);
    state = state.copyWith(session: fresh);
    // Drop the ended session from the live-now grid.
    ref.read(liveNowProvider.notifier).refresh();
  }

  /// Re-read session from repo (used after host moderation actions).
  void refresh() {
    final fresh = ref.read(liveRepoProvider).sessionById(arg);
    state = state.copyWith(session: fresh);
  }
}
