import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import 'settings_hub_screen.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/reelzo_theme.dart';

/// Privacy — private account, comments/mentions/tags controls,
/// hidden words (persisted list), story resharing, activity status.
class PrivacySettingsScreen extends ConsumerStatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  ConsumerState<PrivacySettingsScreen> createState() =>
      _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends ConsumerState<PrivacySettingsScreen> {
  static const _hiddenWordsKey = 's_hiddenWordsList';

  @override
  void initState() {
    super.initState();
    _restoreHiddenWords();
    _restoreReportsOnce();
  }

  /// Preload the persisted hidden-words list into [hiddenWordsProvider].
  Future<void> _restoreHiddenWords() async {
    try {
      final p = await SharedPreferences.getInstance();
      final list = p.getStringList(_hiddenWordsKey);
      if (list != null && mounted) {
        ref.read(hiddenWordsProvider.notifier).state = list;
      }
    } catch (_) {}
  }

  Future<void> _persistHiddenWords(List<String> words) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_hiddenWordsKey, words);
    } catch (_) {}
  }

  /// Reports live across restarts — restore once if the session is empty.
  Future<void> _restoreReportsOnce() async {
    if (ref.read(reportsProvider).isNotEmpty) return;
    await ref.read(socialRepoProvider).restoreReports();
  }

  void _updateHiddenWords(List<String> words) {
    ref.read(hiddenWordsProvider.notifier).state = words;
    _persistHiddenWords(words);
  }

  void _hiddenWordsSheet(BuildContext context, WidgetRef ref) {
    final ctl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: RzColors.backgroundElev,
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          // Watched → add/remove reflects instantly; every change persists.
          final words = sheetRef.watch(hiddenWordsProvider);
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
                left: 18, right: 18, top: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Hidden words',
                    style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 10),
                if (words.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No hidden words yet',
                        style: TextStyle(
                            fontSize: 12.5, color: RzColors.textSecondary)),
                  ),
                ...words.map((w) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(w),
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          sheetRef.read(hiddenWordsProvider.notifier).state =
                              words.where((x) => x != w).toList();
                          _persistHiddenWords(
                              sheetRef.read(hiddenWordsProvider));
                        },
                      ),
                    )),
                const SizedBox(height: 6),
                TextField(
                  controller: ctl,
                  decoration: const InputDecoration(
                      hintText: 'Add a word or phrase…'),
                  onSubmitted: (v) {
                    final word = v.trim().toLowerCase();
                    if (word.isNotEmpty && !words.contains(word)) {
                      _updateHiddenWords([...words, word]);
                      ctl.clear();
                    }
                  },
                ),
                const SizedBox(height: 20),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Undo goes through the SocialRepository so the sets stay persisted AND
  /// reactive (usersVersion bump + rz_privacy_sets prefs) — never mutated
  /// directly from the UI.
  void _undo(String title, String id) {
    final social = ref.read(socialRepoProvider);
    switch (title) {
      case 'Blocked':
        social.unblock(id);
      case 'Restricted':
        social.unrestrict(id);
      default:
        social.unmute(id);
    }
    snackbar(context, 'Undone — @$id restored');
  }

  void _listSheet(
      BuildContext context, String title, List<String> ids, WidgetRef ref) {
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
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text('$title accounts',
                  style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
            ),
            if (ids.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('None yet',
                    style: TextStyle(color: RzColors.textSecondary)),
              )
            else
              ...ids.map((id) {
                final u = ref.watch(userByIdProvider(id));
                return ListTile(
                  leading: AppAvatar(src: u.avatar, size: 40),
                  title: Text(u.username),
                  subtitle: Text(u.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: TextButton(
                    onPressed: () {
                      _undo(title, id);
                      Navigator.pop(ctx);
                    },
                    child: const Text('Undo',
                        style: TextStyle(color: RzColors.accent)),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final blocked = ref.watch(blockedUsersProvider);
    final restricted = ref.watch(restrictedUsersProvider);
    final muted = ref.watch(mutedUsersProvider);
    final hiddenCount = ref.watch(hiddenWordsProvider).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          SwitchTile(
            icon: Icons.lock_outline_rounded,
            label: 'Private account',
            value: s.privateAccount,
            onChanged: (v) async {
              await ref.read(sessionProvider.notifier).setPrivate(v);
              ref.read(settingsProvider.notifier).setPrivateAccount(v);
            },
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Text(
              'Only approved followers can see your posts, reels and stories.',
              style: TextStyle(fontSize: 11.5, color: RzColors.textTertiary, height: 1.5),
            ),
          ),

          _Group('Interactions'),
          _PickerTile(
            icon: Icons.chat_bubble_outline_rounded,
            label: 'Comments',
            value: s.commentControl,
            options: const ['everyone', 'followers', 'off'],
            onChange: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(commentControl: v)),
          ),
          _PickerTile(
            icon: Icons.alternate_email_rounded,
            label: 'Mentions',
            value: s.mentionControl,
            options: const ['everyone', 'peopleYouFollow', 'off'],
            onChange: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(mentionControl: v)),
          ),
          SwitchTile(
            icon: Icons.local_offer_outlined,
            label: 'Allow tags from others',
            value: s.allowTagging,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(allowTagging: v)),
          ),
          SwitchTile(
            icon: Icons.all_inclusive_rounded,
            label: 'Allow story resharing',
            value: s.allowStoryReshares,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(allowStoryReshares: v)),
          ),
          SwitchTile(
            icon: Icons.visibility_outlined,
            label: 'Show activity status',
            value: s.showActivityStatus,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(showActivityStatus: v)),
          ),

          _Group('Hidden words'),
          SwitchTile(
            icon: Icons.hide_source_outlined,
            label: 'Hide comments with hidden words',
            value: s.hiddenWords,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(hiddenWords: v)),
          ),
          // Honest enforcement note — reflects the ACTUAL master toggle.
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Text(
              s.hiddenWords
                  ? 'On — comments containing your $hiddenCount hidden '
                      'word${hiddenCount == 1 ? '' : 's'} are hidden from your '
                      'posts, unless the comment is yours.'
                  : 'Off — nothing is filtered right now. Turn the toggle on '
                      'to start hiding comments that match your list.',
              style: const TextStyle(
                  fontSize: 11.5, color: RzColors.textTertiary, height: 1.5),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.edit_note_rounded, size: 22),
            title: const Text('Manage hidden words'),
            subtitle: Text('$hiddenCount words saved on this device'),
            onTap: () => _hiddenWordsSheet(context, ref),
          ),
          SwitchTile(
            icon: Icons.warning_amber_rounded,
            label: 'Show sensitive content',
            value: s.sensitiveContent,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .update((s) => s.copyWith(sensitiveContent: v)),
          ),

          _Group('Connections'),
          ListTile(
            leading: const Icon(Icons.block_rounded, size: 22),
            title: const Text('Blocked accounts'),
            subtitle: Text('${blocked.length} blocked'),
            onTap: () => _listSheet(context, 'Blocked', blocked.toList(), ref),
          ),
          ListTile(
            leading: const Icon(Icons.person_off_outlined, size: 22),
            title: const Text('Restricted accounts'),
            subtitle: Text('${restricted.length} restricted'),
            onTap: () =>
                _listSheet(context, 'Restricted', restricted.toList(), ref),
          ),
          ListTile(
            leading: const Icon(Icons.notifications_off_outlined, size: 22),
            title: const Text('Muted accounts'),
            subtitle: Text('${muted.length} muted'),
            onTap: () => _listSheet(context, 'Muted', muted.toList(), ref),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final String label;
  const _Group(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
      child: Text(label.toUpperCase(),
          style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: RzColors.textTertiary)),
    );
  }
}

class _PickerTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChange;

  const _PickerTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.options,
    required this.onChange,
  });

  String get _pretty => switch (value) {
        'everyone' => 'Everyone',
        'followers' => 'Followers',
        'peopleYouFollow' => 'People you follow',
        'off' => 'Off',
        _ => value,
      };

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, size: 22, color: RzColors.textPrimary),
      title: Text(label),
      trailing: Text('$_pretty ▾',
          style: const TextStyle(
              fontSize: 12.5,
              color: RzColors.textSecondary,
              fontWeight: FontWeight.w600)),
      onTap: () {
        showModalBottomSheet(
          context: context,
          backgroundColor: RzColors.backgroundElev,
          shape: const RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
          ),
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final o in options)
                  ListTile(
                    title: Text(switch (o) {
                      'everyone' => 'Everyone',
                      'followers' => 'Followers',
                      'peopleYouFollow' => 'People you follow',
                      _ => 'Off',
                    }),
                    trailing: o == value
                        ? const Icon(Icons.check_rounded,
                            color: RzColors.accent, size: 20)
                        : null,
                    onTap: () {
                      onChange(o);
                      Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
