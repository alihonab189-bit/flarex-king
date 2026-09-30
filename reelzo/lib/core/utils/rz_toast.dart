import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Root navigator key — lets global helpers (toasts, dialogs) push UI
/// without a BuildContext (permission callbacks, picker error paths…).
final GlobalKey<NavigatorState> rzRootNavKey = GlobalKey<NavigatorState>();

/// Global toast — floating snackbar rendered at the ROOT scaffold messenger
/// so it is visible above bottom sheets, tabs and the floating nav bar.
/// NEVER silent: every picker/camera/playback failure surfaces here.
void rzToast(String msg, {bool error = false}) {
  final ctx = rzRootNavKey.currentState?.overlay?.context;
  if (ctx == null) return;
  final messenger = ScaffoldMessenger.maybeOf(ctx);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        msg,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      backgroundColor: error ? const Color(0xFFB3261E) : RzColors.surfaceHigh,
      behavior: SnackBarBehavior.floating,
      elevation: 8,
      duration: Duration(milliseconds: error ? 3200 : 2200),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
    ),
  );
}
