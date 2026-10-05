import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as im;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'rz_mesh.dart';
import 'rz_router.dart';

/// FLAREX NET — REAL calls over the mesh (v4.3.0).
///
/// The 16-digit FLAREX number now truly drives audio AND video calls:
///
///  SIGNALLING  routed 'sig' envelopes through [RzMesh.sendTo] —
///              ring → accept / decline / cancel / bye. Works DIRECT,
///              RELAYed (multi-hop chain) and across QUEUEd outbox
///              (a peer that was offline gets the missed call + bye).
///  AUDIO       both sides record 1-second AAC segments and stream them
///              to each other as 'call-audio' envelopes; playback runs
///              through a jitter-buffered sequential player. MUTE stops
///              sending for real.
///  VIDEO       both sides stream real camera JPEG frames ('call-frame')
///              using the same proven transport as live streaming.
///
/// The service owns NO UI — screens listen to [state] and [events].
class RzCallService {
  RzCallService._();
  static final RzCallService I = RzCallService._();

  static const _ringTimeout = Duration(seconds: 35);
  static const _audioSegmentMs = 1000;

  // ── Observable state ──────────────────────────────────────────────────
  final ValueNotifier<RzCallState> state =
      ValueNotifier(const RzCallState.idle());
  final _events = StreamController<RzCallEvent>.broadcast();
  Stream<RzCallEvent> get events => _events.stream;

  RzCallPhase get phase => state.value.phase;
  bool get busy => phase != RzCallPhase.idle;

  // ── Internals ─────────────────────────────────────────────────────────
  String _myId = '';
  String get _callId => state.value.callId;

  final AudioRecorder _rec = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _ring = AudioPlayer();
  CameraController? _cam;
  bool _sendingAudio = false;
  bool _videoPumpBusy = false;
  Timer? _audioTimer;
  Timer? _videoTimer;
  Timer? _ringTimer;
  Timer? _missedTimer;
  final List<Uint8List> _playQueue = [];
  bool _playing = false;
  int _seq = 0;
  Directory? _tmp;

  /// Boot with my FLAREX address (called by RzSync.attach).
  void bind(String myId) {
    _myId = myId;
  }

