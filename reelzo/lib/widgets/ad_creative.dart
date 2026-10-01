import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/reelzo_theme.dart';
import '../core/router/app_router.dart';

/// ── SPONSORED PLACEMENTS — shared ad kit ───────────────────────────────
/// One visual language for EVERY ad surface in FLAREX KING (reels feed, home
/// feed, stories tray + viewer, live discover). Drawn creatives — no
/// image assets, no network, animated like real content.
///
/// Used by:
///   • features/reels/reel_ads.dart      (full-screen reel ad)
///   • features/feed/post_ads.dart       (in-feed sponsored post)
///   • features/stories/sponsored_story_screen.dart (sponsored story)
///   • features/live/live_discover_screen.dart      (sponsored live card)

/// Deterministic emoji + brand palette for creative index [i].
(String, List<Color>) adPalette(int i) {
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

/// Opens the advertiser's link in the browser (fail-safe, honest toast).
Future<void> openAdLink(BuildContext context, String? link) async {
  if (link == null || link.isEmpty) return;
  final uri = Uri.parse(link);
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) snackbar(context, 'Could not open the advertiser');
  } catch (_) {
    if (context.mounted) snackbar(context, 'Could not open the advertiser');
  }
}

/// "Why am I seeing this ad?" — transparency sheet shared by all surfaces.
void showAdInfoSheet(
  BuildContext context, {
  required String brand,
  required String cta,
  String? link,
  String placement = 'posts',
}) {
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
              'This is a paid placement from $brand. FLAREX KING shows a small '
              'number of sponsored $placement between organic ones to keep '
              'the app free. Ads never read your private messages or chats.',
              style: TextStyle(
                  color: RzColors.textSecondary, fontSize: 13, height: 1.5),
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
                  openAdLink(context, link);
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
                label: Text(cta,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Small rounded "⚡ Sponsored" disclosure pill (tap = ad-info sheet).
class SponsoredChip extends StatelessWidget {
  final VoidCallback? onTap;
  final bool onDark; // white-on-dark over creatives

  const SponsoredChip({super.key, this.onTap, this.onDark = true});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: onDark ? Colors.black38 : RzColors.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
              color: onDark ? Colors.white24 : RzColors.stroke),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.campaign_rounded,
                size: 12, color: onDark ? Colors.white : RzColors.accent),
            const SizedBox(width: 4),
            Text('Sponsored',
                style: TextStyle(
                    color: onDark ? Colors.white : RzColors.textPrimary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

/// The animated DRAWN ad creative — drifting gradient + hero emoji +
/// brand wordmark + headline/sub. [compact] renders the post-card /
/// live-card variant (smaller type, tighter layout); full = story/reel.
class AdCreative extends StatefulWidget {
  final int creativeIndex;
  final String brand;
  final String headline;
  final String sub;
  final bool animate;
  final bool compact;

  const AdCreative({
    super.key,
    required this.creativeIndex,
    required this.brand,
    required this.headline,
    required this.sub,
    this.animate = true,
    this.compact = false,
  });

  @override
  State<AdCreative> createState() => _AdCreativeState();
}

class _AdCreativeState extends State<AdCreative>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 5200));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant AdCreative old) {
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
    final spec = adPalette(widget.creativeIndex);
    final compact = widget.compact;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_c.value);
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1 + 2 * t, -1),
              end: Alignment(1 - 2 * t, 1),
              colors: spec.$2,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Slow Ken Burns drift on the hero emoji — the ad "moves"
              // like real content without any video asset.
              Center(
                child: Transform.scale(
                  scale: 1.0 + 0.12 * t,
                  child: Transform.rotate(
                    angle: 0.06 * (t - 0.5),
                    child: Opacity(
                      opacity: 0.92,
                      child: Text(spec.$1,
                          style: TextStyle(
                              fontSize: MediaQuery.of(context).size.width *
                                  (compact ? 0.22 : 0.42))),
                    ),
                  ),
                ),
              ),
              // Brand wordmark — top center
              Positioned(
                top: compact ? 16 : 110,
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
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: compact ? 17 : 30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: compact ? 2 : 3.5,
                              color: Colors.white)),
                    ),
                    SizedBox(height: compact ? 6 : 10),
                    Container(
                      width: compact ? 30 : 46,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: Colors.white70,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
              // Headline + sub — lower block
              Positioned(
                left: compact ? 16 : 24,
                right: compact ? 16 : 24,
                bottom: compact ? 52 : 300,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.headline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: compact ? 17 : 25,
                            height: 1.15,
                            fontWeight: FontWeight.w900,
                            shadows: const [
                              Shadow(
                                  blurRadius: 18,
                                  color: Colors.black45,
                                  offset: Offset(0, 2))
                            ])),
                    const SizedBox(height: 6),
                    Text(widget.sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: compact ? 11.5 : 13.5,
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
