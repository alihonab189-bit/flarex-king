import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/post_model.dart';
import '../../core/router/app_router.dart';
import '../../widgets/ad_creative.dart';
import '../social/share_sheet.dart';

/// ── SPONSORED PLACEMENTS — home feed posts ─────────────────────────────
/// Ads ride inside the Following/For-you feed every few organic posts and
/// render EXACTLY like a normal post card (header, media, action row,
/// caption) with a "Sponsored" disclosure — the way Instagram runs them.
///
/// REAL behavior:
///  • CTA opens the advertiser's link in the browser (url_launcher).
///  • Like really toggles (local); share opens the REAL share sheet;
///    comments are OFF for ads (common practice); save honestly declined.
///  • Ads are synthetic — never stored in DemoData, never persisted.

/// One sponsored-post creative (drawn, Indian-market brands).
class SponsoredAdSpec {
  final String id;
  final String brand;
  final String headline;
  final String sub;
  final String cta;
  final String link;
  final String caption;
  final int creative; // palette index
  final int likes;
  final int comments;
  final int shares;
  final int views;
  final int minutesAgo;

  const SponsoredAdSpec({
    required this.id,
    required this.brand,
    required this.headline,
    required this.sub,
    required this.cta,
    required this.link,
    required this.caption,
    required this.creative,
    required this.likes,
    required this.shares,
    required this.views,
    this.comments = 0,
    this.minutesAgo = 0,
  });
}

/// One entry in the home feed — an organic post OR a sponsored placement.
class HomeFeedEntry {
  final Post? post;
  final SponsoredAdSpec? ad;

  const HomeFeedEntry.organic(Post this.post) : ad = null;
  const HomeFeedEntry.sponsored(SponsoredAdSpec this.ad) : post = null;

  bool get isAd => ad != null;
}

/// Catalog + interleave logic (mirrors [ReelAdCatalog] for the reels feed).
class PostAdCatalog {
  PostAdCatalog._();

  static const _creatives = [
    SponsoredAdSpec(
      id: 'pad_shopkart',
      brand: 'ShopKart',
      headline: 'Big Billion Days — UP TO 80% OFF',
      sub: 'Phones · Fashion · Home. 4-day sale ends Sunday',
      cta: 'Shop Now',
      link: 'https://play.google.com/store/search?q=online%20shopping&c=apps',
      caption: 'The sale everyone waited for is LIVE 🛒 #ShopKart #ad',
      creative: 1,
      likes: 91540,
      shares: 12890,
      views: 822860,
      minutesAgo: 12,
    ),
    SponsoredAdSpec(
      id: 'pad_zesty',
      brand: 'Zesty Eats',
      headline: '50% OFF your first 3 orders',
      sub: 'Biriyani, pizza, momos — delivered in 30 minutes',
      cta: 'Order Now',
      link: 'https://play.google.com/store/search?q=food%20delivery&c=apps',
      caption: 'Hungry? Your first order is half price 🍔 #ad',
      creative: 2,
      likes: 33680,
      shares: 4210,
      views: 303120,
      minutesAgo: 26,
    ),
    SponsoredAdSpec(
      id: 'pad_fantasy11',
      brand: 'Fantasy11',
      headline: 'Build your XI. Win ₹1 Crore',
      sub: 'India\u2019s biggest fantasy cricket league — T20 special',
      cta: 'Install Now',
      link:
          'https://play.google.com/store/search?q=fantasy%20cricket&c=apps',
      caption: 'Play fantasy cricket & WIN BIG 🏆 #Fantasy11 #ad',
      creative: 0,
      likes: 48210,
      shares: 7330,
      views: 433890,
      minutesAgo: 41,
    ),
    SponsoredAdSpec(
      id: 'pad_glow',
      brand: 'GLOW Beauty',
      headline: 'Festive glow collection is here ✨',
      sub: 'Flat 40% off for FLAREX KING users — code FLAREX KING40',
      cta: 'Try Now',
      link: 'https://play.google.com/store/search?q=beauty%20shopping&c=apps',
      caption: 'Festive look, sorted in one tap 💫 #ad',
      creative: 5,
      likes: 22760,
      shares: 2810,
      views: 204840,
      minutesAgo: 55,
    ),
    SponsoredAdSpec(
      id: 'pad_cryptox',
      brand: 'CryptoX',
      headline: 'Learn crypto. Earn while you scroll',
      sub: 'Start with ₹100 — zero fees on your first trade',
      cta: 'Get Started',
      link: 'https://play.google.com/store/search?q=crypto%20wallet&c=apps',
      caption: 'Your money, your moves — start today 📈 #ad',
      creative: 3,
      likes: 27490,
      shares: 3980,
      views: 247410,
      minutesAgo: 73,
    ),
    SponsoredAdSpec(
      id: 'pad_flygo',
      brand: 'FlyGo',
      headline: 'Goa flights from ₹1,999',
      sub: 'Monsoon sale — book now, travel till December',
      cta: 'Book Now',
      link: 'https://play.google.com/store/search?q=flight%20booking&c=apps',
      caption: 'Beach mode: ON. Fares this low won\u2019t last 🌊 #ad',
      creative: 4,
      likes: 18930,
      shares: 2140,
      views: 170370,
      minutesAgo: 96,
    ),
  ];

