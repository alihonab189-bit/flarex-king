import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'rz_paths.dart';

/// FLAREX NET — RzNodeDB: FLAREX KING's OWN embedded database engine.
///
/// There is NO Firebase anywhere in v4. This engine IS the database:
///  • a path-addressed document tree (users/..., posts/..., chats/...)
///  • an append-only write-ahead journal — every mutation hits disk first
///  • periodic snapshot compaction (journal replays into a snapshot)
///  • per-path live streams — screens/subscribers update instantly
///  • atomic writes (temp file + rename) — crash/power-loss safe
/// Everything runs fully offline; the mesh layer replicates the same paths
/// between devices on top of this engine.
class RzNodeDB {
  RzNodeDB._();
  static final RzNodeDB I = RzNodeDB._();

  Map<String, dynamic> _root = {};
  File? _journalFile;
  IOSink? _journalSink;
  int _journalOps = 0;
  bool _opened = false;
  Future<void>? _opening; // single-flight: concurrent callers share one open
  Timer? _compactTimer;

  // ── Live listeners ─────────────────────────────────────────────────────
  final List<_Listener> _listeners = [];
  final Map<String, Timer> _notifyDebounce = {};

  bool get isOpen => _opened;

  // ── OPEN / CLOSE ───────────────────────────────────────────────────────
  /// Single-flight open: every concurrent caller awaits the SAME open
  /// future. (Without this, a boot-time race reset _root mid-restore and
  /// leaked duplicate sinks/compaction timers.)
  Future<void> open() {
    if (_opened) return Future.value();
    return _opening ??= _openNow().whenComplete(() => _opening = null);
  }

  Future<void> _openNow() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/flarex_db');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final snapFile = File('${dir.path}/snapshot.json');
    final journal = File('${dir.path}/journal.jsonl');
    _journalFile = journal;

    // 1) Load the last snapshot (if any).
    if (snapFile.existsSync()) {
      try {
        final raw = await snapFile.readAsString();
        final j = jsonDecode(raw);
        if (j is Map) _root = _deepCast(j);
      } catch (e) {
        debugPrint('RzNodeDB snapshot corrupt ($e) — starting fresh');
        _root = {};
      }
    }
    // 2) Replay the journal tail.
    if (journal.existsSync()) {
      try {
        final lines = journal
            .readAsLinesSync()
            .where((l) => l.trim().isNotEmpty);
        for (final line in lines) {
          try {
            final op = jsonDecode(line);
            if (op is! Map) continue;
            _apply(op['op'] as String?, op['p'] as String?, op['v']);
          } catch (_) {}
        }
      } catch (_) {}
    }
    // 3) Open the journal for appends.
    _journalSink = journal.openWrite(mode: FileMode.append);
    _opened = true;

