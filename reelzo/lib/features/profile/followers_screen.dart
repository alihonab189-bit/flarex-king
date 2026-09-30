import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../core/router/app_router.dart';

/// Followers / Following / Mutuals — backed by the REAL follow graph
/// (persisted edges, not fake samples). Includes follow-request approval
/// for your own private account, search and per-user follow buttons.
class FollowersScreen extends ConsumerStatefulWidget {
  final String userId;
  final int initialTab; // 0 followers · 1 following · 2 mutuals

  const FollowersScreen({super.key, required this.userId, this.initialTab = 0});

  @override
  ConsumerState<FollowersScreen> createState() => _FollowersScreenState();
}

class _FollowersScreenState extends ConsumerState<FollowersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab =
      TabController(length: 3, vsync: this, initialIndex: widget.initialTab.clamp(0, 2));
  final _search = TextEditingController();
  String _query = '';

  /// Local handled-state for follow requests: id → 'accepted' | 'declined'.
  /// Pending rows become "Accepted ✓" / "Declined" instead of disappearing.
  final Map<String, String> _handled = {};

  @override
  void dispose() {
    _tab.dispose();
    _search.dispose();
    super.dispose();
  }

  List<RzUser> _filter(List<RzUser> users) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return users;
    return users
        .where((u) =>
            u.username.toLowerCase().contains(q) ||
            u.name.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(usersVersionProvider); // reactive — follow actions refresh
    final user = ref.watch(userByIdProvider(widget.userId));
    final social = ref.watch(socialRepoProvider);

    final followers = _filter(social.followersOf(widget.userId));
    final following = _filter(social.followingOf(widget.userId));
    final mutuals = _filter(social.mutualsWith(widget.userId));
    final isMe = widget.userId == ref.watch(meProvider).id;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(user.username,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 17,
                  fontWeight: FontWeight.w900)),
          bottom: TabBar(
            controller: _tab,
            tabs: [
              Tab(text: 'Followers'),
              Tab(text: 'Following'),
              Tab(text: 'Mutuals'),
            ],
          ),
        ),
        body: Column(
          children: [
            // Search
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              child: TextField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(
                    fontSize: 13, color: RzColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Search',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 10),
                  filled: true,
                  fillColor: RzColors.surface,
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tab,
                children: [
                  _List(
                    users: followers,
                    mode: isMe ? _ListMode.myFollowers : _ListMode.followers,
                    ownerId: widget.userId,
                    handled: _handled,
                    onHandle: (id, status) =>
                        setState(() => _handled[id] = status),
                    emptyText: isMe
                        ? 'No followers yet — share something great!'
                        : 'No followers here yet',
                  ),
                  _List(
                    users: following,
                    mode: _ListMode.following,
                    ownerId: widget.userId,
                    handled: const {},
                    onHandle: (_, __) {},
                    emptyText: 'Not following anyone yet',
                  ),
                  _List(
                    users: mutuals,
                    mode: _ListMode.followers,
                    ownerId: widget.userId,
                    handled: const {},
                    onHandle: (_, __) {},
                    emptyText: 'No mutuals found',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ListMode { followers, following, myFollowers }

class _List extends ConsumerWidget {
  final List<RzUser> users;
  final _ListMode mode;
  final String ownerId;
  final String emptyText;
  final Map<String, String> handled;
  final void Function(String id, String status) onHandle;

  const _List(
      {required this.users,
      required this.mode,
      required this.ownerId,
      required this.emptyText,
      required this.handled,
      required this.onHandle});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(usersVersionProvider);
    final social = ref.watch(socialRepoProvider);
    final requests = social.incomingFollowRequests();
    // Requests handled this session (accepted/declined) — keep showing the
    // row with its outcome instead of it vanishing.
    final handledNow = [
      for (final e in handled.entries)
        if (!requests.contains(e.key)) e,
    ];
    final requestRows = mode == _ListMode.myFollowers
        ? requests.length + handledNow.length
        : 0;

    if (users.isEmpty && requestRows == 0) {
      return Center(
          child: Text(emptyText,
              style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  color: RzColors.textSecondary)));
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 6, bottom: 40),
      itemCount: users.length + requestRows,
      itemBuilder: (context, i) {
        if (mode == _ListMode.myFollowers && i < requestRows) {
          // Already-handled requests → outcome label, no buttons.
          if (i < handledNow.length) {
            final e = handledNow[i];
            final u = ref.watch(userByIdProvider(e.key));
            final accepted = e.value == 'accepted';
            return ListTile(
              leading: AppAvatar(src: u.avatar, size: 46),
              title: Text(u.username,
                  style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              subtitle: const Text('wants to follow you',
                  style: TextStyle(fontSize: 11.5)),
              trailing: Text(
                  accepted ? 'Accepted ✓' : 'Declined',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: accepted
                          ? RzColors.success
                          : RzColors.textTertiary)),
            );
          }
          // Pending request → Confirm / Delete buttons.
          final u = ref.watch(userByIdProvider(requests[i - handledNow.length]));
          return ListTile(
            leading: AppAvatar(src: u.avatar, size: 46, online: u.isOnline),
            title: Row(
              children: [
                Flexible(
                  child: Text(u.username,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary)),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: RzColors.brandAmber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('REQUEST',
                      style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.w900,
                          color: RzColors.brandAmber)),
                ),
              ],
            ),
            subtitle: const Text('wants to follow you',
                style: TextStyle(fontSize: 11.5)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () {
                    ref.read(socialRepoProvider).acceptFollowRequest(u.id);
                    onHandle(u.id, 'accepted');
                    snackbar(context, '@${u.username} approved ✅');
                  },
                  child: const Text('Confirm',
                      style: TextStyle(
                          color: RzColors.accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5)),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(socialRepoProvider).declineFollowRequest(u.id);
                    onHandle(u.id, 'declined');
                    snackbar(context, 'Request deleted');
                  },
                  child: const Text('Delete',
                      style: TextStyle(
                          color: RzColors.textSecondary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5)),
                ),
              ],
            ),
          );
        }

        final u = users[mode == _ListMode.myFollowers ? i - requestRows : i];
        final followingNow = social.isFollowing(u.id);
        final requested = social.hasRequested(u.id);

        return ListTile(
          onTap: () => context.push('/user/${u.id}'),
          leading: AppAvatar(src: u.avatar, size: 46, online: u.isOnline),
          title: Row(
            children: [
              Flexible(
                child: Text(u.username,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ),
              if (u.verified) ...[
                const SizedBox(width: 4),
                const VerifiedBadge(size: 13),
              ],
            ],
          ),
          subtitle: Text(
              '${u.name} · ${RzFormatters.compact(social.followersOf(u.id).length)} followers',
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          trailing: mode == _ListMode.myFollowers
              ? OutlinedButton(
                  onPressed: () {
                    ref
                        .read(socialRepoProvider)
                        .removeFollower(u.id, ownerId);
                    snackbar(context, 'Removed @${u.username}');
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    side: const BorderSide(color: RzColors.stroke),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(100)),
                  ),
                  child: const Text('Remove',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: RzColors.textPrimary)),
                )
              : OutlinedButton(
                  onPressed: () {
                    final result =
                        ref.read(socialRepoProvider).toggleFollow(u.id);
                    snackbar(
                        context,
                        switch (result) {
                          'followed' => 'Following @${u.username} ✅',
                          'unfollowed' => 'Unfollowed @${u.username}',
                          'requested' => 'Follow request sent to @${u.username} ⏳',
                          'cancelled' => 'Request cancelled',
                          _ => 'Done',
                        });
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    side: BorderSide(
                        color: (followingNow || requested)
                            ? RzColors.stroke
                            : RzColors.accent),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(100)),
                  ),
                  child: Text(
                      requested
                          ? 'Requested'
                          : followingNow
                              ? 'Following'
                              : 'Follow',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: (followingNow || requested)
                              ? RzColors.textPrimary
                              : RzColors.accent)),
                ),
        );
      },
    );
  }
}
