import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/demo/demo_data.dart';
import '../data/demo/demo_social.dart';
import '../data/services/rz_node_db.dart';
import '../data/services/rz_paths.dart';
import '../data/services/rz_sync.dart';
import '../models/message_model.dart';
import 'auth_providers.dart';

/// Chat inbox (main list).
final chatListProvider =
    NotifierProvider<ChatListNotifier, List<Conversation>>(ChatListNotifier.new);

class ChatListNotifier extends Notifier<List<Conversation>> {
  Timer? _t;

  @override
  List<Conversation> build() {
    ref.onDispose(() => _t?.cancel());
    // Realtime inbox poll — picks up incoming DMs, status changes and
    // reorders the list. Diff guard avoids pointless rebuilds.
    _t = Timer.periodic(const Duration(milliseconds: 1200), (_) => _sync());
    return ref.read(chatRepoProvider).conversations();
  }

  void _sync() {
    if (DemoData.I.users.isEmpty) return;
    final fresh = ref.read(chatRepoProvider).conversations();
    if (_same(state, fresh)) return;
    state = fresh;
  }

  bool _same(List<Conversation> a, List<Conversation> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].unreadCount != b[i].unreadCount ||
          a[i].pinned != b[i].pinned ||
          a[i].lastMessage.id != b[i].lastMessage.id ||
          a[i].lastMessage.status != b[i].lastMessage.status) {
        return false;
      }
    }
    return true;
  }

  void refresh() => state = ref.read(chatRepoProvider).conversations();

  void togglePin(String convId) {
    final c = ref.read(chatRepoProvider).conversationById(convId);
    final i =
        DemoData.I.conversations.indexWhere((x) => x.id == convId);
    if (i >= 0) {
      DemoData.I.conversations[i] = c.copyWith(pinned: !c.pinned);
    }
    refresh();
  }

  void toggleMute(String convId) {
    // v4.4.0 FIX: mute now goes through the repository so the mutedBy
    // node is written (the old path mutated DemoData directly and the
    // merge restored the unmuted state).
    final c = ref.read(chatRepoProvider).conversationById(convId);
    ref.read(chatRepoProvider).setMuted(convId, !c.muted);
    refresh();
  }

  void delete(String convId) {
    // v4.4.0 FIX: the chat index entry is removed from the DB — the old
    // local-only delete resurrected the thread on the next snapshot.
    DemoData.I.conversations.removeWhere((c) => c.id == convId);
    if (RzSync.I.attached) {
      RzNodeDB.I.remove('${RzDbPaths.nUserChats}/${DemoData.I.currentUserId}/$convId');
    }
    refresh();
  }
}

/// Live conversation state (messages tick when repository mutates them).
final conversationProvider =
    NotifierProviderFamily<ConversationNotifier, Conversation, String>(
        ConversationNotifier.new);

class ConversationNotifier extends FamilyNotifier<Conversation, String> {
  Timer? _ticker;

  /// Content fingerprint — catches reactions, pins, edits, theme,
  /// status ticks, insertions and deletions (not just message count).
  String _fp(Conversation c) {
    final b = StringBuffer('${c.theme}|${c.pinned}|${c.muted}|'
        '${c.isRequest}|${c.messages.length}|');
    for (final m in c.messages) {
      b.write('${m.id}:${m.status.index}:${m.reactions.join(",")}:'
          '${m.pinned}:${m.isEdited}:${m.text.hashCode};');
    }
    return b.toString();
  }

