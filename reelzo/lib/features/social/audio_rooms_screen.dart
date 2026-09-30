import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_social.dart';
import '../../widgets/app_avatar.dart';

/// Audio Rooms discover — live spaces, scheduled rooms, topic filters.
class AudioRoomsScreen extends StatelessWidget {
  const AudioRoomsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final live = DemoSocial.audioRooms.where((r) => r.live).toList();
    final scheduled = DemoSocial.audioRooms.where((r) => !r.live).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Audio rooms')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Text('Live conversations happening now — grab a seat 🎙️',
                style: TextStyle(
                    fontSize: 13, color: RzColors.textSecondary)),
          ),
          for (final room in live) _RoomCard(room: room),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 10),
            child: Text('SCHEDULED ROOMS',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: RzColors.textTertiary)),
          ),
          for (final room in scheduled) _RoomCard(room: room),
        ],
      ),
    );
  }
}

class _RoomCard extends StatelessWidget {
  final AudioRoom room;

  const _RoomCard({required this.room});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/audio-room/${room.id}'),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: RzColors.surface,
          borderRadius: BorderRadius.circular(RzTheme.rLg),
          border: Border.all(
              color: room.live
                  ? RzColors.brandViolet.withValues(alpha: 0.35)
                  : RzColors.stroke),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (room.live)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      gradient: RzColors.liveGradient,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: const Text('● LIVE',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6)),
                  )
                else
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: RzColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Text('in ${room.startsInMins} min',
                        style: const TextStyle(
                            color: RzColors.textSecondary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700)),
                  ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: RzColors.brandViolet.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(room.topic,
                      style: const TextStyle(
                          color: RzColors.accent,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800)),
                ),
                const Spacer(),
                const Icon(Icons.more_vert_rounded,
                    size: 17, color: RzColors.textTertiary),
              ],
            ),
            const SizedBox(height: 10),
            Text(room.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: room.speakerIds.length * 22.0 + 8,
                  height: 24,
                  child: Stack(
                    children: [
                      for (var i = 0; i < room.speakerIds.length; i++)
                        Positioned(
                          left: i * 22.0,
                          child: Container(
                            padding: const EdgeInsets.all(1.5),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: RzColors.background,
                            ),
                            child: AppAvatar(
                                src: RzDemo.avatar(room.speakerIds[i]),
                                size: 21),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text('${room.speakerIds.length} on stage',
                    style: const TextStyle(
                        fontSize: 11, color: RzColors.textSecondary)),
                const Spacer(),
                const Icon(Icons.graphic_eq_rounded,
                    size: 14, color: RzColors.accent),
                const SizedBox(width: 4),
                Text(
                    room.live
                        ? '${RzFormatters.compact(room.listeners)} listening'
                        : 'Set reminder',
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: RzColors.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Tiny id→avatar resolver for social screens (stable asset paths).
class RzDemo {
  RzDemo._();
  static String avatar(String userId) {
    final idx = int.tryParse(userId.replaceFirst('u', '')) ?? 1;
    return 'assets/demo/avatars/user_${idx.toString().padLeft(2, '0')}.png';
  }
}
