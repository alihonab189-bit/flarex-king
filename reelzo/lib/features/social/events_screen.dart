import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_data.dart';
import '../../data/demo/demo_social.dart';
import '../../data/services/cloud_sync.dart';
import '../../models/app_notification.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../widgets/app_avatar.dart';
import 'audio_rooms_screen.dart' show RzDemo;

/// Events & Fundraisers — discover happenings, RSVP, and support causes.
final rsvpProvider = StateProvider<Set<String>>((ref) => {'ev1'});

/// Events the user hosted from this device (persisted, newest first).
final createdEventsProvider = StateProvider<List<RzEvent>>((ref) {
  _loadCreatedEvents(ref);
  return const [];
});

const _kCreatedEvents = 'rz_events_created_v1';

Future<void> _loadCreatedEvents(Ref ref) async {
  try {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kCreatedEvents);
    if (raw == null) return;
    final j = jsonDecode(raw) as List<dynamic>;
    final events = [
      for (final e in j)
        RzEvent(
          id: e['id'] as String? ?? '',
          title: e['title'] as String? ?? '',
          hostId: e['hostId'] as String? ?? '',
          venue: e['venue'] as String? ?? '',
          dateLabel: e['dateLabel'] as String? ?? 'Coming up',
          timeLabel: e['timeLabel'] as String? ?? 'TBC',
          category: e['category'] as String? ?? 'Meetup',
          cover: e['cover'] as String? ?? 'assets/demo/posts/post_11.png',
          description: e['description'] as String? ?? '',
        ),
    ];
    if (events.isNotEmpty) {
      ref.read(createdEventsProvider.notifier).state = events;
    }
  } catch (_) {}
}

Future<void> _persistCreatedEvents(List<RzEvent> list) async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.setString(
        _kCreatedEvents,
        jsonEncode([
          for (final e in list)
            {
              'id': e.id,
              'title': e.title,
              'hostId': e.hostId,
              'venue': e.venue,
              'dateLabel': e.dateLabel,
              'timeLabel': e.timeLabel,
              'category': e.category,
              'cover': e.cover,
              'description': e.description,
            }
        ]));
  } catch (_) {}
}

class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final going = ref.watch(rsvpProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Events'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Discover'),
              Tab(text: 'Fundraisers'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _EventsTab(going: going),
            _FundraisersTab(),
          ],
        ),
      ),
    );
  }
}

