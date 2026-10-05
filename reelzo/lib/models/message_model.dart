/// Direct messages — 1:1 & group chats, voice notes, media, reactions,
/// replies, disappearing messages, requests.
class Conversation {
  final String id;
  final List<String> participantIds;
  final bool isGroup;
  final String groupName;
  final String groupAvatar; // real picked image path (groups)
  final String adminId; // group creator — ADMIN badge in group info
  final String theme; // chat theme key
  final List<Message> messages;
  final bool isRequest; // message request inbox
  final bool pinned;
  final bool muted;
  final bool archived; // archived chats — out of the main inbox
  final List<String> hiddenForMe; // message ids deleted "for me"
  final List<String> adminIds; // group admins (can remove/promote members)
  final DisappearAfter defaultDisappear; // per-thread disappearing default

  const Conversation({
    required this.id,
    required this.participantIds,
    this.isGroup = false,
    this.groupName = '',
    this.groupAvatar = '',
    this.adminId = '',
    this.theme = 'aurora',
    this.messages = const [],
    this.isRequest = false,
    this.pinned = false,
    this.muted = false,
    this.archived = false,
    this.hiddenForMe = const [],
    this.adminIds = const [],
    this.defaultDisappear = DisappearAfter.off,
  });

  Message get lastMessage =>
      messages.isNotEmpty ? messages.last : const Message.empty();

  /// v4.4.0 FIX: unread counted MY OWN delivered messages (they went to
  /// 'delivered' after send) and never counted real incoming ones (they
  /// arrived hardcoded as 'read'). Only incoming delivered messages count.
  int get unreadCount => messages
      .where((m) =>
          m.status == MessageStatus.delivered &&
          m.senderId != participantIdForUnread)
      .length;

  /// Filled by the repository layer when computing unread counts —
  /// the current user id. Kept off the constructor to stay copy-safe.
  static String? participantIdForUnread;

  Conversation copyWith({
    String? id,
    List<String>? participantIds,
    bool? isGroup,
    String? groupName,
    String? groupAvatar,
    String? adminId,
    String? theme,
    List<Message>? messages,
    bool? isRequest,
    bool? pinned,
    bool? muted,
    bool? archived,
    List<String>? hiddenForMe,
    List<String>? adminIds,
    DisappearAfter? defaultDisappear,
  }) {
    return Conversation(
      id: id ?? this.id,
      participantIds: participantIds ?? this.participantIds,
      isGroup: isGroup ?? this.isGroup,
      groupName: groupName ?? this.groupName,
      groupAvatar: groupAvatar ?? this.groupAvatar,
      adminId: adminId ?? this.adminId,
      theme: theme ?? this.theme,
      messages: messages ?? this.messages,
      isRequest: isRequest ?? this.isRequest,
      pinned: pinned ?? this.pinned,
      muted: muted ?? this.muted,
      archived: archived ?? this.archived,
      hiddenForMe: hiddenForMe ?? this.hiddenForMe,
      adminIds: adminIds ?? this.adminIds,
      defaultDisappear: defaultDisappear ?? this.defaultDisappear,
    );
  }
}

enum MessageType { text, voice, image, video, gif, sticker, share, call }

class Message {
  final String id;
  final String senderId;
  final MessageType type;
  final String text;
  final String? media; // image/gif src, or shared post id
  final int voiceSecs; // voice-note duration
  final int minutesAgo;
  final MessageStatus status;
  final List<String> reactions; // emoji
  final String? replyToId;
  final bool pinned;
  final DisappearAfter disappear;
  final String? editedText; // non-null → message was edited

  const Message({
    required this.id,
    required this.senderId,
    required this.type,
    required this.text,
    this.media,
    this.voiceSecs = 0,
    this.minutesAgo = 0,
    this.status = MessageStatus.read,
    this.reactions = const [],
    this.replyToId,
    this.pinned = false,
    this.disappear = DisappearAfter.off,
    this.editedText,
  });

  const Message.empty()
      : this(
          id: '',
          senderId: '',
          type: MessageType.text,
          text: '',
        );

  bool get isEdited => editedText != null;

  Message copyWith({
    String? id,
    String? senderId,
    MessageType? type,
    String? text,
    String? media,
    int? voiceSecs,
    int? minutesAgo,
    MessageStatus? status,
    List<String>? reactions,
    String? replyToId,
    bool? pinned,
    DisappearAfter? disappear,
    String? editedText,
  }) {
    return Message(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      type: type ?? this.type,
      text: text ?? this.text,
      media: media ?? this.media,
      voiceSecs: voiceSecs ?? this.voiceSecs,
      minutesAgo: minutesAgo ?? this.minutesAgo,
      status: status ?? this.status,
      reactions: reactions ?? this.reactions,
      replyToId: replyToId ?? this.replyToId,
      pinned: pinned ?? this.pinned,
      disappear: disappear ?? this.disappear,
      editedText: editedText ?? this.editedText,
    );
  }
}

enum MessageStatus { sending, sent, delivered, read }

enum DisappearAfter { off, h24, d7, d90 }

/// Voice / video call session (UI + routing model).
class CallSession {
  final String id;
  final String peerId;
  final bool video;
  final CallState state;
  final int seconds;

  const CallSession({
    required this.id,
    required this.peerId,
    required this.video,
    this.state = CallState.ringing,
    this.seconds = 0,
  });

  CallSession copyWith(
          {String? id,
          String? peerId,
          bool? video,
          CallState? state,
          int? seconds}) =>
      CallSession(
        id: id ?? this.id,
        peerId: peerId ?? this.peerId,
        video: video ?? this.video,
        state: state ?? this.state,
        seconds: seconds ?? this.seconds,
      );
}

enum CallState { ringing, connecting, active, ended }
