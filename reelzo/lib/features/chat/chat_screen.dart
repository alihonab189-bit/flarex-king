import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/audio_selection.dart';
import '../../core/utils/media_picker.dart';
import '../../core/utils/rz_permissions.dart';
import '../../core/utils/rz_toast.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../models/message_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/chat_providers.dart';
import '../../providers/reels_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../widgets/rz_video_player.dart';
import '../../core/router/app_router.dart';

/// Chat screen — bubbles with reactions, replies, editing, voice notes,
/// disappearing timer, themes, pinned banner, typing indicator,
/// read receipts, message actions sheet.
class ChatScreen extends ConsumerStatefulWidget {
  final String id;

  const ChatScreen({super.key, required this.id});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  String? _replyTo;
  bool _recording = false;
  int _recSecs = 0;
  Timer? _recTimer;
  // REAL voice notes — AudioRecorder (mic) + audioplayers (playback).
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _voicePlayer = AudioPlayer();
  String? _playingVoiceId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(conversationProvider(widget.id).notifier).markRead();
      // Preselect this thread's PERSISTED disappearing default.
      ref.read(disappearModeProvider(widget.id).notifier).state =
          ref.read(chatRepoProvider).conversationById(widget.id).defaultDisappear;
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _recTimer?.cancel();
    _recorder.dispose();
    _voicePlayer.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (ref.read(chatRepoProvider).isPeerBlocked(widget.id)) return;
    final disappear = ref.read(disappearModeProvider(widget.id));
    ref
        .read(conversationProvider(widget.id).notifier)
        .send(text, replyToId: _replyTo, disappear: disappear);
    _input.clear();
    setState(() => _replyTo = null);
    // v4.4.0: the FLAREX Assistant thread is answered by the on-device
    // agent — keyword-matched FAQ answers, instant and offline. No fake
    // human support anywhere.
    if (widget.id.contains(DemoData.I.currentUserId) &&
        _peerHandle() == 'flarex.assistant') {
      _assistantReply(text);
    }
  }

  String? _peerHandle() {
    final conv = ref.read(conversationProvider(widget.id));
    for (final p in conv.participantIds) {
      if (p != DemoData.I.currentUserId) {
        return DemoData.I.userById(p).username;
      }
    }
    return null;
  }

  void _assistantReply(String question) {
    final t = question.toLowerCase();
    String answer;
    if (t.contains('call')) {
      answer =
          'Calls go over FLAREX Direct — your 16-digit FLAREX number dials '
          'the peer directly on the mesh. Both sides stream real audio '
          '(and camera frames on video calls). No internet involved.';
    } else if (t.contains('storage') || t.contains('3gb') || t.contains('pool')) {
      answer =
          'Every device contributes 3GB to the FLAREX STORAGE GRID. The '
          'pool grows with every new user (3B users = 9B GB). Contents are '
          'opaque — even you cannot inspect what your vault stores.';
    } else if (t.contains('story')) {
      answer =
          'Stories publish to the whole mesh instantly and live for 24 '
          'hours. Seen receipts, polls and reactions come back to you in '
          'real time from every viewer.';
    } else if (t.contains('number') || t.contains('16')) {
      answer =
          'Your 16-digit FLAREX Number is your permanent address on the '
          'network — like a phone number for calls, video, text and voice '
          'messages. Find it any time in Settings.';
    } else if (t.contains('offline') || t.contains('internet')) {
      answer =
          'FLAREX KING never needs the internet — it runs on FLAREX '
          'Direct, an independent device-to-device network that is faster '
          'and stronger than going through towers.';
    } else {
      answer =
          'I can help with calls, chat, reels, stories, live, sports, the '
          'storage pool and your FLAREX Number. For account or billing '
          'issues, use the email rows in Help & Support.';
    }
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      final conv =
          DemoData.I.conversations.firstWhere((c) => c.id == widget.id);
      final idx = DemoData.I.conversations.indexOf(conv);
      DemoData.I.conversations[idx] = conv.copyWith(messages: [
        ...conv.messages,
        Message(
          id: 'asst_${DateTime.now().millisecondsSinceEpoch}',
          senderId: 'flarex_assistant',
          type: MessageType.text,
          text: answer,
          minutesAgo: 0,
          status: MessageStatus.read,
        ),
      ]);
      // The 500ms fingerprint ticker picks the reply up automatically.
    });
  }

  /// REAL voice recording — mic → m4a file → message with a playable path.
  Future<void> _toggleRecord() async {
    if (ref.read(chatRepoProvider).isPeerBlocked(widget.id)) return;
    if (_recording) {
      _recTimer?.cancel();
      setState(() => _recording = false);
      try {
        final path = await _recorder.stop();
        if (path != null && _recSecs >= 1) {
          final persisted = await RzMediaPicker.persistFile(path, 'voice');
          ref
              .read(conversationProvider(widget.id).notifier)
              .sendVoice(_recSecs, path: persisted);
        }
      } catch (_) {
        rzToast('Could not save the voice note', error: true);
      }
      return;
    }
    // Mic gate — RECORD_AUDIO is a runtime permission.
    if (!await RzPermissions.ensureMicrophone()) return;
    try {
      if (!await _recorder.hasPermission()) {
        rzToast('Microphone unavailable', error: true);
        return;
      }
      final dir = Directory.systemTemp.createTempSync('rz_voice');
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      setState(() {
        _recording = true;
        _recSecs = 0;
      });
      _recTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => _recSecs++);
      });
    } catch (_) {
      rzToast('Recording failed — try again', error: true);
    }
  }

  /// REAL voice-note playback (with stop toggle).
  Future<void> _playVoice(Message m) async {
    final path = m.media;
    if (path == null || path.isEmpty) {
      rzToast('This voice note has no audio', error: true);
      return;
    }
    try {
      if (_playingVoiceId == m.id) {
        await _voicePlayer.stop();
        setState(() => _playingVoiceId = null);
        return;
      }
      // rzAudioSource: voice notes are files, but the same helper also
      // accepts 'asset:' paths — uniform source handling for every player.
      await _voicePlayer.play(rzAudioSource(path));
      setState(() => _playingVoiceId = m.id);
      _voicePlayer.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _playingVoiceId = null);
      });
    } catch (_) {
      rzToast('Could not play the voice note', error: true);
    }
  }

  /// REAL forward — pick any thread, the message is copied into it.
  Future<void> _forwardMessage(BuildContext context, Message m) async {
    final all = ref.read(chatListProvider);
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: 420,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text('Forward to…',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: all.length,
                  itemBuilder: (_, i) {
                    final c = all[i];
                    final title = c.isGroup
                        ? c.groupName
                        : ref
                            .read(userByIdProvider(c.participantIds.first))
                            .username;
                    return ListTile(
                      leading: AppAvatar(
                          src: ref
                              .read(userByIdProvider(c.participantIds.first))
                              .avatar,
                          size: 40),
                      title: Text(title,
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: RzColors.textPrimary)),
                      onTap: () => Navigator.pop(ctx, c.id),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || picked == widget.id) return;
    // Preserve the REAL type + media when forwarding — voice keeps its
    // audio file & duration, video/gif/sticker keep their media.
    ref.read(chatRepoProvider).sendMessage(
          picked,
          Message(
            id: '',
            senderId: DemoData.I.currentUserId,
            type: m.type,
            text: m.text,
            media: m.media,
            voiceSecs: m.voiceSecs,
          ),
          DisappearAfter.off,
        );
    if (mounted) snackbar(context, 'Forwarded ✅');
  }

  @override
  Widget build(BuildContext context) {
    final conv = ref.watch(conversationProvider(widget.id));
    final typing = ref.watch(typingProvider(widget.id)).valueOrNull ?? false;
    final me = ref.watch(meProvider);
    final disappear = ref.watch(disappearModeProvider(widget.id));
    // Rebuild when the block-list changes (Unblock button below).
    ref.watch(blockedUsersProvider);
    final blocked = ref.read(chatRepoProvider).isPeerBlocked(conv.id);
    final other = conv.isGroup
        ? null
        : ref.watch(userByIdProvider(conv.participantIds.first));
    // Voice/video call peer — 1:1 → the other person; group → any member.
    final callPeer = other?.id ??
        conv.participantIds.firstWhere((p) => p != me.id,
            orElse: () => conv.participantIds.first);

    final pinned = conv.messages.where((m) => m.pinned).toList();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 66,
        titleSpacing: 0,
        title: Row(
          children: [
            conv.isGroup
                ? const CircleAvatar(
                    radius: 21,
                    backgroundColor: RzColors.surfaceHigh,
                    child: Icon(Icons.group_rounded, color: RzColors.accent),
                  )
                : AppAvatar(
                    src: other!.avatar,
                    size: 42,
                    online: other.isOnline,
                  ),
            const SizedBox(width: 10),
            Expanded(
              // Groups: tapping the header opens Group info (settings,
              // add members, rename…) — the discoverable entry point.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: conv.isGroup
                    ? () => context.push('/group-info/${conv.id}')
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conv.isGroup ? conv.groupName : other!.username,
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: RzColors.textPrimary),
                    ),
                    Text(
                      conv.isGroup
                          ? '${conv.participantIds.length} members'
                          : typing
                              ? 'typing…'
                              : other!.isOnline
                                  ? 'Active now'
                                  : 'Offline',
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: typing
                              ? RzColors.brandPink
                              : (other?.isOnline ?? false)
                                  ? RzColors.online
                                  : RzColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            if (callPeer.isNotEmpty) ...[
              IconButton(
                icon: const Icon(Icons.call_outlined, size: 23),
                tooltip: 'Voice call',
                onPressed: () => context.push('/call/$callPeer'),
              ),
              IconButton(
                icon: const Icon(Icons.videocam_outlined, size: 25),
                tooltip: 'Video call',
                onPressed: () => context.push('/call/$callPeer?video=1'),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline_rounded, size: 22),
            onPressed: () {
              // Groups open the real group info; 1:1 opens chat settings.
              if (conv.isGroup) {
                context.push('/group-info/${conv.id}');
              } else {
                _chatSettings(context, conv.theme);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Pinned banner
          if (pinned.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: RzColors.brandViolet.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: RzColors.brandViolet.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.push_pin_rounded,
                      size: 14, color: RzColors.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pinned: ${pinned.last.text}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: RzColors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),

          // Disappearing banner
          if (disappear != DisappearAfter.off)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: RzColors.success.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined,
                      size: 14, color: RzColors.success),
                  const SizedBox(width: 8),
                  Text(
                    'Disappearing messages: ${disappear.name == 'h24' ? '24 hours' : disappear.name == 'd7' ? '7 days' : '90 days'}',
                    style: const TextStyle(
                        fontSize: 11.5,
                        color: RzColors.success,
                        fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      ref.read(disappearModeProvider(widget.id).notifier).state =
                          DisappearAfter.off;
                      // Persist the change on the thread.
                      ref
                          .read(chatRepoProvider)
                          .setDefaultDisappear(widget.id, DisappearAfter.off);
                    },
                    child: const Text('Turn off',
                        style: TextStyle(
                            fontSize: 11.5,
                            color: RzColors.textSecondary,
                            fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),

          // Messages
          Expanded(
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              itemCount: conv.messages.length,
              itemBuilder: (context, i) {
                final m = conv.messages[conv.messages.length - 1 - i];
                final mine = m.senderId == me.id;
                Message? replyTo;
                if (m.replyToId != null) {
                  replyTo = conv.messages
                      .where((x) => x.id == m.replyToId)
                      .firstOrNull;
                }
                return _Bubble(
                  message: m,
                  mine: mine,
                  replyTo: replyTo,
                  isGroup: conv.isGroup,
                  senderName: conv.isGroup
                      ? ref
                          .watch(userByIdProvider(m.senderId))
                          .username
                      : null,
                  onLongPress: () => _messageActions(context, m, mine),
                  // Swipe-to-reply — same state as long-press → Reply.
                  onSwipeReply: () => setState(() => _replyTo = m.id),
                  onPlayVoice: () => _playVoice(m),
                  onPlayVideo: (p) => _playVideo(context, p),
                  voicePlaying: _playingVoiceId == m.id,
                  onOpenShared: (s) => _openShared(context, ref, s),
                );
              },
            ),
          ),

          // Reply preview
          if (_replyTo != null) _ReplyPreviewBar(),

          // Blocked-peer banner — composer is disabled while blocked.
          if (blocked)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: RzColors.danger.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: RzColors.danger.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.block_rounded,
                      size: 15, color: RzColors.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You blocked @${other?.username ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: RzColors.textPrimary),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      final peer = other?.id ??
                          conv.participantIds.firstWhere((p) => p != me.id,
                              orElse: () => conv.participantIds.first);
                      if (peer.isEmpty) return;
                      ref.read(socialRepoProvider).unblock(peer);
                      snackbar(context, 'Unblocked ✅');
                    },
                    style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 8)),
                    child: const Text('Unblock',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: RzColors.accent)),
                  ),
                ],
              ),
            ),

          // Input bar
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
              decoration: const BoxDecoration(
                color: RzColors.background,
                border: Border(top: BorderSide(color: RzColors.stroke)),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => _plusMenu(context),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        gradient: RzColors.brandGradient,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add_rounded,
                          color: Colors.white, size: 22),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: RzColors.surface,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _input,
                              enabled: !blocked,
                              style: const TextStyle(
                                  fontFamily: ReelzoTheme.fontFamily,
                                  fontSize: 13.5,
                                  color: RzColors.textPrimary),
                              decoration: InputDecoration(
                                hintText: blocked
                                    ? 'You blocked this account'
                                    : 'Message…',
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 12),
                              ),
                              // v4.4.0: the composer now SENDS typing
                              // signals (real routed envelopes) — the
                              // 'typing…' bubble works both ways.
                              onChanged: (_) {
                                if (!blocked) {
                                  ref
                                      .read(chatRepoProvider)
                                      .setTyping(widget.id, true);
                                }
                              },
                              onSubmitted: (_) => _send(),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.emoji_emotions_outlined,
                                size: 21, color: RzColors.textTertiary),
                            onPressed:
                                blocked ? null : () => _showEmojiSheet(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: blocked ? null : _toggleRecord,
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: _recording ? RzColors.danger : RzColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: RzColors.stroke),
                      ),
                      child: Icon(
                        _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        color: _recording ? Colors.white : RzColors.textPrimary,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: blocked ? null : _send,
                    child: const Icon(Icons.send_rounded,
                        color: RzColors.accent, size: 24),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Emoji composer — ~40 common emojis, tap inserts at the cursor.
  void _showEmojiSheet(BuildContext context) {
    const emojis = [
      '😀', '😅', '😂', '🥲', '😊', '😍', '😘', '😎',
      '🤩', '🤔', '🙃', '😉', '😢', '😭', '😤', '😡',
      '🥳', '😱', '🤯', '🤗', '🤫', '🤪', '😴', '🙄',
      '😬', '🥺', '😇', '🤣', '🙂', '🙈', '👍', '👎',
      '👏', '🙏', '💪', '🤝', '✌️', '👋', '❤️', '💔',
      '✨', '🔥', '🎉', '💯', '🌟', '🙌', '😝', '🫶',
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: 300,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Emoji',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 8,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: emojis.length,
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: () => _insertEmoji(emojis[i]),
                    child: Center(
                        child:
                            Text(emojis[i], style: const TextStyle(fontSize: 25))),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Insert [emoji] at the input cursor (keeps caret after it).
  void _insertEmoji(String emoji) {
    final text = _input.text;
    var pos = _input.selection.baseOffset;
    if (pos < 0 || pos > text.length) pos = text.length;
    _input.value = TextEditingValue(
      text: text.substring(0, pos) + emoji + text.substring(pos),
      selection: TextSelection.collapsed(offset: pos + emoji.length),
    );
  }

  /// REAL video playback in a fullscreen dialog.
  void _playVideo(BuildContext context, String path) {
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: RzVideoPlayer(src: path, active: true, loop: false),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: Colors.white, size: 28),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ReplyPreviewBar() {
    final conv = ref.watch(conversationProvider(widget.id));
    final meId = ref.watch(meProvider).id;
    final target =
        conv.messages.where((m) => m.id == _replyTo).firstOrNull;
    if (target == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: RzColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RzColors.stroke),
      ),
      child: Row(
        children: [
          Container(width: 3, height: 30, color: RzColors.brandPink),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Replying to ${target.senderId == meId ? 'yourself' : '@${ref.watch(userByIdProvider(target.senderId)).username}'}',
                    style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.accent)),
                Text(target.text.isEmpty ? 'Media' : target.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: RzColors.textSecondary)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 17),
            onPressed: () => setState(() => _replyTo = null),
          ),
        ],
      ),
    );
  }

  void _messageActions(BuildContext context, Message m, bool mine) {
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Reaction row
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final e in ['❤️', '😂', '😮', '😢', '🔥', '💯'])
                    GestureDetector(
                      onTap: () {
                        ref
                            .read(conversationProvider(widget.id).notifier)
                            .react(m.id, e);
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: m.reactions.contains(e)
                              ? RzColors.brandViolet.withValues(alpha: 0.25)
                              : RzColors.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: RzColors.stroke),
                        ),
                        alignment: Alignment.center,
                        child: Text(e, style: const TextStyle(fontSize: 20)),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(color: RzColors.stroke, height: 1),
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: const Text('Reply'),
              onTap: () {
                setState(() => _replyTo = m.id);
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: const Icon(Icons.push_pin_outlined),
              title: Text(m.pinned ? 'Unpin' : 'Pin in chat'),
              onTap: () {
                ref.read(conversationProvider(widget.id).notifier).pin(m.id);
                Navigator.pop(ctx);
              },
            ),
            if (mine && m.type == MessageType.text) ...[
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit message'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editMessage(context, m);
                },
              ),
            ],
            ListTile(
              leading:
                  const Icon(Icons.copy_rounded),
              title: const Text('Copy text'),
              onTap: () {
                // REAL clipboard write.
                Clipboard.setData(ClipboardData(
                    text: m.text.isEmpty ? (m.media ?? '') : m.text));
                Navigator.pop(ctx);
                snackbar(context, 'Copied to clipboard');
              },
            ),
            ListTile(
              leading: const Icon(Icons.forward_rounded),
              title: const Text('Forward'),
              onTap: () {
                Navigator.pop(ctx);
                _forwardMessage(context, m);
              },
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Delete for me'),
              subtitle: const Text('Hidden on this device only',
                  style: TextStyle(fontSize: 11)),
              onTap: () async {
                Navigator.pop(ctx);
                await ref.read(chatRepoProvider).deleteForMe(widget.id, m.id);
                ref.read(chatListProvider.notifier).refresh();
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded,
                  color: RzColors.danger),
              title: const Text('Unsend',
                  style: TextStyle(color: RzColors.danger)),
              onTap: () {
                Navigator.pop(ctx);
                _confirmUnsend(context, m);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Unsend = delete for EVERYONE — needs a confirmation.
  void _confirmUnsend(BuildContext context, Message m) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: RzColors.backgroundElev,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Unsend for everyone?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: const Text(
          'This message will be removed for everyone in the chat.',
          style: TextStyle(fontSize: 13, color: RzColors.textSecondary),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref
                  .read(conversationProvider(widget.id).notifier)
                  .delete(m.id);
              ref.read(chatListProvider.notifier).refresh();
            },
            child: const Text('Unsend',
                style: TextStyle(color: RzColors.danger,
                    fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  void _editMessage(BuildContext context, Message m) {
    final ctl = TextEditingController(text: m.text);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 20, right: 20, top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Edit message',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              autofocus: true,
              style: const TextStyle(color: RzColors.textPrimary, fontSize: 14),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextButton(
                    onPressed: () {
                      ref
                          .read(conversationProvider(widget.id).notifier)
                          .edit(m.id, ctl.text);
                      Navigator.pop(ctx);
                    },
                    child: const Text('Save',
                        style: TextStyle(
                            color: RzColors.accent,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  /// REAL emoji sticker sheet — sends the chosen emoji as a message that
  /// renders sticker-size in the bubble (replaces the old fake bundled
  /// image sticker).
  void _openStickerSheet() {
    const stickers = [
      '😂', '😍', '🔥', '👏', '🥳', '😎', '🙌', '💜', '✨', '🎉',
      '😮', '😭', '🤣', '🥰', '👀', '💯', '🙏', '💪', '🤝', '⚡',
      '🌟', '🎈', '❤️', '🎵', '🎬', '☕', '🍕', '🌈', '🌞', '🚀',
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Stickers',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 12),
              SizedBox(
                height: 232,
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 6),
                  itemCount: stickers.length,
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      ref
                          .read(conversationProvider(widget.id).notifier)
                          .send(stickers[i]);
                    },
                    child: Center(
                      child: Text(stickers[i],
                          style: const TextStyle(fontSize: 34)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _plusMenu(BuildContext context) {
    final notifier = ref.read(conversationProvider(widget.id).notifier);
    // Preselect this thread's persisted disappearing default.
    final saved =
        ref.read(chatRepoProvider).conversationById(widget.id).defaultDisappear;
    ref.read(disappearModeProvider(widget.id).notifier).state = saved;
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _PlusAction(
                      icon: Icons.image_outlined,
                      label: 'Photo',
                      onTap: () async {
                        Navigator.pop(ctx);
                        // REAL gallery pick — your actual photos send now.
                        final pick = await RzMediaPicker.photo(
                            source: ImageSource.gallery);
                        if (pick != null) notifier.sendImage(pick.path);
                      }),
                  _PlusAction(
                      icon: Icons.photo_camera_outlined,
                      label: 'Camera',
                      onTap: () async {
                        Navigator.pop(ctx);
                        // Opens the REAL device camera.
                        final pick = await RzMediaPicker.photo(
                            source: ImageSource.camera);
                        if (pick != null) notifier.sendImage(pick.path);
                      }),
                  _PlusAction(
                      icon: Icons.videocam_outlined,
                      label: 'Video',
                      onTap: () async {
                        Navigator.pop(ctx);
                        final pick = await RzMediaPicker.video(
                            source: ImageSource.gallery);
                        if (pick != null) notifier.sendVideo(pick.path);
                      }),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _PlusAction(
                      icon: Icons.photo_library_outlined,
                      label: 'Album',
                      onTap: () async {
                        Navigator.pop(ctx);
                        // REAL multi-photo album — every pick sends as its
                        // own image message (the old GIF button faked it
                        // with a bundled demo asset).
                        final picks = await RzMediaPicker.photos(max: 6);
                        for (final p in picks) {
                          notifier.sendImage(p.path);
                        }
                        if (picks.isEmpty) {
                          final single = await RzMediaPicker.photo(
                              source: ImageSource.gallery);
                          if (single != null) notifier.sendImage(single.path);
                        }
                      }),
                  _PlusAction(
                      icon: Icons.emoji_emotions_outlined,
                      label: 'Sticker',
                      onTap: () {
                        Navigator.pop(ctx);
                        _openStickerSheet();
                      }),
                  _PlusAction(
                      icon: Icons.timer_outlined,
                      label: 'Timer',
                      onTap: () {
                        ref
                            .read(disappearModeProvider(widget.id).notifier)
                            .state = DisappearAfter.h24;
                        // Persist the thread default.
                        ref
                            .read(chatRepoProvider)
                            .setDefaultDisappear(widget.id, DisappearAfter.h24);
                        Navigator.pop(ctx);
                        snackbar(context, 'Disappearing: 24h ⏳');
                      }),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final d in DisappearAfter.values.skip(1))
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          ref
                              .read(disappearModeProvider(widget.id).notifier)
                              .state = d;
                          // Persist the thread default.
                          ref
                              .read(chatRepoProvider)
                              .setDefaultDisappear(widget.id, d);
                          Navigator.pop(ctx);
                          snackbar(context,
                              'Disappearing: ${d.name == 'h24' ? '24h' : d.name == 'd7' ? '7d' : '90d'} ⏳');
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: RzColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: RzColors.stroke),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            d.name == 'h24' ? '24h' : d.name.toUpperCase(),
                            style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: RzColors.textPrimary),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _chatSettings(BuildContext context, String theme) {
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Chat theme',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final t in const [
                    ('aurora', 'Aurora', Color(0xFF8B5CF6)),
                    ('bloom', 'Bloom', Color(0xFFEC4899)),
                    ('midnight', 'Midnight', Color(0xFF334155)),
                    ('sunset', 'Sunset', Color(0xFFF59E0B)),
                  ])
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          ref
                              .read(conversationProvider(widget.id).notifier)
                              .setTheme(t.$1);
                          Navigator.pop(ctx);
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 5),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [
                              t.$3,
                              t.$3.withValues(alpha: 0.4),
                            ]),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: Text(t.$2,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Parsed Message.media wire format for inline share cards:
/// '<kind>:<id>|<cover?>' → kind reel/post, target id, preview image.
class _SharedRef {
  final String kind;
  final String id;
  final String cover;
  const _SharedRef(this.kind, this.id, this.cover);

  static _SharedRef? of(String? media) {
    if (media == null || media.isEmpty) return null;
    final parts = media.split('|');
    final head = parts.first.split(':');
    if (head.length != 2) return null;
    if (head[0] != 'reel' && head[0] != 'post') return null;
    return _SharedRef(head[0], head[1], parts.length > 1 ? parts[1] : '');
  }
}

/// Open a shared reel/post from the chat bubble — the REAL thing, in-app.
/// Needs a ref → wired from the owning ConsumerState via [_openShared].
void _openShared(BuildContext context, WidgetRef ref, _SharedRef s) {
  if (s.kind == 'reel') {
    // ReelsScreen is deep-link aware via [activeReelIndexProvider].
    final reels = ref.read(reelsProvider);
    final idx = reels.indexWhere((r) => r.id == s.id);
    ref.read(activeReelIndexProvider.notifier).state = idx >= 0 ? idx : 0;
    context.push('/reels');
  } else {
    context.push('/post/${s.id}');
  }
}

class _Bubble extends StatelessWidget {
  final Message message;
  final bool mine;
  final Message? replyTo;
  final bool isGroup;
  final String? senderName;
  final VoidCallback onLongPress;
  final VoidCallback? onSwipeReply;
  final VoidCallback? onPlayVoice;
  final ValueChanged<String>? onPlayVideo;
  final bool voicePlaying;
  final ValueChanged<_SharedRef>? onOpenShared;

  const _Bubble({
    required this.message,
    required this.mine,
    required this.onLongPress,
    this.replyTo,
    this.isGroup = false,
    this.senderName,
    this.onSwipeReply,
    this.onPlayVoice,
    this.onPlayVideo,
    this.voicePlaying = false,
    this.onOpenShared,
  });

  @override
  Widget build(BuildContext context) {
    final m = message;
    // Rich share = inline reel/post card (or a quoted story reply) —
    // rendered image-style (thin border, no gradient bubble).
    final sharedRef =
        m.type == MessageType.share ? _SharedRef.of(m.media) : null;
    final richShare =
        m.type == MessageType.share && (m.media ?? '').isNotEmpty;
    Widget body;

    switch (m.type) {
      case MessageType.voice:
        body = GestureDetector(
          onTap: onPlayVoice,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                  voicePlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_fill_rounded,
                  size: 30,
                  color: mine ? Colors.white : RzColors.accent),
              const SizedBox(width: 8),
              // waveform
              Row(
                children: [
                  for (var i = 0; i < 18; i++)
                    Container(
                      width: 2.6,
                      height: 6 + (i * 7 + m.voiceSecs * 3) % 18,
                      margin: const EdgeInsets.symmetric(horizontal: 1.4),
                      decoration: BoxDecoration(
                        color: voicePlaying
                            ? (mine ? Colors.white : RzColors.brandPink)
                            : (mine
                                ? Colors.white54
                                : RzColors.accent.withValues(alpha: 0.6)),
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 8),
              Text('${m.voiceSecs}s',
                  style: TextStyle(
                      fontSize: 11,
                      color:
                          mine ? Colors.white70 : RzColors.textSecondary)),
            ],
          ),
        );
      case MessageType.image:
        body = ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: RzMediaImage(src: m.media!, width: 210, fit: BoxFit.cover),
        );
      case MessageType.video:
        body = GestureDetector(
          onTap: () =>
              (m.media ?? '').isNotEmpty ? onPlayVideo!(m.media!) : null,
          child: Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: RzMediaImage(
                    src: m.media ?? '', width: 210, height: 150),
              ),
              const Positioned.fill(
                child: Center(
                  child: Icon(Icons.play_circle_fill_rounded,
                      color: Colors.white, size: 42),
                ),
              ),
            ],
          ),
        );
      case MessageType.share:
        if (sharedRef != null) {
          // INLINE REEL/POST CARD — the real content lands in chat.
          final isReel = sharedRef.kind == 'reel';
          body = GestureDetector(
            onTap: () {
              if (onOpenShared != null) onOpenShared!(sharedRef);
            },
            child: SizedBox(
              width: 224,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: sharedRef.cover.isNotEmpty
                            ? RzMediaImage(src: sharedRef.cover,
                                width: 224, height: 152, fit: BoxFit.cover)
                            : Container(
                                width: 224,
                                height: 152,
                                decoration: BoxDecoration(
                                  gradient: RzColors.brandTint(0.35),
                                ),
                                child: const Center(
                                  child: Icon(Icons.movie_rounded,
                                      color: Colors.white70, size: 42),
                                ),
                              ),
                      ),
                      if (isReel)
                        const Positioned.fill(
                          child: Center(
                            child: Icon(Icons.play_circle_fill_rounded,
                                color: Colors.white, size: 44),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Icon(
                          isReel
                              ? Icons.movie_rounded
                              : Icons.photo_rounded,
                          size: 13,
                          color: mine ? Colors.white : RzColors.accent),
                      const SizedBox(width: 5),
                      Text(isReel ? 'Reel' : 'Post',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color:
                                  mine ? Colors.white : RzColors.textPrimary)),
                      const Spacer(),
                      Text('Tap to open',
                          style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: mine
                                  ? Colors.white70
                                  : RzColors.textTertiary)),
                    ],
                  ),
                  if (m.text.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(m.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: mine
                                ? Colors.white
                                : RzColors.textSecondary)),
                  ],
                ],
              ),
            ),
          );
        } else if ((m.media ?? '').isNotEmpty) {
          // Quoted story reply — show the story media + the reply text.
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: RzMediaImage(src: m.media!, width: 190,
                    height: 240, fit: BoxFit.cover),
              ),
              const SizedBox(height: 6),
              Text(m.text,
                  style: TextStyle(
                      fontSize: 12.5,
                      height: 1.3,
                      color: mine ? Colors.white : RzColors.textPrimary)),
            ],
          );
        } else {
          // Legacy plain-link share (older messages).
          body = Text(
            m.text,
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 13,
                height: 1.4,
                color: mine ? Colors.white : RzColors.info,
                decoration: TextDecoration.underline,
                decorationColor:
                    mine ? Colors.white54 : RzColors.info),
          );
        }
      case MessageType.sticker:
        body = Image.asset(m.media ?? 'assets/demo/avatars/user_07.png',
            width: 110);
      default:
        // Pure-emoji short texts (sticker sheet / keyboard) render
        // sticker-size — like WhatsApp big emojis.
        final isBigEmoji = m.text.length <= 8 &&
            m.text.trim().isNotEmpty &&
            !m.text.contains(RegExp(r'[a-zA-Z0-9]'));
        body = Text(
          m.text + (m.isEdited ? '  (edited)' : ''),
          style: TextStyle(
              fontFamily: ReelzoTheme.fontFamily,
              fontSize: isBigEmoji ? 44 : 13.5,
              color: mine ? Colors.white : RzColors.textPrimary,
              height: 1.4),
        );
    }

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        // Swipe-to-reply — a decisive horizontal fling sets the reply
        // state (same as long-press → Reply).
        onHorizontalDragEnd: (d) {
          if (onSwipeReply == null) return;
          final v = d.primaryVelocity ?? 0;
          if (v.abs() > 350) onSwipeReply!();
        },
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: m.type == MessageType.image ||
                  m.type == MessageType.sticker ||
                  richShare
              ? const EdgeInsets.all(3)
              : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.76),
          decoration: m.type == MessageType.image ||
                  m.type == MessageType.sticker ||
                  richShare
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: RzColors.stroke),
                )
              : BoxDecoration(
                  gradient: mine ? RzColors.brandGradient : null,
                  color: mine ? null : RzColors.surface,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft:
                        Radius.circular(mine ? 18 : 5),
                    bottomRight:
                        Radius.circular(mine ? 5 : 18),
                  ),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isGroup && !mine && senderName != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(senderName!,
                      style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: RzColors.accent)),
                ),
              if (replyTo != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(9),
                    border: Border(
                        left: BorderSide(
                            color: mine ? Colors.white : RzColors.accent,
                            width: 2.5)),
                  ),
                  child: Text(
                    replyTo!.text.isEmpty ? 'Media' : replyTo!.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        color: mine ? Colors.white70 : RzColors.textSecondary),
                  ),
                ),
              body,
              // status + reactions row
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (m.reactions.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(m.reactions.join(' '),
                          style: const TextStyle(fontSize: 11)),
                    ),
                  const Spacer(),
                  if (mine && m.type == MessageType.text)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, left: 8),
                      child: Icon(
                        m.status == MessageStatus.read
                            ? Icons.done_all_rounded
                            : m.status == MessageStatus.delivered
                                ? Icons.done_rounded
                                : Icons.schedule_rounded,
                        size: 13,
                        color: m.status == MessageStatus.read
                            ? Colors.white
                            : Colors.white54,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlusAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PlusAction(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: RzColors.stroke),
              ),
              child: Icon(icon, size: 24, color: RzColors.accent),
            ),
            const SizedBox(height: 6),
            Text(label,
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: RzColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}
