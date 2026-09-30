import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_data.dart';
import '../../data/demo/demo_social.dart';
import '../../widgets/app_avatar.dart';
import 'audio_rooms_screen.dart' show RzDemo;

/// Inside an audio room — stage (speakers), audience, hand-raise,
/// emoji reactions, mute/leave controls. Demo simulates live audio.
final roomStateProvider =
    NotifierProvider<AudioRoomNotifier, AudioRoomState>(AudioRoomNotifier.new);

class AudioRoomState {
  final bool handRaised;
  final bool muted;
  final bool isSpeaker;
  final Set<String> raisedHands; // speaker seats requested
  final List<String> reactions; // floating emoji feed

  const AudioRoomState({
    this.handRaised = false,
    this.muted = false,
    this.isSpeaker = false,
    this.raisedHands = const {},
    this.reactions = const [],
  });

  AudioRoomState copyWith({
    bool? handRaised,
    bool? muted,
    bool? isSpeaker,
    Set<String>? raisedHands,
    List<String>? reactions,
  }) {
    return AudioRoomState(
      handRaised: handRaised ?? this.handRaised,
      muted: muted ?? this.muted,
      isSpeaker: isSpeaker ?? this.isSpeaker,
      raisedHands: raisedHands ?? this.raisedHands,
      reactions: reactions ?? this.reactions,
    );
  }
}

class AudioRoomNotifier extends Notifier<AudioRoomState> {
  final _rng = math.Random(7);
  bool _alive = false;

  @override
  AudioRoomState build() {
    _alive = true;
    ref.onDispose(() => _alive = false);
    _tickReactions();
    return const AudioRoomState();
  }

  Future<void> _tickReactions() async {
    await Future.delayed(const Duration(seconds: 2));
    if (!_alive) return;
    const pool = ['🔥', '😂', '❤️', '👏', '🤯', '🎧', '💯'];
    final next = [...state.reactions, pool[_rng.nextInt(pool.length)]];
    state = state.copyWith(reactions: next.length > 12 ? next.sublist(2) : next);
    _tickReactions();
  }

  void toggleHand() =>
      state = state.copyWith(handRaised: !state.handRaised);
  void toggleMute() => state = state.copyWith(muted: !state.muted);
  void promoteToSpeaker() => state = state.copyWith(isSpeaker: true);

  /// Fresh room — clears hand-raise/mute/speaker + floating reactions
  /// so state never leaks from a previously opened room.
  void reset() => state = const AudioRoomState();
}

class AudioRoomScreen extends ConsumerStatefulWidget {
  final String id;

  const AudioRoomScreen({super.key, required this.id});

  @override
  ConsumerState<AudioRoomScreen> createState() => _AudioRoomScreenState();
}

