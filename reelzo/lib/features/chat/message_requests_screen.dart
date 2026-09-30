import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../providers/auth_providers.dart';
import '../../providers/chat_providers.dart';
import '../../widgets/app_avatar.dart';

/// Message requests — accept / decline.
class MessageRequestsScreen extends ConsumerWidget {
  const MessageRequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(messageRequestsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Message requests')),
      body: requests.isEmpty
          ? const Center(
              child: Text('No pending requests ✨',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 14,
                      color: RzColors.textSecondary)))
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 40),
              itemCount: requests.length,
              itemBuilder: (context, i) {
                final r = requests[i];
                final user =
                    ref.watch(userByIdProvider(r.participantIds.last));
                final last = r.lastMessage;
                return Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: RzColors.surface,
                    borderRadius: BorderRadius.circular(RzTheme.rLg),
                    border: Border.all(color: RzColors.stroke),
                  ),
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppAvatar(src: user.avatar, size: 46),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(user.username,
                                        style: const TextStyle(
                                            fontFamily:
                                                ReelzoTheme.fontFamily,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: RzColors.textPrimary)),
                                    if (user.verified) ...[
                                      const SizedBox(width: 4),
                                      const VerifiedBadge(size: 13),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(last.text,
                                    style: const TextStyle(
                                        fontFamily:
                                            ReelzoTheme.fontFamily,
                                        fontSize: 12.5,
                                        color: RzColors.textSecondary,
                                        height: 1.4)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                ref
                                    .read(chatRepoProvider)
                                    .declineRequest(r.id);
                                ref.read(chatListProvider.notifier).refresh();
                              },
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                    color: RzColors.stroke),
                                shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(100)),
                              ),
                              child: const Text('Decline',
                                  style: TextStyle(
                                      color: RzColors.textSecondary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () async {
                                await ref
                                    .read(chatRepoProvider)
                                    .acceptRequest(r.id);
                                ref
                                    .read(chatListProvider.notifier)
                                    .refresh();
                                if (context.mounted) {
                                  context.push('/chat/${r.id}');
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: RzColors.brandViolet,
                                shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(100)),
                              ),
                              child: const Text('Accept',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
