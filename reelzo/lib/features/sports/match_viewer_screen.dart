import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/sports_model.dart';
import '../../data/demo/demo_data.dart';
import '../../providers/auth_providers.dart';
import '../../providers/sports_providers.dart';
import '../../providers/subscription_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../core/router/app_router.dart';

/// Match viewer — full broadcast experience:
///  · Portrait: scoreboard + 16:9 video BELOW the status bar (never under
///    the front camera) + live match feed.
///  · Landscape: true fullscreen immersive video with floating scoreboard.
///  · Free plan: pre-roll + mid-roll ad breaks. Pro/Season: zero ads.
///  · Premium matches: subscription gate with Paytm/GPay/Navi checkout.
class MatchViewerScreen extends ConsumerStatefulWidget {
  final String matchId;

  const MatchViewerScreen({super.key, required this.matchId});

  @override
  ConsumerState<MatchViewerScreen> createState() => _MatchViewerScreenState();
}

class _MatchViewerScreenState extends ConsumerState<MatchViewerScreen>
    with SingleTickerProviderStateMixin {
  VideoPlayerController? _video;
  bool _videoFailed = false;
  bool _fullscreen = false;
  bool _showAd = false;
  int _adSecondsLeft = 0;
  Timer? _adTimer;
  Timer? _midrollTimer;
  Timer? _ambientTimer;
  late final AnimationController _fx =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..repeat();
  final _rng = Random();
  final _commentCtl = TextEditingController();
  final _comments = <(String, String)>[]; // (userId, text)
  int _watchTicks = 0;
  bool _gated = false;
  static const _ads = [
    'Ad · Swiggy Instamart — Groceries in 10 mins 🛒',
    'Ad · Dream11 — Mega contest tonight 🏆',
    'Ad · boAt — Sound that slaps 🎧',
    'Ad · CRED — Pay bills, get rewards ✨',
    'Ad · Zomato Gold — Free delivery forever 🍔',
  ];

  SportsMatch _matchOf(List<SportsMatch> list) => list.firstWhere(
      (m) => m.id == widget.matchId,
      orElse: () => list.first);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final m = _matchOf(ref.read(sportsProvider));
      final isPremium = ref.read(isPremiumProvider);
      if (m.status == MatchStatus.upcoming) {
        // Upcoming — show preview + countdown; no stream yet.
        setState(() => _videoFailed = true);
      } else if (!m.premium || isPremium) {
        _startBroadcast(isPremium);
      } else {
        setState(() => _gated = true);
      }
      _seedComments();
      _ambientTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
        if (mounted && !_showAd) _ambientComment();
      });
    });
  }

  void _seedComments() {
    const seeds = [
      'what a delivery!! 🔥',
      'that powerplay was brutal 😭',
      'stream quality is insane on FLAREX KING',
      'Dhoni Dhoni Dhoni 🦁🦁',
      'watching from Kolkata 🇮🇳',
      'this chase looks comfortable now',
      'first time here, UI is clean ✨',
      'Haaland is unreal this season ⚽',
      'burn the ball, boys! 🔥🔥',
      'better than my DTH feed honestly',
      '6!! SIXXXX 💥💥',
      'last over thriller incoming 😱',
    ];
    final users = DemoData.I.users;
    for (var i = 0; i < 8; i++) {
      _comments.add((
        users[_rng.nextInt(users.length)].id,
        seeds[_rng.nextInt(seeds.length)],
      ));
    }
    if (mounted) setState(() {});
  }

  void _ambientComment() {
    if (!mounted) return;
    if (_rng.nextInt(10) < 4) return; // bursty chatter
    const seeds = [
      'unreal 🔥', 'who is winning??', 'HHHH 😂', 'clean hit!', 'no way!!',
      'watching from Delhi 🇮🇳', 'that over was madness 😱', 'GOAL!! 🔊',
      'stream is butter smooth', 'Pro plan worth it for this quality 💜',
    ];
    final users = DemoData.I.users;
    setState(() {
      _comments.insert(0,
          (users[_rng.nextInt(users.length)].id, seeds[_rng.nextInt(seeds.length)]));
      if (_comments.length > 80) _comments.removeLast();
    });
  }

  Future<void> _startBroadcast(bool isPremium) async {
    if (!isPremium) {
      _playAd();
      _midrollTimer = Timer.periodic(const Duration(seconds: 90), (_) {
        if (mounted && !_showAd && _watchTicks > 120) _playAd();
      });
    } else {
      await _initVideo();
    }
  }

  Future<void> _initVideo() async {
    final m = _matchOf(ref.read(sportsProvider));
    try {
      final ctl = VideoPlayerController.networkUrl(Uri.parse(m.videoUrl));
      await ctl.initialize();
      ctl.setLooping(true);
      await ctl.play();
      if (!mounted) {
        ctl.dispose();
        return;
      }
      setState(() => _video = ctl);
    } catch (_) {
      if (mounted) setState(() => _videoFailed = true);
    }
  }

  void _playAd() {
    _adTimer?.cancel();
    _video?.pause();
    setState(() {
      _showAd = true;
      _adSecondsLeft = 6;
    });
    _adTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _adSecondsLeft--);
      if (_adSecondsLeft <= 0) {
        t.cancel();
        setState(() => _showAd = false);
        if (_video == null && !_videoFailed) {
          _initVideo();
        } else {
          _video?.play();
        }
      }
    });
  }

  void _enterFullscreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    setState(() => _fullscreen = true);
  }

  void _exitFullscreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    setState(() => _fullscreen = false);
  }

  @override
  void dispose() {
    _adTimer?.cancel();
    _midrollTimer?.cancel();
    _ambientTimer?.cancel();
    _fx.dispose();
    _video?.dispose();
    _commentCtl.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  void _sendComment() {
    final text = _commentCtl.text.trim();
    if (text.isEmpty) return;
    setState(() {
      // Own comment ALWAYS lands at the very top — instantly visible.
      _comments.insert(0, (DemoData.I.currentUserId, text));
      _commentCtl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final matches = ref.watch(sportsProvider);
    final m = _matchOf(matches);
    final isPremium = ref.watch(isPremiumProvider);
    final blocked = m.premium && !isPremium && _gated;
    _watchTicks++;

    if (_fullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            _videoArea(m, landscape: true),
            Positioned(
              top: 14,
              left: 14,
              right: 14,
              child: Row(
                children: [
                  _miniScoreboard(m),
                  const Spacer(),
                  _ctrlBtn(
                      Icons.close_fullscreen_rounded, 'Exit', _exitFullscreen),
                ],
              ),
            ),
            if (_showAd) _adOverlay(),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: RzColors.background,
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${m.league} · ${m.sport}',
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900)),
            Text(m.venue,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 10.5, color: RzColors.textTertiary)),
          ],
        ),
      ),
      body: Column(
        children: [
          // ── Video — sits BELOW the AppBar, never under the front camera ──
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _videoArea(m),
                Positioned(
                  top: 10,
                  left: 10,
                  child: Row(
                    children: [
                      if (m.status == MatchStatus.live)
                        _pill('● LIVE', gradient: RzColors.liveGradient)
                      else
                        _pill('PREVIEW'),
                      const SizedBox(width: 6),
                      _pill('${RzFormatters.compact(m.viewers)} watching'),
                      if (!m.premium && !isPremium) ...[
                        const SizedBox(width: 6),
                        _pill('FREE · ADS'),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  bottom: 10,
                  right: 10,
                  child: _ctrlBtn(Icons.fullscreen_rounded, 'Fullscreen',
                      _enterFullscreen),
                ),
                if (_showAd) _adOverlay(),
                if (blocked) _paywallOverlay(m),
              ],
            ),
          ),
          // ── Scoreboard strip ──
          Container(
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: RzColors.surface,
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(color: RzColors.stroke),
            ),
            child: Row(
              children: [
                _team(m.teamA, m.scoreA, m.status == MatchStatus.live),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: m.status == MatchStatus.live
                              ? RzColors.danger.withValues(alpha: 0.15)
                              : RzColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          m.status == MatchStatus.live
                              ? 'LIVE'
                              : m.status == MatchStatus.upcoming
                                  ? 'in ${m.startsInMins}m'
                                  : 'FT',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: m.status == MatchStatus.live
                                ? RzColors.danger
                                : RzColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(m.note,
                          style: const TextStyle(
                              fontSize: 9.5, color: RzColors.textTertiary)),
                    ],
                  ),
                ),
                _team(m.teamB, m.scoreB, false),
              ],
            ),
          ),
          // ── Match feed header ──
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
            child: Row(
              children: [
                const Text('Match feed',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(width: 8),
                const Icon(Icons.bolt_rounded, size: 14, color: RzColors.accent),
                const Spacer(),
                if (!isPremium)
                  GestureDetector(
                    onTap: () => context.push('/subscription'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: const Text('Remove Ads · Pro ₹99',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
          ),
          // ── Match feed (newest at TOP — your comment is always first) ──
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              itemCount: _comments.length,
              itemBuilder: (context, i) {
                final c = _comments[i];
                final user = ref.watch(userByIdProvider(c.$1));
                final mine = c.$1 == DemoData.I.currentUserId;
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: mine
                        ? RzColors.brandViolet.withValues(alpha: 0.14)
                        : RzColors.surface,
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(
                        color: mine
                            ? RzColors.accent.withValues(alpha: 0.5)
                            : RzColors.stroke),
                  ),
                  child: Row(
                    children: [
                      AppAvatar(src: user.avatar, size: 22),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(
                                text: mine ? 'You  ' : '${user.username}  ',
                                style: TextStyle(
                                    color: mine
                                        ? RzColors.accent
                                        : RzColors.textTertiary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900)),
                            TextSpan(
                                text: c.$2,
                                style: const TextStyle(
                                    color: RzColors.textPrimary,
                                    fontSize: 12)),
                          ]),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          // ── Input — SafeArea keeps it ABOVE the system nav bar ──
          Container(
            decoration: const BoxDecoration(
              color: RzColors.surface,
              border: Border(top: BorderSide(color: RzColors.stroke)),
            ),
            child: Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _commentCtl,
                          style: const TextStyle(
                              color: RzColors.textPrimary, fontSize: 13),
                          decoration: InputDecoration(
                            hintText: 'Cheer for your team…',
                            hintStyle: const TextStyle(
                                color: RzColors.textTertiary, fontSize: 12.5),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            filled: true,
                            fillColor: RzColors.surfaceHigh,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(100),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onSubmitted: (_) => _sendComment(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _sendComment,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            gradient: RzColors.brandGradient,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.send_rounded,
                              color: Colors.white, size: 18),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Video / broadcast area ────────────────────────────────────────
  Widget _videoArea(SportsMatch m, {bool landscape = false}) {
    if (_video != null && _video!.value.isInitialized) {
      return FittedBox(
        fit: landscape ? BoxFit.contain : BoxFit.cover,
        child: SizedBox(
          width: _video!.value.size.width,
          height: _video!.value.size.height,
          child: VideoPlayer(_video!),
        ),
      );
    }
    if (_videoFailed) return _animatedBroadcast(m);
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: RzColors.accent, strokeWidth: 2),
          SizedBox(height: 10),
          Text('Connecting to the broadcast…',
              style: TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ),
    );
  }

  /// Offline / failed-stream fallback — an animated pitch so the viewer
  /// never shows a dead screen.
  Widget _animatedBroadcast(SportsMatch m) {
    return AnimatedBuilder(
      animation: _fx,
      builder: (context, _) => CustomPaint(
        painter: _PitchPainter(
            t: _fx.value * 10, colorA: m.teamA.color, colorB: m.teamB.color),
        child: Container(
          alignment: Alignment.bottomLeft,
          padding: const EdgeInsets.all(10),
          child: Text('LIVE · ${m.league} — broadcast fallback',
              style: const TextStyle(color: Colors.white54, fontSize: 9)),
        ),
      ),
    );
  }

  Widget _adOverlay() {
    final ad = _ads[(_watchTicks ~/ 7) % _ads.length];
    return Container(
      color: const Color(0xE6121018),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: RzColors.brandAmber.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(100),
            ),
            child: const Text('ADVERTISEMENT',
                style: TextStyle(
                    color: RzColors.brandAmber,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2)),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 30),
            child: Text(ad,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    height: 1.4)),
          ),
          const SizedBox(height: 18),
          Text('Stream resumes in ${_adSecondsLeft}s',
              style: const TextStyle(color: Colors.white60, fontSize: 12)),
          const SizedBox(height: 12),
          if (_adSecondsLeft <= 3)
            GestureDetector(
              onTap: () {
                _adTimer?.cancel();
                setState(() {
                  _showAd = false;
                  _adSecondsLeft = 0;
                });
                if (_video == null && !_videoFailed) {
                  _initVideo();
                } else {
                  _video?.play();
                }
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(color: Colors.white30),
                ),
                child: const Text('Skip ad ▸',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800)),
              ),
            ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: () => context.push('/subscription'),
            child: const Text('Go Pro — no ads, all matches · ₹99/month',
                style: TextStyle(
                    color: RzColors.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline)),
          ),
        ],
      ),
    );
  }

  Widget _paywallOverlay(SportsMatch m) {
    return Container(
      color: const Color(0xF20D0B14),
      padding: const EdgeInsets.all(22),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.workspace_premium_rounded,
              color: RzColors.brandAmber, size: 42),
          const SizedBox(height: 10),
          const Text('Premium match',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(
            '${m.teamA.short} vs ${m.teamB.short} is exclusive to FLAREX KING Pro & Season Pass members.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 18),
          GestureDetector(
            onTap: () => context.push('/subscription'),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
              decoration: BoxDecoration(
                gradient: RzColors.brandGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text('Subscribe — Paytm · GPay · Navi',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 13)),
            ),
          ),
          const SizedBox(height: 10),
          const Text('Free plan keeps FREE matches live (with ads).',
              style: TextStyle(color: Colors.white54, fontSize: 10.5)),
        ],
      ),
    );
  }

  Widget _team(SportsTeam t, String score, bool hot) {
    return Expanded(
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Color(t.color).withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(color: Color(t.color), width: 1.6),
            ),
            child: Center(
                child: Text(t.flag, style: const TextStyle(fontSize: 17))),
          ),
          const SizedBox(height: 6),
          Text(t.short,
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: RzColors.textPrimary)),
          Text(score,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: hot ? RzColors.accent : RzColors.textPrimary)),
        ],
      ),
    );
  }

  Widget _pill(String text, {Gradient? gradient}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: gradient == null ? Colors.black54 : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(text,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4)),
      );

  Widget _ctrlBtn(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 5),
            Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _miniScoreboard(SportsMatch m) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${m.teamA.flag} ${m.scoreA}',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w900)),
          const SizedBox(width: 8),
          const Text('vs',
              style: TextStyle(color: Colors.white54, fontSize: 10)),
          const SizedBox(width: 8),
          Text('${m.scoreB} ${m.teamB.flag}',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w900)),
          const SizedBox(width: 10),
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
                color: RzColors.danger, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}

