import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/router/app_router.dart' show snackbar;
import '../../core/utils/formatters.dart';
import '../../data/demo/demo_social.dart';
import '../../models/message_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/chat_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import '../../providers/feed_providers.dart';
import '../social/audio_rooms_screen.dart' show RzDemo;
import 'archived_chats_screen.dart';
import 'message_search_screen.dart';

/// DM inbox — search, pinned, unread badges, requests entry,
/// story-latest ring, swipe-less quick actions via long press.
class ChatListScreen extends ConsumerWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chats = ref.watch(chatListProvider);
    final requests = ref.watch(messageRequestsProvider);
    final me = ref.watch(meProvider);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Text(me.username,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: RzColors.textPrimary,
                    letterSpacing: -0.5)),
            const Icon(Icons.keyboard_arrow_down_rounded,
                color: RzColors.textSecondary),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.archive_outlined,
                size: 23, color: RzColors.textPrimary),
            tooltip: 'Archived chats',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const ArchivedChatsScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded,
                size: 26, color: RzColors.textPrimary),
            onPressed: () => _newMessage(context, ref),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: GestureDetector(
              // In-chat/inbox message search (local, instant).
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const MessageSearchScreen())),
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: RzColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: RzColors.stroke),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.search_rounded,
                        size: 19, color: RzColors.textTertiary),
                    SizedBox(width: 9),
                    Text('Search chats',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 13,
                            color: RzColors.textTertiary)),
                  ],
                ),
              ),
            ),
          ),

          // Notes / requests row
          if (requests.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: GestureDetector(
                onTap: () => context.push('/chats/requests'),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      RzColors.brandViolet.withValues(alpha: 0.14),
                      RzColors.brandPink.withValues(alpha: 0.10),
                    ]),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: RzColors.brandViolet.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.inbox_outlined,
                          size: 19, color: RzColors.accent),
                      const SizedBox(width: 10),
                      Text(
                        '${requests.length} message request${requests.length > 1 ? 's' : ''}',
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: RzColors.textPrimary)),
                      const Spacer(),
                      const Icon(Icons.chevron_right_rounded,
                          size: 19, color: RzColors.textTertiary),
                    ],
                  ),
                ),
              ),
            ),

          // Notes row — IG-style status bubbles above the inbox
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _YourNote(onTap: () => _addNote(context, ref)),
                for (final n in ref.watch(dmNotesProvider))
                  _NoteBubble(note: n),
              ],
            ),
          ),

          // Chat list
          Expanded(
            child: chats.isEmpty
                ? const EmptyState(
                    icon: Icons.mail_outline_rounded,
                    title: 'No chats yet',
                    subtitle: 'Start a conversation from a profile or the + button',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 100),
                    itemCount: chats.length,
                    itemBuilder: (context, i) {
                      final c = chats[i];
                      return _ChatTile(
                        conversation: c,
                        onOpen: () => context.push('/chat/${c.id}'),
                        onLongPress: () => _chatOptions(
                            context, ref, c.id, c.pinned, c.muted,
                            isGroup: c.isGroup),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _newMessage(BuildContext context, WidgetRef ref) {
    final users = ref.watch(suggestedUsersProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      isScrollControlled: true,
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
                child: Text('New message',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
              ),
              Expanded(
                child: ListView(
                  children: [
                    ListTile(
                      onTap: () {
                        Navigator.pop(ctx);
                        context.push('/group-create');
                      },
                      leading: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: RzColors.brandTint(0.3),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.group_add_rounded,
                            color: RzColors.accent, size: 22),
                      ),
                      title: const Text('Create a group',
                          style: TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: const Text(
                          'Chat together with up to 32 people'),
                    ),
                    for (final u in users.take(8))
                      ListTile(
                        onTap: () {
                          // Reuse the existing thread — never duplicate.
                          final id = ref
                              .read(chatRepoProvider)
                              .ensureDirectConversation(u.id);
                          Navigator.pop(ctx);
                          context.push('/chat/$id');
                        },
                        leading: AppAvatar(src: u.avatar, size: 44),
                        title: Text(u.username),
                        subtitle: Text(u.name),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _addNote(BuildContext context, WidgetRef ref) {
    final noteCtl = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Leave a note (24h)',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 4),
            const Text('Only people you follow back can see it',
                style: TextStyle(fontSize: 11, color: RzColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtl,
              autofocus: true,
              maxLength: 60,
              style: const TextStyle(color: RzColors.textPrimary),
              decoration: const InputDecoration(hintText: 'Share a thought…'),
            ),
            const SizedBox(height: 4),
            GestureDetector(
              onTap: () {
                ref.read(dmNotesProvider.notifier).add(noteCtl.text);
                noteCtl.dispose();
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Note shared for 24h ✨')));
              },
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: RzColors.brandGradient,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: const Text('Share note',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _chatOptions(
      BuildContext context, WidgetRef ref, String id, bool pinned, bool muted,
      {bool isGroup = false}) {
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
            if (isGroup)
              ListTile(
                leading: const Icon(Icons.groups_rounded),
                title: const Text('Group settings · add members'),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/group-info/$id');
                },
              ),
            ListTile(
              leading: const Icon(Icons.push_pin_outlined),
              title: Text(pinned ? 'Unpin chat' : 'Pin chat'),
              onTap: () {
                ref.read(chatListProvider.notifier).togglePin(id);
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: const Icon(Icons.notifications_off_outlined),
              title: Text(muted ? 'Unmute' : 'Mute notifications'),
              onTap: () {
                ref.read(chatListProvider.notifier).toggleMute(id);
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: const Text('Archive chat'),
              onTap: () async {
                Navigator.pop(ctx);
                await ref.read(chatRepoProvider).setArchived(id, true);
                ref.read(chatListProvider.notifier).refresh();
                if (context.mounted) {
                  snackbar(context, 'Chat archived — see the 📥 archive icon');
                }
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.delete_outline_rounded, color: RzColors.danger),
              title: const Text('Delete chat',
                  style: TextStyle(color: RzColors.danger)),
              onTap: () {
                ref.read(chatListProvider.notifier).delete(id);
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatTile extends ConsumerWidget {
  final Conversation conversation;
  final VoidCallback onOpen;
  final VoidCallback onLongPress;

  const _ChatTile({
    required this.conversation,
    required this.onOpen,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = conversation;
    final meId = ref.watch(meProvider).id;
    final other = c.isGroup
        ? null
        : ref.watch(userByIdProvider(c.participantIds
            .firstWhere((p) => p != meId, orElse: () => c.participantIds.first)));
    // Group avatar stack — two OTHER members (fallback-safe).
    final others = c.isGroup
        ? c.participantIds.where((p) => p != meId).toList()
        : <String>[];
    final last = c.lastMessage;
    // Muted threads never show an unread dot/bold (notifications off).
    final unread = c.muted ? 0 : c.unreadCount;

    String preview;
    switch (last.type) {
      case MessageType.voice:
        preview = '🎤 Voice message (${last.voiceSecs}s)';
      case MessageType.image:
        preview = '📷 Photo';
      case MessageType.sticker:
        preview = 'Sticker';
      case MessageType.gif:
        preview = 'GIF';
      case MessageType.share:
        final sm = last.media ?? '';
        if (sm.startsWith('reel:')) {
          preview = '🎬 Shared a reel';
        } else if (sm.startsWith('post:')) {
          preview = '📸 Shared a post';
        } else if (sm.isNotEmpty) {
          preview = '↩️ Story reply';
        } else {
          preview = 'Shared a post';
        }
      case MessageType.call:
        preview = '📞 Call';
      default:
        preview = last.text;
    }

    return GestureDetector(
      onTap: onOpen,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            c.isGroup
                ? Stack(
                    children: [
                      AppAvatar(
                          src: ref
                              .watch(userByIdProvider(others.isNotEmpty
                                  ? others.first
                                  : meId))
                              .avatar,
                          size: 54),
                      if (others.length > 1)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: AppAvatar(
                              src: ref
                                  .watch(userByIdProvider(others[1]))
                                  .avatar,
                              size: 26),
                        ),
                    ],
                  )
                : AppAvatar(
                    src: other!.avatar,
                    size: 54,
                    ring: true,
                    ringSeen: true,
                    online: other.isOnline,
                  ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.isGroup ? c.groupName : other!.username,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 14,
                              fontWeight: unread > 0
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: RzColors.textPrimary),
                        ),
                      ),
                      Text(RzFormatters.timeAgo(last.minutesAgo),
                          style: const TextStyle(
                              fontSize: 11, color: RzColors.textTertiary)),
                      if (c.muted) ...[
                        const SizedBox(width: 5),
                        const Icon(Icons.notifications_off_rounded,
                            size: 12, color: RzColors.textTertiary),
                      ],
                      if (c.pinned) ...[
                        const SizedBox(width: 5),
                        const Icon(Icons.push_pin_rounded,
                            size: 12, color: RzColors.textTertiary),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      // "You: " prefix only when the LAST message is MINE
                      // (was inverted — it showed on the peer's messages).
                      if (last.senderId == meId) ...[
                        const Text('You: ',
                            style: TextStyle(
                                fontSize: 12.5,
                                color: RzColors.textTertiary)),
                      ],
                      Expanded(
                        child: Text(
                          preview,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12.5,
                              color: unread > 0
                                  ? RzColors.textPrimary
                                  : RzColors.textSecondary),
                        ),
                      ),
                      if (unread > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            gradient: RzColors.brandGradient,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Your note" bubble — create button style.
class _YourNote extends StatelessWidget {
  final VoidCallback onTap;
  const _YourNote({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                const AppAvatar(src: 'assets/demo/avatars/user_01.png', size: 56),
                Positioned(
                  right: -3,
                  bottom: -1,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                        gradient: RzColors.brandGradient,
                        shape: BoxShape.circle),
                    child: const Icon(Icons.add_rounded,
                        size: 11, color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text('Your note',
                style: TextStyle(fontSize: 10, color: RzColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

/// A friend's DM note — avatar + speech bubble above. Tap → open their
/// existing thread (or create one); long-press → remove the note.
class _NoteBubble extends ConsumerWidget {
  final DmNote note;
  const _NoteBubble({required this.note});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      onLongPress: () =>
          ref.read(dmNotesProvider.notifier).removeByUser(note.userId),
      onTap: () {
        // Resolve the friend's REAL conversation (fixed crash: was '/chat/c1').
        final id = ref
            .read(chatRepoProvider)
            .ensureDirectConversation(note.userId);
        context.push('/chat/$id');
      },
      child: SizedBox(
        width: 84,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  left: 4,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 66),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: RzColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Text(note.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 8.5,
                            height: 1.25,
                            color: RzColors.textPrimary)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 34),
                  child: AppAvatar(
                      src: RzDemo.avatar(note.userId), size: 56, ring: true),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('${RzFormatters.timeAgo(note.minutesAgo)}',
                style:
                    const TextStyle(fontSize: 9, color: RzColors.textTertiary)),
          ],
        ),
      ),
    );
  }
}
