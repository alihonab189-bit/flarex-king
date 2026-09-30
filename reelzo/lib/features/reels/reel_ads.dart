import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/reel_model.dart';
import '../social/share_sheet.dart';
import '../../core/router/app_router.dart';

/// ── SPONSORED PLACEMENTS ────────────────────────────────────────────────
/// Ads inside the Reels feed. They render EXACTLY like a normal reel
/// (full-screen vertical card, engagement rail, caption block, spinning
/// disc) with a "Sponsored" label — the way Instagram/TikTok run them.
///
/// REAL behavior:
///  • CTA opens the advertiser's link in the browser (url_launcher).
///  • Like/share really work; comments are OFF for ads (common practice);
///  • Save is honestly declined ("Ads can't be saved").
///  • Ads are synthetic reels — not stored in DemoData / not persisted.
///
/// [ReelAdCatalog.buildFeed] interleaves them every ~4 organic reels.

/// One full-screen sponsored card in the reels feed — mirrors the real
/// reel page layout (rail, caption block, scrim) with ad creative art.
class SponsoredReelPage extends StatefulWidget {
  final Reel reel;
  final bool isActive;

  const SponsoredReelPage({
    super.key,
    required this.reel,
    required this.isActive,
  });

  @override
  State<SponsoredReelPage> createState() => _SponsoredReelPageState();
}

class _SponsoredReelPageState extends State<SponsoredReelPage> {
  bool _liked = false;
  bool _showHeart = false;

  Reel get ad => widget.reel;

  void _like({bool burst = false}) {
    setState(() {
      if (burst) {
        _liked = true; // double-tap always likes
      } else {
        _liked = !_liked; // single tap toggles
      }
    });
    if (burst && !_showHeart) {
      setState(() => _showHeart = true);
      Timer(const Duration(milliseconds: 650),
          () => mounted ? setState(() => _showHeart = false) : null);
    }
  }

