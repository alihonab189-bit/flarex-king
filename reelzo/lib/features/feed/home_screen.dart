import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../models/sports_model.dart';
import '../../models/story_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/chat_providers.dart';
import '../../providers/feed_providers.dart';
import '../../providers/sports_providers.dart';
import '../../providers/stories_providers.dart';
import '../../providers/subscription_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import 'post_ads.dart';
import 'post_card.dart';

/// Home feed — stories tray, Following/For You tabs, post cards.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(feedProvider);
    final me = ref.watch(meProvider);
    final myStory = ref.watch(myStoryProvider);
    // Wellness → "Take a break": when pauseFeedsProvider is true the feed
    // body is replaced by a paused panel (the brand bar stays).
    final paused = ref.watch(pauseFeedsProvider);
    // SPONSORED PLACEMENTS — ads interleave into the post feed every few
    // organic posts (first after 3, then every 4), rendered exactly like
    // normal post cards with a Sponsored disclosure.
    final entries = PostAdCatalog.buildFeed(feed);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Pinned brand bar — REELZO (left) + 🔔 + 🗨️ (right) are
            // ALWAYS visible, even when the feed is scrolled (Instagram style).
            SliverAppBar(
              floating: true,
              snap: true,
              pinned: true,
              backgroundColor: RzColors.background,
              surfaceTintColor: Colors.transparent,
              titleSpacing: 16,
              title: const _BrandMark(),
              actions: [
                // 🔔 Activity — Instagram-style notification centre.
                _IconBtn(
                  icon: Icons.notifications_none_rounded,
                  badge: ref.watch(unreadCountProvider),
                  onTap: () => context.push('/notifications'),
                ),
                // 🗨️ Realtime DM inbox — single & group chats, calls.
                _IconBtn(
                  icon: Icons.chat_bubble_outline_rounded,
                  badge: ref.watch(unreadDmCountProvider),
                  onTap: () => context.go('/chats'),
                ),
                const SizedBox(width: 10),
              ],
            ),
            if (paused)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _PausedPanel(),
              )
            else ...[
              // Stories tray + feed tabs scroll under the pinned bar.
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    _StoriesTray(me: me, myStory: myStory),
                    const SizedBox(height: 6),
                    const _FeedTabs(),
                    const _SportsStrip(),
                  ],
                ),
              ),
              if (feed.isEmpty)
                SliverFillRemaining(
                  child: EmptyState(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Your feed is warming up',
                    subtitle:
                        'Follow a few creators and your Following feed will come alive. Check For You meanwhile!',
                    cta: 'Explore FLAREX KING',
                    onCta: () => context.push('/explore'),
                  ),
                )
              else
                SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, i) => entries[i].isAd
                      ? SponsoredPostCard(ad: entries[i].ad!)
                      : PostCard(
                          post: entries[i].post!,
                          onOpenComments: () =>
                              _openComments(context, entries[i].post!.id),
                        ),
                ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }

  void _openComments(BuildContext context, String postId) {
    // FULL SCREEN comments page — the input can never hide under the
    // bottom navigation bar / keyboard like the old sheet did.
    context.push('/comments/$postId');
  }
}

/// Premium brand lockup — gradient flare-mark + FLAREX KING wordmark.
class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 27,
          height: 27,
          decoration: BoxDecoration(
            gradient: RzColors.brandTriGradient,
            borderRadius: BorderRadius.circular(8.5),
            boxShadow: [
              BoxShadow(
                color: RzColors.brandViolet.withValues(alpha: 0.45),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(Icons.play_arrow_rounded,
              size: 19, color: Colors.white),
        ),
        const SizedBox(width: 8),
        ShaderMask(
          shaderCallback: (b) =>
              RzColors.brandTriGradient.createShader(b),
          child: const Text(
            'FLAREX KING',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: 1.0),
          ),
        ),
      ],
    );
  }
}

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final int badge;
  final VoidCallback onTap;

  const _IconBtn({required this.icon, required this.onTap, this.badge = 0});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: onTap,
          icon: Icon(icon, size: 26, color: RzColors.textPrimary),
        ),
        if (badge > 0)
          Positioned(
            right: 4,
            top: 5,
            child: Container(
              constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: RzColors.liveGradient,
                shape: badge < 10 ? BoxShape.circle : BoxShape.rectangle,
                borderRadius:
                    badge < 10 ? null : BorderRadius.circular(10),
                border: Border.all(color: RzColors.background, width: 2),
              ),
              child: Text(
                badge > 99 ? '99+' : '$badge',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1),
              ),
            ),
          ),
      ],
    );
  }
}

