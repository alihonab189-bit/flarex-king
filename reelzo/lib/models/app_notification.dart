/// Notification centre model — grouped, typed, actionable.
class RzNotification {
  final String id;
  final NotificationType type;
  final String actorId; // who triggered it
  final String? targetId; // post/reel/user id for deep-linking
  final String? targetPreview; // thumbnail for post/reel/story targets
  final String? text; // extra context e.g. comment text
  final int minutesAgo;
  final bool read;

  const RzNotification({
    required this.id,
    required this.type,
    required this.actorId,
    this.targetId,
    this.targetPreview,
    this.text,
    this.minutesAgo = 0,
    this.read = false,
  });

  /// v4.4.0 FIX: this used to be true for EVERY like/comment — but mesh
  /// notifications carry the COMMENT TEXT as preview (or nothing at all
  /// for likes), so the screen called Image.asset on a text string and
  /// crashed. Only REAL media refs render a preview thumbnail now.
  bool get hasPreview {
    final p = targetPreview;
    if (p == null || p.isEmpty) return false;
    if (p.startsWith('assets/') ||
        p.startsWith('vault://') ||
        p.startsWith('/') ||
        p.startsWith('data:')) {
      return switch (type) {
        NotificationType.like ||
        NotificationType.comment ||
        NotificationType.mention ||
        NotificationType.tag ||
        NotificationType.reelInteraction => true,
        _ => false,
      };
    }
    return false;
  }

  RzNotification copyWith({
    String? id,
    NotificationType? type,
    String? actorId,
    String? targetId,
    String? targetPreview,
    String? text,
    int? minutesAgo,
    bool? read,
  }) {
    return RzNotification(
      id: id ?? this.id,
      type: type ?? this.type,
      actorId: actorId ?? this.actorId,
      targetId: targetId ?? this.targetId,
      targetPreview: targetPreview ?? this.targetPreview,
      text: text ?? this.text,
      minutesAgo: minutesAgo ?? this.minutesAgo,
      read: read ?? this.read,
    );
  }
}

enum NotificationType {
  like,
  comment,
  reply,
  follow,
  followRequest,
  followAccept,
  mention,
  tag,
  message,
  storyInteraction,
  live,
  liveGuestInvite,
  collabInvite,
  eventInvite,
  marketOrder,
  reelInteraction,
  security,
  loginAlert,
  reminder,
}

extension NotificationTypeX on NotificationType {
  String get label => switch (this) {
        NotificationType.like => 'liked your post',
        NotificationType.comment => 'commented:',
        NotificationType.reply => 'replied:',
        NotificationType.follow => 'started following you',
        NotificationType.followRequest => 'requested to follow you',
        NotificationType.followAccept => 'accepted your follow request',
        NotificationType.marketOrder => 'placed an order:',
        NotificationType.mention => 'mentioned you:',
        NotificationType.tag => 'tagged you in a post',
        NotificationType.message => 'sent you a message',
        NotificationType.storyInteraction => 'reacted to your story',
        NotificationType.live => 'is live now',
        NotificationType.liveGuestInvite => 'invited you as a live guest',
        NotificationType.collabInvite => 'invited you to collab:',
        NotificationType.eventInvite => 'invited you to an event:',
        NotificationType.reelInteraction => 'liked your reel',
        NotificationType.security => 'Security alert',
        NotificationType.loginAlert => 'New login detected',
        NotificationType.reminder => 'Reminder',
      };
}
