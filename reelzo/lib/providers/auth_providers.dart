import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo/demo_data.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/content_repository.dart';
import '../data/repositories/chat_repository.dart';
import '../data/repositories/live_repository.dart';
import '../data/repositories/notification_repository.dart';
import '../models/user_model.dart';
import 'sync_bridge.dart' show datasetBumper;

// ── Repository singletons ──────────────────────────────────────────────
final authRepoProvider =
    Provider<AuthRepository>((ref) => AuthRepositoryImpl(ref));
final contentRepoProvider =
    Provider<ContentRepository>((ref) => ContentRepositoryImpl(ref));
final socialRepoProvider = Provider<SocialRepository>((ref) => SocialRepository(ref));
final chatRepoProvider = Provider<ChatRepository>((ref) => ChatRepositoryImpl(ref));
final liveRepoProvider = Provider<LiveRepository>((ref) => LiveRepository(ref));
final notifRepoProvider =
    Provider<NotificationRepository>((ref) => NotificationRepository(ref));
final storiesRepoProvider = Provider<StoriesRepository>((ref) => StoriesRepository(ref));

// ── Auth session ───────────────────────────────────────────────────────
final sessionProvider =
    AsyncNotifierProvider<SessionNotifier, RzUser?>(SessionNotifier.new);

class SessionNotifier extends AsyncNotifier<RzUser?> {
  @override
  Future<RzUser?> build() async {
    await DemoData.I.load();
    return ref.read(authRepoProvider).restoreSession();
  }

  /// Hot-swap the session after a successful login/signup flow
  /// (used by the auth screens so the router reacts instantly).
  void adopt(RzUser? u) => state = AsyncData(u);

  Future<void> loginWithEmail(String email, String password) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
        () => ref.read(authRepoProvider).loginWithEmail(email, password));
  }

  Future<void> loginWithPhone(String phone, String otp) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
        () => ref.read(authRepoProvider).loginWithPhone(phone, otp));
  }

  Future<void> loginWithOAuth(OAuthProvider provider) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
        () => ref.read(authRepoProvider).loginWithOAuth(provider));
  }

  Future<void> signup({
    required String name,
    required String username,
    required String email,
    required String password,
    String? referralCode,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(authRepoProvider).signup(
          name: name,
          username: username,
          email: email,
          password: password,
          referralCode: referralCode,
        ));
  }

  Future<void> logout() async {
    await ref.read(authRepoProvider).logout();
    state = const AsyncData(null);
  }

  Future<void> switchAccount(String userId) async {
    // v4.7.1 — the repo returns the freshly loaded profile; the world was
    // already re-adopted (DemoData) inside _loadMeOrBootstrap.
    final me = await ref.read(authRepoProvider).switchAccount(userId);
    state = AsyncData(me);
    ref.read(usersVersionProvider.notifier).state++;
  }

  Future<void> setAccountType(AccountType t) async {
    await ref.read(authRepoProvider).updateAccountType(t);
    state = AsyncData(DemoData.I.me);
  }

  Future<void> setPrivate(bool v) async {
    await ref.read(authRepoProvider).setPrivate(v);
    state = AsyncData(DemoData.I.me);
  }

  RzUser? get user => state.valueOrNull;
}

/// Current user stream for UI.
/// Reactive to profile edits: also watches [usersVersionProvider] so the
/// profile screen reflects new name/bio/avatar IMMEDIATELY after saving
/// (the session snapshot alone stays stale until next login).
final meProvider = Provider<RzUser>((ref) {
  ref.watch(usersVersionProvider);
  final s = ref.watch(sessionProvider);
  final id = s.valueOrNull?.id ?? DemoData.I.currentUserId;
  return DemoData.I.userById(id);
});

// ── Global bootstrap (loads data + restores the REAL session) ─────────
final bootstrapProvider = FutureProvider<void>((ref) async {
  // RzSync merges → bump every family lookup (user cards, dots, counts).
  datasetBumper = () => ref.read(usersVersionProvider.notifier).state++;
  await DemoData.I.load();
  await ref.watch(sessionProvider.future);
});

/// Bumped on any dataset mutation that family lookups should react to
/// (presence flips, follow edits). Watched by userByIdProvider.
final usersVersionProvider = StateProvider<int>((ref) => 0);

/// User lookup by id (reactive: rebuilds on dataset edits and on the
/// realtime engine's presence ticks so online dots stay live).
final userByIdProvider = Provider.family<RzUser, String>((ref, id) {
  ref.watch(usersVersionProvider);
  return DemoData.I.userById(id);
});
