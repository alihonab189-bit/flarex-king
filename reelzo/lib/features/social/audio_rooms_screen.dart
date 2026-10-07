import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_data.dart';
import '../../data/demo/demo_social.dart';
import '../../data/services/rz_sync.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';

/// Audio Rooms discover — REAL live rooms from the network (cloud-synced),
/// plus a genuine create flow. No bundled demo rooms.
class AudioRoomsScreen extends ConsumerWidget {
  const AudioRoomsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // v4.6.2 CROSS-USER VISIBILITY: the room list read DemoData directly
    // with ZERO watches — rooms opened on OTHER devices never appeared
    // here until you left the screen and came back. The dataset version
    // makes remote rooms (and closed rooms) refresh live.
    ref.watch(usersVersionProvider);
    final rooms = DemoData.I.cloudRooms;
    final live = rooms.where((r) => r.live).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Audio rooms')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createSheet(context, ref),
        icon: const Icon(Icons.podcasts_rounded, size: 20),
        label: const Text('Start a room',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: rooms.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.podcasts_rounded,
                      size: 44, color: RzColors.textTertiary),
                  const SizedBox(height: 12),
                  const Text('No live rooms right now',
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary)),
                  const SizedBox(height: 6),
                  const Text(
                      'Be the first — start a room and the network hears it.',
                      style: TextStyle(
                          fontSize: 12.5, color: RzColors.textSecondary)),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: Text(
                      'Live conversations happening now — grab a seat 🎙️',
                      style: TextStyle(
                          fontSize: 13, color: RzColors.textSecondary)),
                ),
                for (final room in live) _RoomCard(room: room),
              ],
            ),
    );
  }

  void _createSheet(BuildContext context, WidgetRef ref) {
    final title = TextEditingController();
    String topic = 'General';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Start an audio room',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 14),
              TextField(
                controller: title,
                maxLength: 80,
                decoration: InputDecoration(
                  hintText: "What's the conversation about?",
                  filled: true,
                  fillColor: RzColors.surfaceHigh,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in const [
                    'General', 'Tech', 'Cricket', 'Music', 'Study',
                    'Jobs', 'Gaming', 'Debate'
                  ])
                    ChoiceChip(
                      label: Text(t),
                      selected: topic == t,
                      onSelected: (_) => setState(() => topic = t),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () {
                  final t = title.text.trim();
                  if (t.isEmpty) return;
                  final me = DemoData.I.currentUserId;
                  final room = AudioRoom(
                    id: 'ar_${DateTime.now().millisecondsSinceEpoch}_$me',
                    title: t,
                    topic: topic,
                    hostId: me,
                    speakerIds: [me],
                    listeners: 0,
                    live: true,
                  );
                  DemoData.I.cloudRooms.insert(0, room);
                  // REAL network publish — everyone sees the room instantly.
                  unawaited(RzSync.I
                      .pushRoom(room.toJson())
                      .catchError((_) {}));
                  Navigator.pop(ctx);
                  context.push('/audio-room/${room.id}');
                },
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: RzColors.brandGradient,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: const Text('Go on air',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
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
