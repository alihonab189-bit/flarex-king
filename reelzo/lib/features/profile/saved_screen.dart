import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/feed_providers.dart';
import '../../providers/reels_providers.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/media_grid.dart';
import '../../widgets/rz_media.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/router/app_router.dart';

/// Saved posts with REAL collections — folders backed by
/// ContentRepository.collections() (create / open / delete, persisted),
/// plus the saved-reels shortcut into the reels tab.
class SavedScreen extends ConsumerWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedPostsProvider);
    final reels = ref.watch(reelsProvider);
    final savedReels = reels.where((r) => r.saved).length;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Saved'),
          bottom: const TabBar(tabs: [Tab(text: 'All posts'), Tab(text: 'Collections')]),
        ),
        body: TabBarView(
          children: [
            // ── All posts tab
            saved.isEmpty
                ? const EmptyState(
                    icon: Icons.bookmark_border_rounded,
                    title: 'Nothing saved yet',
                    subtitle:
                        'Bookmark posts and reels to find them instantly here',
                  )
                : CustomScrollView(slivers: [
                    MediaGrid(posts: saved),
                    const SliverToBoxAdapter(child: SizedBox(height: 40)),
                  ]),

            // ── Collections tab (REAL folders)
            _CollectionsTab(savedReels: savedReels),
          ],
        ),
      ),
    );
  }
}

class _CollectionsTab extends ConsumerWidget {
  final int savedReels;
  const _CollectionsTab({required this.savedReels});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch the feed so collection counts refresh when posts are saved.
    ref.watch(feedProvider);
    final collections = ref.read(contentRepoProvider).collections();
    final names = collections.keys.toList();

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            delegate: SliverChildListDelegate([
              for (final name in names)
                _CollectionCard(
                  name: name,
                  postIds: collections[name] ?? const [],
                  onDelete: () => _confirmDelete(context, ref, name),
                ),
              _NewCollectionCard(onTap: () => _newCollection(context, ref)),
              _ReelsCollectionCard(
                count: savedReels,
                onTap: () => context.push('/reels'),
              ),
            ]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 60)),
      ],
    );
  }

  Future<void> _newCollection(BuildContext context, WidgetRef ref) async {
    final ctl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New collection'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'e.g. Recipes to try, Travel inspo…'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
              onPressed: () {
                final n = ctl.text.trim();
                if (n.isNotEmpty) Navigator.pop(ctx, n);
              },
              child: const Text('Create',
                  style: TextStyle(
                      color: RzColors.accent, fontWeight: FontWeight.w800))),
        ],
      ),
    );
    if (name == null) return;
    ref.read(contentRepoProvider).createCollection(name);
    if (context.mounted) {
      snackbar(context, 'Collection “$name” created 📁');
    }
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete collection?'),
        content: Text(
            '“$name” will be removed. Saved posts stay in your Saved list.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete',
                  style: TextStyle(color: RzColors.danger))),
        ],
      ),
    );
    if (ok == true) {
      ref.read(contentRepoProvider).deleteCollection(name);
      if (context.mounted) snackbar(context, 'Collection deleted');
    }
  }
}

/// Card for ONE real collection — first saved post as the cover thumbnail.
class _CollectionCard extends ConsumerWidget {
  final String name;
  final List<String> postIds;
  final VoidCallback onDelete;

  const _CollectionCard({
    required this.name,
    required this.postIds,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final first = postIds.isNotEmpty ? ref.watch(postByIdProvider(postIds.first)) : null;
    final cover = first?.media.first.src;

    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => _CollectionDetailScreen(name: name, postIds: postIds))),
      onLongPress: onDelete,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: RzColors.stroke),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: cover != null
                    ? RzMediaImage(src: cover, fit: BoxFit.cover)
                    : Container(
                        color: RzColors.surfaceHigh,
                        child: const Icon(Icons.folder_copy_outlined,
                            size: 34, color: RzColors.textTertiary),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary)),
                  Text(
                      '${postIds.length} item${postIds.length == 1 ? '' : 's'}'
                      '${postIds.isEmpty ? ' · long-press to delete' : ''}',
                      style: const TextStyle(
                          fontSize: 10, color: RzColors.textTertiary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full grid of one collection's posts. Tap → the same /post/:id detail
/// route used everywhere else (MediaGrid default).
class _CollectionDetailScreen extends ConsumerWidget {
  final String name;
  final List<String> postIds;

  const _CollectionDetailScreen({required this.name, required this.postIds});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posts = [
      for (final id in postIds)
        if (ref.watch(postByIdProvider(id)) != null)
          ref.watch(postByIdProvider(id))!,
    ];

    return Scaffold(
      appBar: AppBar(title: Text('$name · ${posts.length}')),
      body: posts.isEmpty
          ? const EmptyState(
              icon: Icons.folder_open_rounded,
              title: 'Empty collection',
              subtitle:
                  'Save posts into it from any post card → Save to collection',
            )
          : CustomScrollView(
              slivers: [
                MediaGrid(posts: posts),
                const SliverToBoxAdapter(child: SizedBox(height: 40)),
              ],
            ),
    );
  }
}

class _NewCollectionCard extends StatelessWidget {
  final VoidCallback onTap;
  const _NewCollectionCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: RzColors.textTertiary.withValues(alpha: 0.4)),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, size: 30, color: RzColors.accent),
            SizedBox(height: 6),
            Text('New collection',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: RzColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

class _ReelsCollectionCard extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const _ReelsCollectionCard({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: RzColors.brandTint(0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: RzColors.brandViolet.withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.play_circle_fill_rounded,
                size: 32, color: RzColors.accent),
            const SizedBox(height: 6),
            const Text('Saved reels',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            Text(count == 1 ? '1 item · view in Reels' : '$count items · view in Reels',
                style: const TextStyle(
                    fontSize: 10, color: RzColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}
