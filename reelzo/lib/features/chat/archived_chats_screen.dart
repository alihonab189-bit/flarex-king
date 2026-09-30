import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/router/app_router.dart' show snackbar;
import '../../core/utils/formatters.dart';
import '../../models/message_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/chat_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/common.dart';
import '../../widgets/rz_media.dart';

/// Archived chats — threads hidden from the main inbox. Tap to open,
/// unarchive button restores them to the inbox (real setArchived(false)).
class ArchivedChatsScreen extends ConsumerWidget {
  const ArchivedChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final archived = ref.watch(archivedChatsProvider);
    final meId = ref.watch(meProvider).id;

    return Scaffold(
      appBar: AppBar(title: const Text('Archived chats')),
      body: archived.isEmpty
          ? const EmptyState(
              icon: Icons.archive_outlined,
              title: 'No archived chats',
              subtitle:
                  'Long-press a chat in the inbox and choose Archive — it lives here, only you can see it',
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 40),
              itemCount: archived.length,
              itemBuilder: (context, i) {
                final c = archived[i];
                final peerId = c.isGroup
                    ? ''
                    : c.participantIds.firstWhere(
                        (p) => p != meId,
                        orElse: () => c.participantIds.first,
                      );
                final peer =
                    peerId.isEmpty ? null : ref.watch(userByIdProvider(peerId));
                final last = c.lastMessage;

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
                    preview = 'Shared a post';
                  case MessageType.call:
                    preview = '📞 Call';
                  default:
                    preview = last.text;
                }

                return GestureDetector(
                  onTap: () => context.push('/chat/${c.id}'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        c.isGroup
                            ? Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  gradient: RzColors.brandTint(0.3),
                                  shape: BoxShape.circle,
                                ),
                                child: c.groupAvatar.isNotEmpty
                                    ? ClipOval(
                                        child: RzMediaImage(
                                            src: c.groupAvatar,
                                            width: 54,
                                            height: 54,
                                            fit: BoxFit.cover),
                                      )
                                    : const Icon(Icons.group_rounded,
                                        color: RzColors.accent, size: 24),
                              )
                            : AppAvatar(
                                src: peer?.avatar ?? '', size: 54, ring: true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      c.isGroup
                                          ? (c.groupName.isEmpty
                                              ? 'Group'
                                              : c.groupName)
                                          : (peer?.username ?? 'Unknown'),
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontFamily: ReelzoTheme.fontFamily,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: RzColors.textPrimary),
                                    ),
                                  ),
                                  Text(
                                      RzFormatters.timeAgo(last.minutesAgo),
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: RzColors.textTertiary)),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  if (last.senderId == meId) ...[
                                    const Text('You: ',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            color: RzColors.textTertiary)),
                                  ],
                                  Expanded(
                                    child: Text(preview,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            color: RzColors.textSecondary)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        // Unarchive — back to the main inbox.
                        IconButton(
                          tooltip: 'Unarchive',
                          icon: const Icon(Icons.unarchive_rounded,
                              size: 21, color: RzColors.success),
                          onPressed: () async {
                            await ref
                                .read(chatRepoProvider)
                                .setArchived(c.id, false);
                            ref.read(chatListProvider.notifier).refresh();
                            if (context.mounted) {
                              snackbar(context, 'Chat restored to inbox ✨');
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
