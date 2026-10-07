import 'dart:async';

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
  List<LiveSession> build() {
    // v4.6.2 CROSS-USER VISIBILITY: the live grid built ONCE and never
    // heard the mesh — a live started on ANOTHER device never appeared
    // here until a full app restart (this screen had no refresh hook
    // either). Watching the dataset version makes remote lives appear
    // the moment the network lands them, and ended lives drop into
    // replays live.
    ref.watch(usersVersionProvider);
    return ref.read(liveRepoProvider).liveNow();
  }

  void refresh() => state = ref.read(liveRepoProvider).liveNow();
}

final liveReplaysProvider = Provider<List<LiveSession>>((ref) {
  // v4.6.2: reactive to mesh merges — replays published on another
  // device show up without a cold restart.
  ref.watch(usersVersionProvider);
  return ref.read(liveRepoProvider).replays();
});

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
  StreamSubscription<LiveComment>? _commentSub;
  StreamSubscription<int>? _heartSub;
  StreamSubscription<LiveSession>? _sessionSub;
  bool _isHost = false;
  int _lastGiftSeen = 0;

  @override
  LiveRoomState build(String arg) {
    final repo = ref.read(liveRepoProvider);
    final session = repo.sessionById(arg);
    _isHost = session.hostId == DemoData.I.currentUserId;
    _lastGiftSeen = session.giftEarnings;
    ref.onDispose(() {
      _commentSub?.cancel();
      _heartSub?.cancel();
      _sessionSub?.cancel();
      // REAL presence: leaving the room decrements the shared counter.
      if (!_isHost) repo.viewerLeft(arg);
    });

    // REAL presence: joining the room increments the SAME counter every
    // other viewer uses — the count is the network's truth.
    if (!_isHost) repo.viewerJoined(arg);

    // REAL remote comments — every device's comments arrive via the cloud
    // node (my own are already shown optimistically and deduped).
    _commentSub = repo.commentStream(arg).listen((c) {
      final next = [...state.comments, c];
      state = state.copyWith(
          comments: next.length > 80 ? next.sublist(next.length - 60) : next);
    });

    // REAL hearts — atomic increments from every device land here.
    _heartSub = repo.heartStream(arg).listen((_) {
      state = state.copyWith(hearts: state.hearts + 1);
    });

    // REAL viewers / gift economy — the shared session node is the source
    // of truth. Host credits its wallet when gifts arrive remotely.
    _sessionSub = repo.sessionStream(arg).listen((s) {
      state = state.copyWith(
          session: s, viewers: s.viewers, hearts: s.totalHearts);
      if (_isHost && s.giftEarnings > _lastGiftSeen) {
        final delta = s.giftEarnings - _lastGiftSeen;
        _lastGiftSeen = s.giftEarnings;
        ref
            .read(monetizationProvider.notifier)
            .addEarning('Live Gifts', delta * 0.10);
      } else if (s.giftEarnings != _lastGiftSeen) {
        _lastGiftSeen = s.giftEarnings;
      }
    });

    return LiveRoomState(
      session: session,
      viewers: session.viewers,
      comments: [...session.comments],
      hearts: session.totalHearts,
    );
  }

  /// Optimistic local render + real cloud fan-out (via the repo).
  void sendComment(String text) =>
      ref.read(liveRepoProvider).sendComment(arg, text);

  /// Local burst + real atomic cloud increment (via the repo).
  void sendHeart() => ref.read(liveRepoProvider).sendHeart(arg);

  /// REAL gift economy: 1) spend MY coins (false → insufficient — the UI
  /// shows a top-up prompt), 2) the repo increments the session's shared
  /// giftEarnings on the cloud node, 3) the HOST device hears the change
  /// and credits ITS wallet. Sending a gift never credits my own wallet
  /// unless I am the host of this live.
  bool sendGift(String gift, {required int coins}) {
    final spent =
        ref.read(coinsProvider.notifier).spend(coins, 'Gift: $gift');
    if (!spent) return false;
    ref.read(liveRepoProvider).sendGift(arg, gift, coins: coins);
    state = state.copyWith(comments: [
      ...state.comments,
      LiveComment(
          userId: DemoData.I.currentUserId,
          text: 'sent a $gift 🎁',
          isHost: false),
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


/// v4.4.0 — REAL heart pulses for the floating-hearts overlay. Emits on
/// every actual heart tap (local + remote echo) — the old overlay ran on
/// a fake Stream.periodic regardless of anyone tapping.
final liveHeartPulseProvider = StreamProvider.family
    .autoDispose<int, String>((ref, sessionId) {
  return ref.read(liveRepoProvider).heartStream(sessionId);
});