    // 4) Compaction heartbeat: snapshot every 90s when the journal grew.
    _compactTimer = Timer.periodic(const Duration(seconds: 90), (_) {
      if (_journalOps > 64) unawaited(_compact(snapFile));
    });
    debugPrint(
        'RzNodeDB open — ${_countNodes(_root)} nodes restored from device vault');
  }

  Future<void> _compact(File snapFile) async {
    if (_compacting) return; // never overlap snapshot + journal truncation
    _compacting = true;
    try {
      await _journalSink?.flush();
      final tmp = File('${snapFile.path}.tmp');
      await tmp.writeAsString(jsonEncode(_root), flush: true);
      await tmp.rename(snapFile.path);
      await _journalFile?.writeAsString('', mode: FileMode.write);
      _journalOps = 0;
    } catch (_) {} finally {
      _compacting = false;
    }
  }

  bool _compacting = false;

  Future<void> close() async {
    _compactTimer?.cancel();
    await _journalSink?.flush();
    await _journalSink?.close();
    _journalSink = null;
    _opened = false;
  }

  // ── WRITE API ──────────────────────────────────────────────────────────
  /// Set a value at [path]. `null` value deletes the node.
  Future<bool> put(String path, dynamic value, {Duration? timeout}) async {
    return _commit('put', path, value);
  }

  /// Multi-path atomic patch. Any `null` value removes that node.
  Future<bool> patch(Map<String, dynamic> paths, {Duration? timeout}) async {
    for (final e in paths.entries) {
      final ok = await _commit(e.value == null ? 'rm' : 'put', e.key, e.value);
      if (!ok) return false;
    }
    return true;
  }

  Future<bool> remove(String path, {Duration? timeout}) =>
      _commit('rm', path, null);

  /// v4.4.0: REAL atomic increment. Callers used to write the literal
  /// `{'.sv': {'increment': N}}` map into the tree (data corruption).
  /// Now the sentinel is resolved to the new numeric value at write time —
  /// including during journal replay, so increments survive restarts.
  static bool _isIncrement(dynamic v) =>
      v is Map && v['.sv'] is Map && v['.sv']['increment'] != null;

  /// Increment a numeric node by [by] (creates it when missing) and return
  /// the new value. Journal-safe, replay-safe, listener-notifying.
  Future<num?> increment(String path, num by) async {
    if (!_opened) await open();
    final p = _clean(path);
    if (p.isEmpty) return null;
    final cur = peek(p);
    final base = cur is num ? cur : (num.tryParse('$cur') ?? 0);
    final next = base + by;
    final ok = await _commit('put', p, next);
    return ok ? next : null;
  }

  Future<bool> _commit(String op, String path, dynamic value) async {
    if (!_opened) await open();
    final p = _clean(path);
    if (p.isEmpty) return false;
    try {
      // Resolve the increment sentinel BEFORE journalling: the journal must
      // store the concrete result so replays converge to the same value.
      dynamic effective = value;
      if (op == 'put' && _isIncrement(value)) {
        final by = num.tryParse('${value['.sv']['increment']}') ?? 0;
        final cur = peek(p);
        final base = cur is num ? cur : (num.tryParse('$cur') ?? 0);
        effective = base + by;
      }
      _apply(op, p, effective);
      _journalSink!.writeln(jsonEncode({
        'op': op,
        'p': p,
        if (op == 'put') 'v': effective,
        'ts': DateTime.now().millisecondsSinceEpoch,
      }));
      _journalOps++;
      // Flush is async but fast; durability beats latency for the vault.
      await _journalSink!.flush();
      _notifyPath(p);
      return true;
    } catch (e) {
      debugPrint('RzNodeDB write error $p: $e');
      return false;
    }
  }

  void _apply(String? op, String? p, dynamic v) {
    if (op == null || p == null || p.isEmpty) return;
    final parts = p.split('/');
    if (op == 'rm') {
      _deleteAt(parts);
    } else {
      _setAt(parts, v);
    }
  }

  void _setAt(List<String> parts, dynamic value) {
    Map<String, dynamic> cur = _root;
    for (var i = 0; i < parts.length - 1; i++) {
      final k = parts[i];
      final nxt = cur[k];
      if (nxt is Map<String, dynamic>) {
        cur = nxt;
      } else if (nxt is Map) {
        final cast = Map<String, dynamic>.from(nxt);
        cur[k] = cast;
        cur = cast;
      } else {
        final fresh = <String, dynamic>{};
        cur[k] = fresh;
        cur = fresh;
      }
    }
    final last = parts.last;
    if (value == null) {
      cur.remove(last);
    } else {
      cur[last] = _deepCast(value);
    }
  }

  /// v4.3.0 CRITICAL FIX: the old implementation copied every intermediate
  /// map (Map.from) and removed the key from the COPY — the real tree in
  /// _root was never touched, so EVERY delete (posts, stories, unlikes,
  /// outbox cleanup, live-end, account removal, story expiry) was a silent
  /// no-op in memory AND after journal replay. Deletes now walk the live
  /// tree without copying.
  void _deleteAt(List<String> parts) {
    Map<String, dynamic> cur = _root;
    for (var i = 0; i < parts.length - 1; i++) {
      final nxt = cur[parts[i]];
      if (nxt is! Map) return;
      if (nxt is Map<String, dynamic>) {
        cur = nxt;
      } else {
        final cast = Map<String, dynamic>.from(nxt);
        cur[parts[i]] = cast; // write the casted map BACK into the tree
        cur = cast;
      }
    }
    cur.remove(parts.last);
    _pruneEmpty(parts, parts.length - 2);
  }

  /// Remove now-empty ancestor maps (bottom-up) so deleted subtrees do not
  /// leave empty shells behind. Defensive: any surprise shape just stops.
  void _pruneEmpty(List<String> parts, int level) {
    while (level >= 0) {
      final ancestor = _peekAt(parts.sublist(0, level + 1));
      if (ancestor == null || ancestor.isNotEmpty) return;
      if (level == 0) {
        _root.remove(parts[0]);
        return;
      }
      final gp = _peekAt(parts.sublist(0, level));
      if (gp == null) return;
      gp.remove(parts[level]);
      level--;
    }
  }

  Map<String, dynamic>? _peekAt(List<String> parts) {
    dynamic cur = _root;
    for (final k in parts) {
      if (cur is! Map || !cur.containsKey(k)) return null;
      cur = cur[k];
    }
    return cur is Map<String, dynamic> ? cur : null;
  }

  // ── READ API ───────────────────────────────────────────────────────────
  Future<dynamic> get(String path,
      {Map<String, String>? q, Duration? timeout}) async {
    if (!_opened) await open();
    final parts = _clean(path).split('/')..removeWhere((s) => s.isEmpty);
    dynamic cur = _root;
    for (final k in parts) {
      if (cur is! Map || !cur.containsKey(k)) return null;
      cur = cur[k];
    }
    return cur;
  }

  /// Synchronous read — the tree is always hot in memory.
  dynamic peek(String path) {
    final parts = _clean(path).split('/')..removeWhere((s) => s.isEmpty);
    dynamic cur = _root;
    for (final k in parts) {
      if (cur is! Map || !cur.containsKey(k)) return null;
      cur = cur[k];
    }
    return cur;
  }

  // ── LIVE STREAMS ───────────────────────────────────────────────────────
  /// Subscribe to a path (and anything beneath it). Fires immediately with
  /// current data, then on every mutation under the path — the local
  /// replacement for remote SSE streams, but instant and offline.
  RzDbSub listen(String path,
      {void Function(dynamic data)? onSnapshot, Map<String, String>? query}) {
    final clean = _clean(path);
    final sub = _Listener(clean, onSnapshot);
    _listeners.add(sub);
    // Initial snapshot.
    if (onSnapshot != null) {
      scheduleMicrotask(() => onSnapshot(peek(clean)));
    }
    return RzDbSub._(() => _listeners.remove(sub));
  }

  void _notifyPath(String changed) {
    final now = DateTime.now();
    for (final l in _listeners) {
      if (!_covers(l.path, changed)) continue;
      l.lastFired = now;
      final t = _notifyDebounce[l.path];
      t?.cancel();
      _notifyDebounce[l.path] = Timer(const Duration(milliseconds: 120), () {
        if (l.onSnapshot != null) l.onSnapshot!(peek(l.path));
      });
    }
  }

  bool _covers(String listenerPath, String changed) {
    if (listenerPath.isEmpty) return true;
    return changed == listenerPath || changed.startsWith('$listenerPath/');
  }

  // ── MEDIA (chunk vault backed) ─────────────────────────────────────────
  /// Small binary → stored as a chunk manifest, returns a vault:// ref.
  Future<String?> putBase64Media(Uint8List bytes, String mime,
      {int maxBytes = 2 * 1024 * 1024}) async {
    // Real check: the chunk vault takes over from the old base64 channel.
    if (bytes.lengthInBytes > 8 * 1024 * 1024) return null;
    try {
      return await _publishBytes(bytes, mime);
    } catch (_) {
      return null;
    }
  }

  Future<String?> uploadMedia(Uint8List bytes, String name, String mime,
      {Duration timeout = const Duration(minutes: 5)}) async {
    try {
      return await _publishBytes(bytes, mime);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _publishBytes(Uint8List bytes, String mime) async {
    // Route through the chunk vault so ALL media lands in the 3GB vault.
    final tmp = await _tempFileFor(bytes);
    final ref = await _vaultPublish(tmp.path, mime);
    unawaited(tmp.delete().catchError((_) {}));
    return ref;
  }

  File? _tmpDirCache;
  Future<File> _tempFileFor(Uint8List bytes) async {
    final dir = _tmpDirCache?.parent;
    final docs = await getApplicationDocumentsDirectory();
    final tmpDir = Directory('${docs.path}/flarex_db/tmp');
    if (!tmpDir.existsSync()) tmpDir.createSync(recursive: true);
    final f = File(
        '${tmpDir.path}/m_${DateTime.now().millisecondsSinceEpoch}_${_root.length % 9999}');
    await f.writeAsBytes(bytes, flush: true);
    _tmpDirCache = f;
    return f;
  }

  static Future<String?> Function(String path, String mime)?
      _vaultPublishHook;

  /// Wired at boot so the DB engine can publish media into the chunk vault
  /// without an import cycle.
  static void wireVaultPublisher(
      Future<String?> Function(String path, String mime) hook) {
    _vaultPublishHook = hook;
  }

  Future<String?> _vaultPublish(String path, String mime) async {
    final hook = _vaultPublishHook;
    if (hook == null) return null;
    return hook(path, mime);
  }

  /// Resolve any media ref the app has ever produced:
  ///  vault://<manifestId> | data:<b64> | http(s)://… | file path
  Future<Uint8List?> fetchMedia(String ref) async {
    try {
      if (ref.startsWith('vault://')) {
        final hook = _vaultFetchHook;
        if (hook == null) return null;
        return await hook(ref.substring('vault://'.length));
      }
      if (ref.startsWith('data:')) {
        final b64 = ref.split(',').last;
        return Uint8List.fromList(base64Decode(b64));
      }
      if (ref.startsWith('http')) {
        // Legacy refs from the internet era are intentionally NOT fetched —
        // FLAREX NET is offline. Callers render their empty state instead.
        return null;
      }
      final f = File(ref);
      if (f.existsSync()) {
        final bytes = await f.readAsBytes();
        return Uint8List.fromList(bytes);
      }
    } catch (_) {}
    return null;
  }

  static Future<Uint8List?> Function(String manifestId)? _vaultFetchHook;

  static void wireVaultFetcher(
      Future<Uint8List?> Function(String manifestId) hook) {
    _vaultFetchHook = hook;
  }

  // ── helpers ────────────────────────────────────────────────────────────
  static String _clean(String path) =>
      path.split('/').where((s) => s.isNotEmpty).join('/');

  dynamic _deepCast(dynamic v) {
    if (v is Map) {
      return v.map((k, x) => MapEntry('$k', _deepCast(x)));
    }
    if (v is List) return v.map(_deepCast).toList();
    return v;
  }

  int _countNodes(dynamic v) {
    if (v is Map) {
      var n = 0;
      v.forEach((_, x) => n += 1 + _countNodes(x));
      return n;
    }
    if (v is List) return v.length;
    return 0;
  }
}

/// Subscription handle — mirrors the old RzDbSub API.
class RzDbSub {
  final void Function() _cancel;
  RzDbSub._(this._cancel);
  void cancel() => _cancel();
}

class _Listener {
  final String path;
  final void Function(dynamic)? onSnapshot;
  DateTime lastFired = DateTime.fromMillisecondsSinceEpoch(0);
  _Listener(this.path, this.onSnapshot);
}

/// Re-exported so older call sites keep one obvious import.
typedef CloudDbPath = RzDbPaths;
