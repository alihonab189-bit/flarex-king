import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/reel_ad_catalog.dart' show ReelAdCatalog;
import '../../providers/auth_providers.dart';
import '../../providers/live_providers.dart';
import '../../widgets/ad_creative.dart';
import '../../widgets/common.dart';
import '../../widgets/app_avatar.dart';

/// Live discovery — live-now carousel grid + replays row.
class LiveDiscoverScreen extends ConsumerWidget {
  const LiveDiscoverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lives = ref.watch(liveNowProvider);
    final replays = ref.watch(liveReplaysProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Live now',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6)),
            const SizedBox(width: 10),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                gradient: RzColors.liveGradient,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text('${lives.length} LIVE',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6)),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: GestureDetector(
              onTap: () => context.push('/go-live'),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  gradient: RzColors.liveGradient,
                  borderRadius: BorderRadius.circular(100),
                  boxShadow: [
                    BoxShadow(
                      color: RzColors.danger.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const Row(
                  children: [
                    Icon(Icons.podcasts_rounded,
                        color: Colors.white, size: 17),
                    SizedBox(width: 6),
                    Text('Go live',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: lives.isEmpty && replays.isEmpty
          ? EmptyState(
              icon: Icons.podcasts_rounded,
              title: 'No lives right now',
              subtitle: 'Be the first — your followers get notified instantly',
              cta: 'Go live',
              onCta: () => context.push('/go-live'),
            )
          : CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                  sliver: SliverToBoxAdapter(
                    child: SizedBox(
                      height: 210,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        // +1 slot = the SPONSORED LIVE card (ads ride inside
                        // the live carousel like a normal room, Sponsored tag).
                        itemCount: lives.length + 1,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, i) => i == 0
                            ? const _SponsoredLiveCard()
                            : _LiveCard(
                                live: lives[i - 1], wide: i == 1),
                      ),
                    ),
                  ),
                ),
                if (replays.isNotEmpty) ...[
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 22, 16, 8),
                      child: Text('Replays you missed',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 16,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.5,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => _ReplayCard(live: replays[i]),
                        childCount: replays.length,
                      ),
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
    );
  }
}

/// SPONSORED LIVE card — rides FIRST in the live-now carousel looking
/// like a real room (drawn creative, LIVE badge, viewer count) with a
/// Sponsored disclosure. Tap = the advertiser's real link + ad info.
class _SponsoredLiveCard extends StatefulWidget {
  const _SponsoredLiveCard();

  @override
  State<_SponsoredLiveCard> createState() => _SponsoredLiveCardState();
}

class _SponsoredLiveCardState extends State<_SponsoredLiveCard> {
  late final _ad = ReelAdCatalog.spec(DateTime.now().day % 6);
  bool _infoTapped = false;

  void _adInfo() => showAdInfoSheet(
        context,
        brand: _ad.brand,
        cta: _ad.cta,
        link: _ad.link,
        placement: 'live rooms',
      );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // Guard: the tap also lands on the info chip — only open the
        // advertiser when the chip wasn't just pressed.
        if (_infoTapped) {
          _infoTapped = false;
          return;
        }
        openAdLink(context, _ad.link);
      },
      child: Container(
        width: 250,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(RzTheme.rLg),
          border: Border.all(color: RzColors.accent.withValues(alpha: 0.4)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AdCreative(
              creativeIndex: _ad.creative,
              brand: _ad.brand,
              headline: _ad.headline,
              sub: _ad.sub,
              animate: true,
              compact: true,
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.35, 1],
                  colors: [Colors.transparent, Colors.black87],
                ),
              ),
            ),
            // LIVE badge
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  gradient: RzColors.liveGradient,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.podcasts_rounded, size: 12, color: Colors.white),
                    SizedBox(width: 4),
                    Text('LIVE',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8)),
                  ],
                ),
              ),
            ),
            // Sponsored chip / viewers
            Positioned(
              top: 10,
              right: 10,
              child: GestureDetector(
                onTap: () {
                  _infoTapped = true;
                  _adInfo();
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.campaign_rounded,
                          size: 11, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(
                          '${RzFormatters.compact(_ad.views)} watching',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
            ),
            // Bottom info
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Sponsored live shopping',
                      style: TextStyle(
                          color: Colors.white70,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text('${_ad.brand} · ${_ad.cta}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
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

class _LiveCard extends ConsumerWidget {
  final dynamic live;
  final bool wide;

  const _LiveCard({required this.live, this.wide = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = ref.watch(userByIdProvider(live.hostId));
    return GestureDetector(
      onTap: () => context.push('/live/${live.id}'),
      child: Container(
        width: wide ? 290 : 220,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(RzTheme.rLg),
          border: Border.all(color: RzColors.stroke),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(live.thumbnail, fit: BoxFit.cover),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.35, 1],
                  colors: [Colors.transparent, Colors.black87],
                ),
              ),
            ),
            // LIVE badge
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  gradient: RzColors.liveGradient,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.podcasts_rounded,
                        size: 12, color: Colors.white),
                    SizedBox(width: 4),
                    Text('LIVE',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8)),
                  ],
                ),
              ),
            ),
            // Viewers
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.visibility_rounded,
                        size: 11, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(RzFormatters.compact(live.viewers),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
            // Host info
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(live.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      AppAvatar(src: host.avatar, size: 20),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(host.username,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 10.5)),
                      ),
                    ],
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

class _ReplayCard extends StatelessWidget {
  final dynamic live;

  const _ReplayCard({required this.live});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/live/${live.id}'),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(RzTheme.rMd),
          border: Border.all(color: RzColors.stroke),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(live.thumbnail, fit: BoxFit.cover),
            const Center(
              child: Icon(Icons.play_circle_fill_rounded,
                  size: 44, color: Colors.white70),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('REPLAY',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
