import 'reel_model.dart';

/// ── SPONSORED PLACEMENTS — ad catalog ───────────────────────────────────
/// Ads ride inside the Reels feed every few organic reels and render
/// exactly like normal reels (Instagram-style). They are SYNTHETIC reels:
/// never stored in DemoData, never persisted by RzStore, never mutated by
/// view counting — the creative is drawn by [SponsoredReelPage] from the
/// ad fields on [Reel].
class ReelAdCatalog {
  ReelAdCatalog._();

  static const _creatives = [
    _AdSpec(
      brand: 'Fantasy11',
      headline: 'Build your XI. Win ₹1 Crore',
      sub: 'India\u2019s biggest fantasy cricket league — T20 special',
      cta: 'Install Now',
      emoji: '🏏',
      link: 'https://play.google.com/store/search?q=fantasy%20cricket&c=apps',
      starts: 48210,
    ),
    _AdSpec(
      brand: 'ShopKart',
      headline: 'Big Billion Days — UP TO 80% OFF',
      sub: 'Phones · Fashion · Home. 4-day sale ends Sunday',
      cta: 'Shop Now',
      emoji: '🛍️',
      link: 'https://play.google.com/store/search?q=online%20shopping&c=apps',
      starts: 91540,
    ),
    _AdSpec(
      brand: 'Zesty Eats',
      headline: '50% OFF your first 3 orders',
      sub: 'Biriyani, pizza, momos — delivered in 30 minutes',
      cta: 'Order Now',
      emoji: '🍕',
      link: 'https://play.google.com/store/search?q=food%20delivery&c=apps',
      starts: 33680,
    ),
    _AdSpec(
      brand: 'CryptoX',
      headline: 'Learn crypto. Earn while you scroll',
      sub: 'Start with ₹100 — zero fees on your first trade',
      cta: 'Get Started',
      emoji: '🪙',
      link: 'https://play.google.com/store/search?q=crypto%20wallet&c=apps',
      starts: 27490,
    ),
    _AdSpec(
      brand: 'FlyGo',
      headline: 'Goa flights from ₹1,999',
      sub: 'Monsoon sale — book now, travel till December',
      cta: 'Book Now',
      emoji: '✈️',
      link: 'https://play.google.com/store/search?q=flight%20booking&c=apps',
      starts: 18930,
    ),
    _AdSpec(
      brand: 'GLOW Beauty',
      headline: 'Festive glow collection is here ✨',
      sub: 'Flat 40% off for FLAREX KING users — code FLAREX KING40',
      cta: 'Try Now',
      emoji: '💄',
      link: 'https://play.google.com/store/search?q=beauty%20shopping&c=apps',
      starts: 22760,
    ),
  ];

  static const _captions = [
    'Play fantasy cricket & WIN BIG 🏆 #Fantasy11 #ad',
    'The sale everyone waited for is LIVE 🛒 #ShopKart #ad',
    'Hungry? Your first order is half price 🍔 #ad',
    'Your money, your moves — start today 📈 #ad',
    'Beach mode: ON. Fares this low won\u2019t last 🌊 #ad',
    'Festive look, sorted in one tap 💫 #ad',
  ];

  /// Read-only creative view for NON-reel surfaces (sponsored stories,
  /// live discover) so one campaign looks coherent across the app.
  static ({String brand, String headline, String sub, String cta,
      String link, String caption, int creative, int views}) spec(int k) {
    final i = k % _creatives.length;
    final s = _creatives[i];
    return (
      brand: s.brand,
      headline: s.headline,
      sub: s.sub,
      cta: s.cta,
      link: s.link,
      caption: _captions[i],
      creative: i,
      views: s.starts,
    );
  }

  /// Build the sponsored reel for insertion position [k] (0-based among
  /// ads). Rotates the creative catalog deterministically.
  static Reel ad(int k) {
    final s = _creatives[k % _creatives.length];
    return Reel(
      id:
          'ad_${s.brand.toLowerCase().replaceAll(' ', '')}_${k % _creatives.length}',
      userId: 'u01',
      cover: '', // creative is drawn — no image asset needed
      caption: _captions[k % _creatives.length],
      hashtags: const ['ad'],
      audio: const AudioTrack(name: 'Promoted Sound', artist: 'FLAREX KING Ads'),
      likes: s.starts,
      comments: 0,
      shares: s.starts ~/ 7,
      saves: 0,
      views: s.starts * 9,
      liked: false,
      saved: false,
      location: 'Sponsored',
      isSponsored: true,
      adBrand: s.brand,
      adHeadline: s.headline,
      adSub: s.sub,
      adCta: s.cta,
      adLink: s.link,
      adCreative: k % _creatives.length,
      adStarts: s.starts,
    );
  }

  /// Interleave ads into the organic reels list: first ad after reel 3,
  /// then one after every 4 organic reels (3, 7, 11, 15 …). With a short
  /// feed (< 3 reels) no ads are injected at all.
  static List<Reel> buildFeed(List<Reel> organic) {
    if (organic.length < 3) return organic;
    final out = <Reel>[];
    var adIdx = 0;
    var organicSinceAd = 0;
    for (final r in organic) {
      out.add(r);
      organicSinceAd++;
      if (organicSinceAd == 3) {
        out.add(ad(adIdx++));
      } else if (organicSinceAd >= 7 && (organicSinceAd - 3) % 4 == 0) {
        out.add(ad(adIdx++));
      }
    }
    return out;
  }
}

class _AdSpec {
  final String brand;
  final String headline;
  final String sub;
  final String cta;
  final String emoji;
  final String link;
  final int starts;

  const _AdSpec({
    required this.brand,
    required this.headline,
    required this.sub,
    required this.cta,
    required this.emoji,
    required this.link,
    required this.starts,
  });
}