  /// Interleave ads into the organic post list: first ad after post 3,
  /// then one after every 4 organic posts (3, 7, 11, 15 …). Short feeds
  /// (< 3 posts) get no ads.
  static List<HomeFeedEntry> buildFeed(List<Post> organic) {
    if (organic.length < 3) {
      return [for (final p in organic) HomeFeedEntry.organic(p)];
    }
    final out = <HomeFeedEntry>[];
    var adIdx = 0;
    var organicSinceAd = 0;
    for (final p in organic) {
      out.add(HomeFeedEntry.organic(p));
      organicSinceAd++;
      if (organicSinceAd == 3) {
        out.add(HomeFeedEntry.sponsored(_creatives[adIdx++ % _creatives.length]));
      } else if (organicSinceAd >= 7 && (organicSinceAd - 3) % 4 == 0) {
        out.add(HomeFeedEntry.sponsored(_creatives[adIdx++ % _creatives.length]));
      }
    }
    return out;
  }
}

/// One in-feed sponsored post card — mirrors the organic PostCard layout
/// (header / media / engagement rail / caption / CTA).
class SponsoredPostCard extends StatefulWidget {
  final SponsoredAdSpec ad;

  const SponsoredPostCard({super.key, required this.ad});

  @override
  State<SponsoredPostCard> createState() => _SponsoredPostCardState();
}

class _SponsoredPostCardState extends State<SponsoredPostCard> {
  bool _liked = false;

  SponsoredAdSpec get ad => widget.ad;

  void _adInfo() => showAdInfoSheet(
        context,
        brand: ad.brand,
        cta: ad.cta,
        link: ad.link,
        placement: 'posts',
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: RzColors.surface,
        border: Border.symmetric(
            horizontal: BorderSide(color: RzColors.stroke.withValues(alpha: 0.5))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: brand avatar + name · Sponsored ──
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RzColors.brandTriGradient,
                  ),
                  child: Text(ad.brand.characters.first,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w900)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ad.brand,
                          style: const TextStyle(
                              color: RzColors.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800)),
                      Text('${RzFormatters.timeAgo(ad.minutesAgo)} · Sponsored',
                          style: const TextStyle(
                              color: RzColors.textTertiary, fontSize: 10.5)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _adInfo,
                  icon: const Icon(Icons.more_vert_rounded,
                      size: 20, color: RzColors.textSecondary),
                ),
              ],
            ),
          ),

          // ── Ad creative (drawn, animated like real media) ──
          GestureDetector(
            onTap: () => openAdLink(context, ad.link),
            child: AspectRatio(
              aspectRatio: 1.05,
              child: AdCreative(
                creativeIndex: ad.creative,
                brand: ad.brand,
                headline: ad.headline,
                sub: ad.sub,
                animate: true,
                compact: true,
              ),
            ),
          ),

          // ── Action row (same order as organic posts) ──
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
            child: Row(
              children: [
                _AdActionBtn(
                  icon: _liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: _liked ? RzColors.brandPink : RzColors.textPrimary,
                  label: RzFormatters.compact(ad.likes + (_liked ? 1 : 0)),
                  onTap: () => setState(() => _liked = !_liked),
                ),
                _AdActionBtn(
                  icon: Icons.chat_bubble_outline_rounded,
                  color: RzColors.textPrimary,
                  label: 'Off',
                  onTap: () => snackbar(
                      context, 'Comments are off for this sponsored post'),
                ),
                _AdActionBtn(
                  icon: Icons.repeat_rounded,
                  color: RzColors.textPrimary,
                  label: RzFormatters.compact(ad.shares),
                  onTap: () => openShareSheet(
                    context,
                    SharedItem(
                      kind: 'post',
                      id: ad.id,
                      caption: '${ad.brand} — ${ad.headline}',
                      media: null,
                    ),
                  ),
                ),
                const Spacer(),
                _AdActionBtn(
                  icon: Icons.bookmark_border_rounded,
                  color: RzColors.textPrimary,
                  label: '',
                  onTap: () => snackbar(
                      context, 'Ads can\u2019t be saved to a collection'),
                ),
              ],
            ),
          ),

          // ── Caption + CTA ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Text(ad.caption,
                style: const TextStyle(
                    color: RzColors.textPrimary, fontSize: 13, height: 1.4)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => openAdLink(context, ad.link),
                    child: Container(
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(ad.cta,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.2)),
                          const SizedBox(width: 6),
                          const Icon(Icons.arrow_forward_rounded,
                              size: 15, color: Colors.white),
                        ],
                      ),
                    ),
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

class _AdActionBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _AdActionBtn({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: color),
            if (label.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 5),
                child: Text(label,
                    style: const TextStyle(
                        color: RzColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800)),
              ),
          ],
        ),
      ),
    );
  }
}
