import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:camera/camera.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as im;

import '../../core/theme/app_colors.dart';
import '../../data/services/rz_node_db.dart';
import '../../data/services/rz_paths.dart';
import '../../models/user_model.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_data.dart';
import '../../data/services/rz_sync.dart';
import '../../providers/auth_providers.dart';
import '../../providers/live_providers.dart';
import '../../providers/reels_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/subscription_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/hearts_overlay.dart';
import '../../core/utils/rz_upi.dart';
import '../../core/router/app_router.dart';

/// Live room viewer — hearts particle overlay, live comments ticker,
/// gift bar, viewer count, guest avatars, moderation & share.
class LiveViewerScreen extends ConsumerStatefulWidget {
  final String id;

  const LiveViewerScreen({super.key, required this.id});

  @override
  ConsumerState<LiveViewerScreen> createState() => _LiveViewerScreenState();
}

class _LiveViewerScreenState extends ConsumerState<LiveViewerScreen> {
  final _commentCtl = TextEditingController();
  // Local follow override — keeps the button on 'Following' after the tap.
  bool? _followed;
  // Local guest-request state — flips the pill to 'Requested ✓'.
  bool _requested = false;

  // ── REAL live video transport ──
  //  Host: captures real camera frames and streams them to the cloud node
  //        (480px JPEG @ ~2.5s cadence — watchable, network-friendly).
  //  Viewers: subscribe to that node and render every arriving frame.
  Timer? _hostPump;
  bool _capturing = false;
  RzDbSub? _frameSub;
  Uint8List? _frame;
  int _frameTs = 0;

