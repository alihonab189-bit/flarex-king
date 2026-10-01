import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/rz_call_log.dart';
import '../../core/utils/rz_permissions.dart';
import '../../core/utils/rz_toast.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';

/// FLAREX KING Call — an honest on-device call session. RINGING loops the
/// bundled ringback tone; CONNECTED starts a real elapsed clock, opens the
/// microphone for real (mute = capture stops/resumes) and, on video calls,
/// shows the REAL front-camera preview. Ending persists a call-history
/// entry and writes the call message into the thread. No server involved.
class CallScreen extends ConsumerStatefulWidget {
  final String peerId;
  final bool video;

  const CallScreen({super.key, required this.peerId, required this.video});

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

enum _CallPhase { ringing, connected }

class _CallScreenState extends ConsumerState<CallScreen> {
  _CallPhase _phase = _CallPhase.ringing;
  int _secs = 0;
  final int _startedAtMs = DateTime.now().millisecondsSinceEpoch;
  Timer? _connectTimer;
  Timer? _timer;
  bool _muted = false;
  bool _videoOn = false;
  bool _ended = false;
  // REAL ringback — the bundled tone looped until connect/end.
  final AudioPlayer _ring = AudioPlayer();
  // REAL microphone capture — one temp file per unmuted stretch.
  final AudioRecorder _recorder = AudioRecorder();
  bool _micToasted = false;
  final List<String> _tempFiles = [];
  // REAL local camera preview (video calls only).
  CameraController? _cam;
  bool _camFailed = false;

  bool get _connected => _phase == _CallPhase.connected;

  @override
  void initState() {
    super.initState();
    _videoOn = widget.video;
    _startRinging();
  }

  /// OUTGOING → RINGING: loop the ringback tone and wait out a realistic
  /// pickup window (2–4s, deterministic per peer).
  Future<void> _startRinging() async {
    try {
      await _ring.setReleaseMode(ReleaseMode.loop);
      await _ring.setVolume(0.85);
      await _ring.play(AssetSource('music/ring_flarex.wav'));
    } catch (_) {
      // No audio on this device — the call continues silently.
    }
    final pickupMs = 2200 + (widget.peerId.hashCode % 4) * 600;
    _connectTimer = Timer(Duration(milliseconds: pickupMs), _connect);
  }

