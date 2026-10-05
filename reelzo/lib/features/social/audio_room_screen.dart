import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/rz_permissions.dart';
import '../../core/utils/rz_toast.dart';
import '../../data/demo/demo_data.dart';
import '../../data/demo/demo_social.dart';
import '../../data/services/rz_paths.dart';
import '../../data/services/rz_node_db.dart';
import '../../data/services/rz_sync.dart';
import '../../widgets/app_avatar.dart';

/// Inside an audio room — 100% REAL transport:
///  • Room/listener data lives on the cloud node; join/leave ±1s it.
///  • The thread (chat + reactions) is a live cloud subscription.
///  • Hold-to-talk records a real AAC segment and pushes it as base64 —
///    every listener's device receives and plays it (walkie-talkie audio,
///    no server, no simulation).
final roomStateProvider =
    NotifierProvider<AudioRoomNotifier, AudioRoomState>(AudioRoomNotifier.new);

class AudioRoomState {
  final bool handRaised;
  final bool muted;
  final bool isSpeaker;
  final Set<String> raisedHands; // speaker seats requested
  final List<String> reactions; // floating emoji feed (real taps only)

  const AudioRoomState({
    this.handRaised = false,
    this.muted = false,
    this.isSpeaker = false,
    this.raisedHands = const {},
    this.reactions = const [],
  });

  AudioRoomState copyWith({
    bool? handRaised,
    bool? muted,
    bool? isSpeaker,
    Set<String>? raisedHands,
    List<String>? reactions,
  }) {
    return AudioRoomState(
      handRaised: handRaised ?? this.handRaised,
      muted: muted ?? this.muted,
      isSpeaker: isSpeaker ?? this.isSpeaker,
      raisedHands: raisedHands ?? this.raisedHands,
      reactions: reactions ?? this.reactions,
    );
  }
}

class AudioRoomNotifier extends Notifier<AudioRoomState> {
  @override
  AudioRoomState build() {
    return const AudioRoomState();
  }

  void toggleHand() =>
      state = state.copyWith(handRaised: !state.handRaised);
  void toggleMute() => state = state.copyWith(muted: !state.muted);
  void promoteToSpeaker() => state = state.copyWith(isSpeaker: true);

  /// Fresh room — clears hand-raise/mute/speaker + floating reactions
  /// so state never leaks from a previously opened room.
  void reset() => state = const AudioRoomState();
}

/// One row in the live room thread (a chat line or a reaction emoji).
class _RoomMsg {
  final String key;
  final String uid;
  final String name;
  final String text;
  final int ts;
  const _RoomMsg(this.key, this.uid, this.name, this.text, this.ts);
}

class AudioRoomScreen extends ConsumerStatefulWidget {
  final String id;

  const AudioRoomScreen({super.key, required this.id});

  @override
  ConsumerState<AudioRoomScreen> createState() => _AudioRoomScreenState();
}

class _AudioRoomScreenState extends ConsumerState<AudioRoomScreen> {
  AudioRoom? _room;
  final List<_RoomMsg> _msgs = [];
  final Set<String> _seenKeys = {};
  final Set<String> _playedAudio = {};
  RzDbSub? _roomSub;
  RzDbSub? _threadSub;
  RzDbSub? _audioSub;
  bool _sending = false;

