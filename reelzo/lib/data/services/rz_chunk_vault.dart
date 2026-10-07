import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'rz_crypto.dart';
import 'rz_native.dart';
import 'rz_node_db.dart';
import 'rz_paths.dart';
import 'rz_vault.dart';


/// FLAREX NET — the 3GB storage vault.
///
/// On first launch FLAREX KING claims a dedicated vault on the device
/// (default 3GB — the plan minimum; up to 5TB at the top of the ladder).
/// Every reel / photo / voice clip is
/// split into 1MB chunks, each named by its SHA-256 content hash and sharded
/// across vault directories. A manifest ties the chunks back together, so:
///  • big media never bloats the database
///  • identical chunks (memes, trending audio) are stored ONCE (dedupe)
///  • the mesh can fetch any single chunk from any peer that holds it
///  • the vault NEVER auto-deletes (v4.7.0) — a full vault refuses honestly
///
/// v4.6.3 REAL RESERVE — [provision] writes a real `vault.pool` file of the
/// full quota size to the disk, so the 3GB is RESERVED ON THE DEVICE for the
/// FLAREX storage grid (Android storage settings shows it, other apps
/// cannot eat it, and the chain always has room for peers' reels).
/// Provisioning checks real free space first (StatFs), reports progress,
/// verifies the bytes landed, and survives restarts. [releasePool] gives
/// the space back when the user opts out.
class RzChunkVault {
  RzChunkVault._();
  static final RzChunkVault I = RzChunkVault._();

  static const int chunkSize = 1024 * 1024; // 1MB
  static const int defaultQuota = 3 * 1024 * 1024 * 1024; // 3GB
  // v4.7.1 VAULT RULES (user-ratified): the plan MINIMUM is 3GB — 1GB and
  // 2GB vaults are forbidden (they starved the mesh and decayed reels).
  // The plan MAXIMUM is 5TB — the top of the FLAREX storage ladder.
  static const int minQuota = 3 * 1024 * 1024 * 1024; // 3GB — hard floor
  static const int maxQuota = 5 * 1024 * 1024 * 1024 * 1024; // 5TB — ceiling
  static const int _poolBlock = 8 * 1024 * 1024; // 8MB write blocks
  static const int _freeHeadroom = 512 * 1024 * 1024; // keep 512MB spare

  Directory? _chunksDir;
  Directory? _cacheDir;
  Directory? _rootDir;
  bool _opened = false;

  int _quota = defaultQuota;

  // v4.6.3 REAL RESERVE — bytes actually committed to disk as vault.pool.
  int _poolBytes = 0;
  bool _provisioning = false;

  // v4.7.0 — fires every time a chunk lands from the mesh, so waiting
  // players/audio can auto-retry instead of showing "file not found".
  final StreamController<String> _chunkArrivals =
      StreamController<String>.broadcast();
  Stream<String> get chunksArrived => _chunkArrivals.stream;

  int get quotaBytes => _quota;
  bool get isOpen => _opened;

  /// Bytes RESERVED on disk by the real vault pool file (0 = not provisioned).
  int get provisionedBytes => _poolBytes;
  bool get isProvisioned => _poolBytes > 0;
  bool get provisioning => _provisioning;

  /// Total bytes this app has committed to FLAREX storage:
  /// content chunks + the reserved pool.
  int get bytesOnDisk => usedBytes + _poolBytes;

  /// Provision refused — carries an honest, user-facing reason.
  static String? lastProvisionError;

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
    _indexPool();

