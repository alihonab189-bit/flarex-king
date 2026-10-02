import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../providers/auth_providers.dart';
import '../../providers/chat_providers.dart';
import '../../providers/stories_providers.dart';
import '../../models/story_model.dart';
import '../../widgets/app_avatar.dart';
import '../../core/router/app_router.dart';

/// What is being shared.
class SharedItem {
  final String kind; // 'post' | 'reel' | 'profile'
  final String id;
  final String caption;
  final String? media; // cover / first media for story reshares

  const SharedItem({
    required this.kind,
    required this.id,
    this.caption = '',
    this.media,
  });

  String get url => switch (kind) {
        'reel' => 'https://flarex.app/r/$id',
        'post' => 'https://flarex.app/p/$id',
        _ => 'https://flarex.app/u/$id',
      };

  String get shareText => switch (kind) {
        'reel' => '🎬 Watch this reel on FLAREX KING!${caption.isEmpty ? '' : ' "$caption"'} $url',
        'post' => '📸 Check out this post on FLAREX KING!${caption.isEmpty ? '' : ' "$caption"'} $url',
        _ => '👤 Follow me on FLAREX KING! $url',
      };
}

/// Instagram-style share flow:
///  1. share button → friends list opens instantly
///  2. select friend(s) → tap Done → link lands in their chat(s)
///  3. extras: Add to your story · WhatsApp · Copy link · system share
///
/// Returns `true` when a REAL share happened (sent / copied / linked out) —
/// callers use this to count the share.
Future<bool> openShareSheet(BuildContext context, SharedItem item) async {
  final shared = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: RzColors.backgroundElev,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
    ),
    builder: (_) => _ShareSheet(item: item),
  );
  return shared ?? false;
}

class _ShareSheet extends ConsumerStatefulWidget {
  final SharedItem item;

  const _ShareSheet({required this.item});