  // REAL walkie-talkie audio — record on hold, play incoming segments.
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  bool _talking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(roomStateProvider.notifier).reset();
        _enterRoom();
      }
    });
  }

  Future<void> _enterRoom() async {
    _room = _lookup();
    if (_room == null) {
      // The just-created local room is pushed by the create sheet; give the
      // mirror a moment before declaring it missing.
      await Future.delayed(const Duration(milliseconds: 400));
      _room = _lookup();
    }
    // REAL presence: my join increments the shared listener count.
    unawaited(RzSync.I.pushRoomJoin(widget.id).catchError((_) {}));
    // Live updates: room node (title/listeners) + thread + audio segments.
    _roomSub = RzNodeDB.I
        .listen('${RzDbPaths.nRooms}/${widget.id}', onSnapshot: (v) {
      if (v is! Map || !mounted) return;
      final j = Map<String, dynamic>.from(v);
      final fresh = AudioRoom.fromJson(j);
      final i =
          DemoData.I.cloudRooms.indexWhere((r) => r.id == widget.id);
      if (i >= 0) {
        DemoData.I.cloudRooms[i] = fresh;
      } else {
        DemoData.I.cloudRooms.insert(0, fresh);
      }
      setState(() => _room = fresh);
    });
    _threadSub = RzNodeDB.I
        .listen('${RzDbPaths.nRoomThreads}/${widget.id}',
            onSnapshot: _onThread);
    _audioSub = RzNodeDB.I
        .listen('${RzDbPaths.nRoomAudio}/${widget.id}',
            onSnapshot: _onAudio);
    if (mounted) setState(() {});
  }

  AudioRoom? _lookup() {
    for (final r in DemoData.I.cloudRooms) {
      if (r.id == widget.id) return r;
    }
    return null;
  }

  void _onThread(dynamic v) {
    if (v is! Map || !mounted) return;
    v.forEach((key, raw) {
      if (raw is! Map) return;
      final k = '$key';
      if (_seenKeys.contains(k)) return;
      _seenKeys.add(k);
      final j = Map<String, dynamic>.from(raw);
      _msgs.add(_RoomMsg(k, '${j['uid'] ?? ''}', '${j['name'] ?? ''}',
          '${j['text'] ?? ''}', (j['ts'] as num?)?.toInt() ?? 0));
    });
    _msgs.sort((a, b) => a.ts.compareTo(b.ts));
    setState(() {});
  }

  void _onAudio(dynamic v) {
    if (v is! Map) return;
    final entries = <MapEntry<String, Map>>[];
    v.forEach((key, raw) {
      if (raw is Map) entries.add(MapEntry('$key', raw));
    });
    entries.sort((a, b) =>
        ((a.value['ts'] as num?) ?? 0).compareTo((b.value['ts'] as num?) ?? 0));
    for (final e in entries) {
      if (_playedAudio.contains(e.key)) continue;
      _playedAudio.add(e.key);
      final b64 = '${e.value['b64'] ?? ''}';
      if (b64.isEmpty) continue;
      // Walkie-talkie playback — newest voice segment wins.
      try {
        final bytes = base64Decode(b64);
        _playBytes(Uint8List.fromList(bytes));
      } catch (_) {}
    }
  }

  Future<void> _playBytes(Uint8List bytes) async {
    try {
      await _player.stop();
      await _player.play(BytesSource(bytes));
    } catch (_) {}
  }

  @override
  void dispose() {
    _roomSub?.cancel();
    _threadSub?.cancel();
    _audioSub?.cancel();
    unawaited(RzSync.I.pushRoomLeave(widget.id).catchError((_) {}));
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _sendChat(String text) async {
    final t = text.trim();
    if (t.isEmpty || _sending) return;
    _sending = true;
    unawaited(RzSync.I
        .pushRoomComment(widget.id, t, DemoData.I.me.username)
        .catchError((_) {}));
    setState(() {});
  }

  void _applyLocalRoom(AudioRoom updated) {
    final i =
        DemoData.I.cloudRooms.indexWhere((r) => r.id == widget.id);
    if (i >= 0) DemoData.I.cloudRooms[i] = updated;
    setState(() => _room = updated);
    unawaited(RzSync.I
        .pushRoom(updated.toJson())
        .catchError((_) {}));
  }

  /// Null-safe accessor: the live room, the DB copy, or an empty shell —
  /// so every call site can read the room without null checks.
  AudioRoom get _activeRoom =>
      _room ??
      _lookup() ??
      const AudioRoom(id: '', title: '', topic: '', hostId: '');

  Future<void> _startTalk() async {
    if (_talking) return;
    // v4.4.0 FIX: the stage was decorative — anyone could talk while the
    // ON STAGE grid lied. The host (and promoted speakers) talk; everyone
    // else RAISES A HAND, which the host sees live and can promote.
    final room = _activeRoom;
    final me = DemoData.I.currentUserId;
    final isSpeaker = room.hostId == me || room.speakerIds.contains(me);
    if (!isSpeaker) {
      unawaited(RzSync.I.sendRoomControl(
        roomId: widget.id,
        act: 'hand',
      ));
      rzToast('✋ Hand raised — the host can invite you to speak');
      return;
    }
    if (!await RzPermissions.ensureMicrophone()) {
      rzToast('Microphone permission needed to speak', error: true);
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/room_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(
            encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 22050),
        path: path,
      );
      setState(() => _talking = true);
    } catch (_) {
      rzToast('Could not start the mic', error: true);
    }
  }

  Future<void> _stopTalk() async {
    if (!_talking) return;
    try {
      final path = await _recorder.stop();
      setState(() => _talking = false);
      if (path == null) return;
      final f = File(path);
      if (!await f.exists() || await f.length() < 800) return; // too short
      final b64 = base64Encode(await f.readAsBytes());
      await f.delete();
      final seq = 'a_${DateTime.now().millisecondsSinceEpoch}';
      await RzSync.I
          .pushRoomAudio(widget.id, seq, b64)
          .timeout(const Duration(seconds: 12));
    } catch (_) {
      rzToast('Voice segment failed to send', error: true);
    }
  }

  void _react(String emoji) {
    // Reactions ride the same live thread — everyone sees them.
    unawaited(RzSync.I
        .pushRoomComment(widget.id, emoji, DemoData.I.me.username)
        .catchError((_) {}));
    final st = ref.read(roomStateProvider);
    final next = [...st.reactions, emoji];
    ref.read(roomStateProvider.notifier).state =
        st.copyWith(reactions: next.length > 12 ? next.sublist(2) : next);
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final st = ref.watch(roomStateProvider);
    final notifier = ref.read(roomStateProvider.notifier);
    final me = DemoData.I.currentUserId;
    final isHost = room?.hostId == me;

    if (room == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('This room has ended',
              style: TextStyle(fontSize: 14, color: RzColors.textSecondary)),
        ),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          // Ambient gradient backdrop
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    RzColors.brandViolet.withValues(alpha: 0.16),
                    RzColors.background,
                  ],
                  stops: const [0, 0.45],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: RzColors.textPrimary, size: 28),
                        onPressed: () => context.pop(),
                      ),
                      const Text('Audio room',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textSecondary)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          gradient: RzColors.liveGradient,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                            '${RzFormatters.compact(room.listeners + 1)} listening',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800)),
                      ),
                      if (isHost) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () async {
                            await RzSync.I.pushRoomEnd(widget.id);
                            DemoData.I.cloudRooms
                                .removeWhere((r) => r.id == widget.id);
                            if (context.mounted) context.pop();
                          },
                          child: const Icon(Icons.close_rounded,
                              size: 20, color: RzColors.danger),
                        ),
                      ],
                      const SizedBox(width: 6),
                    ],
                  ),
                ),

                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    children: [
                      Text(room.title,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              height: 1.25,
                              letterSpacing: -0.3,
                              color: RzColors.textPrimary)),
                      const SizedBox(height: 4),
                      Text('Hosted by @${_nameOf(room.hostId)} · #${room.topic}',
                          style: const TextStyle(
                              fontSize: 12, color: RzColors.textSecondary)),
                      const SizedBox(height: 18),
                      const _SectionLabel('ON STAGE'),
                      const SizedBox(height: 12),
                      _SeatGrid(ids: room.speakerIds),
                      // v4.4.0: raised hands are REAL — the host sees
                      // them live and promotes with one tap.
                      if (room.raisedHands.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        const _SectionLabel('✋ RAISED HANDS'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final uid in room.raisedHands)
                              ActionChip(
                                avatar: const Icon(Icons.front_hand_rounded,
                                    size: 15, color: RzColors.accent),
                                label: Text(_nameOf(uid),
                                    style: const TextStyle(fontSize: 11)),
                                onPressed: room.hostId ==
                                    DemoData.I.currentUserId
                                    ? () {
                                        RzSync.I.sendRoomControl(
                                          roomId: widget.id,
                                          act: 'promote',
                                          target: uid,
                                        );
                                        final updated = room.copyWith(
                                          speakerIds: [...room.speakerIds, uid],
                                          raisedHands: room.raisedHands
                                              .where((h) => h != uid)
                                              .toSet(),
                                        );
                                        _applyLocalRoom(updated);
                                      }
                                    : null,
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      _SectionLabel('LIVE THREAD — ${_msgs.length}'),
                      const SizedBox(height: 10),
                      if (_msgs.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Text(
                              'Say something — everyone in the room sees it instantly.',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: RzColors.textSecondary)),
                        )
                      else
                        for (final m in _msgs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppAvatar(src: _avatarOf(m.uid), size: 26),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(m.name.isEmpty ? m.uid : m.name,
                                          style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: RzColors.textSecondary)),
                                      Text(m.text,
                                          style: const TextStyle(
                                              fontSize: 13,
                                              color: RzColors.textPrimary)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),

                // Bottom controls — chat + REAL push-to-talk
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    decoration: const BoxDecoration(
                      color: RzColors.backgroundElev,
                      border: Border(top: BorderSide(color: RzColors.stroke)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _chat,
                            style: const TextStyle(
                                fontSize: 13.5, color: RzColors.textPrimary),
                            decoration: InputDecoration(
                              hintText: 'Say something…',
                              isDense: true,
                              filled: true,
                              fillColor: RzColors.surfaceHigh,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 11),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(100),
                                  borderSide: BorderSide.none),
                            ),
                            onSubmitted: _sendChat,
                          ),
                        ),
                        const SizedBox(width: 10),
                        // REAL push-to-talk — hold to record, release to send.
                        GestureDetector(
                          onLongPressStart: (_) => _startTalk(),
                          onLongPressEnd: (_) => _stopTalk(),
                          child: Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: _talking
                                  ? RzColors.liveGradient
                                  : RzColors.brandGradient,
                            ),
                            child: Icon(_talking ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                                size: 20, color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Real reaction — rides the live thread.
                        GestureDetector(
                          onTap: () => _react('🔥'),
                          child: Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            child: const Text('🔥',
                                style: TextStyle(fontSize: 22)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () {
                            final t = _chat.text.trim();
                            if (t.isEmpty) return;
                            _chat.clear();
                            _sendChat(t);
                          },
                          child: Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: RzColors.accent,
                            ),
                            child: const Icon(Icons.send_rounded,
                                size: 18, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Floating reactions (only from real taps)
          Positioned(
            right: 18,
            bottom: 110,
            child: IgnorePointer(
              child: Column(
                children: [
                  for (var i = 0; i < st.reactions.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Opacity(
                        opacity: 0.25 + (i / st.reactions.length) * 0.75,
                        child: Text(st.reactions[i],
                            style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  final _chat = TextEditingController();

  String _nameOf(String id) {
    for (final u in DemoData.I.users) {
      if (u.id == id) return u.username;
    }
    return id;
  }

  String _avatarOf(String id) {
    for (final u in DemoData.I.users) {
      if (u.id == id) return u.avatar;
    }
    return '';
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(
            fontFamily: ReelzoTheme.fontFamily,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: RzColors.textTertiary));
  }
}

class _SeatGrid extends StatelessWidget {
  final List<String> ids;

  const _SeatGrid({required this.ids});

  String _nameOf(String id) {
    for (final u in DemoData.I.users) {
      if (u.id == id) return u.username;
    }
    return id;
  }

  String _avatarOf(String id) {
    for (final u in DemoData.I.users) {
      if (u.id == id) return u.avatar;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 16,
        childAspectRatio: 0.82,
      ),
      itemCount: ids.length,
      itemBuilder: (_, i) {
        final id = ids[i];
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: i == 0
                    ? RzColors.goldGradient
                    : RzColors.brandTint(0.5),
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                color: RzColors.background,
                child: AppAvatar(src: _avatarOf(id), size: 52),
              ),
            ),
            const SizedBox(height: 7),
            Text(_nameOf(id),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 10.5, color: RzColors.textSecondary)),
          ],
        );
      },
    );
  }
}
