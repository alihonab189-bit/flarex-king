import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/theme/app_colors.dart';
import '../data/services/rz_chunk_vault.dart';

/// Robust fullscreen-style video player for reels, stories, posts and chat.
/// - file:// paths (user recordings/picks) AND https URLs
/// - verifies local files EXIST before initializing
/// - surfaces REAL errors (codec, missing file, init failure) with a
///   one-tap RETRY — a broken clip never silently shows a frozen cover
/// - autoplay when [active], pauses when not (page-based feeds)
/// - loops, honors global [muted]
class RzVideoPlayer extends StatefulWidget {
  final String src; // absolute file path or network url
  final bool active; // play only when true
  final bool muted;
  final Widget? cover; // shown while loading / on error
  final VoidCallback? onCompleted;
  final bool loop;

  const RzVideoPlayer({
    super.key,
    required this.src,
    required this.active,
    this.muted = false,
    this.cover,
    this.onCompleted,
    this.loop = true,
  });

  @override
  State<RzVideoPlayer> createState() => _RzVideoPlayerState();
}

class _RzVideoPlayerState extends State<RzVideoPlayer>
    with WidgetsBindingObserver {
  VideoPlayerController? _ctl;
  bool _ready = false;
  bool _failed = false;
  bool _created = false;
  bool _completedFired = false; // onCompleted fires ONCE per play-through
  int _vaultRetries = 0; // v4.7.0 — chunk-arrival auto-retries
  StreamSubscription<String>? _chunkSub;
  String _error = '';
  void Function()? _listener; // removed on dispose/recreate (no leaks)

  bool get _isFile =>
      widget.src.startsWith('/') ||
      widget.src.startsWith('file://') ||
      widget.src.startsWith('vault://');

  static bool _isFileSrc(String src) =>
      src.startsWith('/') || src.startsWith('file://');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // LAZY-START: feeds can hold dozens of cards — a controller is only
    // created when this player is actually active (visible page). Covers
    // render meanwhile. Story/editor viewers pass active:true at mount.
    if (widget.active) _create();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // AUTOPLAY survives backgrounding: coming back to the app resumes the
    // active clip (Android pauses media on pause; nothing resumed it).
    if (state == AppLifecycleState.resumed &&
        widget.active &&
        _ready &&
        _ctl != null) {
      _ctl!.play();
    }
  }

  void _create() {
    _created = true;
    _completedFired = false;
    // v4.7.0 — a vault:// source that fails asks the mesh for its chunks
    // right away (the player pulls its own media; no gossip-cycle luck).
    if (widget.src.startsWith('vault://')) {
      final id = widget.src.substring(8);
      final man = RzChunkVault.I.manifestFor(id);
      if (man != null && !RzChunkVault.I.hasAllChunks(id)) {
        RzChunkVault.I.requestChunksFromMesh(man);
      }
    }
    setState(() {
      _failed = false;
      _error = '';
      _ready = false;
    });
    // ── Guard 0: vault:// manifests — reassemble chunks from the 3GB
    // FLAREX vault into a playable cache file first.
    if (widget.src.startsWith('vault://')) {
      _createFromVault();
      return;
    }
    _buildController(widget.src);
  }

  Future<void> _createFromVault() async {
    final manifestId = widget.src.substring('vault://'.length);
    try {
      final path = await RzChunkVault.I.resolveToFile(manifestId);
      if (!mounted) return;
      if (path == null) {
        // v4.7.0 — chunks missing: ASK THE MESH for them right now, then
        // auto-retry as chunks land. The old code just showed an error
        // and waited for a lucky gossip cycle ("reel play hocche na").
        if (_vaultRetries < 8) {
          _vaultRetries++;
          _watchChunkArrivals(manifestId);
        }
        setState(() {
          _failed = true;
          _error = RzChunkVault.lastResolveError ??
              'Media chunks network theke ashtese — net theke ashle auto-play hobe';
        });
        return;
      }
      _buildController(path);
    } catch (e) {
      if (mounted) {
        setState(() {
          _failed = true;
          _error = e.toString();
        });
      }
    }
  }

  /// v4.7.0 — request the missing chunks and retry playback when the last
  /// one lands (capped; the subscription dies with the widget).
  void _watchChunkArrivals(String manifestId) {
    _chunkSub?.cancel();
    _chunkSub = RzChunkVault.I.chunksArrived.listen((_) {
      if (!mounted) return;
      if (!RzChunkVault.I.hasAllChunks(manifestId)) return;
      _chunkSub?.cancel();
      _chunkSub = null;
      Future.delayed(const Duration(milliseconds: 250), () {
        if (mounted && _failed) _create();
      });
    });
  }

  void _buildController(String src) {
    // ── Guard 1: local media that vanished (cache clean, restore, etc.) ──
    if (_isFileSrc(src)) {
      final p = src.startsWith('file://') ? Uri.parse(src).toFilePath() : src;
      if (!File(p).existsSync()) {
        setState(() {
          _failed = true;
          _error = 'Media file is missing on this device';
        });
        return;
      }
      _ctl?.dispose();
      _ctl = VideoPlayerController.file(File(p));
    } else {
      _ctl?.dispose();
      _ctl = VideoPlayerController.networkUrl(Uri.parse(src));
    }
    final ctl = _ctl!;
    ctl.setLooping(widget.loop);
    ctl.setVolume(widget.muted ? 0 : 1);
    // ── Guard 3: runtime playback errors (codec/audio track). Attached
    // ONCE per controller — covers both init-time and play-time errors.
    _listener = () {
      if (!mounted || _ctl != ctl) return;
      if (ctl.value.hasError && !_failed) {
        setState(() {
          _failed = true;
          _error = ctl.value.errorDescription ?? 'Playback error';
        });
      }
    };
    ctl.addListener(_listener!);

    ctl.initialize().then((_) async {
      if (!mounted || _ctl != ctl) return;
      // ── Guard 2: init finished but the value carries an error ──
      if (ctl.value.hasError) {
        setState(() {
          _failed = true;
          _error = ctl.value.errorDescription ?? 'Playback failed';
        });
        return;
      }
      setState(() => _ready = true);
      // Re-assert the CURRENT mute state at the moment of readiness —
      // the user may have toggled while we were still initializing.
      await ctl.setVolume(widget.muted ? 0 : 1);
      if (widget.active) {
        await ctl.play();
      } else {
        await ctl.pause();
      }
    }).catchError((e) {
      if (mounted && _ctl == ctl) {
        setState(() {
          _failed = true;
          _error = e.toString();
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant RzVideoPlayer old) {
    super.didUpdateWidget(old);
    // Source changed (carousel reuse) → rebuild the controller.
    if (old.src != widget.src) {
      _create();
      return;
    }
    // Mute toggle — apply IMMEDIATELY (even mid-init). The old `_ready`
    // gate silently dropped volume changes made while the clip was still
    // initializing: a fast unmute tap then left the reel permanently
    // silent (reel✅ + audio❌). video_player applies setVolume at any
    // stage — before init it takes effect on attach.
    if (old.muted != widget.muted) {
      _ctl?.setVolume(widget.muted ? 0 : 1);
    }
    // Active page changed — lazily create on FIRST activation, then
    // play/pause on every later flip.
    if (old.active != widget.active) {
      if (widget.active) {
        if (!_created) {
          _create();
        } else if (_ready) {
          _ctl?.play();
        }
      } else {
        _ctl?.pause();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _chunkSub?.cancel();
    if (_listener != null) _ctl?.removeListener(_listener!);
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      // Visible, honest failure state with REAL retry — no silent covers.
      final fallback = widget.cover;
      return GestureDetector(
        onTap: _create,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (fallback != null) fallback else Container(color: Colors.black),
            Container(
              color: Colors.black45,
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded,
                      color: Colors.white, size: 38),
                  const SizedBox(height: 10),
                  Text(
                    'Can\u2019t play this video',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap to retry',
                    style: TextStyle(
                        color: Colors.white70, fontSize: 11.5),
                  ),
                  if (_error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 24, right: 24),
                      child: Text(
                        _error.split('\n').first,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 9.5),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (!_ready || _ctl == null || !_ctl!.value.isInitialized) {
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.cover ?? Container(color: Colors.black),
          const Center(
            child: CircularProgressIndicator(
                color: RzColors.accent, strokeWidth: 2.4),
          ),
        ],
      );
    }
    final size = _ctl!.value.size;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Aspect-correct cover-fill: scale the video to fill, then clip.
        ClipRect(
          child: Center(
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: VideoPlayer(_ctl!),
                ),
              ),
            ),
          ),
        ),
        // Fire onCompleted ONCE per non-looping play-through end (the
        // position stays >= duration after completion — without this guard
        // the callback fired dozens of times and stories skipped ahead).
        if (!widget.loop && widget.onCompleted != null)
          Positioned.fill(
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _ctl!,
              builder: (_, v, __) {
                if (v.position >= v.duration &&
                    v.duration > Duration.zero &&
                    !_completedFired) {
                  _completedFired = true;
                  Future.microtask(widget.onCompleted!);
                }
                return const SizedBox.shrink();
              },
            ),
          ),
      ],
    );
  }
}
