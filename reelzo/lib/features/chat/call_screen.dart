import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../models/message_model.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';

/// Voice / video call screen — ringing → connecting → active with timer,
/// mute, speaker, video toggle, end call. Demo simulates pickup.
class CallScreen extends ConsumerStatefulWidget {
  final String peerId;
  final bool video;

  const CallScreen({super.key, required this.peerId, required this.video});

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  int _secs = 0;
  Timer? _timer;
  bool _connected = false;
  bool _muted = false;
  bool _speaker = true;
  bool _video = false;

  @override
  void initState() {
    super.initState();
    _video = widget.video;
    // Simulated pickup
    Future.delayed(const Duration(milliseconds: 2600), () {
      if (!mounted) return;
      setState(() => _connected = true);
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => _secs++);
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _clock {
    final m = (_secs ~/ 60).toString().padLeft(2, '0');
    final s = (_secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  /// End call — writes a REAL call-log message into the DM thread with
  /// the actual duration, then closes the screen.
  void _endCall() {
    if (widget.peerId.isNotEmpty) {
      final repo = ref.read(chatRepoProvider);
      final convId = repo.ensureDirectConversation(widget.peerId);
      repo.sendMessage(
        convId,
        Message(
          id: '', // repo assigns a fresh id + sender/status
          senderId: '',
          type: MessageType.call,
          text: widget.video
              ? '📞 Video call · $_clock'
              : '📞 Voice call · $_clock',
        ),
        DisappearAfter.off,
      );
    }
    context.pop();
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
              // Self-view PIP (video call)
              if (_video && _connected)
                Positioned(
                  top: 16,
                  right: 16,
                  child: Container(
                    width: 110,
                    height: 160,
                    decoration: BoxDecoration(
                      gradient: RzColors.brandGradient,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Icon(Icons.videocam_rounded,
                        color: Colors.white54, size: 30),
                  ),
                ),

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
                          _connected
                              ? _clock
                              : 'Internet calling — preview',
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

                  // Controls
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
                          onTap: () => setState(() => _muted = !_muted),
                        ),
                        _Ctrl(
                          icon: _video
                              ? Icons.videocam_rounded
                              : Icons.videocam_off_rounded,
                          label: 'Video',
                          active: _video,
                          onTap: () => setState(() => _video = !_video),
                        ),
                        _Ctrl(
                          icon: _speaker
                              ? Icons.volume_up_rounded
                              : Icons.hearing_disabled_rounded,
                          label: 'Speaker',
                          active: _speaker,
                          onTap: () => setState(() => _speaker = !_speaker),
                        ),
                        _EndBtn(onTap: _endCall),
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
