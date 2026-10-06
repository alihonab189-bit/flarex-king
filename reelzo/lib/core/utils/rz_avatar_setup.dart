import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/demo/demo_data.dart';
import '../../data/services/rz_node_db.dart';
import '../../data/services/rz_paths.dart';
import '../../data/services/rz_sync.dart';
import '../../widgets/app_avatar.dart';
import '../theme/app_colors.dart';
import '../theme/reelzo_theme.dart';
import 'media_picker.dart';

/// First-identity photo setup — the profile picture chosen ON the auth
/// screens (defect #14: "Login screen ei profile picture set up kore
/// dete parbe").
///
/// One pipeline for BOTH entry points:
///  • the signup form's avatar circle, and
///  • the post-login prompt the login screen shows when the account has
///    no photo yet.
/// The picked image is copied into the app documents dir (survives cache
/// clears), applied to the live user object instantly, uploaded to the
/// mesh vault when attached, and pushed so peers see it too.
class RzAvatarSetup {
  RzAvatarSetup._();

  /// Open the device gallery/camera sheet and return the picked file
  /// (null when the user cancels / picks a video).
  static Future<File?> pick(BuildContext context) async {
    final pick = await RzMediaPicker.pickWithSheet(context);
    if (pick == null || pick.isVideo) return null;
    return File(pick.path);
  }

  /// Persist [picked] as the CURRENT user's avatar.
  /// Returns the final avatar path (vault id after upload, else the
  /// documents copy), or null when there was nothing to do.
  static Future<String?> applyToCurrentUser(File picked) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final avatars = Directory('${dir.path}/avatars');
      if (!avatars.existsSync()) avatars.createSync(recursive: true);
      final dest = File(
          '${avatars.path}/me_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await picked.copy(dest.path);

      final uid = DemoData.I.currentUserId;
      final i = DemoData.I.users.indexWhere((u) => u.id == uid);
      if (i < 0) return dest.path;
      var avatarPath = dest.path;
      DemoData.I.users[i] =
          DemoData.I.users[i].copyWith(avatar: avatarPath);

      // REAL mesh upload + profile push (best effort — the local path is
      // already saved, so a network hiccup never loses the photo).
      String avatar = avatarPath;
      try {
        if (RzSync.I.attached) {
          avatar = await RzSync.I.uploadImageFile(avatarPath,
                  maxBase64: 220000) ??
              avatarPath;
          if (avatar != avatarPath) {
            avatarPath = avatar;
            DemoData.I.users[i] =
                DemoData.I.users[i].copyWith(avatar: avatar);
          }
          await RzSync.I.pushProfile(DemoData.I.users[i]);
        }
      } catch (_) {}
      // The user node also carries the avatar so a fresh device restore
      // shows the photo before the profile push arrives.
      try {
        final node = await RzNodeDB.I.get('${RzDbPaths.nUsers}/$uid');
        final m = node is Map ? Map<String, dynamic>.from(node) : <String, dynamic>{};
        m['avatar'] = avatarPath;
        await RzNodeDB.I.put('${RzDbPaths.nUsers}/$uid', m);
      } catch (_) {}
      return avatarPath;
    } catch (_) {
      return null;
    }
  }

  /// The post-login prompt: when the account has NO photo yet, offer a
  /// skippable sheet to set one right now. Called by the login screen
  /// after a successful sign-in, BEFORE navigating home.
  static Future<void> promptIfMissing(BuildContext context) async {
    final me = DemoData.I.me;
    if (me.avatar.isNotEmpty) return;
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14121F),
      isDismissible: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        File? preview;
        bool busy = false;
        return StatefulBuilder(builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: RzColors.stroke,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 18),
                GestureDetector(
                  onTap: busy
                      ? null
                      : () async {
                          final f = await pick(ctx);
                          if (f == null) return;
                          setSheet(() {
                            preview = f;
                            busy = true;
                          });
                          final nav = Navigator.of(ctx);
                          await applyToCurrentUser(f);
                          busy = false;
                          if (nav.canPop()) nav.pop();
                        },
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      AppAvatar(
                          src: preview?.path ?? me.avatar,
                          size: 96),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                            color: RzColors.accent, shape: BoxShape.circle),
                        child: const Icon(Icons.add_a_photo_outlined,
                            size: 16, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Add your profile picture',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: RzColors.textPrimary)),
                const SizedBox(height: 6),
                const Text(
                    'Tap the circle to choose a photo from your gallery or camera. You can change it anytime in Edit profile.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 12.5,
                        color: RzColors.textSecondary)),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Later',
                          style: TextStyle(color: RzColors.textSecondary)),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ));
      },
    );
  }
}
