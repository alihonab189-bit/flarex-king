#!/usr/bin/env python3
"""Task 20 — rz_chunk_vault.dart: remove the 3GB quota silo (v4.8.0).

Marker-based cuts; every marker must occur exactly once or the script
aborts BEFORE writing.
"""
P = '/home/z/my-project/reelzo/lib/data/services/rz_chunk_vault.dart'
src = open(P, encoding='utf-8').read()


def once(s, what=''):
    c = src.count(s)
    assert c == 1, f'marker not unique ({c}) {what}: {s[:70]!r}'
    return src.index(s)


def cut(start, end=None, repl=''):
    global src
    i = once(start, 'start')
    if end is None:
        j = i + len(start)
    else:
        j = once(end, 'end') + len(end)
        assert j > i, 'end before start'
    src = src[:i] + repl + src[j:]


# ── imports ─────────────────────────────────────────────────────────────
src = src.replace("import 'dart:math';\n", '', 1)
src = src.replace("import 'rz_native.dart';\n", '', 1)

# ── 1. doc comment ──────────────────────────────────────────────────────
DOC_OLD = """/// FLAREX NET — the 3GB storage vault.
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
"""
DOC_NEW = """/// FLAREX — the LOCAL media vault (v4.8.0: quota silo removed).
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
"""
cut(DOC_OLD, repl=DOC_NEW)

# ── 2. constants ────────────────────────────────────────────────────────
cut("""  static const int chunkSize = 1024 * 1024; // 1MB
  static const int defaultQuota = 3 * 1024 * 1024 * 1024; // 3GB
  // v4.7.1 VAULT RULES (user-ratified): the plan MINIMUM is 3GB — 1GB and
  // 2GB vaults are forbidden (they starved the mesh and decayed reels).
  // The plan MAXIMUM is 5TB — the top of the FLAREX storage ladder.
  static const int minQuota = 3 * 1024 * 1024 * 1024; // 3GB — hard floor
  static const int maxQuota = 5 * 1024 * 1024 * 1024 * 1024; // 5TB — ceiling
  static const int _poolBlock = 8 * 1024 * 1024; // 8MB write blocks
  static const int _freeHeadroom = 512 * 1024 * 1024; // keep 512MB spare
""",
    repl="  static const int chunkSize = 1024 * 1024; // 1MB\n")

# ── 3. fields ───────────────────────────────────────────────────────────
cut("""  int _quota = defaultQuota;

  // v4.6.3 REAL RESERVE — bytes actually committed to disk as vault.pool.
  int _poolBytes = 0;
  bool _provisioning = false;

""")

# ── 4. getters ──────────────────────────────────────────────────────────
cut("""  int get quotaBytes => _quota;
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

""",
    repl="""  bool get isOpen => _opened;

""")

# ── 5. open(): quota preference block → legacy pool release ────────────
cut("""    _indexPool();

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
""",
    repl="""    // v4.8.0 — a v4.6/v4.7 install may still hold the old 3GB vault.pool
    // reserve file. The silo is gone: delete it and give the space back.
    await _releaseLegacyPool();
    await _indexExistingChunks();
    _opened = true;
    debugPrint(
        'RzChunkVault open — ${_chunkSizes.length} chunks, '
        '${(usedBytes / (1024 * 1024)).toStringAsFixed(1)}MB on device');
""")

# ── 6. reserve section → single legacy-release helper ──────────────────
RES_START = "  // ── REAL RESERVE (v4.6.3) ───────────────────────────────────────────"
RES_END = "  /// Give the reserved space back (user opts out / shrinks the vault).\n  Future<void> releasePool() async {\n    final f = _poolFile;\n    if (f != null && f.existsSync()) {\n      try {\n        await f.delete();\n      } catch (_) {}\n    }\n    _poolBytes = 0;\n    await RzNodeDB.I.put('vault/poolBytes', 0);\n  }\n\n"
cut(RES_START, RES_END, repl="""  // ── LEGACY RESERVE CLEANUP (v4.8.0) ─────────────────────────────────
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

""")