/// Broadcast-style pitch animation (fallback when the stream can't load).
class _PitchPainter extends CustomPainter {
  final double t;
  final int colorA;
  final int colorB;

  _PitchPainter({required this.t, required this.colorA, required this.colorB});

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF0E3B24);
    canvas.drawRect(Offset.zero & size, bg);

    final stripe = Paint()..color = const Color(0x11111111);
    const stripes = 8;
    for (var i = 0; i < stripes; i++) {
      if (i.isEven) {
        canvas.drawRect(
            Rect.fromLTWH(size.width * i / stripes, 0, size.width / stripes,
                size.height),
            stripe);
      }
    }

    final cx = size.width / 2 + sin(t * 1.1) * size.width * 0.32;
    final cy = size.height / 2 + cos(t * 1.7) * size.height * 0.28;
    canvas.drawCircle(Offset(cx, cy), 7, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(cx, cy),
      12 + sin(t * 3) * 3,
      Paint()
        ..color = Colors.white24
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    canvas.drawRect(Rect.fromLTWH(0, 0, 90, 6), Paint()..color = Color(colorA));
    canvas.drawRect(
      Rect.fromLTWH(size.width - 90, 0, 90, 6),
      Paint()..color = Color(colorB),
    );
  }

  @override
  bool shouldRepaint(covariant _PitchPainter old) => true;
}