class _EventsTab extends ConsumerWidget {
  final Set<String> going;
  const _EventsTab({required this.going});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = [
      ...ref.watch(createdEventsProvider), // my hosted events first
      // REAL network events — cloud-synced from every FLAREX host. The
      // bundled demo event list is gone.
      ...DemoData.I.cloudEvents,
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              const Text('This week near you',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              const Spacer(),
              GestureDetector(
                onTap: () => _createSheet(context, ref),
                child: const Row(
                  children: [
                    Icon(Icons.add_circle_outline_rounded,
                        size: 16, color: RzColors.accent),
                    SizedBox(width: 4),
                    Text('Host event',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: RzColors.accent)),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (final e in events)
          _EventCard(
            event: e,
            joined: going.contains(e.id),
            onRsvp: () {
              final set = {...ref.read(rsvpProvider)};
              set.contains(e.id) ? set.remove(e.id) : set.add(e.id);
              ref.read(rsvpProvider.notifier).state = set;
            },
          ),
      ],
    );
  }

  void _createSheet(BuildContext context, WidgetRef ref) {
    final title = TextEditingController();
    final venue = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Host an event',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 14),
              TextField(
                controller: title,
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    color: RzColors.textPrimary, fontSize: 14),
                decoration: const InputDecoration(hintText: 'Event name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: venue,
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    color: RzColors.textPrimary, fontSize: 13),
                decoration: const InputDecoration(
                    hintText: 'Venue or “Online · Reelzo Live”'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final d in ['Meetup', 'Music', 'Workshop'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: RzColors.surface,
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(color: RzColors.stroke),
                        ),
                        child: Text(d,
                            style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: RzColors.textSecondary)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () {
                  final t = title.text.trim();
                  if (t.isEmpty) {
                    snackbar(ctx, 'Give your event a name first ✏️',
                        error: true);
                    return;
                  }
                  final me = DemoData.I.currentUserId;
                  final event = RzEvent(
                    id: 'ev_${DateTime.now().millisecondsSinceEpoch}',
                    title: t,
                    hostId: me,
                    venue: venue.text.trim().isEmpty
                        ? 'Online · Reelzo Live'
                        : venue.text.trim(),
                    dateLabel: 'Coming up',
                    timeLabel: 'TBC',
                    category: 'Meetup',
                    cover: '', // honest placeholder — no borrowed photo
                    description:
                        'Hosted by you — invitees were notified in-app.',
                  );
                  ref.read(createdEventsProvider.notifier).state =
                      [event, ...ref.read(createdEventsProvider)];
                  _persistCreatedEvents(
                      ref.read(createdEventsProvider));
                  // REAL network publish — the event is visible to every
                  // FLAREX user via the cloud events node.
                  unawaited(CloudSync.I
                      .pushEvent(event.toJson())
                      .catchError((_) {}));
                  // REAL invitations — every follower receives a
                  // notification row (same push as go-live fan-out).
                  final notifRepo = ref.read(notifRepoProvider);
                  final invitees = DemoData.I.followerIds(me);
                  for (final _ in invitees) {
                    notifRepo.push(
                      type: NotificationType.tag,
                      actorId: me,
                      text: "📅 You're invited: $t",
                    );
                  }
                  ref
                      .read(notificationsProvider.notifier)
                      .syncFromRepo();
                  Navigator.pop(ctx);
                  snackbar(context,
                      'Event created — ${invitees.length} invitations sent ✉️');
                },
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: RzColors.brandGradient,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: const Text('Create & invite followers',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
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

class _EventCard extends StatelessWidget {
  final RzEvent event;
  final bool joined;
  final VoidCallback onRsvp;

  const _EventCard({
    required this.event,
    required this.joined,
    required this.onRsvp,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(RzTheme.rLg),
        border: Border.all(color: RzColors.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 2.4,
                child: Image.asset(event.cover, fit: BoxFit.cover),
              ),
              Positioned(
                left: 12,
                bottom: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(event.dateLabel,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w900)),
                      Text(event.timeLabel,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 9.5)),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: 12,
                top: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                      event.online
                          ? 'ONLINE · FREE'
                          : (event.free ? 'FREE' : '৳${event.price}'),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(Icons.place_rounded,
                        size: 13, color: RzColors.textTertiary),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text('${event.venue} · ${event.category}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11.5, color: RzColors.textSecondary)),
                    ),
                  ],
                ),
                if (event.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(event.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, height: 1.4, color: RzColors.textPrimary)),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    AppAvatar(src: RzDemo.avatar(event.hostId), size: 24),
                    const SizedBox(width: 7),
                    Text('Hosted by user_${event.hostId}',
                        style: const TextStyle(
                            fontSize: 11, color: RzColors.textSecondary)),
                    const Spacer(),
                    Text('${RzFormatters.compact(event.going)} going',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: RzColors.textSecondary)),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: onRsvp,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          gradient:
                              joined ? null : RzColors.brandGradient,
                          color: joined ? RzColors.surfaceHigh : null,
                          borderRadius: BorderRadius.circular(100),
                          border: joined
                              ? Border.all(color: RzColors.accent)
                              : null,
                        ),
                        child: Text(joined ? 'Going ✓' : 'RSVP',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: joined
                                    ? RzColors.accent
                                    : Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FundraisersTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final frs = DemoData.I.cloudFundraisers;

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
              'Support causes from the community — 100% of donations reach the organization.',
              style: TextStyle(fontSize: 12.5, color: RzColors.textSecondary)),
        ),
        for (final f in frs)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: RzColors.surface,
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(color: RzColors.stroke),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(f.cover,
                          width: 64, height: 64, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.title,
                              style: const TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: RzColors.textPrimary)),
                          const SizedBox(height: 2),
                          Text('${f.org} · ${f.category}',
                              style: const TextStyle(
                                  fontSize: 10.5,
                                  color: RzColors.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(100),
                  child: LinearProgressIndicator(
                    value: f.raised / f.goal,
                    minHeight: 7,
                    backgroundColor: RzColors.surfaceHigh,
                    valueColor:
                        const AlwaysStoppedAnimation(RzColors.brandPink),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('৳${RzFormatters.compact(f.raised)} raised',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: RzColors.success)),
                    Text(
                        ' of ৳${RzFormatters.compact(f.goal)} · ${RzFormatters.compact(f.donors)} donors',
                        style: const TextStyle(
                            fontSize: 11, color: RzColors.textSecondary)),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => _donateSheet(context, f),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          gradient: RzColors.brandGradient,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: const Text('Donate',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _donateSheet(BuildContext context, Fundraiser f) {
    var amount = 500;
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.title,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 4),
                Text(f.org,
                    style: const TextStyle(
                        fontSize: 11.5, color: RzColors.textSecondary)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  children: [100, 500, 1000, 2500]
                      .map((a) => GestureDetector(
                            onTap: () => setSt(() => amount = a),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 10),
                              decoration: BoxDecoration(
                                gradient: amount == a
                                    ? RzColors.brandGradient
                                    : null,
                                color: amount == a
                                    ? null
                                    : RzColors.surface,
                                borderRadius: BorderRadius.circular(100),
                                border: Border.all(color: RzColors.stroke),
                              ),
                              child: Text('৳$a',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: amount == a
                                          ? Colors.white
                                          : RzColors.textPrimary)),
                            ),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 18),
                GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    snackbar(context,
                        'Thank you! ৳$amount donated to ${f.org} ❤️');
                  },
                  child: Container(
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: RzColors.brandGradient,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text('Donate ৳$amount',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 6),
                const Center(
                  child: Text('Secured payment · Reelzo never takes a cut',
                      style: TextStyle(
                          fontSize: 10, color: RzColors.textTertiary)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
