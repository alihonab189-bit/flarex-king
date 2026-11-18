import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'rz_crypto.dart';
import 'rz_node_db.dart';
import 'rz_paths.dart';
import 'rz_vault.dart';


/// FLAREX — the LOCAL media vault (v4.8.0: quota silo removed).
///
/// Every reel / photo / voice clip is split into 1MB chunks, each named by
/// its SHA-256 content hash and sharded across vault directories. A
/// manifest ties the chunks back together, so:
///  • big media never bloats the database
///  • identical chunks (memes, trending audio) are stored ONCE (dedupe)
///  • the vault NEVER auto-deletes — content lives until the user or the
///    OS removes it
///
/// v4.8.0 REMOVALS: the 3GB plan / 5TB ladder / quota gate / ₹60 top-ups
/// and the 3GB `vault.pool` reserve file are ALL GONE. A device that
/// upgraded from v4.6/v4.7 gets its reserved 3GB pool file DELETED on the
/// first open of this vault — the space returns to the user immediately.
class RzChunkVault {
  RzChunkVault._();
  static final RzChunkVault I = RzChunkVault._();

  static const int chunkSize = 1024 * 1024; // 1MB

  Directory? _chunksDir;
  Directory? _cacheDir;
  Directory? _rootDir;
  bool _opened = false;

  // v4.7.0 — fires every time a chunk lands from the mesh, so waiting
  // players/audio can auto-retry instead of showing "file not found".
  final StreamController<String> _chunkArrivals =
      StreamController<String>.broadcast();
  Stream<String> get chunksArrived => _chunkArrivals.stream;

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
    _rootDir = root;
    // v4.8.0 — a v4.6/v4.7 install may still hold the old 3GB vault.pool
    // reserve file. The silo is gone: delete it and give the space back.
    await _releaseLegacyPool();
    await _indexExistingChunks();
    _opened = true;
    debugPrint(
        'RzChunkVault open — ${_chunkSizes.length} chunks, '
        '${(usedBytes / (1024 * 1024)).toStringAsFixed(1)}MB on device');
  }

  // ── LEGACY RESERVE CLEANUP (v4.8.0) ─────────────────────────────────
  /// Old builds reserved 3GB with a real vault.pool file. The silo is
  /// removed: if such a file exists, delete it and hand the space back.
  Future<void> _releaseLegacyPool() async {
    final f = _rootDir == null
        ? null
        : File('${_rootDir!.path}/vault.pool');
    if (f != null && f.existsSync()) {
      try {
        final mb = (f.lengthSync() / (1024 * 1024)).toStringAsFixed(0);
        await f.delete();
        debugPrint('legacy vault.pool released — ${mb}MB back to the device');
      } catch (_) {}
    }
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
    // v4.8.0 — NO quota gate any more. Storage is bounded only by the
    // device's own disk; a genuinely full disk surfaces as a store error
    // and nothing is ever auto-deleted to make room.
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
      // v4.7.1 — WHO published this media. Per-account cleanup (account
      // deletion on a shared device) removes only THIS owner's manifests;
      // every other account's media stays untouched.
      'owner': RzVault.I.uid ?? '',
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'access': DateTime.now().millisecondsSinceEpoch,
    };
    await RzNodeDB.I.put('${RzDbPaths.nVaultManifests}/$manifestId', manifest);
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
    // v4.7.0 — the assembly itself can fail on a full disk; that must
    // surface as an honest error (and NEVER as a missing chunk loop).
    try {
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
    } catch (e) {
      lastResolveError =
          'Media reassemble kora gelo na — device-e storage ache kina check korun.';
      debugPrint('resolveToFile($manifestId): $e');
      return null;
    }
    await _bumpAccess(manifestId);
    return cache.path;
  }

  /// v4.7.0 — honest reason for the last failed resolve (player shows it).
  static String? lastResolveError;

  /// The manifest map for [manifestId], or null when it is not stored.
  Map? manifestFor(String manifestId) {
    final v = RzNodeDB.I.peek('${RzDbPaths.nVaultManifests}/$manifestId');
    return v is Map ? v : null;
  }

  /// v4.8.0 — the mesh chunk-puller is gone. Playback surfaces still call
  /// this; it is now an honest no-op (missing chunks stay missing).
  void requestChunksFromMesh(Map manifest) {}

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
      // v4.7.0 — announce the arrival so waiting players retry playback.
      if (!_chunkArrivals.isClosed) _chunkArrivals.add(hash);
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

  int get manifestCount {
    final v = RzNodeDB.I.peek(RzDbPaths.nVaultManifests);
    return v is Map ? v.length : 0;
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

  /// v4.7.1 PER-ACCOUNT CLEANUP — delete-account removes ONLY the media
  /// this account published: manifests owned by [uid] (legacy manifests
  /// with no owner only when it is the LAST account on the device), then
  /// every chunk file no surviving manifest references. Other accounts on
  /// this device keep their own vault — nothing of theirs is touched.
  Future<void> wipeForOwner(String uid) async {
    if (!_opened) await open();
    var otherSessions = 0;
    final sess = RzNodeDB.I.peek('vault/session');
    if (sess is Map) {
      sess.forEach((k, v) {
        if ('$k' != uid) otherSessions++;
      });
    }
    final survivors = <String>{}; // chunk hashes other manifests still need
    final manifests = RzNodeDB.I.peek(RzDbPaths.nVaultManifests);
    if (manifests is Map) {
      for (final id in manifests.keys.toList()) {
        final m = manifests['$id'];
        if (m is! Map) continue;
        final owner = '${m['owner'] ?? ''}';
        final mine = owner == uid || (owner.isEmpty && otherSessions == 0);
        if (mine) {
          await RzNodeDB.I.remove('${RzDbPaths.nVaultManifests}/$id');
        } else {
          final chunks = m['chunks'];
          if (chunks is List) {
            survivors.addAll(chunks.map((c) => '$c'));
          }
        }
      }
    }
    // Chunk GC — only bytes nothing references anymore leave the device.
    final dir = _chunksDir;
    if (dir != null && dir.existsSync()) {
      await for (final f in dir.list()) {
        if (f is File) {
          final h = f.uri.pathSegments.last.replaceAll('.chunk', '');
          if (!survivors.contains(h)) {
            try {
              await f.delete();
            } catch (_) {}
          }
        }
      }
    }
    _chunkSizes.removeWhere((h, _) => !survivors.contains(h));
    _chunkAtime.removeWhere((h, _) => !survivors.contains(h));
  }

  /// Full vault wipe (used by reset flows).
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

