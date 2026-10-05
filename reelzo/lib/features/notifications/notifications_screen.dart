import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/app_notification.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../providers/reels_providers.dart';
import '../../widgets/common.dart';
import '../../core/router/app_router.dart';

/// Notification centre — filter tabs, grouped by today/week, typed rows,
/// follow-request inline actions, deep links to posts/users/lives.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

enum _NotifFilter { all, interactions, follows, mentions }

class _NotificationsScreenState
    extends ConsumerState<NotificationsScreen> {
  _NotifFilter _filter = _NotifFilter.all;

  bool _matches(RzNotification n) => switch (_filter) {
        _NotifFilter.all => true,
        _NotifFilter.interactions =>
          n.type == NotificationType.like ||
              n.type == NotificationType.comment ||
              n.type == NotificationType.reply ||
              n.type == NotificationType.reelInteraction ||
              n.type == NotificationType.storyInteraction,
        _NotifFilter.follows =>
          n.type == NotificationType.follow ||
              n.type == NotificationType.followRequest,
        _NotifFilter.mentions =>
          n.type == NotificationType.mention ||
              n.type == NotificationType.tag,
      };

  @override
  Widget build(BuildContext context) {
    final items = ref
        .watch(notificationsProvider)
        .where(_matches)
        .toList();

    final today = items.where((n) => n.minutesAgo < 1440).toList();
    final week = items.where((n) => n.minutesAgo >= 1440).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 19,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4)),
        actions: [
          TextButton(
            onPressed: () =>
                ref.read(notificationsProvider.notifier).markAllRead(),
            child: const Text('Mark all read',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 12,
                    color: RzColors.accent,
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          // Filter tabs
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              children: [
                for (final f in _NotifFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _filter = f),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: _filter == f
                              ? RzColors.brandGradient
                              : null,
                          color: _filter == f
                              ? null
                              : RzColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(color: RzColors.stroke),
                        ),
                        child: Text(switch (f) {
                          _NotifFilter.all => 'All',
                          _NotifFilter.interactions => 'Interactions',
                          _NotifFilter.follows => 'Follows',
                          _NotifFilter.mentions => 'Mentions',
                        },
                            style: TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: _filter == f
                                    ? Colors.white
                                    : RzColors.textSecondary)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                if (today.isNotEmpty) ...[
                  const _GroupLabel('Today'),
                  ...today.map((n) => _Row(n: n)),
                ],
                if (week.isNotEmpty) ...[
                  const _GroupLabel('This week'),
                  ...week.map((n) => _Row(n: n)),
                ],
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 60),
                    child: EmptyState(
                      icon: Icons.notifications_none_rounded,
                      title: 'Nothing here yet',
                      subtitle: 'New activity will show up here.',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  final String label;

  const _GroupLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
      child: Text(label,
          style: const TextStyle(
              fontFamily: ReelzoTheme.fontFamily,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: RzColors.textTertiary,
              letterSpacing: 0.4)),
    );
  }
}

class _Row extends ConsumerWidget {
  final RzNotification n;

  const _Row({required this.n});

  IconData get _icon {
    switch (n.type) {
      case NotificationType.like:
      case NotificationType.reelInteraction:
        return Icons.favorite_rounded;
      case NotificationType.comment:
      case NotificationType.reply:
        return Icons.chat_bubble_rounded;
      case NotificationType.follow:
        return Icons.person_add_alt_1_rounded;
      case NotificationType.followRequest:
        return Icons.person_add_alt_rounded;
      case NotificationType.mention:
        return Icons.alternate_email_rounded;
      case NotificationType.tag:
        return Icons.local_offer_rounded;
      case NotificationType.message:
        return Icons.send_rounded;
      case NotificationType.storyInteraction:
        return Icons.auto_awesome_rounded;
      case NotificationType.live:
        return Icons.podcasts_rounded;
      case NotificationType.followAccept:
        return Icons.how_to_reg_rounded;
      case NotificationType.marketOrder:
        return Icons.shopping_bag_rounded;
      case NotificationType.liveGuestInvite:
        return Icons.mic_rounded;
      case NotificationType.collabInvite:
        return Icons.group_add_rounded;
      case NotificationType.eventInvite:
        return Icons.event_rounded;
      case NotificationType.reminder:
        return Icons.alarm_rounded;
      case NotificationType.security:
      case NotificationType.loginAlert:
        return Icons.shield_outlined;
    }
  }

