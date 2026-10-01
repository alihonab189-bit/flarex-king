import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/post_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import '../../widgets/media_grid.dart';

/// Recent searches — persisted in SharedPreferences.
final recentSearchesProvider =
    NotifierProvider<RecentSearchesNotifier, List<String>>(
        RecentSearchesNotifier.new);

class RecentSearchesNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    _load();
    return [];
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = p.getStringList('rz_recent_searches') ?? [];
    } catch (_) {}
  }

  Future<void> add(String q) async {
    q = q.trim();
    if (q.isEmpty) return;
    final next = [q, ...state.where((s) => s.toLowerCase() != q.toLowerCase())]
        .take(10)
        .toList();
    state = next;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList('rz_recent_searches', next);
    } catch (_) {}
  }

  Future<void> clear() async {
    state = [];
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('rz_recent_searches');
    } catch (_) {}
  }

  Future<void> remove(String q) async {
    state = state.where((s) => s != q).toList();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList('rz_recent_searches', state);
    } catch (_) {}
  }
}

/// Search — query across users/posts/reels/tags/audio/places with tabs.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _ctl = TextEditingController();
  bool _typed = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _commitSearch(String q) {
    if (q.trim().isNotEmpty) {
      ref.read(recentSearchesProvider.notifier).add(q);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _typed ? _ctl.text.trim() : '';
    final suggestions = ref.watch(trendingTagsProvider);
    final audio = ref.watch(trendingAudioProvider);
    final suggestedUsers = ref.watch(suggestedUsersProvider);

    final result = query.isEmpty
        ? null
        : ref.watch(searchProvider(query));

    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded, size: 24),
                onPressed: () => context.pop(),
              ),
              Expanded(
                child: TextField(
                  controller: _ctl,
                  autofocus: true,
                  onChanged: (_) => setState(() => _typed = true),
                  onSubmitted: _commitSearch,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 14,
                      color: RzColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Search users, tags, audio, places…',
                    prefixIcon: const Icon(Icons.search_rounded,
                        size: 19, color: RzColors.textTertiary),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
            ],
          ),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Top'),
              Tab(text: 'Users'),
              Tab(text: 'Reels'),
              Tab(text: 'Tags'),
              Tab(text: 'Audio'),
              Tab(text: 'Places'),
            ],
          ),
        ),
        body: result == null
            ? _DiscoverView(
                tags: suggestions,
                audio: audio,
                users: suggestedUsers,
                recents: ref.watch(recentSearchesProvider),
                onClearRecents: () =>
                    ref.read(recentSearchesProvider.notifier).clear(),
                onRemoveRecent: (q) =>
                    ref.read(recentSearchesProvider.notifier).remove(q),
                onSearchRecent: (q) {
                  setState(() {
                    _ctl.text = q;
                    _typed = true;
                  });
                  _commitSearch(q);
                },
              )
            : result.when(
                loading: () => const Center(
                    child: CircularProgressIndicator(color: RzColors.brandPink)),
                error: (e, _) => const EmptyState(
                    icon: Icons.wifi_off_rounded,
                    title: 'Search failed',
                    subtitle: 'Check your connection and try again'),
                data: (r) => r.isEmpty
                    ? EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No results for "$query"',
                        subtitle: 'Try a different keyword or check the spelling')
                    : TabBarView(children: [
                        _TopResults(result: r),
                        _UsersResult(users: r.users),
                        _ReelsResult(result: r),
                        _TagsResult(tags: r.tags),
                        _AudioResult(result: r),
                        _PlacesResult(places: r.places),
                      ]),
              ),
      ),
    );
  }
}

class _DiscoverView extends StatelessWidget {
  final List<String> tags;
  final List<String> audio;
  final List<dynamic> users;
  final List<String> recents;
  final VoidCallback onClearRecents;
  final ValueChanged<String> onRemoveRecent;
  final ValueChanged<String> onSearchRecent;