  @override
  ConsumerState<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends ConsumerState<_ShareSheet> {
  final _search = TextEditingController();
  final _selected = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _sendToSelected() {
    if (_selected.isEmpty) return;
    for (final uid in _selected) {
      final convId = ref.read(chatRepoProvider).ensureDirectConversation(uid);
      // The REEL/POST itself lands in the chat as an inline media card —
      // no bare link (tap opens the real thing in-app).
      ref.read(conversationProvider(convId).notifier).sendShare(
            kind: widget.item.kind,
            targetId: widget.item.id,
            caption: widget.item.caption,
            cover: widget.item.media,
          );
    }
    final count = _selected.length;
    Navigator.pop(context, true); // real share → caller counts it
    snackbar(
      context,
      count == 1
          ? 'Sent to @${DemoData.I.userById(_selected.first).username} ✅'
          : 'Sent to $count friends ✅',
    );
  }

  Future<void> _addToStory() async {
    final src = widget.item.media;
    if (src == null) {
      snackbar(context, 'Nothing to reshare here', error: true);
      return;
    }
    // Attribution: the story text carries the link back to the original.
    await ref.read(storiesRepoProvider).addStory(
          StoryItem(
            id: 'st_${DateTime.now().millisecondsSinceEpoch}',
            type: StoryType.photo,
            media: src,
            text: 'Shared a ${widget.item.kind} 📌\n${widget.item.url}',
            minutesAgo: 0,
          ),
        );
    ref.read(storyTrayProvider.notifier).refresh();
    if (mounted) {
      Navigator.pop(context, true);
      snackbar(context, 'Added to your story — disappears in 24h ✨');
    }
  }

  Future<void> _shareWhatsApp() async {
    final uri = Uri.parse(
        'https://wa.me/?text=${Uri.encodeComponent(widget.item.shareText)}');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        snackbar(context, 'WhatsApp not available — opening share options');
        await Share.share(widget.item.shareText);
      }
    } catch (_) {
      if (mounted) {
        // Fallback to the system share sheet — WhatsApp is one tap away.
        await Share.share(widget.item.shareText);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider);
    final usersVersion = ref.watch(usersVersionProvider); // reactive follows
    final q = _search.text.trim().toLowerCase();
    final friends = DemoData.I.users
        .where((u) => u.id != me.id)
        .where((u) =>
            q.isEmpty ||
            u.username.toLowerCase().contains(q) ||
            u.name.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => b.isFollowing == a.isFollowing
          ? a.username.compareTo(b.username)
          : (b.isFollowing ? 1 : 0) - (a.isFollowing ? 1 : 0));
    // ignore: unused_local_variable
    final _ = usersVersion;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.82,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 12, 0),
            child: Row(
              children: [
                const Text('Share',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const Spacer(),
                TextButton(
                  onPressed: _selected.isEmpty ? null : _sendToSelected,
                  child: Text(
                    _selected.isEmpty ? 'Done' : 'Done (${_selected.length})',
                    style: TextStyle(
                      color: _selected.isEmpty
                          ? RzColors.textTertiary
                          : RzColors.accent,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Search
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(
                  color: RzColors.textPrimary, fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Search friends',
                prefixIcon: const Icon(Icons.search_rounded,
                    color: RzColors.textTertiary, size: 20),
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                filled: true,
                fillColor: RzColors.surfaceHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          // Quick actions
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Row(
              children: [
                _QuickAction(
                  icon: Icons.add_circle_outline_rounded,
                  label: 'Add to\nstory',
                  onTap: _addToStory,
                ),
                _QuickAction(
                  icon: Icons.chat_rounded,
                  label: 'WhatsApp',
                  onTap: _shareWhatsApp,
                ),
                _QuickAction(
                  icon: Icons.link_rounded,
                  label: 'Copy link',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: widget.item.url));
                    Navigator.pop(context, true);
                    snackbar(context, 'Link copied 🔗');
                  },
                ),
                _QuickAction(
                  icon: Icons.ios_share_rounded,
                  label: 'More apps',
                  onTap: () async {
                    Navigator.pop(context, true);
                    // REAL system share sheet (any installed app).
                    await Share.share(widget.item.shareText);
                  },
                ),
              ],
            ),
          ),
          const Divider(color: RzColors.stroke, height: 20),
          // Friends list
          Expanded(
            child: friends.isEmpty
                ? const Center(
                    child: Text('No friends found',
                        style: TextStyle(color: RzColors.textSecondary)))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: friends.length,
                    itemBuilder: (context, i) {
                      final u = friends[i];
                      final sel = _selected.contains(u.id);
                      return ListTile(
                        onTap: () => setState(() {
                          sel ? _selected.remove(u.id) : _selected.add(u.id);
                        }),
                        leading: AppAvatar(
                            src: u.avatar, size: 46, online: u.isOnline),
                        title: Text(u.username,
                            style: const TextStyle(
                                color: RzColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5)),
                        subtitle: Text(u.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: RzColors.textTertiary,
                                fontSize: 11.5)),
                        trailing: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: sel
                                ? RzColors.brandGradient
                                : null,
                            border: sel
                                ? null
                                : Border.all(color: RzColors.stroke, width: 1.6),
                          ),
                          child: sel
                              ? const Icon(Icons.check_rounded,
                                  size: 16, color: Colors.white)
                              : null,
                        ),
                      );
                    },
                  ),
          ),
          // Bottom send bar (above system nav)
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: RzColors.stroke)),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: GestureDetector(
                  onTap: _selected.isEmpty ? null : _sendToSelected,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: _selected.isEmpty
                          ? const LinearGradient(
                              colors: [Color(0xFF3A3350), Color(0xFF2A2440)])
                          : RzColors.brandGradient,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _selected.isEmpty
                          ? 'Select friends to send'
                          : 'Send to ${_selected.length} friend${_selected.length == 1 ? '' : 's'}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickAction(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: RzColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: RzColors.stroke),
              ),
              child: Icon(icon, color: RzColors.accent, size: 21),
            ),
            const SizedBox(height: 6),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(
                    color: RzColors.textSecondary,
                    fontSize: 9.5,
                    height: 1.15)),
          ],
        ),
      ),
    );
  }
}