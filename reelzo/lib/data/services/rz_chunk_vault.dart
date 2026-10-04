import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'rz_crypto.dart';
import 'rz_node_db.dart';
import 'rz_paths.dart';


/// FLAREX NET — the 3GB storage vault.
///
/// On first launch FLAREX KING claims a dedicated vault on the device
/// (default 3GB, user-adjustable 1–8GB). Every reel / photo / voice clip is
/// split into 1MB chunks, each named by its SHA-256 content hash and sharded
/// across vault directories. A manifest ties the chunks back together, so:
///  • big media never bloats the database
///  • identical chunks (memes, trending audio) are stored ONCE (dedupe)
///  • the mesh can fetch any single chunk from any peer that holds it
///  • when the vault fills, least-recently-used chunks are evicted first
class RzChunkVault {
  RzChunkVault._();
  static final RzChunkVault I = RzChunkVault._();

  static const int chunkSize = 1024 * 1024; // 1MB
  static const int defaultQuota = 3 * 1024 * 1024 * 1024; // 3GB

  Directory? _chunksDir;
  Directory? _cacheDir;
  bool _opened = false;

  int _quota = defaultQuota;

  int get quotaBytes => _quota;
  bool get isOpen => _opened;

  // chunk hash → {size, atime} hot index (manifests persist the truth)
  final Map<String, int> _chunkSizes = {};
  final Map<String, DateTime> _chunkAtime = {};

  Future<void> open() async {
    if (_opened) return;
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory('${docs.path}/flarex_vault');
    for (final d in [
      root,
      Directory('${root.path}/chunks'),
      Directory('${root.path}/cache'),
    ]) {
      if (!d.existsSync()) d.createSync(recursive: true);
    }
    _chunksDir = Directory('${root.path}/chunks');
    _cacheDir = Directory('${root.path}/cache');

    // Quota preference (persisted in the DB engine).
    final saved = await RzNodeDB.I.get('vault/quotaBytes');
    if (saved is int && saved >= 512 * 1024 * 1024) {
      _quota = saved;
    } else {
      await RzNodeDB.I.put('vault/quotaBytes', _quota);
    }
    await _indexExistingChunks();
    _opened = true;
    debugPrint(
        'RzChunkVault open — ${_chunkSizes.length} chunks, '
        '${(usedBytes / (1024 * 1024)).toStringAsFixed(1)}MB / '
        '${(_quota / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB');
  }

  Future<void> _indexExistingChunks() async {
    final stream = _chunksDir?.list(recursive: true);
    if (stream == null) return;
    await for (final f in stream) {
      if (f is File && f.path.endsWith('.chunk')) {
        final name = f.uri.pathSegments.last.replaceAll('.chunk', '');
        try {
          _chunkSizes[name] = f.lengthSync();
          _chunkAtime[name] = f.lastModifiedSync();
        } catch (_) {}
      }
    }
  }

  // ── PUBLISH ────────────────────────────────────────────────────────────
  /// Chunk a file into the vault. Returns a `vault://<manifestId>` media ref.
  Future<String?> publishFile(String path, {String mime = 'video/mp4'}) async {
    if (!_opened) await open();
    final src = File(path);
    if (!src.existsSync()) return null;
    try {
      final bytes = await src.readAsBytes();
      return await publishBytes(bytes, mime: mime);
    } catch (e) {
      debugPrint('vault publish error: $e');
      return null;
    }
  }

  Future<String> publishBytes(Uint8List bytes, {String mime = 'video/mp4'}) async {
    if (!_opened) await open();
    final manifestId =
        'vm_${DateTime.now().millisecondsSinceEpoch}_${bytes.length}';
    final hashes = <String>[];
    for (var off = 0; off < bytes.length; off += chunkSize) {
      final end = (off + chunkSize) < bytes.length
          ? (off + chunkSize)
          : bytes.length;
      final chunk = bytes.sublist(off, end);
      final hash = _hash(chunk);
      await _storeChunk(hash, chunk);
      hashes.add(hash);
      _touch(hash);
    }
    final manifest = {
      'id': manifestId,
      'mime': mime,
      'bytes': bytes.lengthInBytes,
      'chunks': hashes,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'access': DateTime.now().millisecondsSinceEpoch,
    };
    await RzNodeDB.I.put('${RzDbPaths.nVaultManifests}/$manifestId', manifest);
    await _enforceQuota();
    return 'vault://$manifestId';
  }

