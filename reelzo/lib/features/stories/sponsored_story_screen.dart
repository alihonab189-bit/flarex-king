import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../models/reel_ad_catalog.dart' show ReelAdCatalog;
import '../../widgets/ad_creative.dart';

/// ── SPONSORED STORY ─────────────────────────────────────────────────────
/// Full-screen sponsored story opened from the stories tray ("Sponsored"
/// ring tile). Renders exactly like a real story: black canvas, animated
/// drawn creative, top progress bar, brand header, CTA, swipe-down to
/// close. Auto-advances (closes) after 12s like a story would.
class SponsoredStoryScreen extends StatefulWidget {
  final int adIndex;

  const SponsoredStoryScreen({super.key, this.adIndex = 0});

  @override
  State<SponsoredStoryScreen> createState() => _SponsoredStoryScreenState();
}

class _SponsoredStoryScreenState extends State<SponsoredStoryScreen> {
  static const _total = Duration(seconds: 12);
  Timer? _timer;
  int _elapsedMs = 0;
  bool _paused = false;

  late final _ad = ReelAdCatalog.spec(widget.adIndex);

  @override
  void initState() {
    super.initState();
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (_paused) return;
      _elapsedMs += 50;
      if (_elapsedMs >= _total.inMilliseconds) {
        t.cancel();
        if (mounted) Navigator.of(context).maybePop();
        return;
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _adInfo() => showAdInfoSheet(
        context,
        brand: _ad.brand,
        cta: _ad.cta,
        link: _ad.link,
        placement: 'stories',
      );

  @override
  Widget build(BuildContext context) {
    final progress = (_elapsedMs / _total.inMilliseconds).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTapDown: (d) {
          // Tap left third = pause toggle area like stories hold; right = open CTA.
          if (d.localPosition.dx > MediaQuery.of(context).size.width * 0.4) {
            openAdLink(context, _ad.link);
          }
        },
        onLongPressStart: (_) => setState(() => _paused = true),
        onLongPressEnd: (_) => setState(() => _paused = false),
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 250) {
            Navigator.of(context).maybePop();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Drawn animated creative
            AdCreative(
              creativeIndex: _ad.creative,
              brand: _ad.brand,
              headline: _ad.headline,
              sub: _ad.sub,
              animate: !_paused,
            ),

            // Top/bottom scrims (story look)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 130,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black54, Colors.transparent],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 170,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black54, Colors.transparent],
                  ),
                ),
              ),
            ),

            // Progress segment + story header
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 2.6,
                              backgroundColor: Colors.white24,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                  Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 6, 0),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RzColors.brandTriGradient,
                          ),
                          child: Text(_ad.brand.characters.first,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900)),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text('${_ad.brand} · Sponsored',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                        IconButton(
                          onPressed: _adInfo,
                          icon: const Icon(Icons.more_vert_rounded,
                              color: Colors.white, size: 20),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.close_rounded,
                              color: Colors.white, size: 26),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Bottom: caption + CTA
            Positioned(
              left: 16,
              right: 16,
              bottom: 34,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_ad.caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 13.5, height: 1.4)),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: GestureDetector(
                      onTap: () => openAdLink(context, _ad.link),
                      child: Container(
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_ad.cta,
                                style: TextStyle(
                                    color: adPalette(_ad.creative)
                                        .$2
                                        .last,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3)),
                            const SizedBox(width: 8),
                            Icon(Icons.arrow_forward_rounded,
                                size: 17,
                                color: adPalette(_ad.creative).$2.last),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Center(
                    child: Text('Sponsored · tap the creative to learn more',
                        style: TextStyle(color: Colors.white54, fontSize: 10.5)),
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