# ── 7. publishFile: drop RzVaultFullException rethrow ───────────────────
cut("""    } on RzVaultFullException {
      rethrow; // honest refusal travels to the caller
    } catch (e) {
""", repl="""    } catch (e) {
""")

# ── 8. publishBytes: drop the quota gate ────────────────────────────────
cut("""    if (!_opened) await open();
    // v4.7.0 HONEST VAULT-FULL — the old engine silently DELETED the
    // oldest chunks (LRU eviction) when the vault crossed its quota, so
    // older reels/posts decayed into "file not found". NOTHING is ever
    // auto-deleted now: a publish that would not fit is refused with a
    // clear message — free space or top up the plan (₹60 / 3GB).
    if (usedBytes + bytes.lengthInBytes > _quota) {
      throw const RzVaultFullException();
    }
    final manifestId =
""", repl="""    if (!_opened) await open();
    // v4.8.0 — NO quota gate any more. Storage is bounded only by the
    // device's own disk; a genuinely full disk surfaces as a store error
    // and nothing is ever auto-deleted to make room.
    final manifestId =
""")

# ── 9. mesh chunk requester static wiring → plain no-op ────────────────
cut("""  // v4.7.0 — wired at boot: lets playback surfaces pull missing chunks
  // from the mesh without an import cycle (rz_mesh imports this file).
  static void Function(Map manifest)? _meshChunkRequester;
  static void wireMeshChunkRequester(void Function(Map manifest) fn) {
    _meshChunkRequester = fn;
  }

  /// The manifest map for [manifestId], or null when gossip has not
  /// delivered it yet.
""", repl="""  /// The manifest map for [manifestId], or null when it is not stored.
""")

cut("""  /// Ask the mesh for every chunk of [manifest] this device is missing.
  void requestChunksFromMesh(Map manifest) {
    _meshChunkRequester?.call(manifest);
  }
""", repl="""  /// v4.8.0 — the mesh chunk-puller is gone. Playback surfaces still call
  /// this; it is now an honest no-op (missing chunks stay missing).
  void requestChunksFromMesh(Map manifest) {}
""")

# ── 10. quota section: keep usedBytes/chunkCount/manifestCount only ────
cut("""  double get fill =>
      _quota == 0 ? 0.0 : (usedBytes / _quota).clamp(0.0, 1.0);

""")

cut("""  /// v4.7.1 — re-arm the plan for [uid] when the active account changes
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

""")

# ── 11. wipeAll: drop releasePool call ──────────────────────────────────
cut("""  /// Full vault wipe (used by reset flows). The reserve
  /// is released too — the account is leaving, its 3GB goes back to the
  /// device.
  Future<void> wipeAll() async {
    await releasePool();
    await clearCache();
""", repl="""  /// Full vault wipe (used by reset flows).
  Future<void> wipeAll() async {
    await clearCache();
""")

# ── 12. RzVaultFullException class ──────────────────────────────────────
cut("""/// v4.7.0 — the vault is full. NOTHING was deleted to make room; the user
/// must free space or top up the plan (₹60 / +3GB, ladder tops out at 5TB).
/// Carries a Bengali message the UI can show directly.
class RzVaultFullException implements Exception {
  const RzVaultFullException();
  @override
  String toString() =>
      'Vault full — plan quota bhora. Ager content delete hoy na. NET HUB '
      'theke +3GB top-up korun (₹60) — kono content kokhono auto-delete hoy na.';
}

""")

# ── 13. VaultStats class ────────────────────────────────────────────────
cut("""/// Stats snapshot for the vault screen.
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
""")

open(P, 'w', encoding='utf-8').write(src)
print('rz_chunk_vault.dart: quota silo removed')
for bad in ['_quota', 'defaultQuota', 'minQuota', 'maxQuota', 'RzVaultFullException',
            'VaultStats', 'provision', 'releasePool', '_poolBytes', 'RzNative',
            'loadQuotaFor', 'setQuota', 'currentQuotaForPlan', '_enforceQuota',
            'wireMeshChunkRequester']:
    n = src.count(bad)
    if n:
        print(f'  LEFTOVER {bad}: {n}')
print('done')