  // ─────────────────────────────────────────────── OUTGOING ──
  /// Start a call to a 16-digit FLAREX number. Returns false when this
  /// device is already in a call.
  Future<bool> startCall(String peerId, {required bool video}) async {
    if (busy || peerId.isEmpty || peerId == _myId) return false;
    final callId =
        'cl_${DateTime.now().millisecondsSinceEpoch}_${_rand4()}';
    state.value = RzCallState(
      phase: RzCallPhase.outgoing,
      callId: callId,
      peerId: peerId,
      video: video,
      startedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await _playRing(loop: true);
    // Routed delivery: direct now, or store-and-forward until the peer
    // reappears (missed call is still better than a silent void).
    unawaited(RzMesh.I.sendTo(peerId, {
      't': 'sig',
      'callId': callId,
      'kind': 'ring',
      'video': video,
      'from': _myId,
    }));
    _missedTimer = Timer(_ringTimeout, () {
      if (phase == RzCallPhase.outgoing) {
        _events.add(RzCallEvent(RzCallEventType.noAnswer));
        _finish(sendBye: true, logSecs: 0);
      }
    });
    return true;
  }

  // ─────────────────────────────────────────────── INBOUND ──
  /// A 'sig' envelope arrived (wired from RzSync._deliver).
  Future<void> onSignal(String from, Map<String, dynamic> env) async {
    final kind = '${env['kind'] ?? ''}';
    final callId = '${env['callId'] ?? ''}';
    switch (kind) {
      case 'ring':
        if (busy) {
          // Line busy — tell the caller immediately.
          unawaited(RzMesh.I.sendTo(from, {
            't': 'sig',
            'callId': callId,
            'kind': 'busy',
            'from': _myId,
          }));
          return;
        }
        state.value = RzCallState(
          phase: RzCallPhase.incoming,
          callId: callId,
          peerId: from,
          video: env['video'] == true,
          startedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        await _playRing(loop: true);
        _missedTimer = Timer(_ringTimeout, () {
          if (phase == RzCallPhase.incoming) {
            _events.add(RzCallEvent(RzCallEventType.missedIncoming));
            _logMissedCall(from, env['video'] == true, callId);
            _stopRing();
            state.value = const RzCallState.idle();
          }
        });
        break;

      case 'accept':
        if (phase == RzCallPhase.outgoing && callId == _callId) {
          _missedTimer?.cancel();
          await _stopRing();
          await _goActive();
        }
        break;

      case 'decline':
        if (phase == RzCallPhase.outgoing && callId == _callId) {
          _events.add(RzCallEvent(RzCallEventType.declined));
          await _finish(sendBye: false, logSecs: 0);
        }
        break;

      case 'busy':
        if (phase == RzCallPhase.outgoing && callId == _callId) {
          _events.add(RzCallEvent(RzCallEventType.busy));
          await _finish(sendBye: false, logSecs: 0);
        }
        break;

      case 'cancel':
        if (phase == RzCallPhase.incoming && callId == _callId) {
          _missedTimer?.cancel();
          await _stopRing();
          _events.add(RzCallEvent(RzCallEventType.cancelled));
          state.value = const RzCallState.idle();
        }
        break;

      case 'bye':
        if (callId == _callId &&
            (phase == RzCallPhase.active || phase == RzCallPhase.incoming)) {
          _events.add(RzCallEvent(RzCallEventType.peerEnded));
          await _finish(sendBye: false, logSecs: state.value.secs);
        }
        break;
    }
  }

  // ─────────────────────────────────────────────── ACTIONS ──
  /// The LOCAL user accepted an incoming call.
  Future<void> acceptIncoming() async {
    if (phase != RzCallPhase.incoming) return;
    _missedTimer?.cancel();
    await _stopRing();
    unawaited(RzMesh.I.sendTo(state.value.peerId, {
      't': 'sig',
      'callId': _callId,
      'kind': 'accept',
      'from': _myId,
    }));
    await _goActive();
  }

  /// The LOCAL user declined an incoming call.
  Future<void> declineIncoming() async {
    if (phase != RzCallPhase.incoming) return;
    _missedTimer?.cancel();
    await _stopRing();
    unawaited(RzMesh.I.sendTo(state.value.peerId, {
      't': 'sig',
      'callId': _callId,
      'kind': 'decline',
      'from': _myId,
    }));
    state.value = const RzCallState.idle();
  }

  /// Outgoing cancelled before accept.
  Future<void> cancelOutgoing() async {
    if (phase != RzCallPhase.outgoing) return;
    _missedTimer?.cancel();
    await _finish(sendBye: true, logSecs: 0);
  }

  /// End an ACTIVE call (either side).
  Future<void> endActive() async {
    if (phase != RzCallPhase.active) return;
    await _finish(sendBye: true, logSecs: state.value.secs);
  }

  Future<void> toggleMute() async {
    if (!state.value.connected) return;
    state.value = state.value.copyWith(muted: !state.value.muted);
  }

  Future<void> toggleVideo() async {
    final s = state.value;
    if (!s.connected || !s.videoCapable) return;
    final on = !s.videoOn;
    state.value = s.copyWith(videoOn: on);
    if (on) {
      await _startCamera();
      _startVideoPump();
    } else {
      _stopVideoPump();
      await _stopCamera();
    }
  }

  // ─────────────────────────────────────────────── MEDIA ──
  Future<void> _goActive() async {
    final s = state.value;
    state.value = s.copyWith(
      phase: RzCallPhase.active,
      secs: 0,
      videoOn: s.video,
      videoCapable: s.video,
    );
    _startAudioLoop();
    _startClock();
    if (s.video) {
      await _startCamera();
      _startVideoPump();
    }
  }

  void _startClock() {
    _ringTimer?.cancel();
    _ringTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final s = state.value;
      if (s.phase == RzCallPhase.active) {
        state.value = s.copyWith(secs: s.secs + 1);
      }
    });
  }

  /// OUT audio — one AAC segment per second, sent as 'call-audio'.
  void _startAudioLoop() {
    _audioTimer?.cancel();
    _audioTimer = Timer.periodic(
        Duration(milliseconds: _audioSegmentMs), (_) => _sendAudioSegment());
  }