    // Quota preference (persisted in the DB engine).
    // v4.7.1 — anything below the 3GB floor migrates UP to 3GB (the plan
    // minimum is a promise, not a suggestion); anything above 5TB is
    // clamped down. Quotas only ever grow here — nothing is deleted.
    final saved = await RzNodeDB.I.get('vault/quotaBytes');
    if (saved is int && saved >= minQuota) {
      _quota = saved.clamp(minQuota, maxQuota);
    }
    if (_quota != saved) {
      await RzNodeDB.I.put('vault/quotaBytes', _quota);
    }
    // Per-account plan: each user on this device carries their OWN quota
    // (alada alada profile). The signed-in account's plan is the live one.
    final uid = RzVault.I.uid;
    if (uid != null && uid.isNotEmpty) {
      final mine = await RzNodeDB.I.get('${RzDbPaths.nUserQuota}/$uid');
      if (mine is int && mine >= minQuota) {
        _quota = mine.clamp(minQuota, maxQuota);
        await RzNodeDB.I.put('vault/quotaBytes', _quota);
      }
    }
    await _indexExistingChunks();
    _opened = true;
    debugPrint(
        'RzChunkVault open — ${_chunkSizes.length} chunks, '
        '${(usedBytes / (1024 * 1024)).toStringAsFixed(1)}MB / '
        '${(_quota / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB');
  }

  // ── REAL RESERVE (v4.6.3) ───────────────────────────────────────────
  File? get _poolFile =>
      _rootDir == null ? null : File('${_rootDir!.path}/vault.pool');

  /// Re-index the pool file on open: the FILE is the truth (if the OS or a
  /// cleanup tool removed it, the reserve is gone and we report honestly).
  void _indexPool() {
    final f = _poolFile;
    if (f == null || !f.existsSync()) {
      _poolBytes = 0;
      return;
    }
    try {
      _poolBytes = f.lengthSync();
    } catch (_) {
      _poolBytes = 0;
    }
  }

  /// Reserve the full quota ON THE DEVICE: writes a real 3GB pool file
  /// block-by-block with progress, after checking actual free space.
  /// Throws [Exception] (with [lastProvisionError] set) when the device
  /// cannot honestly spare the space.
  Future<void> provision({void Function(double progress)? onProgress}) async {
    if (!_opened) await open();
    if (_provisioning) return;
    _provisioning = true;
    lastProvisionError = null;
    try {
      final target = _quota;
      final current = _poolBytes;
      final needed = target - current + _freeHeadroom;
      final free = await RzNative.freeBytes();
      if (free >= 0 && free < needed) {
        lastProvisionError =
            'Device-e enough free jayga nai — ${((free - _freeHeadroom).clamp(0, 1 << 62) / (1024 * 1024 * 1024)).toStringAsFixed(1)}GB spare ache, ${(target / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB dorkar. Age storage khali koren.';
        throw Exception(lastProvisionError);
      }
      final f = _poolFile!;
      // One pseudo-random 8MB pattern, reused for every block — real bytes
      // (no sparse/holes) so the FS commits the space immediately.
      final seedBlock = Uint8List(64 * 1024);
      final rng = Random.secure();
      for (var i = 0; i < seedBlock.length; i++) {
        seedBlock[i] = rng.nextInt(256);
      }
      final block = Uint8List(_poolBlock);
      for (var i = 0; i < block.length; i += seedBlock.length) {
        block.setRange(i, i + seedBlock.length, seedBlock);
      }
      final sink = f.openSync(mode: FileMode.append);
      try {
        var written = current;
        while (written < target) {
          final n = (_poolBlock < target - written) ? _poolBlock : target - written;
          sink.writeFromSync(block, 0, n);
          written += n;
          onProgress?.call(written / target);
          // yield to the event loop so UI/progress paints smoothly
          if (written % (64 * 1024 * 1024) < _poolBlock) {
            await Future<void>.delayed(Duration.zero);
          }
        }
        sink.flushSync();
      } finally {
        sink.closeSync();
      }
      // VERIFY — the reserve is only real when the bytes are on the disk.
      final len = f.lengthSync();
      if (len != target) {
        _poolBytes = len;
        lastProvisionError = 'Vault reserve incomplete (${(len / (1024 * 1024)).toStringAsFixed(0)}MB/${(target / (1024 * 1024 * 1024)).toStringAsFixed(0)}GB) — storage khali kore abar korun.';
        await RzNodeDB.I.put('vault/poolBytes', _poolBytes);
        throw Exception(lastProvisionError);
      }
      _poolBytes = len;
      await RzNodeDB.I.put('vault/poolBytes', _poolBytes);
    } finally {
      _provisioning = false;
    }
  }

  /// Give the reserved space back (user opts out / shrinks the vault).
  Future<void> releasePool() async {
    final f = _poolFile;
    if (f != null && f.existsSync()) {
      try {
        await f.delete();
      } catch (_) {}
    }
    _poolBytes = 0;
    await RzNodeDB.I.put('vault/poolBytes', 0);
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
    } on RzVaultFullException {
      rethrow; // honest refusal travels to the caller
    } catch (e) {
      debugPrint('vault publish error: $e');
      return null;
    }
  }

  Future<String> publishBytes(Uint8List bytes, {String mime = 'video/mp4'}) async {
    if (!_opened) await open();
    // v4.7.0 HONEST VAULT-FULL — the old engine silently DELETED the
    // oldest chunks (LRU eviction) when the vault crossed its quota, so
    // older reels/posts decayed into "file not found". NOTHING is ever
    // auto-deleted now: a publish that would not fit is refused with a
    // clear message — free space or top up the plan (₹60 / 3GB).
    if (usedBytes + bytes.lengthInBytes > _quota) {
      throw const RzVaultFullException();
    }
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

  // v4.7.0 — wired at boot: lets playback surfaces pull missing chunks
  // from the mesh without an import cycle (rz_mesh imports this file).
  static void Function(Map manifest)? _meshChunkRequester;
  static void wireMeshChunkRequester(void Function(Map manifest) fn) {
    _meshChunkRequester = fn;
  }

  /// The manifest map for [manifestId], or null when gossip has not
  /// delivered it yet.
  Map? manifestFor(String manifestId) {
    final v = RzNodeDB.I.peek('${RzDbPaths.nVaultManifests}/$manifestId');
    return v is Map ? v : null;
  }

  /// Ask the mesh for every chunk of [manifest] this device is missing.
  void requestChunksFromMesh(Map manifest) {
    _meshChunkRequester?.call(manifest);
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

  double get fill =>
      _quota == 0 ? 0.0 : (usedBytes / _quota).clamp(0.0, 1.0);

  int get manifestCount {
    final v = RzNodeDB.I.peek(RzDbPaths.nVaultManifests);
    return v is Map ? v.length : 0;
  }

  /// v4.7.1 — re-arm the plan for [uid] when the active account changes
  /// (multi-account switch). Reads the account's own quota; accounts that
  /// never set one keep the device plan (floored at 3GB). Never deletes —
  /// only the GATE moves, content stays.
  Future<void> loadQuotaFor(String? uid) async {
    if (uid == null || uid.isEmpty) return;
    if (!_opened) await open();
    final mine = await RzNodeDB.I.get('${RzDbPaths.nUserQuota}/$uid');
    if (mine is int && mine >= minQuota) {
      _quota = mine.clamp(minQuota, maxQuota);
      await RzNodeDB.I.put('vault/quotaBytes', _quota);
    }
  }

  /// v4.7.2 — READ the current account's persisted plan bytes without
  /// mutating anything (referral bonuses grow FROM this number).
  Future<int> currentQuotaForPlan() async {
    final uid = RzVault.I.uid;
    if (uid != null && uid.isNotEmpty) {
      final mine = await RzNodeDB.I.get('${RzDbPaths.nUserQuota}/$uid');
      if (mine is int && mine >= minQuota) return mine;
    }
    return _quota;
  }

  /// v4.7.1 — the plan is enforced at BOTH ends: minimum 3GB (1GB/2GB are
  /// rejected — the mesh needs the reserve), maximum 5TB. When an account
  /// is signed in, the quota is ALSO stored per-account so every user on
  /// this device keeps their own separate storage plan.
  Future<void> setQuota(int bytes) async {
    _quota = bytes.clamp(minQuota, maxQuota);
    await RzNodeDB.I.put('vault/quotaBytes', _quota);
    final uid = RzVault.I.uid;
    if (uid != null && uid.isNotEmpty) {
      await RzNodeDB.I.put('${RzDbPaths.nUserQuota}/$uid', _quota);
    }
    // Shrink an oversized reserve honestly — a pool bigger than the quota
    // would be a lie about what the grid can claim from this device.
    if (_poolBytes > _quota) {
      final f = _poolFile;
      if (f != null && f.existsSync()) {
        try {
          final raf = f.openSync(mode: FileMode.append);
          try {
            raf.truncateSync(_quota);
          } finally {
            raf.closeSync();
          }
          _poolBytes = f.lengthSync();
        } catch (_) {}
      }
      await RzNodeDB.I.put('vault/poolBytes', _poolBytes);
    }
  }

  /// v4.7.0 — the old LRU eviction DELETED chunks when the vault crossed
  /// its quota (silent content loss: "reels auto file not found"). It is
  /// GONE. Over-quota publishes are refused honestly instead; users free
  /// space or top up the plan. Kept as a no-op for older call sites.
  Future<void> _enforceQuota() async {}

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

  /// Full vault wipe (used by reset flows). The reserve
  /// is released too — the account is leaving, its 3GB goes back to the
  /// device.
  Future<void> wipeAll() async {
    await releasePool();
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

/// v4.7.0 — the vault is full. NOTHING was deleted to make room; the user
/// must free space or top up the plan (₹60 / +3GB, ladder tops out at 5TB).
/// Carries a Bengali message the UI can show directly.
class RzVaultFullException implements Exception {
  const RzVaultFullException();
  @override
  String toString() =>
      'Vault full — plan quota bhora. Ager content delete hoy na. NET HUB '
      'theke +3GB top-up korun (₹60) — kono content kokhono auto-delete hoy na.';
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
