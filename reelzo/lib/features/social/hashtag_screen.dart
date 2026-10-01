import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/media_grid.dart';

/// Hashtag page — follow (persisted), top/recent tabs, media grid
/// of posts that actually carry this tag.
class HashtagScreen extends ConsumerStatefulWidget {
  final String tag;

  const HashtagScreen({super.key, required this.tag});

  @override
  ConsumerState<HashtagScreen> createState() => _HashtagScreenState();
}

class _HashtagScreenState extends ConsumerState<HashtagScreen> {
  bool following = false;
  String tab = 'Top';

  @override
  void initState() {
    super.initState();
    _loadFollow();
  }

  Future<void> _loadFollow() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() => following =
            p.getStringList('rz_followed_tags')?.contains(widget.tag) ?? false);
      }
    } catch (_) {}
  }

  Future<void> _toggleFollow() async {
    setState(() => following = !following);
    try {
      final p = await SharedPreferences.getInstance();
      final list = p.getStringList('rz_followed_tags') ?? [];
      following ? list.add(widget.tag) : list.remove(widget.tag);
      await p.setStringList('rz_followed_tags', list);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final posts = ref.watch(exploreGridProvider);
    // Real filter: only posts carrying this hashtag. No fake fallback —
    // an empty tag shows an honest empty state.
    final grid = posts
        .where((p) => p.hashtags.any(
            (h) => h.toLowerCase() == widget.tag.toLowerCase()))
        .toList();
    final sorted = tab == 'Recent'
        ? ([...grid]..sort((a, b) => a.minutesAgo.compareTo(b.minutesAgo)))
        : ([...grid]..sort((a, b) => b.likes.compareTo(a.likes)));

    return Scaffold(
      appBar: AppBar(title: Text('#${widget.tag}')),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration:
                            const BoxDecoration(gradient: RzColors.brandGradient, shape: BoxShape.circle),
                        child: const Icon(Icons.tag_rounded,
                            color: Colors.white, size: 32),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${grid.length} posts',
                                style: const TextStyle(
                                    fontFamily: ReelzoTheme.fontFamily,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: RzColors.textPrimary)),
                            const SizedBox(height: 2),
                            if (grid.isNotEmpty)
                              const Text('Trending',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: RzColors.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: _toggleFollow,
                        child: Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 26),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: following ? null : RzColors.brandGradient,
                            color: following ? RzColors.surfaceHigh : null,
                            borderRadius: BorderRadius.circular(100),
                            border: following
                                ? Border.all(color: RzColors.accent)
                                : null,
                          ),
                          child: Text(following ? 'Following ✓' : 'Follow',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: following
                                      ? RzColors.accent
                                      : Colors.white)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => context.push('/audio-rooms'),
                        child: Container(
                          height: 38,
                          padding:
                              const EdgeInsets.symmetric(horizontal: 16),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: RzColors.surface,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.podcasts_rounded,
                                  size: 15, color: RzColors.accent),
                              SizedBox(width: 5),
                              Text('Live rooms',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: RzColors.textPrimary)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => Share.share(
                            'Explore #${widget.tag} on FLAREX KING! https://flarex.app/t/${widget.tag}'),
                        child: Container(
                          height: 38,
                          width: 38,
                          decoration: BoxDecoration(
                            color: RzColors.surface,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          child: const Icon(Icons.ios_share_rounded,
                              size: 15, color: RzColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Top/Recent toggle
                  Row(
                    children: [
                      _TabChip(
                          label: 'Top',
                          active: tab == 'Top',
                          onTap: () => setState(() => tab = 'Top')),
                      const SizedBox(width: 8),
                      _TabChip(
                          label: 'Recent',
                          active: tab == 'Recent',
                          onTap: () => setState(() => tab = 'Recent')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (grid.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 80, 0, 40),
                child: Column(
                  children: [
                    const Icon(Icons.tag_rounded,
                        size: 56, color: RzColors.textTertiary),
                    const SizedBox(height: 12),
                    Text('No posts with #${widget.tag} yet',
                        style: const TextStyle(
                            fontSize: 14, color: RzColors.textSecondary)),
                  ],
                ),
              ),
            )
          else
            MediaGrid(posts: sorted),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _TabChip(
      {required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: RzTheme.fast,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? RzColors.brandViolet.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: active ? RzColors.accent : RzColors.textSecondary)),
      ),
    );
  }
}
