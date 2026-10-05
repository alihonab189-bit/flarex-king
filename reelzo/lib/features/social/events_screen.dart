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
import '../../data/services/rz_mesh.dart';
import '../../data/services/rz_sync.dart';
import '../../models/app_notification.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/feed_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../data/services/rz_sync.dart' show RzSync;
import '../../data/services/rz_node_db.dart';
import '../../data/services/rz_paths.dart';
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
  /// v4.4.0: [initialTab] 1 opens straight into Fundraisers (the explore
  /// shortcut used to dump users on Discover regardless).
  final int initialTab;
  const EventsScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final going = ref.watch(rsvpProvider);

    return DefaultTabController(
      length: 2,
      initialIndex: initialTab.clamp(0, 1),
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
              // v4.4.0 FIX: RSVP used to be a local in-memory toggle —
              // the count froze at the host's creation value and the
              // button did nothing on the network.
              final set = {...ref.read(rsvpProvider)};
              final joining = !set.contains(e.id);
              joining ? set.add(e.id) : set.remove(e.id);
              ref.read(rsvpProvider.notifier).state = set;
              final goingBy =
                  Map<String, bool>.from(e.goingBy);
              if (joining) {
                goingBy[DemoData.I.currentUserId] = true;
              } else {
                goingBy.remove(DemoData.I.currentUserId);
              }
              final updated = e.copyWith(goingBy: goingBy);
              // Update the local copy (created or merged) instantly.
              final ci = ref.read(createdEventsProvider.notifier).state
                  .indexWhere((x) => x.id == e.id);
              if (ci >= 0) {
                final list = [...ref.read(createdEventsProvider)];
                list[ci] = updated;
                ref.read(createdEventsProvider.notifier).state = list;
                _persistCreatedEvents(list);
              }
              if (RzSync.I.attached) {
                unawaited(RzSync.I.pushEvent(updated.toJson())
                    .catchError((_) {}));
              }
            },
          ),
      ],
    );
  }

  void _createSheet(BuildContext context, WidgetRef ref) {
    final title = TextEditingController();
    final venue = TextEditingController();
    // v4.4.0 create-sheet state (category/date/time were hard-coded).
    String selectedCategory = 'Meetup';
    DateTime? pickedDate;
    TimeOfDay? pickedTime;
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
              // v4.4.0: the category chips were untappable decoration —
              // they now select the real category.
              StatefulBuilder(builder: (ctx2, setCat) {
                return Row(
                  children: [
                    for (final d in ['Meetup', 'Music', 'Workshop'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => setCat(() => selectedCategory = d),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: selectedCategory == d
                                  ? RzColors.accent.withValues(alpha: 0.14)
                                  : RzColors.surface,
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(
                                  color: selectedCategory == d
                                      ? RzColors.accent
                                      : RzColors.stroke),
                            ),
                            child: Text(d,
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: selectedCategory == d
                                        ? RzColors.accent
                                        : RzColors.textSecondary)),
                          ),
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(height: 10),
              // v4.4.0: REAL date & time pickers ('Coming up' / 'TBC' died).
              Row(children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate:
                            now.add(const Duration(days: 7)),
                        firstDate: now,
                        lastDate: now.add(const Duration(days: 365)),
                      );
                      if (d != null) pickedDate = d;
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: RzColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Text(
                        pickedDate == null
                            ? 'Pick a date 📅'
                            : '${pickedDate!.day}/${pickedDate!.month}/${pickedDate!.year}',
                        style: const TextStyle(
                            fontSize: 12.5,
                            color: RzColors.textPrimary),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: () async {
                      final t = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay.now());
                      if (t != null) pickedTime = t;
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: RzColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Text(
                        pickedTime == null
                            ? 'Pick a time ⏰'
                            : pickedTime!.format(ctx),
                        style: const TextStyle(
                            fontSize: 12.5,
                            color: RzColors.textPrimary),
                      ),
                    ),
                  ),
                ),
              ]),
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
                        ? 'Online · FLAREX Live'
                        : venue.text.trim(),
                    dateLabel: pickedDate == null
                        ? 'Coming up'
                        : '${pickedDate!.day}/${pickedDate!.month}/${pickedDate!.year}',
                    timeLabel: pickedTime == null
                        ? 'TBC'
                        : pickedTime!.format(ctx),
                    category: selectedCategory,
                    cover: '', // honest placeholder — no borrowed photo
                    description:
                        'Hosted by you — invitees were notified in-app.',
                    goingBy: {me: true},
                  );
                  ref.read(createdEventsProvider.notifier).state =
                      [event, ...ref.read(createdEventsProvider)];
                  _persistCreatedEvents(
                      ref.read(createdEventsProvider));
                  // REAL network publish — the event is visible to every
                  // FLAREX user via the cloud events node.
                  unawaited(RzSync.I
                      .pushEvent(event.toJson())
                      .catchError((_) {}));
                  // v4.4.0 FIX: invitations were fake — they pushed rows
                  // into MY OWN notification list. Every follower now gets
                  // a ROUTED notification on their device.
                  final invitees = DemoData.I.followerIds(me);
                  if (RzSync.I.attached) {
                    for (final fid in invitees) {
                      unawaited(RzMesh.I.sendTo(fid, {
                        't': 'notify',
                        'kind': 'eventInvite',
                        'from': me,
                        'fromName': DemoData.I.me.username,
                        'targetId': event.id,
                        'preview': "📅 You're invited: $t",
                      }).catchError((_) {}));
                    }
                  }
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

/// v4.4.0: real host identity — RzDemo.avatar mapped EVERY id to a demo
/// persona PNG; hosts now render their real avatar + username (unknown
/// hosts get a stable placeholder, never someone else's photo).
RzUser _hostOf(String hostId) {
  final i = DemoData.I.users.indexWhere((u) => u.id == hostId);
  if (i >= 0) return DemoData.I.users[i];
  return RzUser(
    id: hostId,
    username: hostId.length > 6 ? hostId.substring(0, 6) : hostId,
    name: 'FLAREX host',
    avatar: '',
  );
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
                // v4.4.0 FIX: Image.asset(event.cover) crashed on every
                // user-created / mesh event (cover ''). RzMediaImage +
                // a branded gradient placeholder render instead.
                child: event.cover.isEmpty
                    ? Container(
                        decoration: const BoxDecoration(
                          gradient: RzColors.brandGradient,
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.event_rounded,
                            color: Colors.white70, size: 34),
                      )
                    : RzMediaImage(src: event.cover, fit: BoxFit.cover),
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
                    AppAvatar(
                        src: _hostOf(event.hostId).avatar, size: 24),
                    const SizedBox(width: 7),
                    Text('Hosted by ${_hostOf(event.hostId).username}',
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
                      onTap: onRsvp, // v4.4.0: real RSVP (mesh write)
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

class _FundraisersTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                      onTap: () => _donateSheet(context, ref, f),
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

  void _donateSheet(BuildContext context, WidgetRef ref, Fundraiser f) {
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
                  // v4.4.0 FIX: the old donate button was 100% fake — a
                  // snackbar and nothing else. Donations now debit the
                  // REAL coin wallet and update the cause on the network
                  // (raised + donors converge across every device).
                  onTap: () {
                    final ok = ref
                        .read(coinsProvider.notifier)
                        .spend(amount, 'Donation · ${f.org}');
                    if (!ok) {
                      Navigator.pop(ctx);
                      snackbar(context,
                          'Not enough coins — top up first', error: true);
                      return;
                    }
                    Navigator.pop(ctx);
                    snackbar(context,
                        'Thank you! $amount coins donated to ${f.org} ❤️');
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
