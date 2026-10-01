import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/media_picker.dart';
import '../../data/demo/demo_data.dart';
import '../../data/demo/demo_social.dart';
import '../../providers/auth_providers.dart';
import '../../providers/reels_providers.dart';
import '../../providers/scheduler_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/rz_media.dart';

/// Creator scheduling — REAL scheduled items (auto-publish + countdowns)
/// and REAL saved reel drafts (the drafts live in DemoData.I.reelDrafts,
/// persisted by RzStore).
class ScheduledScreen extends ConsumerStatefulWidget {
  const ScheduledScreen({super.key});

  @override
  ConsumerState<ScheduledScreen> createState() => _ScheduledScreenState();
}

class _ScheduledScreenState extends ConsumerState<ScheduledScreen> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    // Auto-publish runs while FLAREX KING is open: check on open + every 30s.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final published = ref.read(schedulerProvider.notifier).publishDue();
      if (published > 0) {
        snackbar(context, '⏰ $published scheduled item(s) went live');
      }
    });
    _t = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      ref.read(schedulerProvider.notifier).publishDue();
      // rebuild for live countdown chips
      setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watch the schedule + the reels feed so freshly published items show
    // everywhere immediately.
    ref.watch(schedulerProvider);
    ref.watch(reelsProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Scheduled & drafts'),
          bottom:
              const TabBar(tabs: [Tab(text: 'Scheduled'), Tab(text: 'Drafts')]),
        ),
        body: TabBarView(
          children: [
            _ScheduledList(onNewSchedule: _newScheduleSheet),
            const _DraftsList(),
          ],
        ),
      ),
    );
  }

  void _newScheduleSheet() {
    String kind = 'Reel';
    final caption = TextEditingController();
    MediaPick? media;
    var when = DateTime.now().add(const Duration(hours: 1));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Schedule a post',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 4),
                const Text(
                    'Saved on this device — FLAREX KING publishes it automatically '
                    'while the app is open.',
                    style: TextStyle(
                        fontSize: 11.5, color: RzColors.textSecondary)),
                const SizedBox(height: 14),
                // Kind
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final k in const ['Reel', 'Post', 'Story'])
                      GestureDetector(
                        onTap: () => setSt(() => kind = k),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            gradient:
                                kind == k ? RzColors.brandGradient : null,
                            color: kind == k ? null : RzColors.surface,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          child: Text(k,
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: kind == k
                                      ? Colors.white
                                      : RzColors.textPrimary)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: caption,
                  maxLines: 2,
                  style: const TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      color: RzColors.textPrimary,
                      fontSize: 13.5),
                  decoration: InputDecoration(
                      hintText: 'Caption for your scheduled $kind'),
                ),
                const SizedBox(height: 12),
                // Media
                GestureDetector(
                  onTap: () async {
                    final pick = await RzMediaPicker.pickMediaWithSheet(ctx);
                    if (pick != null) setSt(() => media = pick);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                      color: RzColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Row(
                      children: [
                        Icon(media == null
                            ? Icons.add_photo_alternate_outlined
                            : Icons.check_circle_rounded,
                            size: 18,
                            color: media == null
                                ? RzColors.accent
                                : RzColors.success),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                              media == null
                                  ? 'Attach a photo or video'
                                  : 'Media attached ✓',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: media == null
                                      ? RzColors.textSecondary
                                      : RzColors.textPrimary)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Date + time
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () async {
                          final d = await showDatePicker(
                            context: ctx,
                            initialDate: when,
                            firstDate: DateTime.now(),
                            lastDate:
                                DateTime.now().add(const Duration(days: 365)),
                          );
                          if (d != null) {
                            setSt(() => when = DateTime(d.year, d.month,
                                d.day, when.hour, when.minute));
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: RzColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_month_rounded,
                                  size: 17, color: RzColors.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(_dateLabel(when),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: RzColors.textPrimary)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () async {
                          final t = await showTimePicker(
                            context: ctx,
                            initialTime:
                                TimeOfDay.fromDateTime(when),
                          );
                          if (t != null) {
                            setSt(() => when = DateTime(
                                when.year, when.month, when.day, t.hour,
                                t.minute));
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: RzColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.schedule_rounded,
                                  size: 17, color: RzColors.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(TimeOfDay.fromDateTime(when)
                                    .format(ctx),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: RzColors.textPrimary)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    ref.read(schedulerProvider.notifier).add(
                          ScheduledPost(
                            id:
                                'sp_${DateTime.now().millisecondsSinceEpoch}',
                            kind: kind,
                            caption: caption.text.trim(),
                            image: media?.path ??
                                'assets/demo/posts/post_03.png',
                            publishAt: _dateLabel(when),
                            publishAtMs:
                                when.millisecondsSinceEpoch,
                            status: 'scheduled',
                          ),
                        );
                    snackbar(context, 'Scheduled for ${_dateLabel(when)} ⏰');
                  },
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: RzColors.brandGradient,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: const Text('Schedule ⏰',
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
      ),
    );
  }

  static String _dateLabel(DateTime d) {
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const mo = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final am = d.hour < 12 ? 'AM' : 'PM';
    final m = d.minute.toString().padLeft(2, '0');
    return '${wd[d.weekday - 1]}, ${d.day} ${mo[d.month - 1]} · $h:$m $am';
  }
}

/// Scheduled rows — REAL items from the persisted scheduler with countdown
/// chips, Publish now / Cancel actions, plus the legacy demo seeds.
class _ScheduledList extends ConsumerWidget {
  final VoidCallback onNewSchedule;
  const _ScheduledList({required this.onNewSchedule});

  static String _countdown(int publishAtMs) {
    final diff = publishAtMs - DateTime.now().millisecondsSinceEpoch;
    if (diff <= 0) return 'Due now';
    final d = Duration(milliseconds: diff);
    if (d.inDays >= 1) return 'in ${d.inDays}d ${d.inHours % 24}h';
    if (d.inHours >= 1) return 'in ${d.inHours}h ${d.inMinutes % 60}m';
    if (d.inMinutes >= 1) return 'in ${d.inMinutes}m';
    return 'in <1m';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(schedulerProvider);
    final scheduled =
        items.where((p) => p.status == 'scheduled').toList();
    final published =
        items.where((p) => p.status == 'published').toList();

    if (scheduled.isEmpty && published.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Nothing scheduled yet',
                style: TextStyle(color: RzColors.textTertiary)),
            const SizedBox(height: 14),
            GestureDetector(
              onTap: onNewSchedule,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: const Text('＋ Schedule something',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        // REAL behavior banner — honest about when auto-publish runs.
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: RzColors.brandViolet.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: RzColors.brandViolet.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              const Icon(Icons.autorenew_rounded,
                  size: 17, color: RzColors.accent),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Auto-publish runs while FLAREX KING is open',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: RzColors.textPrimary)),
              ),
              GestureDetector(
                onTap: onNewSchedule,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: RzColors.brandGradient,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: const Text('＋ New',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
        for (final p in scheduled) _row(context, ref, p),
        if (published.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 18, 18, 0),
            child: Text('Published',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textTertiary,
                    letterSpacing: 0.4)),
          ),
          for (final p in published) _row(context, ref, p),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, ScheduledPost p) {
    final isScheduled = p.status == 'scheduled';
    final due = p.publishAtMs > 0;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RzColors.stroke),
      ),
      child: Row(
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: RzMediaImage(src: p.image,
                    width: 62, height: 62, fit: BoxFit.cover),
              ),
              Positioned(
                left: 4,
                top: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(p.kind,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                        color: isScheduled
                            ? RzColors.textPrimary
                            : RzColors.textTertiary)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      isScheduled
                          ? Icons.schedule_rounded
                          : Icons.check_circle_rounded,
                      size: 13,
                      color: isScheduled
                          ? RzColors.accent
                          : RzColors.success,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        isScheduled
                            ? (due
                                ? '${_countdown(p.publishAtMs)} · ${p.publishAt}'
                                : p.publishAt)
                            : 'Published ✓ — live now',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: isScheduled
                                ? RzColors.accent
                                : RzColors.success),
                      ),
                    ),
                  ],
                ),
                if (isScheduled) ...[
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          final ok = ref
                              .read(schedulerProvider.notifier)
                              .publishNow(p.id);
                          snackbar(
                              context,
                              ok
                                  ? 'Published 🚀 — your '
                                      '${p.kind.toLowerCase()} is live'
                                  : 'Already published');
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            gradient: RzColors.brandGradient,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: const Text('Publish now',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          ref
                              .read(schedulerProvider.notifier)
                              .cancel(p.id);
                          snackbar(context, 'Schedule cancelled');
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: RzColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          child: const Text('Cancel',
                              style: TextStyle(
                                  color: RzColors.textSecondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// REAL drafts — persisted reel blobs from the reel editor. Publish runs
/// the REAL createReel pipeline; Delete removes the blob. No toasts-only
/// placeholders.
class _DraftsList extends ConsumerStatefulWidget {
  const _DraftsList();

  @override
  ConsumerState<_DraftsList> createState() => _DraftsListState();
}

class _DraftsListState extends ConsumerState<_DraftsList> {
  int _bump = 0; // changes identity of the list after mutations

  void _publish(Map<String, dynamic> d) {
    final caption = ((d['caption'] as String?) ?? '').trim();
    final media = ((d['media'] as String?) ?? '');
    final cover = ((d['cover'] as String?) ?? '');
    final isVideo = media.isNotEmpty && RzMediaImage.isVideo(media);
    // Parse #hashtags from the caption (same rule as the editor).
    final hashtags = RegExp(r'#\w+')
        .allMatches(caption)
        .map((m) => m.group(0)!.substring(1))
        .toList();

    final reel = ref.read(contentRepoProvider).createReel(
          caption: caption.isEmpty ? '✨ New reel' : caption,
          cover: cover.isNotEmpty ? cover : 'assets/demo/reels/reel_01.png',
          videoUrl: isVideo ? media : null,
          location: '',
          music: d['music'] as String?,
          audioPath: d['audioPath'] as String?,
          hashtags: hashtags,
        );
    DemoData.I.reelDrafts.remove(d);
    // Fresh-first: refresh re-sorts, then the new reel is pinned at index 0.
    ref.read(reelsProvider.notifier).refresh();
    ref.read(reelsProvider.notifier).addReel(reel);
    ref.read(activeReelIndexProvider.notifier).state = 0;
    setState(() => _bump++);
    snackbar(context, 'Draft published 🎬 — now playing in Reels');
  }

  void _delete(Map<String, dynamic> d) {
    DemoData.I.reelDrafts.remove(d);
    setState(() => _bump++);
    snackbar(context, 'Draft deleted');
  }

  String _savedAt(Map<String, dynamic> d) {
    final ms = d['savedAtMs'] as int?;
    if (ms != null) {
      final mins = DateTime.now().difference(
          DateTime.fromMillisecondsSinceEpoch(ms)).inMinutes;
      if (mins < 1) return 'Saved just now';
      if (mins < 60) return 'Saved ${mins}m ago';
      return 'Saved ${mins ~/ 60}h ago';
    }
    final mins = (d['minutesAgo'] as int?) ?? 0;
    if (mins <= 0) return 'Saved earlier';
    if (mins < 60) return 'Saved ${mins}m ago';
    return 'Saved ${mins ~/ 60}h ago';
  }

  @override
  Widget build(BuildContext context) {
    final drafts = DemoData.I.reelDrafts;
    if (drafts.isEmpty) {
      return const EmptyState(
        icon: Icons.video_library_outlined,
        title: 'No drafts yet',
        subtitle: 'Save one from the reel editor — '
            'tap ⋯ while composing and choose Save draft.',
      );
    }
    return ListView(
      key: ValueKey(_bump),
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        for (final d in drafts)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: RzColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: RzColors.stroke),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: RzMediaImage(
                    src: (d['cover'] as String?) ?? '',
                    width: 62,
                    height: 62,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ((d['caption'] as String?) ?? '').isEmpty
                            ? '(no caption)'
                            : (d['caption'] as String),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                            color: RzColors.textPrimary),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.edit_note_rounded,
                              size: 13, color: RzColors.textTertiary),
                          const SizedBox(width: 4),
                          Text(_savedAt(d),
                              style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: RzColors.textTertiary)),
                          if (((d['music'] as String?) ?? '').isNotEmpty) ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.music_note_rounded,
                                size: 12, color: RzColors.textTertiary),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(d['music'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 10,
                                      color: RzColors.textTertiary)),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _publish(d),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      gradient: RzColors.brandGradient,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: const Text('Publish',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Delete draft',
                  icon: const Icon(Icons.delete_outline_rounded,
                      size: 19, color: RzColors.textTertiary),
                  onPressed: () => _delete(d),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
