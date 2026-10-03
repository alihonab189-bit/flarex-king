import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'cloud_auth.dart';
import 'cloud_config.dart';

/// REAL Realtime Database + Firebase Storage client (Google REST/SSE APIs).
///
/// • Writes are authenticated with the rotating id-token (?auth=…).
/// • Streams are REAL realtime: RTDB Server-Sent Events (put/patch/keep-alive)
///   with automatic reconnect + exponential backoff + auth_revoked handling.
/// • Media: Storage-first (public read URL) with an RTDB base64 fallback
///   channel so images sync even before Storage is provisioned.
class CloudDb {
  CloudDb._();
  static final CloudDb instance = CloudDb._();

  final _client = http.Client();

  Future<Uri> _uri(String path, {Map<String, String>? q}) async {
    final t = await CloudAuth.instance.token();
    final params = <String, String>{...?q};
    if (t != null) params['auth'] = t;
    return Uri.parse(
        '${CloudConfig.dbUrl}/${path.replaceAll(RegExp(r'^/+'), '')}.json')
        .replace(queryParameters: params.isEmpty ? null : params);
  }

  // ── WRITE ───────────────────────────────────────────────────────────────
  /// Multi-path atomic write: {'posts/p1': {...}, 'users/u1/postsCount': 2}
  Future<bool> patch(Map<String, dynamic> paths,
      {Duration timeout = CloudConfig.opTimeout}) async {
    try {
      final u = await _uri('');
      final r = await _client
          .patch(u, body: jsonEncode(paths),
              headers: {'Content-Type': 'application/json'})
          .timeout(timeout);
      return r.statusCode >= 200 && r.statusCode < 300;
    } on CloudAuthException {
      rethrow;
    } catch (e) {
      dbgCloud('patch failed: $e');
      return false;
    }
  }

  Future<bool> put(String path, dynamic value,
      {Duration timeout = CloudConfig.opTimeout}) async {
    try {
      final u = await _uri(path);
      final r = await _client
          .put(u, body: jsonEncode(value),
              headers: {'Content-Type': 'application/json'})
          .timeout(timeout);
      return r.statusCode >= 200 && r.statusCode < 300;
    } catch (e) {
      dbgCloud('put $path failed: $e');
      return false;
    }
  }

  Future<bool> remove(String path,
      {Duration timeout = CloudConfig.opTimeout}) async {
    try {
      final u = await _uri(path);
      final r = await _client.delete(u).timeout(timeout);
      return r.statusCode >= 200 && r.statusCode < 300;
    } catch (e) {
      dbgCloud('remove $path failed: $e');
      return false;
    }
  }

  // ── READ ────────────────────────────────────────────────────────────────
  Future<dynamic> get(String path,
      {Map<String, String>? q,
      Duration timeout = CloudConfig.opTimeout}) async {
    final u = await _uri(path, q: q);
    final r = await _client.get(u).timeout(timeout);
    if (r.statusCode >= 400) {
      final body = r.body;
      if (body.contains('Permission denied')) {
        throw CloudDbLockedException();
      }
      throw Exception('RTDB read ${r.statusCode}');
    }
    if (r.body == 'null') return null;
    return jsonDecode(r.body);
  }

  // ── REALTIME STREAM (SSE) ───────────────────────────────────────────────
  /// Listen to [path] forever. Emits merged events; reconnects with backoff.
  StreamController<RtdbEvent>? _listen(
      String path,
      void Function(String path, dynamic data) onPut,
      void Function(String path, dynamic data) onPatch,
      {Map<String, String>? q}) {
    final ctrl = StreamController<RtdbEvent>.broadcast();
    http.Client? streamClient;
    var attempt = 0;
    var disposed = false;

    Future<void> run() async {
      while (!disposed && !ctrl.isClosed) {
        try {
          final u = await _uri(path, q: q);
          final req = http.Request('GET', u)
            ..headers['Accept'] = 'text/event-stream'
            ..headers['Cache-Control'] = 'no-cache';
          streamClient = http.Client();
          final resp =
              await streamClient!.send(req).timeout(const Duration(seconds: 15));
          if (resp.statusCode >= 400) {
            if (resp.statusCode == 401 || resp.statusCode == 403) {
              ctrl.addError(CloudDbLockedException());
              await Future.delayed(const Duration(seconds: 20));
              continue;
            }
            await Future.delayed(Duration(seconds: 5 + attempt * 3));
            attempt++;
            continue;
          }
          attempt = 0;
          String event = '';
          String dataBuf = '';
          await for (final chunk in resp.stream
              .transform(const Utf8Decoder())
              .transform(const LineSplitter())) {
            if (disposed || ctrl.isClosed) break;
            if (chunk.startsWith('event: ')) {
              event = chunk.substring(7).trim();
            } else if (chunk.startsWith('data: ')) {
              dataBuf = chunk.substring(6);
            } else if (chunk.isEmpty && dataBuf.isNotEmpty) {
              if (event == 'put' || event == 'patch') {
                try {
                  final j = jsonDecode(dataBuf) as Map<String, dynamic>;
                  final p = (j['path'] ?? '/') as String;
                  final d = j['data'];
                  if (event == 'put') {
                    onPut(p, d);
                    ctrl.add(RtdbEvent('put', p, d));
                  } else {
                    onPatch(p, d);
                    ctrl.add(RtdbEvent('patch', p, d));
                  }
                } catch (e) {
                  dbgCloud('sse parse: $e');
                }
              } else if (event == 'auth_revoked') {
                ctrl.addError(CloudDbLockedException());
              }
              event = '';
              dataBuf = '';
            }
          }
          // stream dropped → reconnect
        } catch (e) {
          if (disposed || ctrl.isClosed) break;
          dbgCloud('stream $path dropped: $e');
        } finally {
          streamClient?.close();
          streamClient = null;
        }
        attempt++;
        await Future.delayed(
            Duration(seconds: (2 + attempt * 2).clamp(2, 30)));
      }
    }

    unawaited(run());
    ctrl.onCancel = () {
      disposed = true;
      streamClient?.close();
    };
    return ctrl;
  }