  /// RINGING → CONNECTED: stop the ringback (the green clock is the
  /// connect confirmation), start the elapsed timer, then open the mic —
  /// and the camera on video calls — for real.
  Future<void> _connect() async {
    if (_connected || _ended) return;
    await _stopRingback();
    if (!mounted || _ended) return;
    setState(() => _phase = _CallPhase.connected);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _secs++);
    });
    if (!_muted) await _startCapture();
    if (_videoOn) await _initCamera();
  }

  Future<void> _stopRingback() async {
    try {
      await _ring.stop();
      await _ring.setReleaseMode(ReleaseMode.release);
    } catch (_) {}
  }

  /// REAL mic capture → a temp file per unmuted stretch (same pattern as
  /// voice notes). Deleted on end — nothing is kept from a call.
  Future<void> _startCapture() async {
    try {
      if (!await _recorder.hasPermission()) throw StateError('no mic');
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/flarex_call_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      _tempFiles.add(path);
    } catch (_) {
      // One honest toast, then the call continues without capture.
      if (!_micToasted) {
        _micToasted = true;
        rzToast('Microphone unavailable', error: true);
      }
    }
  }

  Future<void> _stopCapture() async {
    try {
      final path = await _recorder.stop();
      if (path != null && path.isNotEmpty && !_tempFiles.contains(path)) {
        _tempFiles.add(path);
      }
    } catch (_) {}
  }

  /// MUTE — real: capture stops while muted and resumes on unmute.
  Future<void> _toggleMute() async {
    if (_muted) {
      setState(() => _muted = false);
      if (_connected) await _startCapture();
    } else {
      setState(() => _muted = true);
      await _stopCapture();
    }
  }

  /// VIDEO — toggles the REAL local camera preview (video calls only).
  Future<void> _toggleVideo() async {
    if (_videoOn) {
      setState(() => _videoOn = false);
      await _disposeCamera();
    } else {
      setState(() => _videoOn = true);
      await _initCamera();
    }
  }

  Future<void> _initCamera() async {
    if (_cam != null) return;
    if (!await RzPermissions.ensureCamera()) {
      if (!mounted) return;
      setState(() => _camFailed = true);
      return;
    }
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw StateError('no cameras');
      final desc = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cams.first,
      );
      final ctl = CameraController(desc, ResolutionPreset.medium,
          enableAudio: false); // call audio is the mic recorder's job
      _cam = ctl;
      await ctl.initialize();
      if (!mounted) {
        await ctl.dispose();
        _cam = null;
        return;
      }
      setState(() => _camFailed = false);
    } catch (_) {
      _cam = null;
      if (!mounted) return;
      setState(() => _camFailed = true);
    }
  }

  Future<void> _disposeCamera() async {
    final c = _cam;
    _cam = null;
    try {
      await c?.dispose();
    } catch (_) {}
  }

  /// END — stops every real resource, writes the call entry into the
  /// thread (chat list preview shows '📞 Call') and the device call
  /// history, then closes the screen.
  Future<void> _endCall() async {
    if (_ended) return;
    _ended = true;
    _connectTimer?.cancel();
    _timer?.cancel();
    // Capture the repo BEFORE any await — ref dies with the widget.
    final repo = ref.read(chatRepoProvider);
    final convId = widget.peerId.isNotEmpty
        ? repo.ensureDirectConversation(widget.peerId)
        : '';
    await _stopRingback();
    await _stopCapture();
    _cleanupTempFiles();
    await _disposeCamera();

    if (convId.isNotEmpty) {
      unawaited(repo.sendCallLog(
          convId: convId, video: widget.video, secs: _secs));
      unawaited(RzCallLog.add(RzCallLogEntry(
        convId: convId,
        peerUserId: widget.peerId,
        isVideo: widget.video,
        outgoing: true,
        startedAtMs: _startedAtMs,
        secs: _secs,
      )));
    }
    if (!mounted) return;
    context.pop();
  }

  void _cleanupTempFiles() {
    for (final p in _tempFiles) {
      try {
        final f = File(p);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    _tempFiles.clear();
  }

  @override
  void dispose() {
    _connectTimer?.cancel();
    _timer?.cancel();
    _ring.dispose();
    _cam?.dispose();
    unawaited(_disposeRecorder()); // stop capture + clean temp files
    super.dispose();
  }

  Future<void> _disposeRecorder() async {
    try {
      await _recorder.stop();
    } catch (_) {}
    _recorder.dispose();
    _cleanupTempFiles();
  }

  String get _clock {
    final m = (_secs ~/ 60).toString().padLeft(2, '0');
    final s = (_secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  /// Self-view PIP — the REAL front-camera preview, or an honest dark
  /// placeholder while the camera starts / when it is unavailable.
  Widget _pip() {
    final cam = _cam;
    final ready = cam != null && cam.value.isInitialized;
    return Container(
      width: 110,
      height: 160,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF101018),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white24),
      ),
      child: ready
          ? FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: 110,
                height: 110 / cam.value.aspectRatio,
                child: CameraPreview(cam),
              ),
            )
          : _camFailed
              ? const Center(
                  child: Icon(Icons.videocam_off_rounded,
                      color: Colors.white24, size: 30),
                )
              : const Center(
                  child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white24)),
                ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final peer = ref.watch(userByIdProvider(widget.peerId));

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.2),
            radius: 1.5,
            colors: [Color(0xFF1C1030), Color(0xFF07070D)],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Self-view PIP (video call) — real camera preview.
              if (widget.video && _videoOn)
                Positioned(top: 16, right: 16, child: _pip()),

              Column(
                children: [
                  const SizedBox(height: 40),
                  Center(
                    child: Column(
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 1, end: _connected ? 1 : 1.08),
                          duration: const Duration(milliseconds: 900),
                          curve: Curves.easeInOut,
                          builder: (context, scale, child) => Transform.scale(
                            scale: scale,
                            child: child,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _connected
                                    ? RzColors.online
                                    : RzColors.brandPink,
                                width: 3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: (_connected
                                          ? RzColors.online
                                          : RzColors.brandPink)
                                      .withValues(alpha: 0.4),
                                  blurRadius: 40,
                                ),
                              ],
                            ),
                            child: AppAvatar(src: peer.avatar, size: 110),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(peer.name,
                            style: const TextStyle(
                                fontFamily: ReelzoTheme.fontFamily,
                                fontSize: 23,
                                fontWeight: FontWeight.w900,
                                color: RzColors.textPrimary,
                                letterSpacing: -0.5)),
                        const SizedBox(height: 6),
                        Text(
                          _connected ? _clock : 'FLAREX KING Call',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: _connected
                                  ? RzColors.online
                                  : RzColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),

                  // Controls — every button does something real.
                  Container(
                    margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 20),
                    decoration: BoxDecoration(
                      color: RzColors.surface.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(RzTheme.rXl),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _Ctrl(
                          icon: _muted
                              ? Icons.mic_off_rounded
                              : Icons.mic_rounded,
                          label: _muted ? 'Unmute' : 'Mute',
                          active: _muted,
                          onTap: () => _toggleMute(),
                        ),
                        if (widget.video)
                          _Ctrl(
                            icon: _videoOn && !_camFailed && _cam != null
                                ? Icons.videocam_rounded
                                : Icons.videocam_off_rounded,
                            label: 'Video',
                            active: _videoOn,
                            onTap: () => _toggleVideo(),
                          ),
                        _EndBtn(onTap: () => _endCall()),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ctrl extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _Ctrl({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: active
                  ? RzColors.brandViolet.withValues(alpha: 0.3)
                  : RzColors.surfaceHigh,
              shape: BoxShape.circle,
              border: Border.all(color: RzColors.stroke),
            ),
            child: Icon(icon,
                color: active ? RzColors.accent : RzColors.textPrimary,
                size: 23),
          ),
          const SizedBox(height: 6),
          Text(label,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 10,
                  color: RzColors.textSecondary,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _EndBtn extends StatelessWidget {
  final VoidCallback onTap;

  const _EndBtn({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: RzColors.liveGradient,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: RzColors.danger.withValues(alpha: 0.4),
                  blurRadius: 18,
                ),
              ],
            ),
            child: const Icon(Icons.call_end_rounded,
                color: Colors.white, size: 26),
          ),
        ),
        const SizedBox(height: 6),
        const Text('End',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 10,
                color: RzColors.textSecondary,
                fontWeight: FontWeight.w600)),
      ],
    );
  }
}