  Future<void> _sendAudioSegment() async {
    if (_sendingAudio ||
        state.value.muted ||
        phase != RzCallPhase.active) {
      return;
    }
    _sendingAudio = true;
    try {
      _tmp ??= await getTemporaryDirectory();
      final path =
          '${_tmp!.path}/call_${DateTime.now().millisecondsSinceEpoch}.m4a';
      if (!await _rec.hasPermission()) return;
      await _rec.start(
          const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000),
          path: path);
      await Future.delayed(
          const Duration(milliseconds: _audioSegmentMs - 120));
      final segPath = await _rec.stop();
      if (segPath == null) return;
      final f = File(segPath);
      if (!f.existsSync()) return;
      final bytes = await f.readAsBytes();
      try {
        await f.delete();
      } catch (_) {}
      if (bytes.lengthInBytes < 64) return; // silence/frame artifact
      if (phase != RzCallPhase.active) return;
      unawaited(RzMesh.I.sendTo(state.value.peerId, {
        't': 'call-audio',
        'callId': _callId,
        'seq': _seq++,
        'b64': base64Encode(bytes),
        'from': _myId,
      }));
    } catch (_) {
      // Segment skipped — the loop continues.
    } finally {
      _sendingAudio = false;
    }
  }

  /// IN audio — jitter-buffered sequential playback.
  Future<void> onCallAudio(Map<String, dynamic> env) async {
    if ('${env['callId'] ?? ''}' != _callId) return;
    if (phase != RzCallPhase.active) return;
    try {
      final bytes = base64Decode('${env['b64'] ?? ''}');
      if (bytes.isEmpty) return;
      _playQueue.add(bytes);
      while (_playQueue.length > 8) {
        _playQueue.removeAt(0); // catch up instead of lagging behind
      }
      unawaited(_drainPlayQueue());
    } catch (_) {}
  }

  Future<void> _drainPlayQueue() async {
    if (_playing) return;
    if (_playQueue.length < 2) return; // jitter buffer
    _playing = true;
    try {
      _tmp ??= await getTemporaryDirectory();
      while (_playQueue.isNotEmpty && phase == RzCallPhase.active) {
        final bytes = _playQueue.removeAt(0);
        final path =
            '${_tmp!.path}/pin_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await File(path).writeAsBytes(bytes, flush: true);
        // play() resolves when playback STARTS — the segment ends when
        // onPlayerComplete fires (waiting on play() alone would stack
        // every segment on top of the previous one).
        final done = _player.onPlayerComplete.first;
        await _player.play(DeviceFileSource(path));
        await done;
        try {
          await File(path).delete();
        } catch (_) {}
      }
    } catch (_) {
      _playQueue.clear();
    } finally {
      _playing = false;
    }
  }

  /// OUT video — real camera frames at ~1.4s cadence (lighter than live).
  void _startVideoPump() {
    _videoTimer?.cancel();
    _videoTimer =
        Timer.periodic(const Duration(milliseconds: 1400), (_) async {
      if (_videoPumpBusy || !state.value.videoOn) return;
      final cam = _cam;
      if (cam == null || !cam.value.isInitialized) return;
      _videoPumpBusy = true;
      try {
        final xfile = await cam.takePicture();
        final raw = await File(xfile.path).readAsBytes();
        try {
          await File(xfile.path).delete();
        } catch (_) {}
        final small = _downscaleJpgSync(raw, 360, 40);
        if (small != null && phase == RzCallPhase.active) {
          unawaited(RzMesh.I.sendTo(state.value.peerId, {
            't': 'call-frame',
            'callId': _callId,
            'b64': base64Encode(small),
            'from': _myId,
          }, heavyPayload: true));
        }
      } catch (_) {
      } finally {
        _videoPumpBusy = false;
      }
    });
  }

  void _stopVideoPump() {
    _videoTimer?.cancel();
    _videoTimer = null;
  }

  /// IN video — render the newest frame from the peer.
  Future<void> onCallFrame(Map<String, dynamic> env) async {
    if ('${env['callId'] ?? ''}' != _callId) return;
    try {
      final bytes = base64Decode('${env['b64'] ?? ''}');
      if (bytes.isEmpty) return;
      state.value = state.value.copyWith(remoteFrame: bytes);
    } catch (_) {}
  }

  Future<CameraController?> _startCamera() async {
    if (_cam != null) return _cam;
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) return null;
      final desc = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cams.first,
      );
      final ctl = CameraController(desc, ResolutionPreset.low,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await ctl.initialize();
      _cam = ctl;
      state.value = state.value.copyWith(cam: ctl);
      return ctl;
    } catch (_) {
      return null;
    }
  }

  Future<void> _stopCamera() async {
    final c = _cam;
    _cam = null;
    state.value = state.value.copyWith(cam: null, clearFrame: true);
    try {
      await c?.dispose();
    } catch (_) {}
  }

  // ─────────────────────────────────────────────── TEARDOWN ──
  Future<void> _finish({required bool sendBye, required int logSecs}) async {
    final s = state.value;
    if (sendBye && s.peerId.isNotEmpty) {
      unawaited(RzMesh.I.sendTo(s.peerId, {
        't': 'sig',
        'callId': s.callId,
        'kind': 'bye',
        'secs': logSecs,
        'from': _myId,
      }));
    }
    _audioTimer?.cancel();
    _videoTimer?.cancel();
    _ringTimer?.cancel();
    _missedTimer?.cancel();
    _audioTimer = null;
    _videoTimer = null;
    _ringTimer = null;
    _missedTimer = null;
    _playQueue.clear();
    try {
      await _rec.stop();
    } catch (_) {}
    try {
      await _player.stop();
    } catch (_) {}
    await _stopRing();
    await _stopCamera();
    state.value = const RzCallState.idle();
  }

  /// v4.4.0 — a missed call leaves a REAL trace: a call-log message lands
  /// in the DM thread and the call history, instead of vanishing.
  static void Function(String peerId, bool video, String callId)?
      _missedCallHook;
  static void wireMissedCall(
      void Function(String peerId, bool video, String callId) hook) {
    _missedCallHook = hook;
  }

  void _logMissedCall(String peerId, bool video, String callId) {
    _missedCallHook?.call(peerId, video, callId);
  }

  Future<void> _playRing({required bool loop}) async {
    try {
      await _ring.setReleaseMode(
          loop ? ReleaseMode.loop : ReleaseMode.release);
      await _ring.setVolume(0.9);
      await _ring.play(AssetSource('music/ring_flarex.wav'));
    } on PlatformException {
      // Devices without audio assets — call continues silently.
    } catch (_) {}
  }

  Future<void> _stopRing() async {
    try {
      await _ring.stop();
      await _ring.setReleaseMode(ReleaseMode.release);
    } catch (_) {}
  }

  /// JPEG decode → downscale → re-encode (same pipeline as live frames).
  static Uint8List? _downscaleJpgSync(Uint8List raw, int width, int quality) {
    try {
      final decoded = im.decodeJpg(raw);
      if (decoded == null) return null;
      final small = decoded.width > width
          ? im.copyResize(decoded, width: width)
          : decoded;
      return Uint8List.fromList(im.encodeJpg(small, quality: quality));
    } catch (_) {
      return null;
    }
  }

  String _rand4() =>
      List.generate(4, (_) => DateTime.now().microsecondsSinceEpoch % 10)
          .join();
}

