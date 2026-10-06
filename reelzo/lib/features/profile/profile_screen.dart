import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/rz_toast.dart';
import '../../data/services/rz_id.dart';
import '../../models/post_model.dart';
import '../../models/story_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../providers/reels_providers.dart';
import '../../providers/stories_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import '../../widgets/media_grid.dart';
import '../../widgets/rz_media.dart';
import '../../core/router/app_router.dart';
import '../../widgets/gradient_button.dart';

/// Own profile — stats, highlights, tabs (posts/reels/saved/tagged),
/// account badges, story ring, tools drawer.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 4, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  /// REFER & EARN — invite friends over WhatsApp with a pre-filled
  /// message: app pitch + the user's personal refer code. Opens WhatsApp
  /// directly; when WhatsApp isn't installed it falls back to the system
  /// share sheet so the invite ALWAYS goes out.
  Future<void> _referOnWhatsApp(
      BuildContext context, WidgetRef ref) async {
    final me = ref.read(meProvider);
    final code =
        'FLAREX KING-${me.username.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '')}';
    final text = '🎉 I\'m on FLAREX KING — the all-in-one short video & social '
        'super-app!\n\n'
        '🔥 Reels • Live • Stories • Chat • Games • Sports\n'
        '📲 Download free: '
        'https://play.google.com/store/apps/details?id=com.reelzo.reelzo\n'
        '🎁 Use my refer code: $code — we both get bonus coins!\n\n'
        '#FLAREX KING #$code';
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        await Share.share(text);
      }
    } catch (_) {
      try {
        await Share.share(text);
      } catch (_) {
        if (context.mounted) {
          snackbar(context, 'Could not open WhatsApp', error: true);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider);
    ref.watch(usersVersionProvider); // follow/unfollow refreshes counts
    final social = ref.watch(socialRepoProvider);
    final posts = ref.watch(postsByUserProvider(me.id));
    final saved = ref.watch(savedPostsProvider);
    final reels = ref.watch(userReelsProvider(me.id));
    final highlights = ref.watch(highlightsProvider(me.id));
    // REAL graph counts (not the seeded static numbers).
    final followersCount = social.followersOf(me.id).length;
    final followingCount = social.followingOf(me.id).length;
    // Posts where I'm @mentioned (incl. collabs) → Tagged tab.
    final tagged = ref
        .watch(exploreGridProvider)
        .where((p) =>
            p.userId != me.id &&
            (p.mentions.any((m) => m.toLowerCase() == me.username.toLowerCase()) ||
                p.collabUserId == me.id))
        .toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Text(me.username,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5)),
            if (me.verified) ...[
              const SizedBox(width: 5),
              const VerifiedBadge(size: 17),
            ],
            if (me.isPrivate) ...[
              const SizedBox(width: 6),
              const Icon(Icons.lock_rounded, size: 14, color: RzColors.textSecondary),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_2_rounded, size: 24),
            onPressed: () => context.push('/qr-code'),
          ),
          IconButton(
            icon: const Icon(Icons.add_box_outlined, size: 24),
            onPressed: () => openCreateSheet(context),
          ),
          IconButton(
            icon: const Icon(Icons.menu_rounded, size: 25),
            onPressed: () => context.push('/profile-tools'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ── Header ──
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          AppAvatar(src: me.avatar, size: 82, ring: true),
                          if (me.isProfessional)
                            Positioned(
                              right: -4,
                              bottom: -2,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(
                                  gradient: RzColors.brandGradient,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                    Icons.workspace_premium_rounded,
                                    size: 13,
                                    color: Colors.white),
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      _Stat(value: '${posts.length}', label: 'Posts'),
                      GestureDetector(
                        onTap: () => context.push('/followers/${me.id}',
                            extra: 0),
                        child: _Stat(
                            value: RzFormatters.compact(followersCount),
                            label: 'Followers'),
                      ),
                      GestureDetector(
                        onTap: () => context.push('/followers/${me.id}',
                            extra: 1),
                        child: _Stat(
                            value: RzFormatters.compact(followingCount),
                            label: 'Following'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(me.name,
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary)),
                  // DISTINCT PROFILE ID (defect #15) — every account's own
                  // permanent 16-digit FLAREX Number, right on the profile.
                  // Tap copies it; peers reach this account by this number.
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: GestureDetector(
                      onTap: () {
                        Clipboard.setData(
                            ClipboardData(text: me.id));
                        rzToast('FLAREX Number copied');
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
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
                          Text(
                              'FLAREX Number  ${RzId.pretty(me.id)}',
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
                  if (me.isProfessional)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(me.category,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: RzColors.textTertiary)),
                    ),
                  if (me.bio.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(me.bio,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13,
                              color: RzColors.textPrimary,
                              height: 1.5)),
                    ),
                  if (me.pronouns.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(me.pronouns,
                          style: const TextStyle(
                              fontSize: 11.5,
                              color: RzColors.textTertiary)),
                    ),
                  if (me.links.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: GestureDetector(
                        onTap: () async {
                          final raw = me.links.first.trim();
                          final uri = Uri.parse(
                              raw.startsWith('http') ? raw : 'https://$raw');
                          try {
                            final ok = await launchUrl(uri,
                                mode: LaunchMode.externalApplication);
                            if (!ok) {
                              snackbar(context, 'Could not open link',
                                  error: true);
                            }
                          } catch (_) {
                            snackbar(context, 'Could not open link',
                                error: true);
                          }
                        },
                        child: Text(me.links.first,
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: RzColors.info)),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: GhostButton(
                          label: 'Edit profile',
                          onPressed: () => context.push('/edit-profile'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GhostButton(
                          label: 'Dashboard',
                          icon: Icons.insights_rounded,
                          onPressed: () => context.push('/creator'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // REFER & EARN — invite friends over WhatsApp (msg9).
                  // Pre-filled FLAREX KING invite + the user's own refer code;
                  // opens WhatsApp directly (system share as fallback).
                  GestureDetector(
                    onTap: () => _referOnWhatsApp(context, ref),
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF25D366).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                            color: const Color(0xFF25D366).withValues(alpha: 0.55)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: Color(0xFF25D366),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.chat_rounded,
                                size: 17, color: Colors.white),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text('Refer friends on WhatsApp',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF25D366))),
                          ),
                          Icon(Icons.card_giftcard_rounded,
                              size: 18,
                              color: const Color(0xFF25D366).withValues(alpha: 0.9)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Highlights
          SliverToBoxAdapter(
            child: SizedBox(
              height: 96,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(14),
                children: [
                  GestureDetector(
                    onTap: () => _newHighlight(context),
                    child: Column(
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            border: Border.all(
                                color: RzColors.textTertiary, width: 1.2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.add_rounded,
                              size: 26, color: RzColors.textSecondary),
                        ),
                        const SizedBox(height: 5),
                        const Text('New',
                            style: TextStyle(
                                fontSize: 10.5,
                                color: RzColors.textSecondary)),
                      ],
                    ),
                  ),
                  ...highlights.map((h) => GestureDetector(
                        onTap: () => _openHighlight(context, h),
                        child: Container(
                          width: 74,
                          margin: const EdgeInsets.only(right: 4),
                          child: Column(
                            children: [
                              Container(
                                width: 58,
                                height: 58,
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: RzColors.stroke, width: 1.4),
                                ),
                                child: ClipOval(
                                  child: RzMediaImage(
                                      src: h.cover, fit: BoxFit.cover),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(h.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 10.5,
                                      color: RzColors.textSecondary)),
                            ],
                          ),
                        ))),
                ],
              ),
            ),
          ),

          // Tabs
          SliverToBoxAdapter(
            child: Column(
              children: [
                TabBar(
                  controller: _tab,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  tabs: const [
                    Tab(
                        icon: Icon(Icons.grid_on_rounded, size: 21),
                        height: 42),
                    Tab(
                        icon: Icon(Icons.play_arrow_rounded, size: 24),
                        height: 42),
                    Tab(
                        icon: Icon(Icons.bookmark_border_rounded, size: 21),
                        height: 42),
                    Tab(
                        icon: Icon(Icons.local_offer_outlined, size: 21),
                        height: 42),
                  ],
                ),
                SizedBox(
                  height: (posts.isNotEmpty || saved.isNotEmpty
                          ? (((posts.length > saved.length
                                              ? posts.length
                                              : saved.length) >
                                          tagged.length
                                      ? (posts.length > saved.length
                                          ? posts.length
                                          : saved.length)
                                      : tagged.length) /
                                  3)
                              .ceil() *
                          128 +
                          20
                          : 220)
                      .toDouble(),
                  child: TabBarView(
                    controller: _tab,
                    children: [
                      posts.isNotEmpty
                          ? MediaGrid(posts: posts)
                          : const EmptyState(
                              icon: Icons.photo_library_outlined,
                              title: 'Share your first post',
                              subtitle:
                                  'Photos and carousels you share appear here'),
                      reels.isNotEmpty
                          ? MediaGrid(
                              posts: reels
                                  .map((r) => Post(
                                        id: r.id,
                                        userId: r.userId,
                                        media: [
                                          MediaItem(
                                              type: r.videoUrl != null &&
                                                      r.videoUrl!.isNotEmpty
                                                  ? 'video'
                                                  : 'image',
                                              src: r.cover,
                                              aspect: 0.56)
                                        ],
                                        caption: r.caption,
                                      ))
                                  .toList(),
                              // REAL deep-link: tapping a reel cover opens
                              // it IN the reels feed and starts playing —
                              // not a dead fake post-detail page.
                              onTap: (fake) {
                                final idx =
                                    reels.indexWhere((r) => r.id == fake.id);
                                if (idx < 0) return;
                                ref
                                    .read(activeReelIndexProvider.notifier)
                                    .state = idx;
                                context.push('/reels');
                              })
                          : const EmptyState(
                              icon: Icons.movie_creation_outlined,
                              title: 'Create your first reel',
                              subtitle:
                                  'Short videos you share appear here'),
                      saved.isNotEmpty
                          ? MediaGrid(posts: saved)
                          : const EmptyState(
                              icon: Icons.bookmark_outline_rounded,
                              title: 'Save posts for later',
                              subtitle:
                                  'Tap the bookmark icon on any post to save it here'),
                      tagged.isNotEmpty
                          ? MediaGrid(posts: tagged)
                          : const EmptyState(
                              icon: Icons.local_offer_outlined,
                              title: 'No tagged posts',
                              subtitle:
                                  'When people tag you in their posts, they\'ll show up here'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }

  /// REAL highlight creation from your current live stories.
  void _newHighlight(BuildContext ctx) {
    final ctl = TextEditingController(text: 'New highlight');
    showDialog<bool>(
      context: ctx,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1D1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('New highlight',
            style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: ctl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                  hintText: 'Name', hintStyle: TextStyle(color: Colors.white38)),
            ),
            const SizedBox(height: 8),
            const Text('Your current live stories will be saved into it.',
                style: TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: const Text('Create')),
        ],
      ),
    ).then((ok) {
      if (ok != true) return;
      final created =
          ref.read(storiesRepoProvider).createHighlight(ctl.text.trim());
      ref.read(usersVersionProvider.notifier).state++;
      snackbar(ctx,
          created ? 'Highlight created ⭐' : 'Post a story first to make a highlight',
          error: !created);
    });
  }

  /// REAL highlight viewer — grid of the stories inside it.
  void _openHighlight(BuildContext ctx, Highlight h) {
    final items = ref.read(storiesRepoProvider).highlightItems(h);
    showDialog(
      context: ctx,
      builder: (_) => Dialog(
        backgroundColor: const Color(0xFF16121F),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text(h.title,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      size: 18, color: Colors.white54),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ]),
              const SizedBox(height: 6),
              SizedBox(
                height: 300,
                width: 300,
                child: items.isEmpty
                    ? const Center(
                        child: Text('Stories expired — highlight kept its cover',
                            style: TextStyle(
                                color: Colors.white38, fontSize: 12)))
                    : GridView.builder(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 4,
                                mainAxisSpacing: 4),
                        itemCount: items.length,
                        itemBuilder: (_, i) => ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: RzMediaImage(
                              src: items[i].media ??
                                  'assets/demo/posts/post_07.png',
                              fit: BoxFit.cover),
                        ),
                      ),
              ),
            ],
          ),
        ),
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
                  color: RzColors.textPrimary,
                  letterSpacing: -0.4)),
          Text(label,
              style: const TextStyle(
                  fontSize: 11.5, color: RzColors.textSecondary)),
        ],
      ),
    );
  }
}
