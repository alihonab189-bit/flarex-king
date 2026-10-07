import 'dart:async';
import 'dart:convert' show base64Decode;
import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../data/services/rz_chunk_vault.dart';
import '../data/services/rz_node_db.dart';

/// Universal media renderer — resolves network / local-file / asset sources
/// in one widget. Used by feeds, grids, stories, chat, marketplace and
/// comments so ANY user-picked photo or video displays correctly everywhere.
class RzMediaImage extends StatelessWidget {
  final String src;
  final BoxFit fit;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final Color? color;
  final BlendMode? colorBlendMode;
  final bool showVideoBadge; // overlay play chip for video files

  const RzMediaImage({
    super.key,
    required this.src,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius,
    this.color,
    this.colorBlendMode,
    this.showVideoBadge = true,
  });

  static bool isVideo(String src) {
    final l = src.toLowerCase();
    return l.endsWith('.mp4') ||
        l.endsWith('.mov') ||
        l.endsWith('.webm') ||
        l.endsWith('.m4v') ||
        l.endsWith('.3gp') ||
        l.endsWith('.avi') ||
        l.endsWith('.mkv');
  }

  Widget _core(BoxFit f) {
    // Vault manifests (3GB chunk vault) + legacy rtdb:// refs
    if (src.startsWith('rtdb://') || src.startsWith('vault://')) {
      return _FetchedImage(
        src: src,
        fetcher: () => RzNodeDB.I.fetchMedia(src),
        fit: f,
        width: width,
        height: height,
      );
    }
    // Inline base64 data URL (real avatars / thumbnails)
    if (src.startsWith('data:')) {
      return _FetchedImage(
        src: src,
        fetcher: () async => Uint8List.fromList(src.contains(',')
            ? base64Decode(src.split(',')[1])
            : <int>[]),
        fit: f,
        width: width,
        height: height,
      );
    }
    // Remote
    if (src.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl: src,
        fit: f,
        width: width,
        height: height,
        placeholder: (_, __) => Container(color: RzColors.surfaceHigh),
        errorWidget: (_, __, ___) => Container(
          color: RzColors.surfaceHigh,
          child: const Icon(Icons.broken_image_outlined,
              color: RzColors.textTertiary),
        ),
      );
    }
    // Local file (user picked / captured)
    if (src.startsWith('/')) {
      if (isVideo(src)) return _videoTile();
      return Image.file(
        File(src),
        fit: f,
        width: width,
        height: height,
        color: color,
        colorBlendMode: colorBlendMode,
        errorBuilder: (_, __, ___) => Container(
          color: RzColors.surfaceHigh,
          child: const Icon(Icons.image_not_supported_outlined,
              color: RzColors.textTertiary),
        ),
      );
    }
    // Bundled asset / empty (placeholder gradient tile)
    if (src.isEmpty) {
      return Container(
        width: width,
        height: height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2A1B3D), Color(0xFF12101C)],
          ),
        ),
        child: Icon(Icons.person_rounded,
            color: RzColors.textTertiary,
            size: (width ?? 44) * 0.5),
      );
    }
    return Image.asset(
      src,
      fit: f,
      width: width,
      height: height,
      gaplessPlayback: true,
      color: color,
      colorBlendMode: colorBlendMode,
      errorBuilder: (_, __, ___) => Container(
        color: RzColors.surfaceHigh,
        child: const Icon(Icons.image_outlined, color: RzColors.textTertiary),
      ),
    );
  }

  /// Local video files have no thumbnail — render a stylish playable tile.
  Widget _videoTile() {
    return Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A1B3D), Color(0xFF12101C)],
        ),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          color: Colors.black38,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white38),
        ),
        child: const Icon(Icons.play_arrow_rounded,
            color: Colors.white, size: 32),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final core = _core(fit);
    final hasVideoBadge = showVideoBadge && isVideo(src);
    final body = hasVideoBadge
        ? Stack(
            fit: StackFit.passthrough,
            alignment: Alignment.center,
            children: [
              core,
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.black45,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54),
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 28),
              ),
            ],
          )
        : core;
    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: body);
    }
    return body;
  }
}

/// Fetches bytes asynchronously (rtdb:// refs / data: URLs) then renders.
class _FetchedImage extends StatefulWidget {
  final String src; // v4.7.0 — carried so the state can mesh-heal vault refs
  final Future<Uint8List?> Function() fetcher;
  final BoxFit fit;
  final double? width;
  final double? height;
  const _FetchedImage({
    required this.src,
    required this.fetcher,
    required this.fit,
    this.width,
    this.height,
  });
  @override
  State<_FetchedImage> createState() => _FetchedImageState();
}

class _FetchedImageState extends State<_FetchedImage> {
  Uint8List? _bytes;
  bool _failed = false;
  int _vaultRetries = 0; // v4.7.0 — chunk-arrival retries for vault:// tiles
  StreamSubscription<String>? _chunkSub;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      var b = await widget.fetcher();
      // v4.7.0 — vault:// tiles with missing chunks ASK the mesh for them
      // and self-heal as chunks land (photos no longer stay broken when
      // the bytes were seconds away on a peer).
      if (b == null && widget.src.startsWith('vault://') && _vaultRetries < 6) {
        _vaultRetries++;
        final id = widget.src.substring(8);
        final man = RzChunkVault.I.manifestFor(id);
        if (man != null) {
          RzChunkVault.I.requestChunksFromMesh(man);
          _chunkSub ??= RzChunkVault.I.chunksArrived.listen((_) {
            if (!mounted) return;
            if (!RzChunkVault.I.hasAllChunks(id)) return;
            _chunkSub?.cancel();
            _chunkSub = null;
            _load();
          });
        }
      }
      if (mounted) {
        setState(() {
          _bytes = b;
          _failed = b == null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _chunkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return Image.memory(
        _bytes!,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        gaplessPlayback: true,
      );
    }
    return Container(
      width: widget.width,
      height: widget.height,
      color: RzColors.surfaceHigh,
      child: _failed
          ? const Icon(Icons.broken_image_outlined,
              color: RzColors.textTertiary)
          : const Padding(
              padding: EdgeInsets.all(18),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
    );
  }
}
