import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/demo/demo_data.dart';
import '../../models/message_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../providers/chat_providers.dart';
import '../../providers/feed_providers.dart';
import '../../core/utils/media_picker.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/rz_media.dart';
import '../../widgets/rz_video_player.dart';
import '../../core/router/app_router.dart';

/// Create group chat — REAL group: avatar photo, name, multi-select
/// members. Lands in the inbox immediately and persists.
class GroupCreateScreen extends ConsumerStatefulWidget {
  const GroupCreateScreen({super.key});

  @override
  ConsumerState<GroupCreateScreen> createState() => _GroupCreateScreenState();
}

class _GroupCreateScreenState extends ConsumerState<GroupCreateScreen> {
  final _name = TextEditingController();
  final Set<String> picked = {};
  String? _avatar; // real picked group photo

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final pick = await RzMediaPicker.pickWithSheet(context);
    if (pick != null && !pick.isVideo) {
      setState(() => _avatar = pick.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(suggestedUsersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('New group'),
        actions: [
          TextButton(
            onPressed: picked.isEmpty
                ? null
                : () async {
                    // REAL group creation — lands in the inbox immediately.
                    final conv = await ref.read(chatRepoProvider).createConversation(
                          [ref.read(meProvider).id, ...picked],
                          isGroup: true,
                          groupName: _name.text.trim().isEmpty
                              ? 'New group'
                              : _name.text.trim(),
                          groupAvatar: _avatar ?? '',
                        );
                    ref.read(chatListProvider.notifier).refresh();
                    if (context.mounted) {
                      context.pop();
                      context.push('/group-info/${conv.id}');
                      snackbar(context,
                          'Group created with ${picked.length + 1} members 💬');
                    }
                  },
            child: Text('Create',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: picked.isEmpty
                        ? RzColors.textTertiary
                        : RzColors.accent)),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _pickAvatar,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _avatar != null
                          ? CircleAvatar(
                              radius: 27,
                              backgroundColor: RzColors.surfaceHigh,
                              child: ClipOval(
                                child: RzMediaImage(
                                    src: _avatar!,
                                    width: 54,
                                    height: 54,
                                    fit: BoxFit.cover),
                              ),
                            )
                          : CircleAvatar(
                              radius: 27,
                              backgroundColor: RzColors.surfaceHigh,
                              child: const Icon(Icons.group_rounded,
                                  color: RzColors.textTertiary, size: 26),
                            ),
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                              gradient: RzColors.brandGradient,
                              shape: BoxShape.circle),
                          child: const Icon(Icons.add_a_photo_rounded,
                              size: 11, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: TextField(
                    controller: _name,
                    style: const TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: RzColors.textPrimary),
                    decoration: const InputDecoration(
                        hintText: 'Group name (e.g. FLAREX KING Gang)'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Text(
                'ADD MEMBERS · ${picked.length + 1} selected (incl. you)',
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: RzColors.textTertiary)),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 40),
              itemCount: people.length,
              itemBuilder: (_, i) {
                final u = people[i];
                final on = picked.contains(u.id);
                return ListTile(
                  onTap: () => setState(() {
                    on ? picked.remove(u.id) : picked.add(u.id);
                  }),
                  leading: AppAvatar(src: u.avatar, size: 44, online: u.isOnline),
                  title: Text(u.username,
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: RzColors.textPrimary)),
                  subtitle: Text(u.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5)),
                  trailing: AnimatedContainer(
                    duration: RzTheme.fast,
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      gradient: on ? RzColors.brandGradient : null,
                      color: on ? null : Colors.transparent,
                      shape: BoxShape.circle,
                      border: on
                          ? null
                          : Border.all(
                              color: RzColors.textTertiary, width: 1.6),
                    ),
                    child: on
                        ? const Icon(Icons.check_rounded,
                            size: 15, color: Colors.white)
                        : null,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Group info / settings — REAL data: live conversation, avatar, admin
/// badge, add members, rename, copyable invite link, media grid,
/// mute toggle, leave group.
class GroupInfoScreen extends ConsumerWidget {
  final String id;

  const GroupInfoScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(conversationProvider(id));
    final meId = ref.watch(meProvider).id;
    final members = c.participantIds
        .map((pid) => ref.watch(userByIdProvider(pid)))
        .toList();
    final media = c.messages
        .where((m) => (m.type == MessageType.image ||
                m.type == MessageType.video) &&
            (m.media ?? '').isNotEmpty)
        .toList();
    final isMuted = c.muted;
    // Admin = group creator OR promoted via adminIds (Make admin).
    final isAdmin =
        c.adminId == meId || c.adminIds.contains(meId);

    return Scaffold(
      appBar: AppBar(title: const Text('Group info')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const SizedBox(height: 10),
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => _changeAvatar(context, ref, c),
                  child: Stack(
                    children: [
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          gradient: RzColors.brandTint(0.5),
                          shape: BoxShape.circle,
                        ),
                        child: c.groupAvatar.isNotEmpty
                            ? ClipOval(
                                child: RzMediaImage(
                                    src: c.groupAvatar,
                                    width: 84,
                                    height: 84,
                                    fit: BoxFit.cover),
                              )
                            : const Icon(Icons.group_rounded,
                                color: Colors.white, size: 38),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                              gradient: RzColors.brandGradient,
                              shape: BoxShape.circle),
                          child: const Icon(Icons.edit_rounded,
                              size: 11, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => _rename(context, ref, c),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c.groupName.isEmpty ? 'Group' : c.groupName,
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: RzColors.textPrimary)),
                      const SizedBox(width: 6),
                      const Icon(Icons.edit_rounded,
                          size: 15, color: RzColors.textTertiary),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Text('${members.length} members',
                    style: const TextStyle(
                        fontSize: 12, color: RzColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Quick actions
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _Quick(
                  icon: Icons.person_add_rounded,
                  label: 'Add',
                  onTap: () => _addMembers(context, ref, c),
                ),
                const SizedBox(width: 10),
                _Quick(
                  icon: isMuted
                      ? Icons.notifications_off_rounded
                      : Icons.notifications_none_rounded,
                  label: isMuted ? 'Unmute' : 'Mute',
                  onTap: () {
                    ref.read(chatListProvider.notifier).toggleMute(c.id);
                    snackbar(context, isMuted ? 'Unmuted 🔔' : 'Muted 🔕');
                  },
                ),
                const SizedBox(width: 10),
                _Quick(
                  icon: Icons.link_rounded,
                  label: 'Invite',
                  onTap: () {
                    // REAL invite — native share sheet, link also copied.
                    final link = 'https://flarex.app/g/${c.id}';
                    Clipboard.setData(ClipboardData(text: link));
                    Share.share(
                        'Join our FLAREX KING group "${c.groupName.isEmpty ? 'Group' : c.groupName}"! 🔗 $link');
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(color: RzColors.stroke),

          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
            child: Text('MEMBERS · ${members.length}',
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: RzColors.textTertiary)),
          ),
          for (var i = 0; i < members.length; i++)
            ListTile(
              onTap: () => context.push('/user/${members[i].id}'),
              leading: AppAvatar(
                  src: members[i].avatar,
                  size: 42,
                  online: members[i].isOnline),
              title: Row(
                children: [
                  Flexible(
                    child: Text(members[i].username,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: RzColors.textPrimary)),
                  ),
                  if (members[i].verified) ...[
                    const SizedBox(width: 5),
                    const VerifiedBadge(size: 13),
                  ],
                  // ADMIN chip — creator OR promoted admin.
                  if (members[i].id == c.adminId ||
                      c.adminIds.contains(members[i].id)) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: RzColors.brandAmber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('ADMIN',
                          style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: RzColors.brandAmber)),
                    ),
                  ],
                  if (members[i].id == meId) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: RzColors.brandViolet.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('YOU',
                          style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: RzColors.accent)),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                  members[i].isOnline
                      ? 'online'
                      : 'last seen recently',
                  style: TextStyle(
                      fontSize: 11,
                      color: members[i].isOnline
                          ? RzColors.online
                          : RzColors.textTertiary)),
              trailing: (isAdmin && members[i].id != meId)
                  ? IconButton(
                      icon: const Icon(Icons.more_horiz_rounded,
                          size: 20, color: RzColors.textSecondary),
                      tooltip: 'Member actions',
                      onPressed: () => _memberActions(
                          context, ref, c, members[i]),
                    )
                  : const Icon(Icons.chevron_right_rounded,
                      size: 19, color: RzColors.textTertiary),
            ),
          const Divider(color: RzColors.stroke),

          // Media grid — the ACTUAL photos/videos sent in this group.
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
            child: Text('MEDIA · ${media.length}',
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: RzColors.textTertiary)),
          ),
          if (media.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: Text('No photos or videos shared yet',
                  style: TextStyle(fontSize: 12, color: RzColors.textTertiary)),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: media.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                ),
                itemBuilder: (_, i) {
                  final m = media[i];
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: m.type == MessageType.video
                        ? RzVideoPlayer(
                            src: m.media!,
                            active: false,
                            loop: false,
                            cover: Container(
                                color: RzColors.surfaceHigh,
                                child: const Icon(Icons.play_arrow_rounded,
                                    color: Colors.white70)),
                          )
                        : RzMediaImage(src: m.media!, fit: BoxFit.cover),
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          const Divider(color: RzColors.stroke),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: RzColors.danger),
            title: const Text('Leave group',
                style: TextStyle(color: RzColors.danger)),
            onTap: () {
              // REAL leave — drops ME from participants, not the thread.
              ref.read(chatRepoProvider).leaveGroup(c.id);
              ref.read(chatListProvider.notifier).refresh();
              context.pop();
              snackbar(context, 'You left the group');
            },
          ),
        ],
      ),
    );
  }

  /// Admin powers — remove a member / promote to admin.
  void _memberActions(
      BuildContext context, WidgetRef ref, Conversation c, RzUser member) {
    final memberIsAdmin =
        c.adminId == member.id || c.adminIds.contains(member.id);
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
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Row(
                children: [
                  AppAvatar(src: member.avatar, size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(member.username,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: RzColors.textPrimary)),
                  ),
                ],
              ),
            ),
            const Divider(color: RzColors.stroke, height: 1),
            if (!memberIsAdmin)
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: const Text('Make admin'),
                subtitle: const Text('Can remove members and manage the group',
                    style: TextStyle(fontSize: 11)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref.read(chatRepoProvider).addAdmin(c.id, member.id);
                  ref.read(chatListProvider.notifier).refresh();
                  if (context.mounted) {
                    snackbar(context, '${member.username} is now an admin 🛡️');
                  }
                },
              ),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined,
                  color: RzColors.danger),
              title: const Text('Remove from group',
                  style: TextStyle(color: RzColors.danger)),
              onTap: () async {
                Navigator.pop(ctx);
                await ref.read(chatRepoProvider).removeMember(c.id, member.id);
                // System note inside the thread — honest audit trail.
                await ref.read(chatRepoProvider).sendMessage(
                      c.id,
                      Message(
                        id: '',
                        senderId: DemoData.I.currentUserId,
                        type: MessageType.text,
                        text: '${member.username} was removed by admin',
                      ),
                      DisappearAfter.off,
                    );
                ref.read(chatListProvider.notifier).refresh();
                if (context.mounted) {
                  snackbar(context, '${member.username} removed from group');
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeAvatar(
      BuildContext context, WidgetRef ref, Conversation c) async {
    final pick = await RzMediaPicker.pickWithSheet(context);
    if (pick != null && !pick.isVideo) {
      await ref
          .read(chatRepoProvider)
          .updateGroup(c.id, groupAvatar: pick.path);
      snackbar(context, 'Group photo updated 📸');
    }
  }

  Future<void> _rename(
      BuildContext context, WidgetRef ref, Conversation c) async {
    final ctl = TextEditingController(text: c.groupName);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: RzColors.backgroundElev,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Rename group',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          style: const TextStyle(color: RzColors.textPrimary),
          decoration:
              const InputDecoration(hintText: 'Group name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
              child: const Text('Save',
                  style: TextStyle(
                      color: RzColors.accent,
                      fontWeight: FontWeight.w800))),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await ref.read(chatRepoProvider).updateGroup(c.id, groupName: name);
      snackbar(context, 'Group renamed ✅');
    }
  }

  Future<void> _addMembers(
      BuildContext context, WidgetRef ref, Conversation c) async {
    // Candidates: everyone NOT already in the group.
    final candidates = DemoData.I.users
        .where((u) => !c.participantIds.contains(u.id))
        .take(20)
        .toList();
    final picked = <String>{};
    await showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.7,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Text('Add members',
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: RzColors.textPrimary)),
                      const Spacer(),
                      TextButton(
                        onPressed: picked.isEmpty
                            ? null
                            : () => Navigator.pop(ctx),
                        child: Text('Add (${picked.length})',
                            style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: picked.isEmpty
                                    ? RzColors.textTertiary
                                    : RzColors.accent)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: candidates.length,
                    itemBuilder: (_, i) {
                      final u = candidates[i];
                      final on = picked.contains(u.id);
                      return ListTile(
                        onTap: () =>
                            setSheet(() => on ? picked.remove(u.id) : picked.add(u.id)),
                        leading: AppAvatar(src: u.avatar, size: 40),
                        title: Text(u.username,
                            style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: RzColors.textPrimary)),
                        subtitle: Text(u.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5)),
                        trailing: AnimatedContainer(
                          duration: RzTheme.fast,
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            gradient: on ? RzColors.brandGradient : null,
                            shape: BoxShape.circle,
                            border: on
                                ? null
                                : Border.all(
                                    color: RzColors.textTertiary, width: 1.5),
                          ),
                          child: on
                              ? const Icon(Icons.check_rounded,
                                  size: 14, color: Colors.white)
                              : null,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked.isNotEmpty) {
      await ref.read(chatRepoProvider).updateGroup(c.id,
          participantIds: [...c.participantIds, ...picked]);
      snackbar(context, '${picked.length} member(s) added 🎉');
    }
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _Quick({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: RzColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: RzColors.stroke),
          ),
          child: Column(
            children: [
              Icon(icon, size: 19, color: RzColors.accent),
              const SizedBox(height: 4),
              Text(label,
                  style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: RzColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}
