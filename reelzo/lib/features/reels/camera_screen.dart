import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/media_picker.dart';
import '../../core/utils/audio_selection.dart';
import '../../core/utils/rz_permissions.dart';
import '../../providers/reels_providers.dart';
import '../../widgets/common.dart';
import '../../core/router/app_router.dart';

/// Camera capture screen — REAL device camera preview (front/back flip),
/// video recording with timer, speed/effects chrome, and gallery pick.
/// If the camera is unavailable (permission denied / emulator), falls
/// back to the bundled demo viewfinder so nothing ever dead-ends.
class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({super.key});

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _camReady = false;
  bool _camFailed = false;
  bool _permDenied = false;
  bool _front = false;
  bool _recording = false;
  int _recordedSecs = 0;
  Timer? _timer;
  FlashMode _flash = FlashMode.off;
  int _countdown = 0; // 0 = off → 3 → 5 → off
  int _countingDown = 0; // live countdown tick shown as overlay
  double _speed = 1.0;
  int _effect = 0;
  int _align = 0;
  String? _music;

  static const _effects = ['None', 'Glitch', 'VHS', 'Retro', 'Glow', 'Mono'];
  static const _arts = [
    'assets/demo/reels/reel_01.png',
    'assets/demo/reels/reel_03.png',
    'assets/demo/reels/reel_05.png',
    'assets/demo/reels/reel_07.png',
  ];
  int _art = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  Future<void> _initCamera() async {
    setState(() {
      _camReady = false;
      _permDenied = false;
    });
    // Runtime gate: without CAMERA (+MIC) the plugin throws and the
    // screen used to dead-end silently. Ask FIRST, explain on denial.
    final granted = await RzPermissions.ensureCamera(withMic: true);
    if (!granted) {
      if (!mounted) return;
      setState(() {
        _permDenied = true;
        _camFailed = false;
      });
      return;
    }
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('no cameras');
      final desc = cameras.firstWhere(
        (c) =>
            (c.lensDirection == CameraLensDirection.front) == _front &&
            c.lensDirection != CameraLensDirection.external,
        orElse: () => cameras.first,
      );
      final old = _controller;
      final ctl = CameraController(desc, ResolutionPreset.high,
          enableAudio: true, imageFormatGroup: ImageFormatGroup.jpeg);
      _controller = ctl;
      await old?.dispose();
      await ctl.initialize();
      if (!mounted) {
        await ctl.dispose();
        return;
      }
      setState(() {
        _camReady = true;
        _camFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _camFailed = true;
        _camReady = false;
      });
    }
  }

  /// Full-screen recovery panel when the user denied camera access.
  Widget _permissionPanel() {
    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(
                gradient: RzColors.brandGradient, shape: BoxShape.circle),
            child: const Icon(Icons.photo_camera_rounded,
                color: Colors.white, size: 38),
          ),
          const SizedBox(height: 20),
          const Text('Camera access needed',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text(
              'FLAREX KING needs camera & microphone access to record reels,\nstories and go live. Grant it to continue.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.5)),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: () async {
                  await RzPermissions.ensureCamera(withMic: true);
                  if (mounted) _initCamera();
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(100)),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () => openAppSettings(),
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: const Text('Open Settings'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(100)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Release the camera when backgrounded, resume when back.
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _controller?.dispose();
      if (mounted) {
        setState(() {
          _controller = null;
          _camReady = false;
        });
      }
    } else if (state == AppLifecycleState.resumed &&
        _controller == null &&
        !_camFailed) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  /// REAL torch/flash toggle via the camera plugin (never silent).
  Future<void> _cycleFlash() async {
    final ctl = _controller;
    final next =
        _flash == FlashMode.torch ? FlashMode.off : FlashMode.torch;
    setState(() => _flash = next);
    try {
      await ctl?.setFlashMode(next);
    } catch (_) {
      if (mounted) {
        snackbar(context, 'Flash not available on this camera', error: true);
      }
    }
  }

  Future<void> _toggleRecord() async {
    final ctl = _controller;
    if (_countingDown > 0) return; // already counting down — ignore re-entry
    if (_recording) {
      _timer?.cancel();
      setState(() => _recording = false);
      try {
        final file = await ctl?.stopVideoRecording();
        if (file != null) {
          final path = await RzMediaPicker.persistFile(file.path, 'vid');
          ref.read(reelDraftProvider.notifier).state =
              MediaPick(path: path, isVideo: true);
          if (_recordedSecs > 0 && mounted) context.push('/reel-editor');
        }
      } catch (_) {
        if (mounted) {
          snackbar(context, 'Recording failed — try again', error: true);
        }
      }
      return;
    }
    if (ctl == null || !ctl.value.isInitialized) {
      if (_permDenied) {
        snackbar(context, 'Grant camera access first', error: true);
        return;
      }
      // Demo fallback: straight to the editor — but only when there is
      // actually a draft to edit (never silently publish a stale one).
      if (ref.read(reelDraftProvider) == null) {
        snackbar(context, 'Camera not ready — try again', error: true);
        return;
      }
      context.push('/reel-editor');
      return;
    }
    try {
      // REAL countdown timer — big white number before recording starts.
      if (_countdown > 0) {
        for (var c = _countdown; c > 0; c--) {
          if (!mounted) return;
          setState(() => _countingDown = c);
          await Future.delayed(const Duration(seconds: 1));
        }
        if (!mounted) return;
        setState(() => _countingDown = 0);
      }
      await ctl.prepareForVideoRecording();
      await ctl.startVideoRecording();
      setState(() {
        _recording = true;
        _recordedSecs = 0;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => _recordedSecs++);
        if (_recordedSecs >= 90) _toggleRecord();
      });
    } catch (_) {
      if (mounted) snackbar(context, 'Camera busy — try again', error: true);
    }
  }

  Future<void> _capturePhoto() async {
    final ctl = _controller;
    if (ctl == null || !ctl.value.isInitialized) return;
    try {
      final x = await ctl.takePicture();
      final path = await RzMediaPicker.persistFile(x.path, 'img');
      ref.read(reelDraftProvider.notifier).state = MediaPick(path: path);
      if (mounted) context.push('/reel-editor');
    } catch (_) {
      if (mounted) snackbar(context, 'Photo capture failed — try again', error: true);
    }
  }

  Future<void> _pickFromGallery() async {
    final pick = await RzMediaPicker.pickWithSheet(context, recordVideo: true);
    if (pick != null && mounted) {
      ref.read(reelDraftProvider.notifier).state = pick;
      context.push('/reel-editor');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Viewfinder — REAL camera when available, demo art otherwise
            if (_permDenied)
              _permissionPanel()
            else if (_camReady && _controller != null)
              CameraPreview(_controller!)
            else if (_camFailed)
              Image.asset(
                _arts[_art],
                fit: BoxFit.cover,
                color: _effect == 0
                    ? null
                    : const Color(0x33EC4899),
                colorBlendMode: _effect == 0 ? null : BlendMode.overlay,
              )
            else
              const Center(child: CircularProgressIndicator(color: Colors.white)),

            // Align grid
            if (_align > 0)
              IgnorePointer(
                child: CustomPaint(
                  painter: _AlignPainter(mode: _align),
                  size: MediaQuery.of(context).size,
                ),
              ),

            // Top bar
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.close_rounded,
                              color: Colors.white, size: 27),
                          onPressed: () => context.pop(),
                        ),
                        const Spacer(),
                        _SpeedPill(speed: _speed, onCycle: _cycleSpeed),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.grid_on_rounded,
                              color: Colors.white, size: 22),
                          onPressed: () =>
                              setState(() => _align = (_align + 1) % 3),
                        ),
                        IconButton(
                          icon: Icon(
                              _flash == FlashMode.torch
                                  ? Icons.flash_on_rounded
                                  : Icons.flash_off_rounded,
                              color: Colors.white,
                              size: 22),
                          onPressed: _cycleFlash,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _effects.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => GestureDetector(
                        onTap: () => setState(() => _effect = i),
                        child: AnimatedContainer(
                          duration: RzTheme.fast,
                          padding:
                              const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _effect == i
                                ? Colors.white
                                : Colors.white12,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(_effects[i],
                              style: TextStyle(
                                  color: _effect == i
                                      ? Colors.black
                                      : Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                  ),
                  if (_camFailed)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                          'Camera unavailable — check permissions in Settings',
                          style: TextStyle(
                              color: Colors.white54, fontSize: 10.5)),
                    ),
                ],
              ),
            ),

            // Countdown overlay — REAL pre-record timer
            if (_countingDown > 0)
              Positioned.fill(
                child: Container(
                  color: Colors.black38,
                  alignment: Alignment.center,
                  child: Text('$_countingDown',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 96,
                          fontWeight: FontWeight.w900)),
                ),
              ),

            // Recording indicator
            if (_recording)
              Positioned(
                top: MediaQuery.of(context).padding.top + 100,
                left: 0,
                right: 0,
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                            color: RzColors.danger, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'REC ${(_recordedSecs / 60).floor()}:${(_recordedSecs % 60).toString().padLeft(2, '0')} / 1:30',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),

            // Bottom controls
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black54],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          _SideCtl(
                            icon: Icons.music_note_rounded,
                            label: _music == null ? 'Add sound' : _music!,
                            onTap: () async {
                              final raw =
                                  await context.push<String>('/music-picker');
                              if (raw != null && mounted) {
                                final sel = PickedAudio.decode(raw);
                                setState(() => _music = sel.title);
                                ref.read(cameraMusicProvider.notifier).state =
                                    raw;
                              }
                            },
                          ),
                          _SideCtl(
                            icon: Icons.flip_camera_ios_outlined,
                            label: 'Flip',
                            onTap: () {
                              setState(() => _front = !_front);
                              _initCamera();
                            },
                          ),
                          _SideCtl(
                            icon: Icons.timer_outlined,
                            label: _countdown == 0
                                ? 'Timer'
                                : '${_countdown}s',
                            onTap: () => setState(() => _countdown =
                                _countdown == 0
                                    ? 3
                                    : _countdown == 3
                                        ? 5
                                        : 0),
                          ),
                          _SideCtl(
                            icon: Icons.copyright_outlined,
                            label: 'Align',
                            onTap: () =>
                                setState(() => _align = (_align + 1) % 3),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Gallery (REAL picks)
                          GestureDetector(
                            onTap: _pickFromGallery,
                            child: Container(
                              width: 44,
                              height: 44,
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white38),
                              ),
                              child: const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.photo_library_outlined,
                                      color: Colors.white, size: 18),
                                  SizedBox(height: 2),
                                  Text('Upload',
                                      style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 7.5)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 30),
                          // Shutter — long-press records, tap snaps photo
                          GestureDetector(
                            onLongPressStart: (_) => _toggleRecord(),
                            onLongPressEnd: (_) => _toggleRecord(),
                            // While recording a tap also stops (covers the
                            // case where the countdown outlived the press).
                            onTap: _recording
                                ? _toggleRecord
                                : _camReady && _countingDown == 0
                                    ? _capturePhoto
                                    : null,
                            child: AnimatedContainer(
                              duration: RzTheme.fast,
                              width: _recording ? 62 : 76,
                              height: _recording ? 62 : 76,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: RzColors.brandPink, width: 5),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _recording
                                        ? RzColors.danger
                                        : RzColors.brandPink,
                                    shape: _recording
                                        ? BoxShape.rectangle
                                        : BoxShape.circle,
                                    borderRadius: _recording
                                        ? BorderRadius.circular(12)
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 30),
                          GestureDetector(
                            onTap: () => context.push('/reel-editor'),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white12,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white38),
                              ),
                              child: const Icon(Icons.auto_awesome_rounded,
                                  color: Colors.white, size: 20),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(_recording
                          ? 'Release to stop · max 1:30'
                          : 'Tap = photo · Hold = record video',
                          style: const TextStyle(
                              color: Colors.white60, fontSize: 10)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _cycleSpeed() {
    const speeds = [0.3, 0.5, 1.0, 2.0, 3.0];
    final i = speeds.indexOf(_speed);
    setState(() => _speed = speeds[(i + 1) % speeds.length]);
  }
}

class _SpeedPill extends StatelessWidget {
  final double speed;
  final VoidCallback onCycle;

  const _SpeedPill({required this.speed, required this.onCycle});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onCycle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: Colors.white24),
        ),
        child: Text(
          '${speed}x',
          style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900),
        ),
      ),
    );
  }
}

class _SideCtl extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SideCtl({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: [
            Icon(icon, color: Colors.white, size: 23),
            const SizedBox(height: 4),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 10,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _AlignPainter extends CustomPainter {
  final int mode; // 1 = thirds, 2 = center cross

  const _AlignPainter({required this.mode});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white30
      ..strokeWidth = 0.8;
    if (mode == 1) {
      for (var i = 1; i < 3; i++) {
        canvas.drawLine(Offset(size.width * i / 3, 0),
            Offset(size.width * i / 3, size.height), paint);
        canvas.drawLine(Offset(0, size.height * i / 3),
            Offset(size.width, size.height * i / 3), paint);
      }
    } else if (mode == 2) {
      canvas.drawLine(Offset(0, size.height / 2),
          Offset(size.width, size.height / 2), paint);
      canvas.drawLine(Offset(size.width / 2, 0),
          Offset(size.width / 2, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AlignPainter old) => old.mode != mode;
}
