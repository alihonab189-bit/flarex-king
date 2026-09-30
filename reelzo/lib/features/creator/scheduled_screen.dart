import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../data/demo/demo_social.dart';
import '../../providers/auth_providers.dart';
import '../../providers/reels_providers.dart';
import '../../widgets/common.dart';
import '../../widgets/rz_media.dart';

/// Creator scheduling — upcoming scheduled posts & REAL saved reel drafts
/// (the drafts live in DemoData.I.reelDrafts, persisted by RzStore).
class ScheduledScreen extends ConsumerWidget {
  const ScheduledScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch the reels feed so a freshly published draft shows everywhere.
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
            // Upcoming scheduled items — display-only (scheduling itself
            // isn't implemented, so there are no fake action buttons).
            _ScheduledList(items: DemoSocial.scheduled),
            const _DraftsList(),
          ],
        ),
      ),
    );
  }
}

/// Scheduled seeds — honest display-only rows.
class _ScheduledList extends StatelessWidget {
  final List<ScheduledPost> items;
  const _ScheduledList({required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const Center(
        child: Text('Nothing scheduled yet',
            style: TextStyle(color: RzColors.textTertiary)),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        for (final p in items)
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
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.schedule_rounded,
                              size: 13, color: RzColors.accent),
                          const SizedBox(width: 4),
                          Text(p.publishAt,
                              style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: RzColors.accent)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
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