class _AudioRoomScreenState extends ConsumerState<AudioRoomScreen> {
  @override
  void initState() {
    super.initState();
    // Fresh state for EVERY room — no leaked hand-raise/mute/speaker
    // (or floating reactions) carried over from a previously opened room.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(roomStateProvider.notifier).reset();
    });
  }

  @override
  Widget build(BuildContext context) {
    final room = DemoSocial.audioRooms.firstWhere(
      (r) => r.id == widget.id,
      orElse: () => DemoSocial.audioRooms.first,
    );
    final st = ref.watch(roomStateProvider);
    final notifier = ref.read(roomStateProvider.notifier);

    return Scaffold(
      body: Stack(
        children: [
          // Ambient gradient backdrop
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    RzColors.brandViolet.withValues(alpha: 0.16),
                    RzColors.background,
                  ],
                  stops: const [0, 0.45],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: RzColors.textPrimary, size: 28),
                        onPressed: () => context.pop(),
                      ),
                      const Text('Audio room',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textSecondary)),
                      const Spacer(),
                      if (room.live)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            gradient: RzColors.liveGradient,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                              '${RzFormatters.compact(room.listeners + 1)} listening',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                      const SizedBox(width: 6),
                    ],
                  ),
                ),

                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    children: [
                      Text(room.title,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              height: 1.25,
                              letterSpacing: -0.3,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text(
                          'Hosted by @${DemoData.I.userById(room.hostId).username} · #${room.tags.join(" #")}',
                          style: const TextStyle(
                              fontSize: 12, color: RzColors.textSecondary)),
                      const SizedBox(height: 22),
                      _SectionLabel('SPEAKERS (${room.speakerIds.length + (st.isSpeaker ? 1 : 0)})'),
                      const SizedBox(height: 12),
                      _SeatGrid(
                        ids: [
                          ...room.speakerIds,
                          if (st.isSpeaker) DemoData.I.currentUserId,
                        ],
                        mutedFor: st.isSpeaker && st.muted
                            ? {DemoData.I.currentUserId}
                            : {},
                      ),
                      if (st.handRaised) ...[
                        const SizedBox(height: 20),
                        _SectionLabel('RAISED HANDS — HOST CAN INVITE'),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: RzColors.brandAmber.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: RzColors.brandAmber.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.back_hand_rounded,
                                  color: RzColors.brandAmber, size: 18),
                              const SizedBox(width: 10),
                              Text('You\u2019re in the request queue · position 1',
                                  style: TextStyle(
                                      fontFamily: ReelzoTheme.fontFamily,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: RzColors.textPrimary)),
                              const Spacer(),
                              GestureDetector(
                                onTap: notifier.toggleHand,
                                child: const Text('Cancel',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: RzColors.accent)),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      _SectionLabel('AUDIENCE'),
                      const SizedBox(height: 6),
                      _AudienceStrip(room: room),
                    ],
                  ),
                ),

                // Bottom controls
                SafeArea(
                  top: false,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    decoration: const BoxDecoration(
                      color: RzColors.backgroundElev,
                      border: Border(top: BorderSide(color: RzColors.stroke)),
                    ),
                    child: Row(
                      children: [
                        _Ctrl(
                          icon: st.handRaised
                              ? Icons.back_hand_rounded
                              : Icons.waving_hand_outlined,
                          label: st.handRaised ? 'Hand up' : 'Raise',
                          tint: st.handRaised ? RzColors.brandAmber : null,
                          onTap: notifier.toggleHand,
                        ),
                        const SizedBox(width: 14),
                        _Ctrl(
                          icon: Icons.emoji_emotions_outlined,
                          label: 'React',
                          onTap: () => _reactSheet(context, notifier),
                        ),
                        const Spacer(),
                        if (st.isSpeaker)
                          _RoundCtrl(
                            icon: st.muted
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                            tint: st.muted ? RzColors.danger : null,
                            onTap: notifier.toggleMute,
                          ),
                        if (st.isSpeaker) const SizedBox(width: 14),
                        GestureDetector(
                          onTap: () {
                            if (!st.isSpeaker) {
                              notifier.promoteToSpeaker();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Host invited you to speak 🎙️ — you are unmuted')),
                              );
                            } else {
                              context.pop();
                            }
                          },
                          child: Container(
                            height: 44,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 20),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient: st.isSpeaker ? null : RzColors.liveGradient,
                              color: st.isSpeaker ? RzColors.surfaceHigh : null,
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              st.isSpeaker ? 'Leave quietly' : 'Request to speak',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Floating reactions
          Positioned(
            right: 18,
            bottom: 110,
            child: IgnorePointer(
              child: Column(
                children: [
                  for (var i = 0; i < st.reactions.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Opacity(
                        opacity: 0.25 + (i / st.reactions.length) * 0.75,
                        child: Text(st.reactions[i],
                            style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _reactSheet(BuildContext context, AudioRoomNotifier notifier) {
    const emojis = ['🔥', '😂', '❤️', '👏', '🤯', '🎧', '💯', '🙌'];
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Send a reaction',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                children: emojis
                    .map((e) => GestureDetector(
                          onTap: () {
                            notifier
                                .state = notifier.state.copyWith(
                                reactions: [...notifier.state.reactions, e]);
                            Navigator.pop(ctx);
                          },
                          child: Container(
                            width: 46,
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: RzColors.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: RzColors.stroke),
                            ),
                            child:
                                Text(e, style: const TextStyle(fontSize: 22)),
                          ),
                        ))
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(
            fontFamily: ReelzoTheme.fontFamily,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: RzColors.textTertiary));
  }
}

class _SeatGrid extends StatelessWidget {
  final List<String> ids;
  final Set<String> mutedFor;

  const _SeatGrid({required this.ids, this.mutedFor = const {}});

  /// REAL display name — resolves the user id to a username; falls back
  /// to the raw id only when the user is unknown.
  String _nameOf(String id) {
    for (final u in DemoData.I.users) {
      if (u.id == id) return u.username;
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 16,
        childAspectRatio: 0.82,
      ),
      itemCount: ids.length,
      itemBuilder: (_, i) {
        final id = ids[i];
        final muted = mutedFor.contains(id);
        return Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: i == 0
                        ? RzColors.goldGradient
                        : RzColors.brandTint(0.5),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    color: RzColors.background,
                    child: AppAvatar(src: RzDemo.avatar(id), size: 52),
                  ),
                ),
                if (muted)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                          color: RzColors.danger, shape: BoxShape.circle),
                      child: const Icon(Icons.mic_off_rounded,
                          size: 10, color: Colors.white),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            Text(_nameOf(id),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 10.5, color: RzColors.textSecondary)),
          ],
        );
      },
    );
  }
}

class _AudienceStrip extends StatelessWidget {
  final AudioRoom room;
  const _AudienceStrip({required this.room});

  @override
  Widget build(BuildContext context) {
    final audience = List.generate(12, (i) => 'u${(i + 3).toString().padLeft(2, '0')}');
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: audience.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) => AppAvatar(src: RzDemo.avatar(audience[i]), size: 38),
      ),
    );
  }
}

class _Ctrl extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? tint;
  final VoidCallback onTap;

  const _Ctrl({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: tint ?? RzColors.textPrimary),
          const SizedBox(height: 3),
          Text(label,
              style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: tint ?? RzColors.textSecondary)),
        ],
      ),
    );
  }
}

class _RoundCtrl extends StatelessWidget {
  final IconData icon;
  final Color? tint;
  final VoidCallback onTap;

  const _RoundCtrl({required this.icon, required this.onTap, this.tint});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: (tint ?? RzColors.textTertiary).withValues(alpha: 0.16),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 20, color: tint ?? RzColors.textPrimary),
      ),
    );
  }
}
