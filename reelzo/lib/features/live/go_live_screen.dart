import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/rz_permissions.dart';
import '../../providers/auth_providers.dart';
import '../../providers/live_providers.dart';
import '../../providers/reels_providers.dart';
import '../../widgets/gradient_button.dart';
import '../../core/router/app_router.dart';

/// Go-live setup — title, category, cover, guest invites, privacy.
class GoLiveScreen extends ConsumerStatefulWidget {
  const GoLiveScreen({super.key});

  @override
  ConsumerState<GoLiveScreen> createState() => _GoLiveScreenState();
}

class _GoLiveScreenState extends ConsumerState<GoLiveScreen> {
  final _title = TextEditingController();
  String _category = 'Chat';
  String _cover = 'assets/demo/live/live_01.png';
  bool _allowGuests = true;
  bool _allowComments = true;
  bool _going = false;
  bool _handedOver = false;
  bool _camReady = false;
  bool _permDenied = false;
  CameraController? _controller;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  /// REAL device camera preview for the live stream.
  Future<void> _initCamera({bool front = true}) async {
    setState(() {
      _camReady = false;
      _permDenied = false;
    });
    // Live NEEDS camera + mic — gate before the plugin touches hardware.
    final ok = await RzPermissions.ensureCamera(withMic: true);
    if (!ok) {
      if (mounted) setState(() => _permDenied = true);
      return;
    }
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('no cameras');
      final desc = cameras.firstWhere(
        (c) => (c.lensDirection == CameraLensDirection.front) == front,
        orElse: () => cameras.first,
      );
      final old = _controller;
      final ctl = CameraController(desc, ResolutionPreset.high,
          enableAudio: true);
      _controller = ctl;
      await old?.dispose();
      await ctl.initialize();
      if (!mounted) {
        await ctl.dispose();
        return;
      }
      setState(() => _camReady = true);
    } catch (_) {
      if (mounted) setState(() => _camReady = false);
    }
  }

  @override
  void dispose() {
    if (!_handedOver) _controller?.dispose();
    _title.dispose();
    super.dispose();
  }

  static const _categories = [
    'Chat', 'Music', 'Gaming', 'Food', 'Fitness', 'Fashion', 'Art', 'Tech',
  ];
  static const _covers = [
    'assets/demo/live/live_01.png',
    'assets/demo/live/live_02.png',
    'assets/demo/live/live_03.png',
    'assets/demo/live/live_04.png',
  ];

  Future<void> _goLive() async {
    setState(() => _going = true);
    // Hand the live camera over to the live room (host side preview).
    ref.read(liveCameraProvider.notifier).state = _controller;
    _handedOver = true;
    final session = await ref.read(liveRepoProvider).goLive(
          title: _title.text.trim().isEmpty
              ? "Let's hang out on FLAREX KING 💜"
              : _title.text.trim(),
          category: _category,
          cover: _cover,
          allowGuests: _allowGuests,
          allowComments: _allowComments,
        );
    ref.read(liveNowProvider.notifier).refresh();
    if (mounted) {
      context.go('/live/${session.id}');
      snackbar(context, 'You are LIVE! Followers notified 🔴');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Go live',
            style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          TextButton(
            onPressed: _going ? null : _goLive,
            child: _going
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Start',
                    style: TextStyle(
                        color: RzColors.brandPink,
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Live preview
            ClipRRect(
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              child: Stack(
                children: [
                  _camReady && _controller != null
                      ? SizedBox(
                          height: 190,
                          width: double.infinity,
                          child: CameraPreview(_controller!),
                        )
                      : _permDenied
                          ? Container(
                              height: 190,
                              width: double.infinity,
                              color: Colors.black,
                              alignment: Alignment.center,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.videocam_off_rounded,
                                      color: Colors.white54, size: 34),
                                  const SizedBox(height: 10),
                                  const Text(
                                      'Camera & mic access needed to go live',
                                      style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 12)),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      ElevatedButton(
                                        onPressed: _initCamera,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: Colors.black,
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 16, vertical: 8),
                                        ),
                                        child: const Text('Try again',
                                            style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800)),
                                      ),
                                      const SizedBox(width: 10),
                                      OutlinedButton(
                                        onPressed: openAppSettings,
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.white,
                                          side: const BorderSide(
                                              color: Colors.white38),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 16, vertical: 8),
                                        ),
                                        child: const Text('Settings',
                                            style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            )
                          : Image.asset(_cover,
                              height: 190,
                              width: double.infinity,
                              fit: BoxFit.cover),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        gradient: RzColors.liveGradient,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.podcasts_rounded,
                              size: 13, color: Colors.white),
                          SizedBox(width: 5),
                          Text('LIVE PREVIEW',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.8)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Cover picker
            Row(
              children: [
                for (var i = 0; i < _covers.length; i++)
                  GestureDetector(
                    onTap: () => setState(() => _cover = _covers[i]),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8, top: 8),
                      width: 52,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: _cover == _covers[i]
                            ? Border.all(color: RzColors.brandPink, width: 2)
                            : Border.all(color: RzColors.stroke),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.asset(_covers[i], fit: BoxFit.cover),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),

            Text('Title',
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              maxLength: 80,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  color: RzColors.textPrimary,
                  fontSize: 14),
              decoration: const InputDecoration(
                  hintText: "What's your stream about?",
                  counterText: ''),
            ),
            const SizedBox(height: 14),

            Text('Category',
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in _categories)
                  GestureDetector(
                    onTap: () => setState(() => _category = c),
                    child: AnimatedContainer(
                      duration: RzTheme.fast,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: _category == c
                            ? RzColors.brandGradient
                            : null,
                        color:
                            _category == c ? null : RzColors.surface,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Text(c,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _category == c
                                  ? Colors.white
                                  : RzColors.textSecondary)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _allowGuests,
              onChanged: (v) => setState(() => _allowGuests = v),
              title: const Text('Allow guest invites',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13.5,
                      color: RzColors.textPrimary)),
              subtitle: const Text('Viewers can request to join on stage'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _allowComments,
              onChanged: (v) => setState(() => _allowComments = v),
              title: const Text('Allow comments',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13.5,
                      color: RzColors.textPrimary)),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: RzColors.brandViolet.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: RzColors.brandViolet.withValues(alpha: 0.25)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 18, color: RzColors.accent),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Followers with notifications on get an alert the moment you go live. Your stream stays live while this screen is open.',
                      style: TextStyle(
                          fontSize: 11.5,
                          color: RzColors.textSecondary,
                          height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GradientButton(
              label: 'Go live now',
              height: 52,
              loading: _going,
              gradient: RzColors.liveGradient,
              onPressed: _going ? null : _goLive,
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}