  // ── RESOLVE (for playback / rendering) ─────────────────────────────────
  bool hasAllChunks(String manifestId) {
    final m = RzNodeDB.I.peek('${RzDbPaths.nVaultManifests}/$manifestId');
    if (m is! Map) return false;
    for (final h in (m['chunks'] as List? ?? [])) {
      if (!_chunkSizes.containsKey('$h')) return false;
    }
    return true;
  }

  /// Reassemble a manifest into a playable cache file. Returns the file path
  /// or null when chunks are missing (mesh can fetch them).
  Future<String?> resolveToFile(String manifestId) async {
    if (!_opened) await open();
    final m = RzNodeDB.I.peek('${RzDbPaths.nVaultManifests}/$manifestId');
    if (m is! Map) return null;
    final chunks = (m['chunks'] as List? ?? []).map((e) => '$e').toList();
    if (chunks.isEmpty) return null;
    for (final h in chunks) {
      if (!_chunkSizes.containsKey(h)) return null; // mesh must fetch first
      _touch(h);
    }
    final cache = File('${_cacheDir!.path}/$manifestId.bin');
    if (cache.existsSync() && cache.lengthSync() == (m['bytes'] as int? ?? 0)) {
      await _bumpAccess(manifestId);
      return cache.path;
    }
    final sink = cache.openSync(mode: FileMode.write);
    try {
      for (final h in chunks) {
        final f = _chunkFile(h);
        if (f == null || !f.existsSync()) {
          sink.closeSync();
          return null;
        }
        final bytes = await f.readAsBytes();
        sink.writeFromSync(bytes);
      }
    } finally {
      sink.closeSync();
    }
    await _bumpAccess(manifestId);
    return cache.path;
  }

  Future<Uint8List?> readManifest(String manifestId) async {
    final p = await resolveToFile(manifestId);
    if (p == null) return null;
    final b = await File(p).readAsBytes();
    return Uint8List.fromList(b);
  }

  Future<void> _bumpAccess(String manifestId) =>
      RzNodeDB.I.patch({
        '${RzDbPaths.nVaultManifests}/$manifestId/access':
            DateTime.now().millisecondsSinceEpoch,
      });

  // ── CHUNK STORE ────────────────────────────────────────────────────────
  Future<void> _storeChunk(String hash, Uint8List chunk) async {
    if (_chunkSizes.containsKey(hash)) return; // content-addressed dedupe
    final f = _chunkFile(hash, create: true)!;
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(chunk, flush: true);
    await tmp.rename(f.path);
    _chunkSizes[hash] = chunk.lengthInBytes;
    _chunkAtime[hash] = DateTime.now();
  }

  File? _chunkFile(String hash, {bool create = false}) {
    if (_chunksDir == null) return null;
    final shard = hash.length >= 2 ? hash.substring(0, 2) : 'zz';
    final dir = Directory('${_chunksDir!.path}/$shard');
    if (create && !dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}/$hash.chunk');
  }

