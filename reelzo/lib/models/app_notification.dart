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

  bool get hasPreview =>
      type == NotificationType.like ||
      type == NotificationType.comment ||
      type == NotificationType.mention ||
      type == NotificationType.tag ||
      type == NotificationType.reelInteraction;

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
  mention,
  tag,
  message,
  storyInteraction,
  live,
  reelInteraction,
  security,
  loginAlert,
}

extension NotificationTypeX on NotificationType {
  String get label => switch (this) {
        NotificationType.like => 'liked your post',
        NotificationType.comment => 'commented:',
        NotificationType.reply => 'replied:',
        NotificationType.follow => 'started following you',
        NotificationType.followRequest => 'requested to follow you',
        NotificationType.mention => 'mentioned you:',
        NotificationType.tag => 'tagged you in a post',
        NotificationType.message => 'sent you a message',
        NotificationType.storyInteraction => 'reacted to your story',
        NotificationType.live => 'is live now',
        NotificationType.reelInteraction => 'liked your reel',
        NotificationType.security => 'Security alert',
        NotificationType.loginAlert => 'New login detected',
      };
}
