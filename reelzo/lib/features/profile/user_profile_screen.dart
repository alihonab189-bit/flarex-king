import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/rz_toast.dart';
import '../../data/demo/demo_data.dart';
import '../../data/services/rz_id.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../providers/reels_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/stories_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import '../../widgets/media_grid.dart';
import '../../core/router/app_router.dart';
import '../../widgets/gradient_button.dart';

/// Other-user profile — follow/unfollow, message, block/mute/report,
/// private-account gate, mutual followers.
class UserProfileScreen extends ConsumerWidget {
  final String userId;

  const UserProfileScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(userId));
    final posts = ref.watch(postsByUserProvider(userId));
    final reels = ref.watch(userReelsProvider(userId));
    final highlights = ref.watch(highlightsProvider(userId));
    final isMe = userId == ref.watch(meProvider).id;

    final following = ref.watch(usersVersionProvider) >= 0 && user.isFollowing;

    // REAL follow-graph counts (reactive via usersVersionProvider). The
    // seeded profile numbers are only kept while the graph has no edges
    // for this user yet.
    final social = ref.watch(socialRepoProvider);
    final realFollowers = social.followersOf(userId);
    final realFollowing = social.followingOf(userId);
    final followersCount =
        realFollowers.isNotEmpty ? realFollowers.length : user.followers;
    final followingCount =
        realFollowing.isNotEmpty ? realFollowing.length : user.following;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Text(user.username,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 18,
                    fontWeight: FontWeight.w900)),
            if (user.verified) ...[
              const SizedBox(width: 5),
              const VerifiedBadge(size: 16),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => _options(context, ref, user),
          ),
        ],
      ),
      body: user.isPrivate && !isMe && !following
          ? ListView(
              children: [
                const SizedBox(height: 30),
                _Header(
                    user: user,
                    posts: 0,
                    reels: 0,
                    highlights: highlights,
                    following: following,
                    followersCount: followersCount,
                    followingCount: followingCount),
                const SizedBox(height: 20),
                const EmptyState(
                  icon: Icons.lock_outline_rounded,
                  title: 'This account is private',
                  subtitle:
                      'Follow to see their photos, reels and stories.',
                ),
              ],
            )
          : CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _Header(
                    user: user,
                    posts: posts.length,
                    reels: reels.length,
                    highlights: highlights,
                    following: following,
                    followersCount: followersCount,
                    followingCount: followingCount,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: following || isMe
                              ? GhostButton(
                                  label: 'Message',
                                  onPressed: () async {
                                    // Reuse the existing thread (never duplicate).
                                    final id = ref
                                        .read(chatRepoProvider)
                                        .ensureDirectConversation(user.id);
                                    if (context.mounted) {
                                      context.push('/chat/$id');
                                    }
                                  },
                                )
                              : ElevatedButton(
                                  onPressed: () async {
                                    final result = ref
                                        .read(socialRepoProvider)
                                        .toggleFollow(user.id);
                                    snackbar(
                                        context,
                                        switch (result) {
                                          'followed' =>
                                            'Following ${user.username} ✨',
                                          'unfollowed' =>
                                            'Unfollowed @${user.username}',
                                          'requested' =>
                                            'Follow request sent ⏳',
                                          'cancelled' => 'Request cancelled',
                                          _ => 'Done',
                                        });
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: RzColors.brandViolet,
                                    minimumSize: const Size(0, 46),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(100)),
                                  ),
                                  child: Text(
                                      ref.watch(socialRepoProvider)
                                              .hasRequested(user.id)
                                          ? 'Requested'
                                          : 'Follow',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800)),
                                ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: GhostButton(
                            label: following ? 'Following ▾' : 'Similar',
                            onPressed: () => following
                                ? _followingMenu(context, ref, user)
                                : _similarSheet(context, ref, user),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (posts.isNotEmpty)
                  MediaGrid(posts: posts)
                else if (!user.isPrivate)
                  const SliverFillRemaining(
                    child: EmptyState(
                        icon: Icons.camera_alt_outlined,
                        title: 'No posts yet',
                        subtitle: 'When they share photos, they\u2019ll appear here'),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
    );
  }

  /// "Similar" — a REAL sheet of this user's mutual followers (people who
  /// follow them AND whom you also follow), not the full followers list.
  void _similarSheet(BuildContext context, WidgetRef ref, RzUser user) {
    final social = ref.read(socialRepoProvider);
    final mutuals = social.mutualsWith(user.id);
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text('Mutual followers of @${user.username}',
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
            ),
            if (mutuals.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                    'No mutual followers yet — follow people to find your overlap',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12.5, color: RzColors.textSecondary)),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: mutuals.length,
                  itemBuilder: (ctx, i) {
                    final m = mutuals[i];
                    return ListTile(
                      onTap: () {
                        Navigator.pop(ctx);
                        context.push('/user/${m.id}');
                      },
                      leading: AppAvatar(src: m.avatar, size: 44),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(m.username,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ),
                          if (m.verified) ...[
                            const SizedBox(width: 4),
                            const VerifiedBadge(size: 13),
                          ],
                        ],
                      ),
                      subtitle: Text(
                          '${m.name} · ${RzFormatters.compact(social.followersOf(m.id).length)} followers',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right_rounded,
                          size: 20, color: RzColors.textTertiary),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _followingMenu(BuildContext context, WidgetRef ref, RzUser user) {
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_remove_outlined),
              title: const Text('Unfollow'),
              onTap: () {
                ref.read(socialRepoProvider).toggleFollow(user.id);
                Navigator.pop(ctx);
                snackbar(context, 'Unfollowed @${user.username}');
              },
            ),
            ListTile(
              leading: const Icon(Icons.all_inclusive_rounded,
                  color: RzColors.success),
              title: const Text('Add to Close Friends'),
              onTap: () async {
                await ref
                    .read(socialRepoProvider)
                    .setCloseFriend(user.id, true);
                if (ctx.mounted) Navigator.pop(ctx);
                snackbar(context, 'Added to Close Friends ✨');
              },
            ),
            ListTile(
              leading: const Icon(Icons.star_border_rounded,
                  color: RzColors.warning),
              title: Text(user.isFavorite ? 'Remove from Favorites' : 'Add to Favorites'),
              onTap: () {
                final i = DemoData.I.users.indexWhere((u) => u.id == user.id);
                if (i >= 0) {
                  DemoData.I.users[i] = DemoData.I.users[i]
                      .copyWith(isFavorite: !user.isFavorite);
                }
                ref.read(usersVersionProvider.notifier).state++;
                Navigator.pop(ctx);
                snackbar(context, 'Added to Favorites ⭐');
              },
            ),
            ListTile(
              leading: const Icon(Icons.notifications_off_outlined),
              title: const Text('Mute'),
              onTap: () {
                ref.read(socialRepoProvider).mute(user.id);
                Navigator.pop(ctx);
                snackbar(context, 'Muted — posts hidden from feed');
              },
            ),
          ],
        ),
      ),
    );
  }

  void _options(BuildContext context, WidgetRef ref, RzUser user) {
    final social = ref.read(socialRepoProvider);
    final blocked = ref.watch(blockedUsersProvider).contains(user.id);
    final muted = ref.watch(mutedUsersProvider).contains(user.id);
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.link_rounded),
              title: const Text('Copy profile URL'),
              onTap: () {
                Clipboard.setData(ClipboardData(
                    text: 'https://flarex.app/u/${user.username}'));
                Navigator.pop(ctx);
                snackbar(context, 'flarex.app/${user.username} copied 🔗');
              },
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_rounded),
              title: const Text('Share profile'),
              onTap: () async {
                Navigator.pop(ctx);
                await Share.share(
                    '👤 Follow @${user.username} on FLAREX KING! https://flarex.app/u/${user.username}');
              },
            ),
            ListTile(
              leading: Icon(
                  muted
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  color: muted ? RzColors.success : null),
              title: Text(muted ? 'Unmute' : 'Mute'),
              onTap: () {
                muted
                    ? social.unmute(user.id)
                    : social.mute(user.id);
                Navigator.pop(ctx);
                snackbar(
                    context, muted ? 'Unmuted ✅' : 'Muted — posts hidden');
              },
            ),
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: const Text('Restrict'),
              onTap: () {
                social.restrict(user.id);
                Navigator.pop(ctx);
                snackbar(context, 'Restricted — comments need approval');
              },
            ),
            ListTile(
              leading: Icon(Icons.block_flipped,
                  color: blocked ? RzColors.success : RzColors.danger),
              title: Text(blocked ? 'Unblock' : 'Block',
                  style: TextStyle(
                      color: blocked ? RzColors.success : RzColors.danger)),
              onTap: () {
                blocked
                    ? social.unblock(user.id)
                    : social.block(user.id);
                Navigator.pop(ctx);
                snackbar(context,
                    blocked ? 'Unblocked @${user.username}' : 'Blocked @${user.username}');
              },
            ),
            ListTile(
              leading: const Icon(Icons.flag_outlined, color: RzColors.danger),
              title: const Text('Report account',
                  style: TextStyle(color: RzColors.danger)),
              onTap: () {
                Navigator.pop(ctx);
                _reportSheet(context, ref, user);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _reportSheet(BuildContext context, WidgetRef ref, RzUser user) {
    const reasons = [
      ('Spam or fraud', Icons.money_off_rounded),
      ('Pretending to be someone else', Icons.face_retouching_off_rounded),
      ('Harassment or bullying', Icons.sentiment_very_dissatisfied_rounded),
      ('Inappropriate content', Icons.warning_amber_rounded),
      ('Something else', Icons.more_horiz_rounded),
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text('Why are you reporting this account?',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
            ),
            for (final r in reasons)
              ListTile(
                leading: Icon(r.$2, color: RzColors.textSecondary),
                title: Text(r.$1),
                onTap: () {
                  ref
                      .read(socialRepoProvider)
                      .report(user.id, r.$1);
                  Navigator.pop(ctx);
                  snackbar(
                      context, 'Report submitted — thank you 🛡️');
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final RzUser user;
  final int posts;
  final int reels;
  final List highlights;
  final bool following;
  final int followersCount;
  final int followingCount;

  const _Header({
    required this.user,
    required this.posts,
    required this.reels,
    required this.highlights,
    required this.following,
    required this.followersCount,
    required this.followingCount,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(src: user.avatar, size: 82, ring: true, online: user.isOnline),
              const Spacer(),
              _Stat(value: '$posts', label: 'Posts'),
              _Stat(
                  value: RzFormatters.compact(followersCount),
                  label: 'Followers'),
              _Stat(
                  value: RzFormatters.compact(followingCount),
                  label: 'Following'),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(user.name,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              if (user.accountType != AccountType.personal) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: RzColors.brandViolet.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    user.accountType == AccountType.creator
                        ? 'Creator'
                        : 'Business',
                    style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.accent,
                        letterSpacing: 0.4)),
                ),
              ],
            ],
          ),
          // DISTINCT PROFILE ID (defect #15) — every account's own
          // permanent 16-digit FLAREX Number on their profile card.
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: user.id));
                rzToast('FLAREX Number copied');
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: RzColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: RzColors.accent.withValues(alpha: 0.35)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.tag_rounded,
                      size: 12, color: RzColors.accent),
                  const SizedBox(width: 5),
                  Text('FLAREX Number  ${RzId.pretty(user.id)}',
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: RzColors.textSecondary)),
                ]),
              ),
            ),
          ),
          if (user.bio.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(user.bio,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13,
                      color: RzColors.textPrimary,
                      height: 1.5)),
            ),
          if (highlights.isNotEmpty)
            SizedBox(
              height: 90,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(top: 12),
                children: [
                  for (final h in highlights)
                    Container(
                      width: 72,
                      margin: const EdgeInsets.only(right: 6),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 27,
                            backgroundImage: AssetImage(h.cover),
                          ),
                          const SizedBox(height: 5),
                          Text(h.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: RzColors.textSecondary)),
                        ],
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

class _Stat extends StatelessWidget {
  final String value;
  final String label;

  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Text(value,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: RzColors.textPrimary)),
          Text(label,
              style: const TextStyle(
                  fontSize: 11.5, color: RzColors.textSecondary)),
        ],
      ),
    );
  }
}
