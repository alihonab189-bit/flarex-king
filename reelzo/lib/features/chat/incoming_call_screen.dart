import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/services/rz_call.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';

/// FLAREX NET Incoming Call — mounted globally by [ReelzoApp].
///
/// When a peer's 16-digit number rings this device, the panel covers the
/// app with Accept / Decline. Accept streams real mesh audio (and video
/// frames) both ways; Decline sends the caller straight to "declined".
class IncomingCallOverlay extends ConsumerStatefulWidget {
  const IncomingCallOverlay({super.key});

  @override
  ConsumerState<IncomingCallOverlay> createState() =>
      _IncomingCallOverlayState();
}

class _IncomingCallOverlayState extends ConsumerState<IncomingCallOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);

  bool _handling = false;
  String? _navigatedCallId;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _accept(RzCallState st) async {
    if (_handling) return;
    _handling = true;
    await RzCallService.I.acceptIncoming();
    if (!mounted) return;
    _navigatedCallId = st.callId;
    await context.push(
        '/call/${st.peerId}?video=${st.video ? '1' : '0'}');
    _handling = false;
  }

  Future<void> _decline(RzCallState st) async {
    if (_handling) return;
    _handling = true;
    await RzCallService.I.declineIncoming();
    _handling = false;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RzCallState>(
      valueListenable: RzCallService.I.state,
      builder: (context, st, child) {
        final show = st.phase == RzCallPhase.incoming &&
            _navigatedCallId != st.callId;
        if (!show) return const SizedBox.shrink();
        final peer = ref.watch(userByIdProvider(st.peerId));
        return Positioned.fill(
          child: Material(
            color: Colors.black.withOpacity(0.9),
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.25),
                  radius: 1.4,
                  colors: [Color(0xFF241239), Color(0xFF07070D)],
                ),
              ),
              child: SafeArea(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(),
                    // Pulsing avatar ring — same visual language as calls.
                    ScaleTransition(
                      scale: Tween(begin: 0.96, end: 1.06)
                          .animate(CurvedAnimation(
                              parent: _pulse, curve: Curves.easeInOut)),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: RzColors.brandPink, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: RzColors.brandPink
                                  .withValues(alpha: 0.45),
                              blurRadius: 46,
                            ),
                          ],
                        ),
                        child: AppAvatar(src: peer.avatar, size: 116),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Text(peer.name,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                            color: RzColors.textPrimary,
                            letterSpacing: -0.5)),
                    const SizedBox(height: 8),
                    Text(
                      'Incoming ${st.video ? 'video' : 'audio'} call · FLAREX Direct',
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13,
                          color: RzColors.textSecondary,
                          fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment:
                          MainAxisAlignment.spaceEvenly,
                      children: [
                        _RoundAction(
                          gradient: const LinearGradient(colors: [
                            Color(0xFF55556B),
                            Color(0xFF2E2E3E)
                          ]),
                          icon: Icons.call_end_rounded,
                          label: 'Decline',
                          onTap: () => _decline(st),
                        ),
                        _RoundAction(
                          gradient: const LinearGradient(colors: [
                            Color(0xFF16A34A),
                            Color(0xFF22C55E)
                          ]),
                          icon: Icons.call_rounded,
                          label: 'Accept',
                          onTap: () => _accept(st),
                        ),
                      ],
                    ),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RoundAction extends StatelessWidget {
  final Gradient gradient;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _RoundAction({
    required this.gradient,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(
              gradient: gradient,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 18,
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
          const SizedBox(height: 8),
          Text(label,
              style: const TextStyle(
                  fontFamily: ReelzoTheme.fontFamily,
                  fontSize: 12,
                  color: RzColors.textSecondary,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
