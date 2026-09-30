import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/reel_model.dart';
import '../../providers/reels_providers.dart';
import '../../widgets/rz_media.dart';

/// Push the audio-detail page for a reel's sound above everything (works
/// from inside the bottom-nav shell too).
void openAudioDetailScreen(BuildContext context, {required Reel reel}) {
  Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
    builder: (_) => AudioDetailScreen(
      audioName: reel.audio.name,
      artist: reel.audio.artist,
    ),
  ));
}

/// AUDIO DETAIL — the page behind the reels spinning disc / audio name.
/// Shows the sound's name + artist, a real "Use this audio" entry into the
/// music picker, and a grid of every reel using this exact sound.
class AudioDetailScreen extends ConsumerWidget {
  final String audioName;
  final String artist;

  const AudioDetailScreen({
    super.key,
    required this.audioName,
    this.artist = '',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // REAL: reels whose audio track name matches this sound.
    final using = ref
        .watch(reelsProvider)
        .where((r) => r.audio.name == audioName)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Audio')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // Header — the sound itself.
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: RzColors.brandTint(0.12),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: RzColors.brandViolet.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    gradient: RzColors.brandTriGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.music_note_rounded,
                      color: Colors.white, size: 30),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(audioName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 3),
                      Text(
                          artist.isEmpty ? 'Original audio' : '· $artist',
                          style: const TextStyle(
                              fontSize: 12, color: RzColors.textSecondary)),
                      const SizedBox(height: 3),
                      Text(
                          '${using.length} reel${using.length == 1 ? '' : 's'} use this sound',
                          style: const TextStyle(
                              fontSize: 11, color: RzColors.textTertiary)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // REAL entry into the music picker — uploaded tracks carry the
          // actual audio file; demo tracks are honest "preview only".
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: GestureDetector(
              onTap: () => context.push('/music-picker'),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.music_note_rounded,
                        color: Colors.white, size: 18),
                    SizedBox(width: 8),
                    Text('Use this audio',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(
              'Opens the music picker — upload your own audio there to attach a real file.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: RzColors.textTertiary),
            ),
          ),

          // Grid of reels using this sound — same navigation as the app's
          // existing reels grids (opens the reels feed focused on that reel).
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
            child: Text('REELS WITH THIS SOUND',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: RzColors.textTertiary)),
          ),
          if (using.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Text(
                'No reels use this sound yet — yours could be the first.',
                style: TextStyle(fontSize: 12.5, color: RzColors.textSecondary),
              ),
            )
          else
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 1),
              crossAxisCount: 3,
              mainAxisSpacing: 1,
              crossAxisSpacing: 1,
              childAspectRatio: 1,
              children: [
                for (final r in using) _ReelTile(reel: r),
              ],
            ),
        ],
      ),
    );
  }
}

class _ReelTile extends ConsumerWidget {
  final Reel reel;

  const _ReelTile({required this.reel});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        // Deep-link: the reels feed opens focused on THIS reel.
        final feed = ref.read(reelsProvider);
        final idx = feed.indexWhere((x) => x.id == reel.id);
        if (idx >= 0) {
          ref.read(activeReelIndexProvider.notifier).state = idx;
        }
        context.push('/reels');
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          RzMediaImage(src: reel.cover, fit: BoxFit.cover),
          Positioned(
            left: 6,
            bottom: 6,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.play_arrow_rounded,
                    size: 13, color: Colors.white, shadows: [
                  Shadow(blurRadius: 6, color: Colors.black54)
                ]),
                const SizedBox(width: 2),
                Text(RzFormatters.compact(reel.views),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        shadows: [
                          Shadow(blurRadius: 6, color: Colors.black54)
                        ])),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
