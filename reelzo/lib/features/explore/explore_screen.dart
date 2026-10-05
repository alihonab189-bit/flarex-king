import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/media_grid.dart';
import '../../core/router/app_router.dart';

/// Explore — trending tags, suggested accounts, masonry-style grid.
class ExploreScreen extends ConsumerWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grid = ref.watch(exploreGridProvider);
    final tags = ref.watch(trendingTagsProvider);
    final suggested = ref.watch(suggestedUsersProvider);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: GestureDetector(
          onTap: () => context.push('/explore/search'),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: RzColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: RzColors.stroke),
            ),
            child: const Row(
              children: [
                Icon(Icons.search_rounded,
                    size: 19, color: RzColors.textTertiary),
                SizedBox(width: 9),
                Text('Search FLAREX KING',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 13.5,
                        color: RzColors.textTertiary)),
              ],
            ),
          ),
        ),
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // Shortcuts — social ecosystem entry points
          SliverToBoxAdapter(
            child: SizedBox(
              height: 86,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
                children: [
                  _Shortcut(
                      icon: Icons.podcasts_rounded,
                      label: 'Audio rooms',
                      gradient: const LinearGradient(colors: [
                        Color(0xFF8B5CF6),
                        Color(0xFF6D28D9)
                      ]),
                      onTap: () => context.push('/audio-rooms')),
                  _Shortcut(
                      icon: Icons.storefront_rounded,
                      label: 'Marketplace',
                      gradient: const LinearGradient(colors: [
                        Color(0xFFEC4899),
                        Color(0xFFBE185D)
                      ]),
                      onTap: () => context.push('/marketplace')),
                  _Shortcut(
                      icon: Icons.event_rounded,
                      label: 'Events',
                      gradient: const LinearGradient(colors: [
                        Color(0xFFF59E0B),
                        Color(0xFFD97706)
                      ]),
                      onTap: () => context.push('/events')),
                  _Shortcut(
                      icon: Icons.favorite_rounded,
                      label: 'Fundraisers',
                      gradient: const LinearGradient(colors: [
                        Color(0xFF34D399),
                        Color(0xFF059669)
                      ]),
                      onTap: () => context.push('/events/fundraisers')),
                  _Shortcut(
                      icon: Icons.music_note_rounded,
                      label: 'Music',
                      gradient: const LinearGradient(colors: [
                        Color(0xFF60A5FA),
                        Color(0xFF2563EB)
                      ]),
                      onTap: () => context.push('/music-picker')),
                ],
              ),
            ),
          ),

          // Trending tags
          SliverToBoxAdapter(
            child: SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: tags.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => context.push(
                      '/hashtag/${tags[i].replaceAll('#', '')}'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: i < 2 ? RzColors.brandGradient : null,
                      color: i < 2 ? null : RzColors.surface,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Text(tags[i],
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: i < 2
                                ? Colors.white
                                : RzColors.textPrimary)),
                  ),
                ),
              ),
            ),
          ),

          // Suggested accounts
          SliverToBoxAdapter(
            child: SizedBox(
              height: 120,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(14),
                itemCount: suggested.length,
                itemBuilder: (context, i) {
                  final u = suggested[i];
                  final isFollowing = u.isFollowing;
                  return Container(
                    width: 128,
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: RzColors.surface,
                      borderRadius: BorderRadius.circular(RzTheme.rMd),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Column(
                      children: [
                        AppAvatar(src: u.avatar, size: 42, ring: true),
                        const SizedBox(height: 7),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(u.username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontFamily: ReelzoTheme.fontFamily,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: RzColors.textPrimary)),
                            ),
                            if (u.verified) ...[
                              const SizedBox(width: 3),
                              const VerifiedBadge(size: 11),
                            ],
                          ],
                        ),
                        Text('${RzFormatters.compact(u.followers)} followers',
                            style: const TextStyle(
                                fontSize: 9, color: RzColors.textTertiary)),
                        const SizedBox(height: 7),
                        GestureDetector(
                          onTap: () => ref
                              .read(socialRepoProvider)
                              .toggleFollow(u.id),
                          child: Container(
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient: isFollowing
                                  ? null
                                  : RzColors.brandGradient,
                              color: isFollowing
                                  ? RzColors.surfaceHigh
                                  : null,
                              borderRadius: BorderRadius.circular(100),
                              border: isFollowing
                                  ? Border.all(color: RzColors.stroke)
                                  : null,
                            ),
                            child: Text(
                                isFollowing ? 'Following' : 'Follow',
                                style: TextStyle(
                                    color: isFollowing
                                        ? RzColors.textSecondary
                                        : Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),

          // Grid
          MediaGrid(posts: grid),

          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }
}

/// Gradient circle shortcut into a social ecosystem surface.
class _Shortcut extends StatelessWidget {
  final IconData icon;
  final String label;
  final Gradient gradient;
  final VoidCallback onTap;

  const _Shortcut({
    required this.icon,
    required this.label,
    required this.gradient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                gradient: gradient,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(height: 5),
            Text(label,
                style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: RzColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}