  @override
  Conversation build(String arg) {
    ref.onDispose(() => _ticker?.cancel());
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final fresh = ref.read(chatRepoProvider).conversationById(arg);
      if (_fp(fresh) != _fp(state)) state = fresh;
    });
    return ref.read(chatRepoProvider).conversationById(arg);
  }

  void send(String text, {String? replyToId, DisappearAfter disappear = DisappearAfter.off}) {
    ref.read(chatRepoProvider).sendMessage(
          arg,
          Message(
            id: '',
            senderId: DemoData.I.currentUserId,
            type: MessageType.text,
            text: text,
            replyToId: replyToId,
          ),
          disappear,
        );
  }

  /// [path] = the REAL recorded audio file (null → legacy fake note).
  void sendVoice(int seconds, {String? path}) {
    ref.read(chatRepoProvider).sendMessage(
          arg,
          Message(
            id: '',
            senderId: DemoData.I.currentUserId,
            type: MessageType.voice,
            text: '',
            voiceSecs: seconds,
            media: path,
          ),
          DisappearAfter.off,
        );
  }

  void sendImage(String asset) {
    ref.read(chatRepoProvider).sendMessage(
          arg,
          Message(
            id: '',
            senderId: DemoData.I.currentUserId,
            type: MessageType.image,
            text: '',
            media: asset,
          ),
          DisappearAfter.off,
        );
  }

  void sendVideo(String path) {
    ref.read(chatRepoProvider).sendMessage(
          arg,
          Message(
            id: '',
            senderId: DemoData.I.currentUserId,
            type: MessageType.video,
            text: '',
            media: path,
          ),
          DisappearAfter.off,
        );
  }

  /// Share a post/reel INTO the thread as the real thing — no bare link.
  /// The chat bubble renders an inline media card (cover + caption) that
  /// opens the reel/post directly when tapped.
  /// Wire format (Message.media): '<kind>:<id>|<cover?>' where cover is an
  /// optional preview image (asset path or file path, no '|' chars).
  void sendShare({
    required String kind, // 'reel' | 'post' | 'profile'
    required String targetId,
    String caption = '',
    String? cover,
  }) {
    ref.read(chatRepoProvider).sendMessage(
          arg,
          Message(
            id: '',
            senderId: DemoData.I.currentUserId,
            type: MessageType.share,
            text: caption,
            media: cover == null || cover.isEmpty
                ? '$kind:$targetId'
                : '$kind:$targetId|$cover',
          ),
          DisappearAfter.off,
        );
  }

  void react(String messageId, String emoji) {
    ref.read(chatRepoProvider).react(arg, messageId, emoji);
  }

  void pin(String messageId) => ref.read(chatRepoProvider).pinMessage(arg, messageId);

  void edit(String messageId, String text) =>
      ref.read(chatRepoProvider).editMessage(arg, messageId, text);

  void delete(String messageId) =>
      ref.read(chatRepoProvider).deleteMessage(arg, messageId);

  void markRead() => ref.read(chatRepoProvider).markRead(arg);

  void setTheme(String theme) => ref.read(chatRepoProvider).setTheme(arg, theme);
}

/// Typing indicator stream.
final typingProvider = StreamProvider.family
    .autoDispose<bool, String>((ref, convId) {
  return ref.read(chatRepoProvider).typingStream(convId);
});

/// Message requests.
final messageRequestsProvider = Provider<List<Conversation>>((ref) {
  ref.watch(chatListProvider);
  return ref.read(chatRepoProvider).requests();
});

/// Selected disappearing-mode per conversation (UI scratch).
final disappearModeProvider = StateProvider.family<DisappearAfter, String>(
    (ref, id) => DisappearAfter.off);

/// Drafts per conversation.
final draftsProvider =
    StateProvider.family<String, String>((ref, id) => '');

/// DM Notes — leave a note on your profile (24h), persisted locally.
final dmNotesProvider =
    NotifierProvider<DmNotesNotifier, List<DmNote>>(DmNotesNotifier.new);

class DmNotesNotifier extends Notifier<List<DmNote>> {
  @override
  List<DmNote> build() {
    _load();
    // Honest start: an EMPTY notes tray. The old bundled demo notes came
    // from legacy bot accounts (u02/u05/u07) — gone. Only notes the user
    // actually writes (or their real friends' synced notes) render here.
    return [];
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('rz_dm_notes');
      if (raw != null) {
        final list = (jsonDecode(raw) as List)
            .map((e) => DmNote(
                  (e as Map<String, dynamic>)['u'] as String,
                  e['t'] as String,
                  minutesAgo: e['m'] as int? ?? 0,
                ))
            .toList();
        if (list.isNotEmpty) state = list;
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          'rz_dm_notes',
          jsonEncode(state
              .map((n) => {'u': n.userId, 't': n.text, 'm': n.minutesAgo})
              .toList()));
    } catch (_) {}
  }

  void add(String text) {
    if (text.trim().isEmpty) return;
    state = [
      DmNote(DemoData.I.currentUserId, text.trim(), minutesAgo: 0),
      ...state.where((n) => n.userId != DemoData.I.currentUserId),
    ].take(8).toList();
    _save();
  }

  void removeByUser(String userId) {
    state = state.where((n) => n.userId != userId).toList();
    _save();
  }
}

/// Total unread DMs across the inbox — drives the home-screen chat badge.
/// Muted conversations never count as unread (their dot is suppressed too).
final unreadDmCountProvider = Provider<int>((ref) {
  final chats = ref.watch(chatListProvider);
  var n = 0;
  for (final c in chats) {
    if (c.muted) continue;
    n += c.unreadCount;
  }
  return n;
});

/// Archived threads — opened from the chat-list archive entry point.
final archivedChatsProvider = Provider<List<Conversation>>((ref) {
  ref.watch(chatListProvider); // rebuild on inbox refreshes
  return ref.read(chatRepoProvider).archivedChats();
});