  // ── RAW CHUNK ACCESS (mesh integration) ──────────────────────────────
  /// Store one chunk by hash (mesh arrivals). No manifest needed.
  Future<bool> storeChunkRaw(String hash, Uint8List bytes) async {
    if (!_opened) await open();
    try {
      await _storeChunk(hash, bytes);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool hasChunk(String hash) =>
      _opened && _chunkSizes.containsKey(hash) && (_chunkFile(hash)?.existsSync() ?? false);

  File? chunkFile(String hash) => _opened ? _chunkFile(hash) : null;

  /// Synchronous resolve for audio players (voice notes over the mesh).
  /// Returns the cached assembly path when the manifest is fully local,
  /// otherwise null (caller falls back / shows an honest error).
  String? peekPathSync(String manifestId) {
    if (!_opened || _cacheDir == null) return null;
    final m = RzNodeDB.I.peek('${RzDbPaths.nVaultManifests}/$manifestId');
    if (m is! Map) return null;
    final chunks = (m['chunks'] as List? ?? []).map((e) => '$e').toList();
    for (final h in chunks) {
      final f = _chunkFile(h);
      if (f == null || !f.existsSync()) return null;
    }
    final cache = File('${_cacheDir!.path}/$manifestId.bin');
    if (cache.existsSync() &&
        cache.lengthSync() == (m['bytes'] as int? ?? -1)) {
      return cache.path;
    }
    try {
      final sink = cache.openSync(mode: FileMode.write);
      try {
        for (final h in chunks) {
          sink.writeFromSync(_chunkFile(h)!.readAsBytesSync());
        }
      } finally {
        sink.closeSync();
      }
      return cache.path;
    } catch (_) {
      return null;
    }
  }

  void _touch(String hash) => _chunkAtime[hash] = DateTime.now();

  // ── QUOTA + EVICTION ───────────────────────────────────────────────────
  int get usedBytes => _chunkSizes.values.fold(0, (a, b) => a + b);

  int get chunkCount => _chunkSizes.length;

  double get fill =>
      _quota == 0 ? 0.0 : (usedBytes / _quota).clamp(0.0, 1.0);

  int get manifestCount {
    final v = RzNodeDB.I.peek(RzDbPaths.nVaultManifests);
    return v is Map ? v.length : 0;
  }

  Future<void> setQuota(int bytes) async {
    _quota = bytes.clamp(512 * 1024 * 1024, 8 * 1024 * 1024 * 1024);
    await RzNodeDB.I.put('vault/quotaBytes', _quota);
    await _enforceQuota();
  }

  /// LRU eviction: never touch chunks referenced by manifests with recent
  /// access; evict stalest chunks until the vault fits the quota.
  Future<void> _enforceQuota() async {
    if (usedBytes <= _quota) return;
    final manifests = RzNodeDB.I.peek(RzDbPaths.nVaultManifests);
    final referenced = <String, int>{}; // hash → latest manifest access
    if (manifests is Map) {
      manifests.forEach((_, v) {
        if (v is! Map) return;
        final acc = (v['access'] as num?)?.toInt() ?? 0;
        for (final h in (v['chunks'] as List? ?? [])) {
          final key = '$h';
          if ((referenced[key] ?? 0) < acc) referenced[key] = acc;
        }
      });
    }
    final order = _chunkAtime.entries.toList()
      ..sort((a, b) {
        final ra = referenced[a.key] ?? a.value.millisecondsSinceEpoch;
        final rb = referenced[b.key] ?? b.value.millisecondsSinceEpoch;
        return ra.compareTo(rb);
      });
    for (final e in order) {
      if (usedBytes <= _quota) break;
      final f = _chunkFile(e.key);
      if (f == null) continue;
      try {
        if (f.existsSync()) await f.delete();
      } catch (_) {}
      _chunkSizes.remove(e.key);
      _chunkAtime.remove(e.key);
    }
  }

  /// Drop reassembled playback cache (chunks stay).
  Future<void> clearCache() async {
    if (_cacheDir == null) return;
    await for (final f in _cacheDir!.list()) {
      if (f is File) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
  }

  /// Full vault wipe (used by delete-account / reset flows).
  Future<void> wipeAll() async {
    await clearCache();
    if (_chunksDir != null && _chunksDir!.existsSync()) {
      await _chunksDir!.delete(recursive: true);
      _chunksDir!.createSync(recursive: true);
    }
    _chunkSizes.clear();
    _chunkAtime.clear();
    await RzNodeDB.I.remove(RzDbPaths.nVaultManifests);
  }

  static String _hash(Uint8List bytes) =>
      base64Encode(sha256Bytes(bytes)).replaceAll('/', '_').replaceAll('+', '-')
          .substring(0, 32);
}

/// Stats snapshot for the vault screen.
class VaultStats {
  final int usedBytes;
  final int quotaBytes;
  final int chunkCount;
  final int manifestCount;
  const VaultStats({
    required this.usedBytes,
    required this.quotaBytes,
    required this.chunkCount,
    required this.manifestCount,
  });
  double get fill => quotaBytes == 0 ? 0 : usedBytes / quotaBytes;
}
