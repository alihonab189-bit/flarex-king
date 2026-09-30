import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../models/post_model.dart';
import '../../models/story_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../providers/stories_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/rz_media.dart';
import '../../core/router/app_router.dart';

/// Archive — archived stories & posts (only visible to you).
class ArchiveScreen extends ConsumerWidget {
  const ArchiveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(usersVersionProvider);
    final meId = ref.watch(meProvider).id;
    final storyItems = ref.read(storiesRepoProvider).archivedStoryItems();
    final posts = ref.watch(archivedPostsProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Archive'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Stories'),
            Tab(text: 'Posts'),
          ]),
        ),
        body: TabBarView(children: [
          storyItems.isEmpty
              ? const EmptyState(
                  icon: Icons.auto_awesome_outlined,
                  title: 'Story archive empty',
                  subtitle:
                      'Archive a story from the viewer — it lives here, only you can see it')
              : GridView.builder(
                  padding: const EdgeInsets.all(2),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 0.6,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                  ),
                  itemCount: storyItems.length,
                  itemBuilder: (context, i) {
                    final s = storyItems[i];
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (s.media != null)
                          RzMediaImage(src: s.media!, fit: BoxFit.cover)
                        else
                          Container(
                            color: RzColors.surfaceHigh,
                            padding: const EdgeInsets.all(8),
                            alignment: Alignment.center,
                            child: Text(s.text ?? '',
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 10,
                                    color: RzColors.textPrimary)),
                          ),
                      ],
                    );
                  },
                ),
          posts.isEmpty
              ? const EmptyState(
                  icon: Icons.archive_outlined,
                  title: 'No archived posts',
                  subtitle:
                      'Archive posts to hide them from your profile without deleting')
              : GridView.builder(
                  padding: const EdgeInsets.all(2),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 1,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                  ),
                  itemCount: posts.length,
                  itemBuilder: (context, i) {
                    final p = posts[i] as Post;
                    return GestureDetector(
                      onTap: () => context.push('/post/${p.id}'),
                      onLongPress: () => _postActions(context, ref, p),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RzMediaImage(src: p.media.first.src, fit: BoxFit.cover),
                          Positioned(
                            bottom: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.black45,
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: const Icon(Icons.unarchive_rounded,
                                  size: 13, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ]),
      ),
    );
  }

  void _postActions(BuildContext context, WidgetRef ref, Post post) {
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
              leading: const Icon(Icons.unarchive_rounded,
                  color: RzColors.success),
              title: const Text('Unarchive — show on profile again',
                  style: TextStyle(fontSize: 14)),
              onTap: () {
                ref.read(contentRepoProvider).unarchivePost(post.id);
                Navigator.pop(ctx);
                snackbar(context, 'Post restored to your profile ✨');
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_outline_rounded, color: RzColors.danger),
              title: const Text('Delete permanently',
                  style: TextStyle(color: RzColors.danger, fontSize: 14)),
              onTap: () {
                ref.read(contentRepoProvider).deletePost(post.id);
                Navigator.pop(ctx);
                snackbar(context, 'Post deleted');
              },
            ),
          ],
        ),
      ),
    );
  }
}