// ── STATE / EVENTS ─────────────────────────────────────────────────────
enum RzCallPhase { idle, outgoing, incoming, active }

class RzCallState {
  final RzCallPhase phase;
  final String callId;
  final String peerId;
  final bool video; // the negotiated call type
  final bool videoOn; // local camera currently streaming
  final bool videoCapable;
  final bool muted;
  final int startedAtMs;
  final int secs; // connected seconds
  final Uint8List? remoteFrame; // newest JPEG from the peer
  final CameraController? cam; // service-owned local camera

  const RzCallState({
    required this.phase,
    this.callId = '',
    this.peerId = '',
    this.video = false,
    this.videoOn = false,
    this.videoCapable = false,
    this.muted = false,
    this.startedAtMs = 0,
    this.secs = 0,
    this.remoteFrame,
    this.cam,
  });

  const RzCallState.idle() : this(phase: RzCallPhase.idle);

  bool get connected => phase == RzCallPhase.active;
  bool get ringing =>
      phase == RzCallPhase.outgoing || phase == RzCallPhase.incoming;

  RzCallState copyWith({
    RzCallPhase? phase,
    String? callId,
    String? peerId,
    bool? video,
    bool? videoOn,
    bool? videoCapable,
    bool? muted,
    int? secs,
    Uint8List? remoteFrame,
    CameraController? cam,
    bool clearFrame = false,
  }) {
    return RzCallState(
      phase: phase ?? this.phase,
      callId: callId ?? this.callId,
      peerId: peerId ?? this.peerId,
      video: video ?? this.video,
      videoOn: videoOn ?? this.videoOn,
      videoCapable: videoCapable ?? this.videoCapable,
      muted: muted ?? this.muted,
      startedAtMs: startedAtMs,
      secs: secs ?? this.secs,
      remoteFrame:
          clearFrame ? null : (remoteFrame ?? this.remoteFrame),
      cam: cam ?? this.cam,
    );
  }
}

enum RzCallEventType { declined, busy, noAnswer, cancelled, peerEnded, missedIncoming }

class RzCallEvent {
  final RzCallEventType type;
  final DateTime at = DateTime.now();
  RzCallEvent(this.type);
}

/// Delivered-byte counter bridge (router UI shows honest numbers).
extension RzCallMetrics on RzCallService {
  int get routedEnvelopes => RzRouter.I.delivered;
}