  @override
  void initState() {
    super.initState();
    // No ambient theatre — the room notifier wires the REAL cloud streams
    // (comments, hearts, viewers, gifts) the moment it builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isMine =
          ref.read(liveRoomProvider(widget.id)).session.hostId ==
              DemoData.I.currentUserId;
      if (isMine) {
        _startHostPump();
      } else {
        _subscribeFrames();
      }
    });
  }

  /// HOST — periodic frame capture → downscale → cloud push.
  void _startHostPump() {
    _hostPump?.cancel();
    _hostPump = Timer.periodic(const Duration(milliseconds: 2500), (_) {
      _captureAndPush();
    });
  }

  Future<void> _captureAndPush() async {
    if (_capturing || !mounted) return;
    final cam = ref.read(liveCameraProvider);
    if (cam == null || !cam.value.isInitialized) return;
    _capturing = true;
    try {
      final xfile = await cam.takePicture();
      final bytes = await File(xfile.path).readAsBytes();
      try {
        await File(xfile.path).delete();
      } catch (_) {}
      final decoded = im.decodeJpg(bytes);
      if (decoded != null) {
        final small = decoded.width > 480
            ? im.copyResize(decoded, width: 480)
            : decoded;
        final jpg = im.encodeJpg(small, quality: 45);
        await RzSync.I
            .pushLiveFrame(widget.id, base64Encode(jpg))
            .timeout(const Duration(seconds: 8));
      }
    } catch (_) {
      // Frame skipped — the next tick retries. Never blocks the host.
    } finally {
      _capturing = false;
    }
  }

  /// VIEWER — live subscription to the host's frame node.
  void _subscribeFrames() {
    _frameSub?.cancel();
    _frameSub = RzNodeDB.I
        .listen('${RzDbPaths.nLiveFrames}/${widget.id}', onSnapshot: (v) {
      if (v is! Map || !mounted) return;
      final b64 = '${v['b64'] ?? ''}';
      final ts = (v['ts'] as num?)?.toInt() ?? 0;
      if (b64.isEmpty || ts <= _frameTs) return;
      try {
        final bytes = base64Decode(b64);
        setState(() {
          _frame = bytes;
          _frameTs = ts;
        });
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    // Host live: stop the frame pump + release the camera handed over by
    // the go-live setup. Viewer: drop the frame subscription.
    _hostPump?.cancel();
    _frameSub?.cancel();
    final cam = ref.read(liveCameraProvider);
    if (cam != null) {
      cam.dispose();
      ref.read(liveCameraProvider.notifier).state = null;
    }
    _commentCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(liveRoomProvider(widget.id));
    final host = ref.watch(userByIdProvider(room.session.hostId));
    final guests = room.session.guestIds
        .map((g) => ref.watch(userByIdProvider(g)))
        .toList();
    final isMine = room.session.hostId == ref.read(meProvider).id;
    final isModerator =
        isMine || room.session.moderatorIds.contains(ref.read(meProvider).id);
    final followed = _followed ?? room.session.followsHost;

    if (!room.session.live) {
      return Scaffold(
        appBar: AppBar(title: const Text('Live replay')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(RzTheme.rLg),
                child: Image.asset(room.session.thumbnail,
                    width: 280, fit: BoxFit.cover),
              ),
              const SizedBox(height: 18),
              const Text('This live has ended',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 6),
              Text(
                '${RzFormatters.compact(room.session.viewers)} peak viewers · ${RzFormatters.compact(room.session.totalHearts)} hearts',
                style: const TextStyle(
                    fontSize: 12.5, color: RzColors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // REAL live video — the host streams actual camera frames to the
          // cloud; remote viewers render every arriving frame. Host sees
          // their own live preview; a cover/placeholder shows before the
          // first frame arrives.
          if (isMine && ref.watch(liveCameraProvider) != null)
            CameraPreview(ref.watch(liveCameraProvider)!)
          else if (_frame != null)
            Image.memory(_frame!, fit: BoxFit.cover, gaplessPlayback: true)
          else
            Container(
              color: RzColors.surfaceHigh,
              alignment: Alignment.center,
              child: const Text('Starting stream…',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.25, 0.6, 1],
                colors: [
                  Colors.black45,
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black87,
                ],
              ),
            ),
          ),

          // Hearts overlay — v4.4.0 FIX: this used to feed the overlay a
          // Stream.periodic so hearts floated constantly with nobody
          // tapping (ambient theatre). It pulses on REAL heart taps now
          // (mine instantly, remote taps via the routed live-heart echo).
          Positioned.fill(
            child: HeartsOverlay(
              // The RAW tap stream (provider.stream) — overlay subscribes
              // itself, so every real heart (mine + remote echo) pulses.
              pulse: ref.watch(liveHeartPulseProvider(widget.id).stream),
            ),
          ),

          // ── Top bar ──
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      AppAvatar(src: host.avatar, size: 38, ring: true),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(host.username,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5)),
                            Text(
                              '${RzFormatters.compact(room.viewers)} watching',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      if (!isMine)
                        GestureDetector(
                          onTap: () {
                            // REAL follow — updates the graph AND the button
                            // label (stays 'Following' after the tap).
                            ref.read(socialRepoProvider).toggleFollow(host.id);
                            setState(() => _followed = !followed);
                            if (!followed) {
                              snackbar(context,
                                  'Following ${host.username} ✅');
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 13, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: followed
                                  ? null
                                  : RzColors.liveGradient,
                              color: followed ? Colors.white24 : null,
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                                followed ? 'Following' : 'Follow',
                                style: TextStyle(
                                    color: followed
                                        ? Colors.white70
                                        : Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800)),
                          ),
                        ),
                      const SizedBox(width: 8),
                      // Guest avatars
                      if (guests.isNotEmpty)
                        SizedBox(
                          width: 60,
                          height: 32,
                          child: Stack(
                            children: [
                              for (var i = 0; i < guests.length.clamp(0, 2); i++)
                                Positioned(
                                  left: i * 22.0,
                                  child: AppAvatar(
                                      src: guests[i].avatar, size: 30),
                                ),
                            ],
                          ),
                        ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white),
                        onPressed: () => context.pop(),
                      ),
                    ],
                  ),
                ),

                // Guests on stage — avatar tiles with a LIVE ring.
                if (guests.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 14, top: 10),
                    child: SizedBox(
                      height: 62,
                      child: Row(
                        children: [
                          for (final g in guests.take(4))
                            Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: SizedBox(
                                width: 50,
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: RzColors.liveGradient,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.all(2),
                                        color: Colors.black,
                                        child: AppAvatar(
                                            src: g.avatar, size: 36),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(g.username,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                const Spacer(),

                // Viewer: request to join the stage (guests enabled).
                if (!isMine &&
                    room.session.allowGuests &&
                    !room.session.guestIds.contains(ref.read(meProvider).id))
                  Padding(
                    padding: const EdgeInsets.only(left: 14, bottom: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        onTap: _requested
                            ? null
                            : () {
                                ref
                                    .read(liveRoomProvider(widget.id).notifier)
                                    .requestGuest();
                                setState(() => _requested = true);
                                snackbar(context,
                                    'Join request sent — the host will confirm 🎤');
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(
                            color:
                                _requested ? Colors.white24 : Colors.black38,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Text(
                            _requested ? 'Requested ✓' : 'Request to join 🎤',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── Comments ticker ──
                SizedBox(
                  height: 168,
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: room.comments.length.clamp(0, 12),
                    itemBuilder: (context, i) {
                      final idx = room.comments.length - 1 - i;
                      if (idx < 0) return const SizedBox.shrink();
                      final c = room.comments[idx];
                      final user = ref.watch(userByIdProvider(c.userId));
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 7),
                        decoration: BoxDecoration(
                          color: c.isHost
                              ? RzColors.brandPink.withValues(alpha: 0.18)
                              : Colors.black38,
                          borderRadius: BorderRadius.circular(100),
                          border: c.isHost
                              ? Border.all(
                                  color: RzColors.brandPink
                                      .withValues(alpha: 0.5))
                              : Border.all(color: Colors.white12),
                        ),
                        child: Row(
                          children: [
                            AppAvatar(src: user.avatar, size: 20),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text.rich(
                                TextSpan(children: [
                                  TextSpan(
                                      text: c.isHost
                                          ? 'HOST  '
                                          : '${user.username}  ',
                                      style: TextStyle(
                                          color: c.isHost
                                              ? RzColors.brandPink
                                              : Colors.white70,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900)),
                                  TextSpan(
                                      text: c.text,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12)),
                                ]),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),

                // ── Comment input + actions (above system nav) ──
                SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                      child: Row(
                        children: [
                      // Composer hidden when the host locked comments —
                      // reactions still work.
                      if (room.session.allowComments)
                      Expanded(
                        child: Container(
                          height: 44,
                          padding:
                              const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(100),
                            border:
                                Border.all(color: Colors.white30, width: 1),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _commentCtl,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 13),
                                  decoration: const InputDecoration(
                                    hintText: 'Say something…',
                                    hintStyle:
                                        TextStyle(color: Colors.white54),
                                    border: InputBorder.none,
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) {
                                    if (_commentCtl.text.trim().isNotEmpty) {
                                      ref
                                          .read(liveRoomProvider(widget.id)
                                              .notifier)
                                          .sendComment(
                                              _commentCtl.text.trim());
                                      _commentCtl.clear();
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _LiveAction(
                        icon: Icons.favorite_rounded,
                        color: RzColors.brandPink,
                        onTap: () => ref
                            .read(liveRoomProvider(widget.id).notifier)
                            .sendHeart(),
                      ),
                      _LiveAction(
                        icon: Icons.card_giftcard_rounded,
                        color: RzColors.brandAmber,
                        onTap: () => _giftSheet(context),
                      ),
                      if (isModerator)
                        _LiveAction(
                          icon: Icons.group_rounded,
                          color: Colors.white,
                          onTap: () => _viewersSheet(context),
                        ),
                      _LiveAction(
                        icon: Icons.ios_share_rounded,
                        color: Colors.white,
                        onTap: () {
                          // REAL share — copy the stream link.
                          Clipboard.setData(ClipboardData(
                              text: 'https://flarex.app/live/${widget.id}'));
                          snackbar(context, 'Stream link copied 🔗');
                        },
                      ),
                        ],
                      ),
                    ),
                ),
              ],
            ),
          ),

          // ── Host controls (own live) ──
          if (isMine)
            Positioned(
              top: MediaQuery.of(context).padding.top + 56,
              right: 12,
              child: Column(
                children: [
                  _HostCtrl(
                      icon: Icons.person_add_alt_1_rounded,
                      label: room.session.guestIds.isEmpty
                          ? 'Guests'
                          : 'Guests ${room.session.guestIds.length}',
                      onTap: () => _guestInviteSheet(context)),
                  _HostCtrl(
                      icon: Icons.comment_bank_outlined,
                      label: 'Mod',
                      onTap: () => _moderationSheet(context, ref)),
                  _HostCtrl(
                      icon: Icons.stop_circle_outlined,
                      label: 'End',
                      danger: true,
                      onTap: () {
                        ref
                            .read(liveRoomProvider(widget.id).notifier)
                            .endLive();
                      }),
                ],
              ),
            ),

          // Hearts counter
          Positioned(
            top: MediaQuery.of(context).padding.top + 56,
            left: 12,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.favorite_rounded,
                      size: 13, color: RzColors.brandPink),
                  const SizedBox(width: 5),
                  Text(RzFormatters.compact(room.hearts),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _moderationSheet(BuildContext context, WidgetRef ref) {
    final room = ref.read(liveRoomProvider(widget.id));
    final comments = room.session.comments.reversed.take(12).toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: Text('Moderation — recent comments',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
            ),
            if (comments.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('No comments yet.',
                    style: TextStyle(
                        fontSize: 13, color: RzColors.textSecondary)),
              )
            else
              ...comments.map(
                (c) {
                  // Resolve the real username (no raw ids).
                  final uname =
                      ref.read(userByIdProvider(c.userId)).username;
                  return ListTile(
                    dense: true,
                    leading: Icon(
                        c.isPinned
                            ? Icons.push_pin_rounded
                            : Icons.chat_bubble_outline_rounded,
                        size: 18,
                        color: c.isPinned
                            ? RzColors.accent
                            : RzColors.textTertiary),
                    title: Text('$uname: ${c.text}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5)),
                    trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.push_pin_outlined,
                            size: 18, color: RzColors.accent),
                        tooltip: 'Pin',
                        onPressed: () {
                          ref.read(liveRepoProvider).pinComment(widget.id, c);
                          ref
                              .read(liveRoomProvider(widget.id).notifier)
                              .refresh();
                          Navigator.pop(ctx);
                          snackbar(context, 'Comment pinned 📌');
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 18, color: RzColors.danger),
                        tooltip: 'Remove',
                        onPressed: () {
                          ref
                              .read(liveRepoProvider)
                              .removeComment(widget.id, c);
                          ref
                              .read(liveRoomProvider(widget.id).notifier)
                              .refresh();
                          Navigator.pop(ctx);
                          snackbar(context, 'Comment removed');
                        },
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  void _giftSheet(BuildContext context) {
    const gifts = [
      ('Rose 🌹', 10),
      ('Fire 🔥', 50),
      ('Crown 👑', 500),
      ('Rocket 🚀', 1000),
      ('Diamond 💎', 5000),
      ('Universe 🌌', 10000),
    ];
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
              const Text('Send a gift',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
              const SizedBox(height: 4),
              // REAL coins balance — sends deduct from it. Top up opens the
              // same checkout pattern as the sports subscription.
              Consumer(builder: (ctx, ref2, _) {
                final coins = ref2.watch(coinsProvider);
                return Row(
                  children: [
                    Text('You have $coins coins 🪙',
                        style: const TextStyle(
                            fontSize: 11.5, color: RzColors.textSecondary)),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => _topUpSheet(ctx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: RzColors.brandGradient,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: const Text('Top up',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                );
              }),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                childAspectRatio: 1.5,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (final g in gifts)
                    GestureDetector(
                      onTap: () {
                        // Full loop: spend coins → repo (giftEarnings) →
                        // host wallet credit. False = insufficient balance.
                        final ok = ref
                            .read(liveRoomProvider(widget.id).notifier)
                            .sendGift(g.$1, coins: g.$2);
                        if (!ok) {
                          snackbar(context, 'Not enough coins — top up 🪙',
                              error: true);
                          return;
                        }
                        Navigator.pop(ctx);
                        snackbar(context, 'Sent ${g.$1} 🎁');
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: RzColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: RzColors.stroke),
                        ),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(g.$1,
                                style: const TextStyle(fontSize: 17)),
                            Text('${g.$2} 🪙',
                                style: const TextStyle(
                                    fontSize: 10,
                                    color: RzColors.textSecondary)),
                          ],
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

  /// Coin top-up — REAL UPI checkout: pick a pack + your UPI app → the
  /// device's UPI chooser opens; after the user confirms back in FLAREX KING,
  /// coins land in coinsProvider (ledger + persisted balance) and a
  /// receipt is appended to payment history.
  void _topUpSheet(BuildContext sheetCtx) {
    PaymentMethod method = PaymentMethod.upi;
    var pack = 1000; // coins
    var processing = false;
    var done = false;
    const packs = [(1000, 99), (6000, 499)];
    showModalBottomSheet(
      context: sheetCtx,
      backgroundColor: RzColors.backgroundElev,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Top up coins',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 4),
                const Text('Coins buy gifts for live hosts',
                    style: TextStyle(
                        fontSize: 11.5, color: RzColors.textSecondary)),
                const SizedBox(height: 14),
                if (!done) ...[
                  Row(
                    children: [
                      for (final (coins, price) in packs)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setSheet(() => pack = coins),
                            child: Container(
                              margin:
                                  EdgeInsets.only(right: coins == 1000 ? 10 : 0),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: pack == coins
                                    ? RzColors.brandViolet
                                        .withValues(alpha: 0.14)
                                    : RzColors.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color: pack == coins
                                        ? RzColors.accent
                                        : RzColors.stroke,
                                    width: pack == coins ? 1.6 : 1),
                              ),
                              child: Column(
                                children: [
                                  Text('$coins coins 🪙',
                                      style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: RzColors.textPrimary)),
                                  const SizedBox(height: 2),
                                  Text('₹$price',
                                      style: const TextStyle(
                                          fontSize: 11.5,
                                          color: RzColors.textSecondary)),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('PAY WITH',
                      style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                          color: RzColors.textTertiary)),
                  const SizedBox(height: 8),
                  for (final m in PaymentMethod.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GestureDetector(
                        onTap: () => setSheet(() => method = m),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: method == m
                                ? RzColors.brandViolet.withValues(alpha: 0.14)
                                : RzColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color:
                                    method == m ? RzColors.accent : RzColors.stroke,
                                width: method == m ? 1.6 : 1),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(m.label,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: RzColors.textPrimary)),
                              ),
                              Text(m.tagline,
                                  style: const TextStyle(
                                      fontSize: 10,
                                      color: RzColors.textTertiary)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: processing
                        ? null
                        : () async {
                            final price = packs
                                .firstWhere((p) => p.$1 == pack)
                                .$2
                                .toDouble();
                            setSheet(() => processing = true);
                            // REAL UPI intent — opens the device's UPI
                            // app chooser (GPay/PhonePe/Paytm/Navi…).
                            final launched = await RzUpi.pay(
                              amountInRupees: price,
                              note: 'FLAREX KING coins $pack',
                              context: ctx,
                            );
                            if (!launched) {
                              if (ctx.mounted) {
                                setSheet(() => processing = false);
                              }
                              return;
                            }
                            if (!ctx.mounted) return;
                            // Back from the UPI app — confirm here.
                            final paid = await RzUpi.confirmPaid(
                              ctx,
                              amountLabel: '₹${price.toStringAsFixed(2)}',
                            );
                            if (!paid) {
                              if (ctx.mounted) {
                                setSheet(() => processing = false);
                              }
                              return;
                            }
                            ref
                                .read(coinsProvider.notifier)
                                .add(pack, 'Top up via ${method.label}');
                            DemoData.I.paymentHistory.insert(0, {
                              'plan': 'Coin pack · $pack coins',
                              'amount': pack == 1000 ? 99 : 499,
                              'method': method.label,
                              'at': DateTime.now().toIso8601String(),
                            });
                            if (!ctx.mounted) return;
                            setSheet(() {
                              processing = false;
                              done = true;
                            });
                            if (mounted) {
                              snackbar(context, '+$pack coins added 🪙');
                            }
                            await Future.delayed(
                                const Duration(milliseconds: 900));
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: processing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : Text(
                              'Pay ₹${packs.firstWhere((p) => p.$1 == pack).$2} with ${method.label}',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13.5)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Center(
                    child: Text('Secured by UPI · GPay · PhonePe · Paytm · Navi',
                        style: TextStyle(
                            color: RzColors.textTertiary, fontSize: 10)),
                  ),
                ] else
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 26),
                    alignment: Alignment.center,
                    child: const Column(
                      children: [
                        Icon(Icons.check_circle_rounded,
                            color: RzColors.success, size: 44),
                        SizedBox(height: 10),
                        Text('Coins added — happy gifting! 🪙',
                            style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: RzColors.textPrimary)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Host: invite followers onto the stage. Rows are the host's REAL
  /// followers from the social graph; inviting adds them to guestIds and
  /// they render as LIVE-ring tiles on the stage strip.
  void _guestInviteSheet(BuildContext context) {
    final me = ref.read(meProvider);
    final followers = ref.read(socialRepoProvider).followersOf(me.id);
    final invited = <String>{};
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text('Invite guests',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                    'Invitees appear as tiles on your stage — no camera needed for a guest tile.',
                    style: TextStyle(
                        fontSize: 11.5, color: RzColors.textSecondary)),
              ),
              if (followers.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                      'No followers yet — viewers can also request to join from this room.',
                      style: TextStyle(
                          fontSize: 13, color: RzColors.textSecondary)),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.45),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: followers.length,
                    itemBuilder: (ctx2, i) {
                      final u = followers[i];
                      final onStage = ref
                          .read(liveRoomProvider(widget.id))
                          .session
                          .guestIds
                          .contains(u.id);
                      final added = invited.contains(u.id) || onStage;
                      return ListTile(
                        leading: AppAvatar(src: u.avatar, size: 36),
                        title: Text(u.username,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                        trailing: added
                            ? const Text('On stage ✓',
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: RzColors.success))
                            : GestureDetector(
                                onTap: () {
                                  final ok = ref
                                      .read(
                                          liveRoomProvider(widget.id).notifier)
                                      .addGuest(u.id);
                                  if (!ok) return;
                                  setSheet(() => invited.add(u.id));
                                  snackbar(context,
                                      '${u.username} invited to the stage 🎤');
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 7),
                                  decoration: BoxDecoration(
                                    gradient: RzColors.brandGradient,
                                    borderRadius: BorderRadius.circular(100),
                                  ),
                                  child: const Text('Invite',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800)),
                                ),
                              ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  /// Host/moderator: who's in the room — the REAL viewer roster that
  /// remote devices announced through live-ctl envelopes (the old sheet
  /// listed the host's FOLLOWERS as viewers: fabricated presence).
  void _viewersSheet(BuildContext context) {
    final room = ref.read(liveRoomProvider(widget.id));
    final blocked = ref.read(blockedUsersProvider);
    final vm = RzNodeDB.I.peek('${RzDbPaths.nLives}/${room.session.hostId}/viewers');
    final roster = <RzUser>[
      if (vm is Map)
        for (final e in vm.entries)
          if ('${e.key}' != room.session.hostId &&
              !blocked.contains('${e.key}'))
            ref.read(userByIdProvider('${e.key}')),
    ];
    final promoted = <String>{};
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text('Viewers · In this room (${roster.length})',
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ),
              if (roster.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('Just you right now.',
                      style: TextStyle(
                          fontSize: 13, color: RzColors.textSecondary)),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.45),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: roster.length,
                    itemBuilder: (ctx2, i) {
                      final u = roster[i];
                      final isMod = promoted.contains(u.id) ||
                          room.session.moderatorIds.contains(u.id);
                      return ListTile(
                        leading: AppAvatar(src: u.avatar, size: 36),
                        title: Text(u.username,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                        subtitle: isMod
                            ? const Text('Moderator 🛡️',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: RzColors.accent))
                            : null,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isMod)
                              IconButton(
                                icon: const Icon(Icons.shield_outlined,
                                    size: 19, color: RzColors.accent),
                                tooltip: 'Add moderator',
                                onPressed: () {
                                  final ok = ref
                                      .read(
                                          liveRoomProvider(widget.id).notifier)
                                      .addModerator(u.id);
                                  if (!ok) return;
                                  setSheet(() => promoted.add(u.id));
                                  snackbar(context,
                                      '${u.username} can now moderate 🛡️');
                                },
                              ),
                            IconButton(
                              icon: const Icon(Icons.block_rounded,
                                  size: 19, color: RzColors.danger),
                              tooltip: 'Block',
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: ctx,
                                  builder: (dctx) => AlertDialog(
                                    backgroundColor: RzColors.backgroundElev,
                                    title: Text('Block ${u.username}?'),
                                    content: const Text(
                                        'They will leave this live and can no longer comment.'),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dctx, true),
                                        child: const Text('Block',
                                            style: TextStyle(
                                                color: RzColors.danger)),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok != true) return;
                                ref
                                    .read(liveRepoProvider)
                                    .blockViewer(widget.id, u.id);
                                ref
                                    .read(liveRoomProvider(widget.id).notifier)
                                    .refresh();
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  snackbar(context,
                                      '${u.username} blocked from this live');
                                }
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _LiveAction(
      {required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        margin: const EdgeInsets.only(left: 6),
        decoration: BoxDecoration(
          color: Colors.black38,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white24),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }
}

class _HostCtrl extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool danger;
  final VoidCallback onTap;

  const _HostCtrl({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: danger
                  ? RzColors.danger.withValues(alpha: 0.85)
                  : Colors.black38,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white24),
            ),
            child: Icon(icon,
                size: 19, color: danger ? Colors.white : Colors.white),
          ),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
