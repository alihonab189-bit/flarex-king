import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../models/message_model.dart';
import '../demo/demo_data.dart';
import '../services/rz_sync.dart';
import '../services/rz_status.dart';
import '../services/rz_node_db.dart';
import '../services/rz_paths.dart';
import '../../providers/settings_providers.dart';
import 'auth_repository.dart' show AppLatency;

/// Fire-and-forget cloud write.
void _cloudF(Future<void> f) {
  f.catchError((_) {});
}

/// Chat repository — conversations, messages, reactions, typing, requests.
abstract class ChatRepository {
  List<Conversation> conversations();
  List<Conversation> archivedChats();
  List<Conversation> requests();
  Conversation conversationById(String id);
  Future<void> sendMessage(
      String convId, Message message, DisappearAfter disappear);
  /// Appends a call-type message (delivered state) after a call ends —
  /// the chat list preview shows '📞 Call'. No bot reply to call entries.
  Future<void> sendCallLog(
      {required String convId, required bool video, required int secs});
  Future<void> react(String convId, String messageId, String emoji);
  Future<void> setTyping(String convId, bool typing);
  Future<void> acceptRequest(String convId);
  Future<void> declineRequest(String convId);
  Future<void> markRead(String convId);
  Future<void> pinMessage(String convId, String messageId);
  Future<void> editMessage(String convId, String messageId, String text);
  Future<void> deleteMessage(String convId, String messageId);
  Future<void> deleteForMe(String convId, String messageId);
  Future<void> setMuted(String convId, bool muted);
  Future<void> setArchived(String convId, bool archived);
  Future<void> setDefaultDisappear(String convId, DisappearAfter d);
  Future<void> addAdmin(String convId, String userId);
  Future<void> removeMember(String convId, String userId);
  Future<void> setTheme(String convId, String theme);
  Future<Conversation> createConversation(List<String> participants,
      {bool isGroup = false, String groupName = '', String groupAvatar = ''});
  /// Group management — rename, avatar, add members.
  Future<void> updateGroup(String convId,
      {String? groupName, String? groupAvatar, List<String>? participantIds});
  /// Leave a group — removes me from participants (REAL membership change).
  void leaveGroup(String convId);
  String ensureDirectConversation(String userId);
  /// Search message text across ALL conversations (real in-chat search).
  List<Map<String, dynamic>> searchMessages(String query);
  /// True when the peer of a 1:1 thread is blocked by me.
  bool isPeerBlocked(String convId);
  Stream<bool> typingStream(String convId);
}

class ChatRepositoryImpl implements ChatRepository {
  final Ref _ref;
  ChatRepositoryImpl(this._ref);

  bool get _demo => true; // local reactive store is the render source;
  // RzSync mirrors chats across the FLAREX NET mesh (zero Firebase).
  String get _meId => DemoData.I.currentUserId;

  /// ALL conversations are REAL now (no bot theatre anywhere).
  bool _isSimulated(String convId) => false;
  final _typing = <String, bool>{};
  final _typingControllers = <String, StreamController<bool>>{};

  Conversation _conv(String id) {
    for (final c in DemoData.I.conversations) {
      if (c.id == id) return c;
    }
    // v4.4.0 FIX: the old fallback returned the FIRST conversation when
    // the id was unknown — a send into a not-yet-pulled thread landed in
    // a RANDOM thread. A true ghost is returned instead: never crashes,
    // never cross-wires.
    return Conversation(id: id, participantIds: const []);
  }

  /// Hide messages deleted "for me" from a read view.
  Conversation _visible(Conversation c) => c.copyWith(
      messages: c.messages
          .where((m) => !c.hiddenForMe.contains(m.id))
          .toList());

  @override
  String ensureDirectConversation(String userId) {
    for (final c in DemoData.I.conversations) {
      if (!c.isGroup &&
          !c.isRequest &&
          c.participantIds.contains(userId)) {
        return c.id; // reuse the existing thread — never duplicate
      }
    }
    // REAL deterministic dm id: BOTH devices compute the SAME id with zero
    // network — the cloud meta push happens in the background.
    final ids = [_meId, userId]..sort();
    final id = 'dm_${ids.first}_${ids[1]}';
    final c = Conversation(id: id, participantIds: [userId]);
    if (_demo) DemoData.I.conversations.insert(0, c);
    if (RzSync.I.attached) {
      _cloudF(RzSync.I.ensureDirectChatCreate(userId));
    }
    return id;
  }