  /// Subscribe to realtime updates of [path]. Returns a broadcast stream of
  /// full snapshots: after every put/patch the [snapshot] callback receives
  /// the whole [path] value (re-read via a lightweight follow-up GET).
  RtdbSubscription listen(
    String path, {
    Map<String, String>? query,
    required void Function(dynamic snapshot) onSnapshot,
  }) {
    late final RtdbSubscription sub;
    Timer? debounce;
    void scheduleReload() {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 250), () async {
        try {
          final v = await get(path, q: query);
          onSnapshot(v);
        } catch (_) {}
      });
    }

    final ctrl = _listen(path, (_, __) => scheduleReload(),
        (_, __) => scheduleReload(), q: query);
    unawaited(Future.delayed(const Duration(milliseconds: 50), scheduleReload));
    sub = RtdbSubscription._(() {
      ctrl?.close();
      debounce?.cancel();
    });
    return sub;
  }

  // ── MEDIA (Firebase Storage REST + base64 fallback) ─────────────────────
  /// Upload bytes to Storage → plain public-read URL.
  /// Returns null when Storage isn't provisioned yet (404) or offline.
  Future<String?> uploadMedia(Uint8List bytes, String name, String mime,
      {Duration timeout = const Duration(seconds: 60)}) async {
    final t = await CloudAuth.instance.token();
    if (t == null) return null;
    final safeName = Uri.encodeComponent(name);
    try {
      final r = await _client
          .post(Uri.parse('${CloudConfig.storageBase}'
              '?uploadType=media&name=$safeName'),
              headers: {'Authorization': 'Bearer $t', 'Content-Type': mime},
              body: bytes)
          .timeout(timeout);
      if (r.statusCode >= 200 && r.statusCode < 300) {
        return '${CloudConfig.storageBase}/$safeName?alt=media';
      }
      dbgCloud('storage upload ${r.statusCode}: ${r.body.substring(0, 100)}');
    } catch (e) {
      dbgCloud('storage upload failed: $e');
    }
    return null;
  }

  /// Fallback channel for small images: base64 inside RTDB (works with the
  /// same rules as everything else). Returns 'rtdb://mediaCache/{id}'.
  Future<String?> putBase64Media(Uint8List bytes, String mime,
      {int maxBytes = 380000}) async {
    if (bytes.length > maxBytes) return null;
    final id = 'm${DateTime.now().millisecondsSinceEpoch}'
        '_${bytes.length.toRadixString(36)}';
    final ok = await put(CloudConfig.nMediaCache, {
      id: {
        'b64': base64Encode(bytes),
        'mime': mime,
        'ts': DateTime.now().millisecondsSinceEpoch,
      }
    });
    return ok ? 'rtdb://$id' : null;
  }

  /// Fetch bytes behind a media reference.
  ///  • https://…        → plain GET (storage public read)
  ///  • rtdb://mediaId   → auth GET mediaCache/{id} → base64 decode
  Future<Uint8List?> fetchMedia(String ref) async {
    try {
      if (ref.startsWith('rtdb://')) {
        final id = ref.substring(7);
        final v = await get('${CloudConfig.nMediaCache}/$id');
        if (v is Map && v['b64'] != null) {
          return base64Decode('${v['b64']}');
        }
        return null;
      }
      if (ref.startsWith('http')) {
        final r = await _client.get(Uri.parse(ref))
            .timeout(const Duration(seconds: 20));
        return r.statusCode == 200 ? r.bodyBytes : null;
      }
    } catch (_) {}
    return null;
  }
}

class RtdbEvent {
  final String type; // put | patch
  final String path;
  final dynamic data;
  RtdbEvent(this.type, this.path, this.data);
}

class RtdbSubscription {
  final void Function() _cancel;
  RtdbSubscription._(this._cancel);
  void cancel() => _cancel();
}

/// Thrown when RTDB rules reject the request (rules not pasted yet).
class CloudDbLockedException implements Exception {
  @override
  String toString() => 'Cloud database locked (rules pending)';
}