  const _DiscoverView({
    required this.tags,
    required this.audio,
    required this.users,
    required this.recents,
    required this.onClearRecents,
    required this.onRemoveRecent,
    required this.onSearchRecent,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        if (recents.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(
                  child: SectionHeader(title: 'Recent')),
              GestureDetector(
                onTap: onClearRecents,
                child: const Text('Clear all',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: RzColors.accent)),
              ),
            ],
          ),
          for (final q in recents)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history_rounded,
                  size: 20, color: RzColors.textTertiary),
              title: Text(q,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, color: RzColors.textPrimary)),
              trailing: GestureDetector(
                onTap: () => onRemoveRecent(q),
                child: const Icon(Icons.close_rounded,
                    size: 17, color: RzColors.textTertiary),
              ),
              onTap: () => onSearchRecent(q),
            ),
        ],
        const SectionHeader(title: 'Trending'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in tags)
              GestureDetector(
                onTap: () => context
                    .push('/hashtag/${t.replaceFirst('#', '')}'),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  decoration: BoxDecoration(
                    color: RzColors.surface,
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: RzColors.stroke),
                  ),
                  child: Text(t,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: RzColors.accent)),
                ),
              ),
          ],
        ),
        const SectionHeader(title: 'Trending audio'),
        ...audio.take(5).map((a) => ListTile(
              onTap: () => context.push('/music-picker'),
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.music_note_rounded,
                    color: Colors.white, size: 20),
              ),
              title: Text(a,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
              subtitle: const Text('Trending on FLAREX KING',
                  style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.playlist_add_rounded,
                  color: RzColors.textTertiary),
            )),
        const SectionHeader(title: 'Suggested for you'),
        ...users.take(5).map((u) => UserTile(
              user: u as dynamic,
              onTap: () => context.push('/user/${u.id as String}'),
              trailing: _FollowPill(userId: u.id as String),
            )),
      ],
    );
  }
}

class _TopResults extends StatelessWidget {
  final dynamic result;