  Color get _iconColor {
    switch (n.type) {
      case NotificationType.like:
      case NotificationType.reelInteraction:
        return RzColors.brandPink;
      case NotificationType.comment:
      case NotificationType.reply:
        return RzColors.info;
      case NotificationType.live:
        return RzColors.danger;
      case NotificationType.follow:
      case NotificationType.followRequest:
        return RzColors.brandViolet;
      case NotificationType.security:
      case NotificationType.loginAlert:
        return RzColors.warning;
      default:
        return RzColors.accent;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actor = ref.watch(userByIdProvider(n.actorId));
    final isRequest = n.type == NotificationType.followRequest;
    final isAlert =
        n.type == NotificationType.security || n.type == NotificationType.loginAlert;

    return GestureDetector(
      onTap: () {
        ref.read(notificationsProvider.notifier).markRead(n.id);
        switch (n.type) {
          case NotificationType.like:
          case NotificationType.comment:
          case NotificationType.reply:
          case NotificationType.mention:
          case NotificationType.tag:
            if (n.targetId != null) {
              context.push('/post/${n.targetId}');
            } else if (n.hasPreview) {
              context.push('/profile');
            } else {
              context.push('/user/${n.actorId}');
            }
          case NotificationType.reelInteraction:
            // v4.4.0 FIX: reel notifications used to deep-link to the POST
            // detail which cannot resolve 'r_' ids — dead end. Reels now
            // open the reels player at the right index.
            if (n.targetId != null) {
              final reels = ref.read(reelsProvider);
              final i = reels.indexWhere((r) => r.id == n.targetId);
              if (i >= 0) {
                ref.read(activeReelIndexProvider.notifier).state = i;
                context.push('/reels');
              } else {
                context.push('/reels');
              }
            } else {
              context.push('/profile');
            }
          case NotificationType.follow:
          case NotificationType.followRequest:
          case NotificationType.followAccept:
            context.push('/user/${n.actorId}');
          case NotificationType.collabInvite:
          case NotificationType.liveGuestInvite:
            context.push('/profile');
          case NotificationType.marketOrder:
            context.push('/marketplace');
          case NotificationType.reminder:
            break;
          case NotificationType.live:
            context.push('/live');
          case NotificationType.message:
            context.push('/chats');
          case NotificationType.storyInteraction:
            context.push('/story/${n.actorId}');
          case NotificationType.security:
          case NotificationType.loginAlert:
            context.push('/settings/security');
          case NotificationType.eventInvite:
            context.push('/events');
        }
      },
      child: Container(
        color: n.read ? null : RzColors.brandViolet.withValues(alpha: 0.05),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            isAlert
                ? Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: RzColors.warning.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: RzColors.warning.withValues(alpha: 0.4)),
                    ),
                    child: Icon(_icon, size: 20, color: RzColors.warning),
                  )
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AppAvatar(
                          src: actor.avatar,
                          size: 44,
                          onTap: () => context.push('/user/${actor.id}')),
                      Positioned(
                        right: -3,
                        bottom: -3,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: _iconColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: RzColors.background, width: 2),
                          ),
                          child: Icon(_icon,
                              size: 10, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: isAlert ? '' : '${actor.username} ',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      TextSpan(
                          text: n.text ?? n.type.label,
                          style: const TextStyle(
                              color: RzColors.textSecondary)),
                    ]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily, fontSize: 13),
                  ),
                  const SizedBox(height: 3),
                  Text(RzFormatters.timeAgo(n.minutesAgo),
                      style: const TextStyle(
                          fontSize: 11, color: RzColors.textTertiary)),
                  if (isRequest) ...[
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            ref
                                .read(notifRepoProvider)
                                .declineFollowRequest(n.id);
                            ref
                                .read(notificationsProvider.notifier)
                                .syncFromRepo();
                            snackbar(context, 'Request declined');
                          },
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 34),
                            side:
                                const BorderSide(color: RzColors.stroke),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(100)),
                          ),
                          child: const Text('Decline',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: RzColors.textSecondary,
                                  fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            ref
                                .read(notifRepoProvider)
                                .acceptFollowRequest(n.id);
                            ref
                                .read(notificationsProvider.notifier)
                                .syncFromRepo();
                            snackbar(context,
                                'Accepted — @${actor.username} can now follow you');
                          },
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 34),
                            backgroundColor: RzColors.brandViolet,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(100)),
                          ),
                          child: const Text('Accept',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (n.hasPreview)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  // v4.4.0 FIX: RzMediaImage resolves assets/vault/files —
                  // the old Image.asset threw on vault refs and paths.
                  child: SizedBox(
                    width: 46,
                    height: 46,
                    child: RzMediaImage(
                      src: n.targetPreview!, fit: BoxFit.cover),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
