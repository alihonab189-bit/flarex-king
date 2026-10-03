import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/media_picker.dart';
import '../../models/user_model.dart';
import '../../data/demo/demo_data.dart';
import '../../data/services/cloud_config.dart';
import '../../data/services/cloud_db.dart';
import '../../data/services/cloud_sync.dart';
import '../../providers/auth_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/gradient_button.dart';
import '../../core/router/app_router.dart';

/// Edit profile — photo picker, name, username, bio, pronouns, links,
/// category (professional accounts).
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final me = ref.read(meProvider);
  late final _name = TextEditingController(text: me.name);
  late final _username = TextEditingController(text: me.username);
  late final _bio = TextEditingController(text: me.bio);
  late final _pronouns = TextEditingController(text: me.pronouns);
  late final _link = TextEditingController(
      text: me.links.isNotEmpty ? me.links.first : '');
  File? _pickedImage;
  bool _saving = false;
  late bool _isPrivate = me.isPrivate;

  /// Username rules (same as signup): 3–30 chars, lowercase letters,
  /// numbers, dots & underscores only — plus uniqueness.
  static final RegExp _usernameRe = RegExp(r'^[a-z0-9._]{3,30}$');

  String? get _usernameError {
    final u = _username.text.trim().toLowerCase();
    if (u.isEmpty) return null;
    if (!_usernameRe.hasMatch(u)) {
      return '3–30 characters · lowercase letters, numbers, dots & '
          'underscores only';
    }
    final taken = DemoData.I.users.any((x) =>
        x.id != DemoData.I.currentUserId &&
        x.username.toLowerCase() == u);
    if (taken) return '@$u is already taken — pick another';
    return null;
  }

  /// Avatar preview that supports BOTH assets and saved local file paths.
  ImageProvider _avatarProvider(String src) {
    if (src.startsWith('/') || src.startsWith('file:')) {
      return FileImage(File(src));
    }
    return AssetImage(src);
  }

  static const _pronounOptions = [
    'she/her', 'he/him', 'they/them', 'she/they', 'he/they', ''
  ];

  Future<void> _pickPhoto() async {
    // Gallery or camera — the REAL device picker/camera opens.
    final pick = await RzMediaPicker.pickWithSheet(context);
    if (pick != null && !pick.isVideo) {
      setState(() => _pickedImage = File(pick.path));
    }
  }

  Future<void> _save() async {
    // Username validity + uniqueness — a REAL validation (mentions/QR
    // resolve by handle), surfaced inline under the field.
    final newUname = _username.text.trim().toLowerCase();
    if (newUname.isEmpty) {
      snackbar(context, 'Username cannot be empty', error: true);
      return;
    }
    if (!_usernameRe.hasMatch(newUname)) {
      setState(() {});
      snackbar(context, _usernameError ?? 'Invalid username', error: true);
      return;
    }
    if (_usernameError != null) {
      snackbar(context, _usernameError!, error: true);
      return;
    }
    setState(() => _saving = true);
    // Copy the picked photo into the app's documents dir so the avatar
    // survives cache clears (image_picker paths are temp-only).
    String? avatarPath;
    if (_pickedImage != null) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        final avatars = Directory('${dir.path}/avatars');
        if (!avatars.existsSync()) avatars.createSync(recursive: true);
        final dest = File(
            '${avatars.path}/me_${DateTime.now().millisecondsSinceEpoch}.jpg');
        await _pickedImage!.copy(dest.path);
        avatarPath = dest.path;
      } catch (_) {
        avatarPath = _pickedImage!.path; // fallback: temp path
      }
    }
    final i =
        DemoData.I.users.indexWhere((u) => u.id == DemoData.I.currentUserId);
    if (i >= 0) {
      final oldUname = DemoData.I.users[i].username.toLowerCase();
      final nu = DemoData.I.users[i].copyWith(
        name: _name.text.trim(),
        username: newUname,
        bio: _bio.text.trim(),
        pronouns: _pronouns.text.trim(),
        links: _link.text.trim().isEmpty ? [] : [_link.text.trim()],
        avatar: avatarPath ?? DemoData.I.users[i].avatar,
      );
      DemoData.I.users[i] = nu;
      ref.read(usersVersionProvider.notifier).state++; // refresh everywhere
      // REAL cloud update — every device sees the new profile instantly.
      if (CloudSync.I.attached) {
        try {
          if (newUname != oldUname) {
            final ok = await CloudSync.I.claimUsername(newUname, nu.id);
            if (!ok) {
              if (mounted) {
                setState(() => _saving = false);
                snackbar(context, 'Username @$newUname is already taken',
                    error: true);
              }
              return;
            }
            await CloudDb.instance
                .remove('${CloudConfig.nUsernames}/$oldUname');
          }
          String avatar = nu.avatar;
          if (avatarPath != null && avatarPath.startsWith('/')) {
            avatar = await CloudSync.I.uploadImageFile(avatarPath,
                    maxBase64: 220000) ??
                avatarPath;
            if (mounted && avatar != nu.avatar) {
              DemoData.I.users[i] = nu.copyWith(avatar: avatar);
              ref.read(usersVersionProvider.notifier).state++;
            }
          }
          await CloudSync.I.pushProfile(nu.copyWith(avatar: avatar));
        } catch (_) {}
      }
    }
    await ref
        .read(settingsProvider.notifier)
        .setPrivateAccount(_isPrivate); // applied on Save (not mid-edit)
    if (mounted) {
      context.pop();
      snackbar(context, 'Profile updated ✨');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit profile',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 17,
                fontWeight: FontWeight.w900)),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save',
                    style: TextStyle(
                        color: RzColors.accent,
                        fontWeight: FontWeight.w900,
                        fontSize: 14)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            18, 18, 18, 18 + MediaQuery.of(context).viewPadding.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: GestureDetector(
                onTap: _pickPhoto,
                child: Stack(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        gradient: RzColors.storyRing,
                        shape: BoxShape.circle,
                      ),
                      child: CircleAvatar(
                        radius: 48,
                        backgroundColor: RzColors.surface,
                        backgroundImage: _pickedImage != null
                            ? FileImage(_pickedImage!)
                            : _avatarProvider(me.avatar),
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          gradient: RzColors.brandGradient,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.photo_camera_rounded,
                            size: 14, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            _Label('Name'),
            const SizedBox(height: 6),
            TextField(controller: _name),
            const SizedBox(height: 14),
            _Label('Username'),
            const SizedBox(height: 6),
            TextField(
              controller: _username,
              onChanged: (_) => setState(() {}),
            ),
            if (_usernameError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_usernameError!,
                    style: const TextStyle(
                        color: RzColors.danger, fontSize: 11.5)),
              ),
            const SizedBox(height: 14),
            _Label('Bio'),
            const SizedBox(height: 6),
            TextField(
              controller: _bio,
              maxLines: 3,
              maxLength: 150,
            ),
            const SizedBox(height: 6),
            _Label('Pronouns'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _pronounOptions)
                  GestureDetector(
                    onTap: () => setState(() => _pronouns.text = p),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 7),
                      decoration: BoxDecoration(
                        color: _pronouns.text == p
                            ? RzColors.brandViolet.withValues(alpha: 0.2)
                            : RzColors.surface,
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                            color: _pronouns.text == p
                                ? RzColors.brandViolet
                                : RzColors.stroke),
                      ),
                      child: Text(
                          p.isEmpty ? 'Not specified' : p,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _pronouns.text == p
                                  ? RzColors.accent
                                  : RzColors.textSecondary)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _Label('Link'),
            const SizedBox(height: 6),
            TextField(
              controller: _link,
              decoration:
                  const InputDecoration(hintText: 'https://your-link.com'),
            ),
            const SizedBox(height: 24),
            GradientButton(
              label: 'Save changes',
              loading: _saving,
              onPressed: _saving ? null : _save,
            ),
            const SizedBox(height: 8),
            // Private / Public account quick toggle — applied on Save.
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isPrivate,
              onChanged: (v) {
                setState(() => _isPrivate = v);
              },
              title: const Text('Private account',
                  style: TextStyle(
                      fontFamily: ReelzoTheme.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: RzColors.textPrimary)),
              subtitle: const Text(
                  'Only approved followers can see your posts & stories',
                  style: TextStyle(fontSize: 11, color: RzColors.textTertiary)),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;

  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(),
        style: const TextStyle(
            fontFamily: ReelzoTheme.fontFamily,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: RzColors.textTertiary));
  }
}