  const _TopResults({required this.result});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 40),
      children: [
        if (result.users.isNotEmpty) ...[
          const SectionHeader(title: 'Users'),
          ...result.users.take(3).map((u) => UserTile(
                user: u,
                onTap: () => context.push('/user/${u.id}'),
                trailing: _FollowPill(userId: u.id),
              )),
        ],
        if (result.tags.isNotEmpty) ...[
          const SectionHeader(title: 'Tags'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in result.tags)
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: GestureDetector(
                    onTap: () => context
                        .push('/hashtag/${t.toString().replaceFirst('#', '')}'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 8),
                      decoration: BoxDecoration(
                        color: RzColors.surface,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Text(t,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: RzColors.accent)),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (result.posts.isNotEmpty) ...[
          const SectionHeader(title: 'Posts'),
          // Box-grid (a Sliver can't live inside a ListView — crash fix).
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(1),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 1,
              crossAxisSpacing: 1,
              childAspectRatio: 1,
            ),
            itemCount: result.posts.length,
            itemBuilder: (context, i) {
              final p = result.posts[i] as Post;
              return GestureDetector(
                onTap: () => context.push('/post/${p.id}'),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    mediaImage(p.media.first.src),
                    if (p.isCarousel)
                      const Positioned(
                        top: 7,
                        right: 7,
                        child: Icon(Icons.collections_rounded,
                            size: 15,
                            color: Colors.white,
                            shadows: [
                              Shadow(blurRadius: 6, color: Colors.black54)
                            ]),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _UsersResult extends StatelessWidget {
  final List<dynamic> users;

  const _UsersResult({required this.users});

  @override
  Widget build(BuildContext context) {
    return users.isEmpty
        ? const Center(child: Text('No users found'))
        : ListView(
            padding: const EdgeInsets.only(top: 6, bottom: 40),
            children: [for (final u in users) UserTile(user: u, onTap: () => context.push('/user/${u.id}'), trailing: _FollowPill(userId: u.id))],
          );
  }
}

/// Follow pill used in result rows.
class _FollowPill extends ConsumerStatefulWidget {
  final String userId;

  const _FollowPill({required this.userId});

  @override
  ConsumerState<_FollowPill> createState() => _FollowPillState();
}

class _FollowPillState extends ConsumerState<_FollowPill> {
  @override
  Widget build(BuildContext context) {
    ref.watch(usersVersionProvider);
    final repo = ref.read(socialRepoProvider);
    final following = repo.isFollowing(widget.userId);
    final requested = !following && repo.hasRequested(widget.userId);
    return GestureDetector(
      onTap: () =>
          ref.read(socialRepoProvider).toggleFollow(widget.userId),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          gradient: (following || requested) ? null : RzColors.brandGradient,
          color: (following || requested) ? RzColors.surfaceHigh : null,
          borderRadius: BorderRadius.circular(100),
          border: (following || requested)
              ? Border.all(color: RzColors.stroke)
              : null,
        ),
        child: Text(
            following
                ? 'Following'
                : requested
                    ? 'Requested'
                    : 'Follow',
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: (following || requested)
                    ? RzColors.textSecondary
                    : Colors.white)),
      ),
    );
  }
}

class _ReelsResult extends StatelessWidget {
  final dynamic result;

  const _ReelsResult({required this.result});

  @override
  Widget build(BuildContext context) {
    final reels = result.reels;
    if (reels.isEmpty) {
      return const Center(
          child: Text('No reels found',
              style: TextStyle(color: RzColors.textSecondary)));
    }
    return GridView.builder(
      padding: const EdgeInsets.all(1),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 1,
        crossAxisSpacing: 1,
        childAspectRatio: 0.66,
      ),
      itemCount: reels.length,
      itemBuilder: (context, i) => GestureDetector(
        onTap: () => context.push('/reels'),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(reels[i].cover, fit: BoxFit.cover),
            Positioned(
              left: 6,
              bottom: 6,
              child: Row(
                children: [
                  const Icon(Icons.play_arrow_rounded,
                      size: 15, color: Colors.white),
                  const SizedBox(width: 3),
                  Text(RzFormatters.compact(reels[i].views),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagsResult extends StatelessWidget {
  final List<String> tags;

  const _TagsResult({required this.tags});

  @override
  Widget build(BuildContext context) {
    return tags.isEmpty
        ? const Center(
            child: Text('No tags found',
                style: TextStyle(color: RzColors.textSecondary)))
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final t in tags)
                ListTile(
                  onTap: () =>
                      context.push('/hashtag/${t.replaceFirst('#', '')}'),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: RzColors.brandViolet.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                          color: RzColors.brandViolet.withValues(alpha: 0.4)),
                    ),
                    child: const Icon(Icons.tag_rounded,
                        color: RzColors.accent, size: 21),
                  ),
                  title: Text(t,
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary)),
                  subtitle: const Text('Trending',
                      style: TextStyle(fontSize: 11.5)),
                ),
            ],
          );
  }
}

class _AudioResult extends StatelessWidget {
  final dynamic result;

  const _AudioResult({required this.result});

  @override
  Widget build(BuildContext context) {
    return result.audio.isEmpty
        ? const Center(
            child: Text('No audio found',
                style: TextStyle(color: RzColors.textSecondary)))
        : ListView(
            padding: const EdgeInsets.all(8),
            children: [
              for (final a in result.audio)
                ListTile(
                  onTap: () => context.push('/music-picker'),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: RzColors.brandGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.music_note_rounded,
                        color: Colors.white, size: 21),
                  ),
                  title: Text(a.name,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  subtitle: Text(a.artist,
                      style: const TextStyle(fontSize: 11.5)),
                ),
            ],
          );
  }
}

class _PlacesResult extends StatelessWidget {
  final List<String> places;

  const _PlacesResult({required this.places});

  @override
  Widget build(BuildContext context) {
    return places.isEmpty
        ? const Center(
            child: Text('No places found',
                style: TextStyle(color: RzColors.textSecondary)))
        : ListView(
            padding: const EdgeInsets.all(8),
            children: [
              for (final p in places)
                ListTile(
                  onTap: () => context.push('/explore'),
                  leading: const Icon(Icons.location_on_outlined,
                      color: RzColors.accent),
                  title: Text(p,
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: RzColors.textPrimary)),
                  subtitle: const Text('Location',
                      style: TextStyle(fontSize: 11.5)),
                ),
            ],
          );
  }
}