  void _replace(Conversation c) {
    final i = DemoData.I.conversations.indexWhere((x) => x.id == c.id);
    DemoData.I.conversations[i] = c;
  }

  /// Disappearing-messages sweep: drops messages whose window elapsed.
  /// v4.4.0: expired messages are deleted from the device DB too — the
  /// old sweep edited memory only, so a restart resurrected them.
  void sweepExpired() {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < DemoData.I.conversations.length; i++) {
      final c = DemoData.I.conversations[i];
      final kept = <Message>[];
      final expired = <String>[];
      for (final m in c.messages) {
        final limit = switch (m.disappear) {
          DisappearAfter.h24 => 24 * 60,
          DisappearAfter.d7 => 7 * 24 * 60,
          DisappearAfter.d90 => 90 * 24 * 60,
          DisappearAfter.off => null,
        };
        if (limit != null && m.minutesAgo >= limit) {
          expired.add(m.id);
        } else {
          kept.add(m);
        }
      }
      if (expired.isNotEmpty) {
        DemoData.I.conversations[i] = c.copyWith(messages: kept);
        if (RzSync.I.attached) {
          _cloudF(() async {
            for (final mid in expired) {
              await RzNodeDB.I
                  .remove('${RzDbPaths.nChats}/${c.id}/msgs/$mid');
            }
          }());
        }
      }
    }
  }

  @override
  void leaveGroup(String convId) {
    if (!_demo) return;
    final i = DemoData.I.conversations.indexWhere((c) => c.id == convId);
    if (i < 0) return;
    final c = DemoData.I.conversations[i];
    final remaining =
        c.participantIds.where((p) => p != _meId).toList();
    if (remaining.isEmpty) {
      DemoData.I.conversations.removeAt(i);
    } else {
      DemoData.I.conversations[i] = c.copyWith(participantIds: remaining);
    }
    // REAL: leave on the network too — remaining members drop me from
    // the member set (was one-sided before).
    if (RzSync.I.attached) {
      _cloudF(RzSync.I.leaveChat(convId, c.participantIds));
      _cloudF(RzSync.I.sendChatControl(chatId: convId, act: 'leave'));
    }
  }

  @override
  List<Conversation> conversations() {
    if (!_demo) return [];
    Conversation.participantIdForUnread = _meId; // v4.4.0 unread semantics
    sweepExpired(); // expired disappearing messages vanish on every load
    final list = DemoData.I.conversations
        .where((c) => !c.isRequest && !c.archived)
        .map(_visible)
        .toList();
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.lastMessage.minutesAgo.compareTo(a.lastMessage.minutesAgo);
    });
    return list;
  }

  @override
  List<Conversation> archivedChats() {
    if (!_demo) return [];
    Conversation.participantIdForUnread = _meId;
    sweepExpired();
    final list = DemoData.I.conversations
        .where((c) => !c.isRequest && c.archived)
        .map(_visible)
        .toList();
    list.sort((a, b) =>
        b.lastMessage.minutesAgo.compareTo(a.lastMessage.minutesAgo));
    return list;
  }

  @override
  List<Conversation> requests() {
    if (!_demo) return [];
    Conversation.participantIdForUnread = _meId;
    return DemoData.I.conversations.where((c) => c.isRequest).toList();
  }

  @override
  Conversation conversationById(String id) => _visible(_conv(id));

  @override
  Future<void> sendMessage(
      String convId, Message message, DisappearAfter disappear) async {
    if (!_demo) return;
    // FLAREX NET: local DB write is instant — zero artificial latency.
    final c = _conv(convId);
    final msg = message.copyWith(
      id: 'm_${const Uuid().v4().substring(0, 8)}',
      senderId: _meId,
      status: MessageStatus.sent,
      disappear: disappear,
      minutesAgo: 0,
    );
    _replace(c.copyWith(messages: [...c.messages, msg]));
    // REAL: deliver to every member via the cloud (media uploads first).
    if (RzSync.I.attached) {
      final members = {...c.participantIds, _meId}.toList();
      _cloudF(() async {
        var m = msg;
        if (m.media != null &&
            m.media!.startsWith('/') &&
            (m.type == MessageType.image ||
                m.type == MessageType.video ||
                m.type == MessageType.voice)) {
          // v4.4.0 FIX: voice notes were uploaded as image/jpeg — bytes
          // survived but the manifest metadata lied. Real mimes now.
          final up = m.type == MessageType.video
              ? await RzSync.I.uploadVideoFile(m.media!)
              : m.type == MessageType.voice
                  ? await RzSync.I.uploadImageFile(m.media!,
                      mime: 'audio/mp4')
                  : await RzSync.I.uploadImageFile(m.media!);
          if (up != null) m = m.copyWith(media: up);
          final c2 = _conv(convId);
          final list = [...c2.messages];
          final idx = list.indexWhere((x) => x.id == msg.id);
          if (idx >= 0) {
            list[idx] = list[idx].copyWith(media: up);
            _replace(c2.copyWith(messages: list));
          }
        }
        await RzSync.I.pushChatMessage(
            chatId: convId, members: members, m: m);
      }());
    }
    // v4.4.0 FIX: the FAKE 300ms delivered tick is gone — ticks now move
    // from REAL mesh acks (RzSync._onMessageAck flips the status when the
    // peer's device actually confirms receipt).
  }

  @override
  Future<void> sendCallLog(
      {required String convId, required bool video, required int secs}) async {
    if (!_demo) return;
    final mm = (secs ~/ 60).toString().padLeft(2, '0');
    final ss = (secs % 60).toString().padLeft(2, '0');
    final c = _conv(convId);
    final msg = Message(
      id: 'm_${const Uuid().v4().substring(0, 8)}',
      senderId: _meId,
      type: MessageType.call,
      text: video ? '📞 Video call · $mm:$ss' : '📞 Voice call · $mm:$ss',
      minutesAgo: 0,
      status: MessageStatus.sent,
      disappear: DisappearAfter.off,
    );
    _replace(c.copyWith(messages: [...c.messages, msg]));
    _bump(convId);
    // v4.4.0 FIX: call logs now TRAVEL — the peer's thread used to show
    // nothing at all. Delivered via the same msg envelope as messages.
    if (RzSync.I.attached) {
      final members = {...c.participantIds, _meId}.toList();
      _cloudF(RzSync.I.pushChatMessage(
          chatId: convId, members: members, m: msg));
    }
  }

  void _bump(String convId) {
    // Touch a version marker so listeners refresh; demo bus:
    _convVersion[convId] = (_convVersion[convId] ?? 0) + 1;
  }

  final _convVersion = <String, int>{};
  int version(String convId) => _convVersion[convId] ?? 0;

  @override
  Future<void> react(String convId, String messageId, String emoji) async {
    if (!_demo) return;
    final c = _conv(convId);
    final msgs = [...c.messages];
    final i = msgs.indexWhere((m) => m.id == messageId);
    if (i < 0) return;
    final m = msgs[i];
    final reactions = [...m.reactions];
    if (reactions.contains(emoji)) {
      reactions.remove(emoji);
    } else {
      reactions.add(emoji);
    }
    msgs[i] = m.copyWith(reactions: reactions);
    _replace(c.copyWith(messages: msgs));
    _bump(convId);
    if (RzSync.I.attached) {
      _cloudF(RzSync.I.pushChatReactions(convId, messageId, reactions));
      // v4.4.0: reactions reach the peer instantly (were DB-local only,
      // so 👍 never appeared on the other device).
      _cloudF(RzSync.I.sendChatControl(
          chatId: convId, act: 'react', mid: messageId, emoji: emoji));
    }
  }

  @override
  Future<void> setTyping(String convId, bool typing) async {
    // v4.4.0: typing is a REAL routed signal now — the old stream was
    // dead code nothing ever emitted. Throttled to one envelope per 2.5s.
    if (RzSync.I.attached) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (typing && now - (_lastTypingSent[convId] ?? 0) < 2500) return;
      if (typing) _lastTypingSent[convId] = now;
      final c = _conv(convId);
      _cloudF(RzSync.I.sendTyping(
          chatId: convId,
          typing: typing,
          members: {...c.participantIds, _meId}.toList()));
    }
  }

  final _lastTypingSent = <String, int>{};

  @override
  Stream<bool> typingStream(String convId) {
    // Fires true while a peer is typing (4s expiry), false otherwise.
    return RzSync.I.typingChanged.stream.map((_) {
      final names = RzSync.I.typingNamesFor(convId);
      return names.isNotEmpty;
    }).distinct();
  }

  @override
  Future<void> acceptRequest(String convId) async {
    if (!_demo) return;
    final c = _conv(convId);
    _replace(c.copyWith(isRequest: false));
  }

  @override
  Future<void> declineRequest(String convId) async {
    if (!_demo) return;
    DemoData.I.conversations.removeWhere((c) => c.id == convId);
  }

  @override
  Future<void> markRead(String convId) async {
    if (!_demo) return;
    final c = _conv(convId);
    _replace(c.copyWith(
      messages: c.messages
          .map((m) =>
              m.senderId != _meId && m.status == MessageStatus.delivered
                  ? m.copyWith(status: MessageStatus.read)
                  : m)
          .toList(),
    ));
    _bump(convId);
    if (RzSync.I.attached) {
      _cloudF(RzSync.I.markChatRead(convId));
      // v4.4.0: the sender's ticks turn blue for real.
      _cloudF(RzSync.I.sendChatControl(chatId: convId, act: 'read'));
    }
  }

  @override
  Future<void> pinMessage(String convId, String messageId) async {
    if (!_demo) return;
    final c = _conv(convId);
    final target = c.messages.firstWhere((m) => m.id == messageId,
        orElse: () => c.messages.last);
    final nowPinned = !target.pinned;
    _replace(c.copyWith(
      messages: c.messages
          .map((m) => m.id == messageId
              ? m.copyWith(pinned: nowPinned)
              : m.copyWith(pinned: false))
          .toList(),
    ));
    _bump(convId);
    // v4.4.0 FIX: pin now persists on the network (meta/pinnedBy was read
    // by the merge but never written by anyone).
    if (RzSync.I.attached) {
      _cloudF(RzSync.I.sendChatControl(
          chatId: convId, act: nowPinned ? 'pin' : 'unpin', mid: messageId));
    }
  }

  @override
  Future<void> editMessage(String convId, String messageId, String text) async {
    if (!_demo) return;
    final c = _conv(convId);
    _replace(c.copyWith(
      messages: c.messages
          .map((m) => m.id == messageId
              ? m.copyWith(text: text, editedText: text)
              : m)
          .toList(),
    ));
    _bump(convId);
    if (RzSync.I.attached) {
      _cloudF(RzNodeDB.I.patch({
        '${RzDbPaths.nChats}/$convId/msgs/$messageId/text': text,
        '${RzDbPaths.nChats}/$convId/msgs/$messageId/editedText': text,
      }));
      // v4.4.0: "(edited)" appears on every device now.
      _cloudF(RzSync.I.sendChatControl(
          chatId: convId, act: 'edit', mid: messageId, text: text));
    }
  }

  @override
  Future<void> deleteMessage(String convId, String messageId) async {
    if (!_demo) return;
    final c = _conv(convId);
    _replace(c.copyWith(
        messages: c.messages.where((m) => m.id != messageId).toList()));
    _bump(convId);
    if (RzSync.I.attached) {
      _cloudF(RzNodeDB.I
          .remove('${RzDbPaths.nChats}/$convId/msgs/$messageId'));
      // v4.4.0: unsend-for-everyone is REAL now — the confirmation
      // dialog used to lie, the message survived on every other device.
      _cloudF(RzSync.I.sendChatControl(
          chatId: convId, act: 'unsend', mid: messageId));
    }
  }

  /// Delete FOR ME — keeps the message for the peer, hides it locally.
  @override
  Future<void> deleteForMe(String convId, String messageId) async {
    if (!_demo) return;
    final c = _conv(convId);
    _replace(c.copyWith(
        hiddenForMe: [...c.hiddenForMe, messageId]));
    _bump(convId);
  }

  @override
  Future<void> setMuted(String convId, bool muted) async {
    if (!_demo) return;
    _replace(_conv(convId).copyWith(muted: muted));
    _bump(convId);
    if (RzSync.I.attached) {
      _cloudF(RzNodeDB.I
          .put('${RzDbPaths.nChats}/$convId/meta/mutedBy/$_meId', muted ? true : null));
    }
  }

  @override
  Future<void> setArchived(String convId, bool archived) async {
    if (!_demo) return;
    _replace(_conv(convId).copyWith(archived: archived));
    _bump(convId);
    if (RzSync.I.attached) {
      _cloudF(RzNodeDB.I
          .put('${RzDbPaths.nChats}/$convId/meta/archivedBy/$_meId', archived ? true : null));
    }
  }

  @override
  Future<void> setDefaultDisappear(String convId, DisappearAfter d) async {
    if (!_demo) return;
    _replace(_conv(convId).copyWith(defaultDisappear: d));
    _bump(convId);
  }

  @override
  Future<void> addAdmin(String convId, String userId) async {
    if (!_demo) return;
    final c = _conv(convId);
    if (!c.adminIds.contains(userId)) {
      _replace(c.copyWith(adminIds: [...c.adminIds, userId]));
    }
    _bump(convId);
    if (RzSync.I.attached) {
      _cloudF(RzNodeDB.I
          .put('${RzDbPaths.nChats}/$convId/meta/admins/$userId', true));
      _broadcastGroupMeta(convId);
    }
  }

  @override
  Future<void> removeMember(String convId, String userId) async {
    if (!_demo) return;
    final c = _conv(convId);
    _replace(c.copyWith(
      participantIds:
          c.participantIds.where((p) => p != userId).toList(),
      adminIds: c.adminIds.where((a) => a != userId).toList(),
    ));
    _bump(convId);
    // REAL: the member loses the room on their device too (routed
    // 'removed' control — the old DB patch edited MY database, not
    // theirs, so the removed member kept the group forever).
    if (RzSync.I.attached) {
      _cloudF(RzNodeDB.I.patch({
        '${RzDbPaths.nChats}/$convId/meta/members/$userId': null,
        '${RzDbPaths.nUserChats}/$userId/$convId': null,
      }));
      _cloudF(RzSync.I.sendChatControl(
          chatId: convId, act: 'remove-member', target: userId));
    }
  }

  @override
  List<Map<String, dynamic>> searchMessages(String query) {
    if (!_demo || query.trim().isEmpty) return [];
    final q = query.trim().toLowerCase();
    final hits = <Map<String, dynamic>>[];
    for (final c in DemoData.I.conversations) {
      if (c.isRequest) continue;
      for (final m in c.messages) {
        if (c.hiddenForMe.contains(m.id)) continue;
        if (m.text.toLowerCase().contains(q)) {
          hits.add({
            'convId': c.id,
            'messageId': m.id,
            'title': c.isGroup ? c.groupName : _peerName(c),
            'text': m.text,
            'senderId': m.senderId,
            'minutesAgo': m.minutesAgo,
          });
        }
      }
    }
    hits.sort((a, b) =>
        (a['minutesAgo'] as int).compareTo(b['minutesAgo'] as int));
    return hits;
  }

  String _peerName(Conversation c) {
    final peer = c.participantIds.firstWhere((p) => p != _meId,
        orElse: () => c.participantIds.first);
    return DemoData.I.userById(peer).username;
  }

  @override
  bool isPeerBlocked(String convId) {
    final c = _conv(convId);
    if (c.isGroup) return false;
    final peer = c.participantIds.firstWhere((p) => p != _meId,
        orElse: () => '');
    return peer.isNotEmpty &&
        _ref.read(blockedUsersProvider).contains(peer);
  }

  @override
  Future<void> setTheme(String convId, String theme) async {
    if (!_demo) return;
    _replace(_conv(convId).copyWith(theme: theme));
    _bump(convId);
    if (RzSync.I.attached) {
      _cloudF(RzNodeDB.I
          .put('${RzDbPaths.nChats}/$convId/meta/theme', theme));
    }
  }

  @override
  Future<Conversation> createConversation(List<String> participants,
      {bool isGroup = false, String groupName = '', String groupAvatar = ''}) async {
    final members = {...participants, _meId}.toList();
    final c = Conversation(
      id: isGroup
          ? 'grp_${DateTime.now().millisecondsSinceEpoch.toString()}'
          : RzSync.I.dmIdFor(members.where((m) => m != _meId).first),
      participantIds: participants,
      isGroup: isGroup,
      groupName: groupName,
      groupAvatar: groupAvatar,
      adminId: isGroup ? _meId : '',
    );
    if (_demo) DemoData.I.conversations.insert(0, c);
    // REAL room on the network — every member gets it instantly.
    if (RzSync.I.attached) {
      final meta = <String, dynamic>{
        'type': isGroup ? 'group' : 'dm',
        'members': {for (final m in members) m: true},
        'owner': _meId,
        'admins': {for (final a in ([if (isGroup) _meId])) a: true},
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      };
      if (isGroup) meta['name'] = groupName;
      if (groupAvatar.isNotEmpty) meta['photo'] = groupAvatar;
      _cloudF(() async {
        if (groupAvatar.startsWith('/')) {
          final up = await RzSync.I.uploadImageFile(groupAvatar);
          if (up != null) meta['photo'] = up;
        }
        final idx = <String, dynamic>{
          '${RzDbPaths.nChats}/${c.id}/meta': meta,
        };
        for (final m in members) {
          idx['${RzDbPaths.nUserChats}/$m/${c.id}'] = {
            'lastTs': DateTime.now().millisecondsSinceEpoch
          };
        }
        await RzNodeDB.I.patch(idx);
        // v4.4.0 FIX: group IDENTITY now travels — a group created on
        // this device rendered as an empty-name DM on every other device
        // because meta was a local DB write only.
        await RzSync.I.broadcastChatMeta(
          chatId: c.id,
          members: members,
          meta: {
            'type': meta['type'],
            'name': meta['name'] ?? groupName,
            'owner': meta['owner'],
            'admins': meta['admins'],
            'photo': meta['photo'],
            'ts': DateTime.now().millisecondsSinceEpoch,
          },
        );
      }());
    }
    return c;
  }

  /// v4.4.0: push the CURRENT group identity to every member (rename,
  /// photo change, membership changes).
  void _broadcastGroupMeta(String convId) {
    if (!RzSync.I.attached) return;
    final c = _conv(convId);
    final members = {...c.participantIds, _meId}.toList();
    _cloudF(RzSync.I.broadcastChatMeta(
      chatId: convId,
      members: members,
      meta: {
        'type': 'group',
        'name': c.groupName,
        'owner': c.adminId,
        'admins': {for (final a in c.adminIds) a: true},
        'photo': c.groupAvatar,
        'ts': DateTime.now().millisecondsSinceEpoch,
      },
    ));
  }

  @override
  Future<void> updateGroup(String convId,
      {String? groupName, String? groupAvatar, List<String>? participantIds}) async {
    if (!_demo) return;
    final c = _conv(convId);
    _replace(c.copyWith(
      groupName: groupName,
      groupAvatar: groupAvatar,
      participantIds: participantIds,
    ));
    _bump(convId);
    // REAL group settings sync (name / photo / members).
    if (RzSync.I.attached) {
      final meta = <String, dynamic>{};
      if (groupName != null) meta['name'] = groupName;
      if (participantIds != null) {
        final members = {...participantIds, _meId}.toList();
        meta['members'] = {for (final m in members) m: true};
      }
      _cloudF(() async {
        if (groupAvatar != null && groupAvatar.startsWith('/')) {
          final up = await RzSync.I.uploadImageFile(groupAvatar);
          if (up != null) {
            meta['photo'] = up;
            final c2 = _conv(convId);
            _replace(c2.copyWith(groupAvatar: up));
          }
        }
        if (meta.isNotEmpty) {
          await RzSync.I.pushChatMeta(convId, meta);
        }
        _broadcastGroupMeta(convId);
      }());
    }
  }
}
