import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';

/// In-chat/inbox message search — local, instant results as you type.
/// Tapping a hit opens that conversation (same route as the inbox list).
class MessageSearchScreen extends ConsumerStatefulWidget {
  const MessageSearchScreen({super.key});

  @override
  ConsumerState<MessageSearchScreen> createState() =>
      _MessageSearchScreenState();
}

class _MessageSearchScreenState extends ConsumerState<MessageSearchScreen> {
  final _query = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final meId = ref.watch(meProvider).id;
    final hits = _q.trim().isEmpty
        ? const <Map<String, dynamic>>[]
        : ref.read(chatRepoProvider).searchMessages(_q);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 14),
          child: TextField(
            controller: _query,
            autofocus: true,
            onChanged: (v) => setState(() => _q = v),
            style: const TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 14,
                color: RzColors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Search messages',
              hintStyle: const TextStyle(
                  fontSize: 13.5, color: RzColors.textTertiary),
              isDense: true,
              filled: true,
              fillColor: RzColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(100),
                borderSide: const BorderSide(color: RzColors.stroke),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(100),
                borderSide: const BorderSide(color: RzColors.stroke),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              suffixIcon: _q.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded,
                          size: 17, color: RzColors.textTertiary),
                      onPressed: () {
                        _query.clear();
                        setState(() => _q = '');
                      },
                    ),
            ),
          ),
        ),
      ),
      body: _q.trim().isEmpty
          ? const Center(
              child: Text('Search across all your chats 🔍',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13,
                      color: RzColors.textTertiary)))
          : hits.isEmpty
              ? const Center(
                  child: Text('No messages found',
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13,
                          color: RzColors.textTertiary)))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 40),
                  itemCount: hits.length,
                  itemBuilder: (context, i) {
                    final hit = hits[i];
                    final senderId = hit['senderId'] as String;
                    final sender = ref.watch(userByIdProvider(senderId));
                    final byMe = senderId == meId;
                    return ListTile(
                      onTap: () =>
                          context.push('/chat/${hit['convId'] as String}'),
                      leading: AppAvatar(src: sender.avatar, size: 42),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text('${hit['title']}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontFamily: ReelzoTheme.fontFamily,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: RzColors.textPrimary)),
                          ),
                          Text(
                              RzFormatters.timeAgo(
                                  hit['minutesAgo'] as int? ?? 0),
                              style: const TextStyle(
                                  fontSize: 10.5,
                                  color: RzColors.textTertiary)),
                        ],
                      ),
                      subtitle: Text(
                        '${byMe ? 'You' : sender.username}: ${hit['text']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5,
                            color: RzColors.textSecondary,
                            height: 1.35),
                      ),
                    );
                  },
                ),
    );
  }
}