  Future<void> _openCta() async {
    final raw = ad.adLink;
    if (raw == null || raw.isEmpty) return;
    final uri = Uri.parse(raw);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) snackbar(context, 'Could not open the advertiser');
    } catch (_) {
      if (mounted) snackbar(context, 'Could not open the advertiser');
    }
  }

  void _adInfo() {
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.campaign_rounded, color: RzColors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Why am I seeing this ad?',
                      style: TextStyle(
                          color: RzColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          fontFamily: ReelzoTheme.fontFamily)),
                ),
              ]),
              const SizedBox(height: 12),
              Text(
                'This is a paid placement from ${ad.adBrand}. FLAREX shows a '
                'small number of sponsored reels between organic ones to keep '
                'the app free. Ads never read your private messages or chats.',
                style: TextStyle(
                    color: RzColors.textSecondary,
                    fontSize: 13,
                    height: 1.5),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: RzColors.accent,
                      foregroundColor: Colors.white),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openCta();
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: Text(ad.adCta,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final spec = _palette(ad.adCreative);
    final liked = _liked;
    return GestureDetector(
      onDoubleTap: () => _like(burst: true),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // ── Ad creative (drawn, animated like a reel) ──
          _AdCreative(
            emoji: spec.$1,
            colors: spec.$2,
            brand: ad.adBrand,
            headline: ad.adHeadline,
            sub: ad.adSub,
            animate: widget.isActive,
          ),

          // Scrim (same as organic reels)
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.12, 0.55, 1],
                colors: [
                  Colors.black38,
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black87,
                ],
              ),
            ),
          ),

          // Heart burst
          if (_showHeart)
            const IgnorePointer(
              child: Center(
                child: Icon(Icons.favorite_rounded,
                    size: 110, color: Colors.white70),
              ),
            ),

          // Remix-style badge: Sponsored disclosure
          Positioned(
            top: 60,
            left: 14,
            child: GestureDetector(
              onTap: _adInfo,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.campaign_rounded,
                        size: 12, color: Colors.white),
                    const SizedBox(width: 4),
                    Text('Sponsored',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ),

          // ── Right rail ──
          Positioned(
            right: 10,
            bottom: 96,
            child: Column(
              children: [
                _RailBtn(
                  icon: liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: liked ? RzColors.brandPink : Colors.white,
                  label: RzFormatters.compact(ad.likes + (liked ? 1 : 0)),
                  onTap: () => _like(),
                ),
                _RailBtn(
                  icon: Icons.chat_bubble_rounded,
                  color: Colors.white,
                  label: 'Off',
                  onTap: () => snackbar(
                      context, 'Comments are off for this sponsored reel'),
                ),
                _RailBtn(
                  icon: Icons.repeat_rounded,
                  color: Colors.white,
                  label: RzFormatters.compact(ad.shares),
                  onTap: () => openShareSheet(
                    context,
                    SharedItem(
                      kind: 'reel',
                      id: ad.id,
                      caption: '${ad.adBrand} — ${ad.adHeadline}',
                      media: null,
                    ),
                  ),
                ),
                _RailBtn(
                  icon: Icons.bookmark_border_rounded,
                  color: Colors.white,
                  label: RzFormatters.compact(ad.saves),
                  onTap: () =>
                      snackbar(context, 'Ads can\u2019t be saved to a collection'),
                ),
                _RailBtn(
                  icon: Icons.more_vert_rounded,
                  color: Colors.white,
                  label: '',
                  onTap: _adInfo,
                ),
              ],
            ),
          ),

          // ── Bottom info block ──
          Positioned(
            left: 14,
            right: 74,
            bottom: 92,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RzColors.brandTriGradient,
                      ),
                      child: Text(ad.adBrand.characters.first,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(ad.adBrand,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14)),
                    ),
                    const SizedBox(width: 8),
                    const Text('· Sponsored',
                        style: TextStyle(
                            color: Colors.white60,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  ad.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 12),
                // CTA — the ad's real action
                GestureDetector(
                  onTap: _openCta,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(ad.adCta,
                            style: TextStyle(
                                color: spec.$2.last,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.2)),
                        const SizedBox(width: 6),
                        Icon(Icons.arrow_forward_rounded,
                            size: 15, color: spec.$2.last),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Row(
                  children: [
                    Icon(Icons.music_note_rounded,
                        size: 14, color: Colors.white),
                    SizedBox(width: 5),
                    Text('Promoted audio · FLAREX Ads',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (String, List<Color>) _palette(int i) {
    const emojis = ['🏏', '🛍️', '🍕', '🪙', '✈️', '💄'];
    const palettes = [
      [Color(0xFF043927), Color(0xFF0B6E4F), Color(0xFF05261C)],
      [Color(0xFF3B1D0F), Color(0xFFB45309), Color(0xFF2A1207)],
      [Color(0xFF3F0D12), Color(0xFFA71D31), Color(0xFF2B090D)],
      [Color(0xFF0B1B3A), Color(0xFF1D4ED8), Color(0xFF081027)],
      [Color(0xFF062A30), Color(0xFF0E7490), Color(0xFF041C21)],
      [Color(0xFF3D0A2E), Color(0xFFBE185D), Color(0xFF2A0720)],
    ];
    final k = i % palettes.length;
    return (emojis[k], palettes[k]);
  }
}

class _AdCreative extends StatefulWidget {
  final String emoji;
  final List<Color> colors;
  final String brand;
  final String headline;
  final String sub;
  final bool animate;

  const _AdCreative({
    required this.emoji,
    required this.colors,
    required this.brand,
    required this.headline,
    required this.sub,
    required this.animate,
  });

  @override
  State<_AdCreative> createState() => _AdCreativeState();
}

class _AdCreativeState extends State<_AdCreative>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 5200));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _AdCreative old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.animate && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_c.value);
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1 + 2 * t, -1),
              end: Alignment(1 - 2 * t, 1),
              colors: widget.colors,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Slow Ken Burns drift on the hero emoji — the ad "moves"
              // like a reel without any video asset.
              Center(
                child: Transform.scale(
                  scale: 1.0 + 0.12 * t,
                  child: Transform.rotate(
                    angle: 0.06 * (t - 0.5),
                    child: Opacity(
                      opacity: 0.92,
                      child: Text(widget.emoji,
                          style: TextStyle(
                              fontSize:
                                  MediaQuery.of(context).size.width * 0.42)),
                    ),
                  ),
                ),
              ),
              // Brand wordmark — top center
              Positioned(
                top: 110,
                left: 0,
                right: 0,
                child: Column(
                  children: [
                    ShaderMask(
                      shaderCallback: (b) =>
                          const LinearGradient(colors: [
                        Colors.white,
                        Color(0xFFE9D5FF)
                      ]).createShader(b),
                      child: Text(widget.brand.toUpperCase(),
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 3.5,
                              color: Colors.white)),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: 46,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: Colors.white70,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
              // Headline + sub — center-lower
              Positioned(
                left: 24,
                right: 24,
                bottom: 300,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.headline,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            height: 1.15,
                            fontWeight: FontWeight.w900,
                            shadows: [
                              Shadow(
                                  blurRadius: 18,
                                  color: Colors.black45,
                                  offset: Offset(0, 2))
                            ])),
                    const SizedBox(height: 8),
                    Text(widget.sub,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 13.5,
                            height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RailBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _RailBtn({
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
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          children: [
            Icon(icon, size: 27, color: color),
            if (label.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(label,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800)),
              ),
          ],
        ),
      ),
    );
  }
}