/// Wellness pause — calm centered panel replacing the feed while
/// pauseFeedsProvider is true ("Take a break" from settings).
class _PausedPanel extends ConsumerWidget {
  const _PausedPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: RzColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: RzColors.stroke),
              ),
              child: const Icon(Icons.pause_rounded,
                  size: 38, color: RzColors.accent),
            ),
            const SizedBox(height: 22),
            const Text('FLAREX KING is paused',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 8),
            const Text(
                'Your feeds are taking a break. Notifications are still delivered — jump back in whenever you\u2019re ready.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12.5, height: 1.5,
                    color: RzColors.textSecondary)),
            const SizedBox(height: 26),
            GestureDetector(
              onTap: () =>
                  ref.read(pauseFeedsProvider.notifier).set(false),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 34),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_arrow_rounded,
                        color: Colors.white, size: 20),
                    SizedBox(width: 6),
                    Text('Resume',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live sports score strip — FLAREX League & user sports streams ticking
/// feed; tap a card to watch, tap the tail for the full schedule.
class _SportsStrip extends ConsumerWidget {
  const _SportsStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(sportsProvider);
    final isPremium = ref.watch(isPremiumProvider);
    final live = matches
        .where((m) => m.status == MatchStatus.live)
        .take(4)
        .toList();
    if (live.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              const Text('🏏 FLAREX LEAGUE · LIVE',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: RzColors.textPrimary)),
              const Spacer(),
              GestureDetector(
                onTap: () => context.push('/sports'),
                child: const Text('See all',
                    style: TextStyle(
                        color: RzColors.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: live.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              if (i == live.length) {
                return GestureDetector(
                  onTap: () => context.push('/sports'),
                  child: Container(
                    width: 74,
                    decoration: BoxDecoration(
                      color: RzColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.sports_baseball_rounded,
                            color: RzColors.accent, size: 22),
                        SizedBox(height: 4),
                        Text('Schedule',
                            style: TextStyle(
                                color: RzColors.textSecondary, fontSize: 9.5)),
                      ],
                    ),
                  ),
                );
              }
              final m = live[i];
              return GestureDetector(
                onTap: () => context.push('/match/${m.id}'),
                child: Container(
                  width: 190,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: RzColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: RzColors.danger.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                                color: RzColors.danger,
                                shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 4),
                          Text('LIVE',
                              style: TextStyle(
                                  color: RzColors.danger,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900)),
                          const Spacer(),
                          if (m.premium && !isPremium)
                            const Icon(Icons.lock_rounded,
                                size: 10, color: RzColors.brandAmber)
                          else
                            Text(m.premium ? 'PRO' : 'FREE',
                                style: TextStyle(
                                    color: m.premium
                                        ? RzColors.brandAmber
                                        : RzColors.success,
                                    fontSize: 8,
                                    fontWeight: FontWeight.w900)),
                        ],
                      ),
                      const Spacer(),
                      Text('${m.teamA.flag} ${m.teamA.short}  ${m.scoreA}',
                          style: const TextStyle(
                              color: RzColors.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('${m.teamB.flag} ${m.teamB.short}  ${m.scoreB}',
                          style: const TextStyle(
                              color: RzColors.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w800)),
                      Text(m.note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: RzColors.textTertiary, fontSize: 8)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FeedTabs extends ConsumerWidget {
  const _FeedTabs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: RzColors.stroke),
      ),
      child: Row(
        children: [
          _TabBtn(
            label: 'Following',
            active: ref.watch(feedTabProvider) == FeedTab.following,
            onTap: () =>
                ref.read(feedProvider.notifier).switchTab(FeedTab.following),
          ),
          _TabBtn(
            label: 'Favorites',
            active: ref.watch(feedTabProvider) == FeedTab.favorites,
            onTap: () =>
                ref.read(feedProvider.notifier).switchTab(FeedTab.favorites),
          ),
          _TabBtn(
            label: 'For you',
            active: ref.watch(feedTabProvider) == FeedTab.forYou,
            onTap: () =>
                ref.read(feedProvider.notifier).switchTab(FeedTab.forYou),
          ),
        ],
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _TabBtn({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: RzTheme.fast,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: active ? RzColors.brandGradient : null,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(label,
              style: TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : RzColors.textSecondary)),
        ),
      ),
    );
  }
}

class _StoriesTray extends ConsumerWidget {
  final RzUser me;
  final StoryGroup? myStory;

  const _StoriesTray({required this.me, required this.myStory});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tray = ref.watch(storyTrayProvider);

    return SizedBox(
      height: 108,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          // Your story — add or view
          GestureDetector(
            onTap: () {
              if (myStory != null) {
                context.push('/story/${me.id}');
              } else {
                context.push('/story-create');
              }
            },
            child: SizedBox(
              width: 68,
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AppAvatar(src: me.avatar, size: 60, ring: myStory != null),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            gradient: RzColors.brandGradient,
                            shape: BoxShape.circle,
                            border:
                                Border.all(color: RzColors.background, width: 2.4),
                          ),
                          child: const Icon(Icons.add_rounded,
                              size: 14, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text('Your story',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 10.5,
                          color: RzColors.textSecondary)),
                ],
              ),
            ),
          ),
          ...tray.map((g) {
            final user = ref.watch(userByIdProvider(g.userId));
            return GestureDetector(
              onTap: () => context.push('/story/${user.id}'),
              child: Container(
                width: 68,
                margin: const EdgeInsets.only(left: 12),
                child: Column(
                  children: [
                    AppAvatar(
                      src: user.avatar,
                      size: 60,
                      ring: true,
                      ringSeen: !g.hasUnseen,
                    ),
                    const SizedBox(height: 6),
                    Text(user.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 10.5,
                            color: RzColors.textSecondary)),
                  ],
                ),
              ),
            );
          }),
          // SPONSORED story tile — full-screen ad, story-style viewer.
          GestureDetector(
            onTap: () => context.push(
                '/sponsored-story?i=${DateTime.now().day % 6}'),
            child: Container(
              width: 68,
              margin: const EdgeInsets.only(left: 12),
              child: Column(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    padding: const EdgeInsets.all(2.6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RzColors.brandTriGradient,
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(2.4),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: RzColors.background,
                      ),
                      alignment: Alignment.center,
                      child: ShaderMask(
                        shaderCallback: (b) =>
                            RzColors.brandTriGradient.createShader(b),
                        child: const Icon(Icons.campaign_rounded,
                            size: 27, color: Colors.white),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text('Ads',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: RzColors.accent)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
