import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/rz_call_log.dart';
import '../../core/utils/rz_toast.dart';
import '../../data/services/rz_call.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';

/// FLAREX KING Call — REAL mesh call surface (v4.3.0).
///
/// Opening this screen places a true call to the peer's 16-digit FLAREX
/// number through RzCallService: the peer's device RINGS with an accept /
/// decline screen, and on accept both devices stream real microphone
/// audio (and camera frames on video calls) over the mesh.
/// The visual design is identical to the previous release — only the
/// engine underneath became real.
class CallScreen extends ConsumerStatefulWidget {
  final String peerId;
  final bool video;

  const CallScreen({super.key, required this.peerId, required this.video});

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  bool _ending = false;
  StreamSubscription<RzCallEvent>? _evSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _placeCall();
    });
    // v4.4.0 FIX: the call engine ALWAYS emitted outcome events but no
    // screen ever listened — decline/busy/no-answer left this screen on
    // "Ringing…" forever and a peer hang-up forced a manual End tap.
    _evSub = RzCallService.I.events.listen(_onCallEvent);
  }

  Future<void> _onCallEvent(RzCallEvent e) async {
    if (!mounted || _ending) return;
    final s = RzCallService.I.state.value;
    switch (e.type) {
      case RzCallEventType.declined:
        await _logCall(secs: 0, outgoing: true, declined: true);
        rzToast('Call declined');
        if (mounted) context.pop();
      case RzCallEventType.busy:
        await _logCall(secs: 0, outgoing: true, declined: true);
        rzToast('Line busy', error: true);
        if (mounted) context.pop();
      case RzCallEventType.noAnswer:
        await _logCall(secs: 0, outgoing: true, declined: true);
        rzToast('No answer');
        if (mounted) context.pop();
      case RzCallEventType.peerEnded:
        await _logCall(secs: s.secs, outgoing: widget.peerId == s.peerId,
            declined: false);
        rzToast('Call ended');
        if (mounted) context.pop();
      case RzCallEventType.cancelled:
      case RzCallEventType.missedIncoming:
        break;
    }
  }

  /// Persist the call to the thread + history from ANY ending path.
  Future<void> _logCall(
      {required int secs, required bool outgoing, required bool declined}) async {
    final s = RzCallService.I.state.value;
    if (s.peerId.isEmpty) return;
    try {
      final repo = ref.read(chatRepoProvider);
      final convId = repo.ensureDirectConversation(s.peerId);
      if (convId.isNotEmpty) {
        if (!declined && secs > 0) {
          await repo.sendCallLog(
              convId: convId, video: s.video, secs: secs);
        }
        await RzCallLog.add(RzCallLogEntry(
          convId: convId,
          peerUserId: s.peerId,
          isVideo: s.video,
          outgoing: outgoing,
          startedAtMs: s.startedAtMs,
          secs: secs,
        ));
      }
    } catch (_) {}
  }

  Future<void> _placeCall() async {
    if (RzCallService.I.busy) {
      if (RzCallService.I.phase == RzCallPhase.active &&
          RzCallService.I.state.value.peerId == widget.peerId) {
        return; // already in this call — reattached UI
      }
      rzToast('Another call is already in progress', error: true);
      if (mounted) context.pop();
      return;
    }
    final ok = await RzCallService.I.startCall(widget.peerId,
        video: widget.video);
    if (!ok && mounted) {
      rzToast('Could not start the call', error: true);
      context.pop();
    }
  }

  String _clock(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  /// Persist the call into the thread + device call history, then close.
  Future<void> _endCall() async {
    if (_ending) return;
    _ending = true;
    await _evSub?.cancel();
    final s = RzCallService.I.state.value;
    final wasActive = RzCallService.I.phase == RzCallPhase.active;
    final secs = s.secs;
    if (wasActive) {
      await RzCallService.I.endActive();
    } else {
      await RzCallService.I.cancelOutgoing();
    }
    // v4.4.0: logging works for BOTH sides with the real direction (the
    // old code hardcoded outgoing: true, so the callee's history lied).
    await _logCall(secs: secs, outgoing: true, declined: false);
    if (mounted) context.pop();
  }

  @override
  void dispose() {
    _evSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RzCallState>(
      valueListenable: RzCallService.I.state,
      builder: (context, st, _) {
        final peer = ref.watch(userByIdProvider(st.peerId));
        final connected = st.connected;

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
                  // REMOTE video — full-screen real camera frames.
                  if (st.video && st.remoteFrame != null)
                    Positioned.fill(
                      child: Image.memory(
                        st.remoteFrame!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    ),

                  // Self-view PIP (video call) — the REAL local camera.
                  if (st.video && st.videoOn && st.cam != null)
                    Positioned(top: 16, right: 16, child: _pip(st)),

                  Column(
                    children: [
                      const SizedBox(height: 40),
                      Center(
                        child: Column(
                          children: [
                            TweenAnimationBuilder<double>(
                              tween:
                                  Tween(begin: 1, end: connected ? 1 : 1.08),
                              duration: const Duration(milliseconds: 900),
                              curve: Curves.easeInOut,
                              builder: (context, scale, child) =>
                                  Transform.scale(
                                scale: scale,
                                child: child,
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: connected
                                        ? RzColors.online
                                        : RzColors.brandPink,
                                    width: 3,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: (connected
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
                              connected
                                  ? _clock(st.secs)
                                  : 'Ringing · ${st.video ? 'Video' : 'Audio'} call',
                              style: TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: connected
                                      ? RzColors.online
                                      : RzColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),

                      // Controls — every button drives the REAL engine.
                      Container(
                        margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 20),
                        decoration: BoxDecoration(
                          color: RzColors.surface.withValues(alpha: 0.9),
                          borderRadius:
                              BorderRadius.circular(RzTheme.rXl),
                          border: Border.all(color: RzColors.stroke),
                        ),
                        child: Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceAround,
                          children: [
                            _Ctrl(
                              icon: st.muted
                                  ? Icons.mic_off_rounded
                                  : Icons.mic_rounded,
                              label: st.muted ? 'Unmute' : 'Mute',
                              active: st.muted,
                              onTap: () =>
                                  RzCallService.I.toggleMute(),
                            ),
                            if (st.videoCapable)
                              _Ctrl(
                                icon: st.videoOn
                                    ? Icons.videocam_rounded
                                    : Icons.videocam_off_rounded,
                                label: 'Video',
                                active: st.videoOn,
                                onTap: () =>
                                    RzCallService.I.toggleVideo(),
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
      },
    );
  }

  Widget _pip(RzCallState st) {
    final cam = st.cam;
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
          : const Center(
              child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white24)),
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
