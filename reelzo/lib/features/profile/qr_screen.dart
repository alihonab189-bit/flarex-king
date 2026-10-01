import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/app_avatar.dart';
import 'package:share_plus/share_plus.dart';

/// QR profile — your follow link as a scannable Reelzo code with
/// brand gradient, nametag-style design and share actions.
class QrScreen extends ConsumerWidget {
  const QrScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('QR profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share_rounded,
                color: RzColors.accent, size: 22),
            onPressed: () =>
                snackbarShare(context, 'flarex.app/@${me.username}'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
        child: Column(
          children: [
            // Nametag card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: RzColors.surface,
                borderRadius: BorderRadius.circular(RzTheme.rXl),
                border: Border.all(color: RzColors.stroke),
                boxShadow: [
                  BoxShadow(
                    color: RzColors.brandPink.withValues(alpha: 0.14),
                    blurRadius: 46,
                    offset: const Offset(0, 18),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      AppAvatar(src: me.avatar, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(me.username,
                                style: const TextStyle(
                                    fontFamily: ReelzoTheme.fontFamily,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: RzColors.textPrimary)),
                            Text(me.name,
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    color: RzColors.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: RzColors.brandTint(0.10),
                      borderRadius: BorderRadius.circular(RzTheme.rLg),
                      border: Border.all(color: RzColors.stroke),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      color: Colors.white,
                      child: QrImageView(
                        // REAL scannable QR encoding the profile URL.
                        data: 'https://flarex.app/u/${me.username}',
                        version: QrVersions.auto,
                        size: 220,
                        eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Color(0xFF17111F)),
                        dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Color(0xFF17111F)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Scan to follow @${me.username}',
                      style: const TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: RzColors.textPrimary)),
                  const SizedBox(height: 3),
                  Text('flarex.app/@${me.username}',
                      style: const TextStyle(
                          fontSize: 11, color: RzColors.textTertiary)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Actions
            Row(
              children: [
                _Action(
                  icon: Icons.copy_rounded,
                  label: 'Copy link',
                  onTap: () {
                    Clipboard.setData(ClipboardData(
                        text: 'https://flarex.app/u/${me.username}'));
                    snackbarShare(
                        context, 'Link copied · flarex.app/@${me.username}');
                  },
                ),
                const SizedBox(width: 12),
                _Action(
                  icon: Icons.ios_share_rounded,
                  label: 'Share',
                  onTap: () async {
                    await Share.share(
                        '👤 Follow @${me.username} on FLAREX KING! https://flarex.app/u/${me.username}');
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Text(
                'Point the camera of another phone at the code — the app opens your profile instantly.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11.5, height: 1.5, color: RzColors.textTertiary)),
          ],
        ),
      ),
    );
  }

  void snackbarShare(BuildContext context, String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _Action(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: RzColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: RzColors.stroke),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: RzColors.accent),
              const SizedBox(width: 8),
              Text(label,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: RzColors.textPrimary)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Deterministic QR-look pattern (demo visual — real app renders the
/// actual follow-link QR via the qr_flutter package or server side).
class _QrPainter extends CustomPainter {
  final int seed;
  _QrPainter({required this.seed});

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(seed);
    final cell = size.width / 25;
    final dark = Paint()..color = RzColors.textPrimary;
    final brand = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [RzColors.brandViolet, RzColors.brandPink],
      ).createShader(Offset.zero & size);

    // random modules (skip finder zones)
    for (var y = 0; y < 25; y++) {
      for (var x = 0; x < 25; x++) {
        final inFinder =
            (x < 8 && y < 8) || (x > 16 && y < 8) || (x < 8 && y > 16);
        if (inFinder) continue;
        if (rng.nextDouble() < 0.44) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x * cell + 0.5, y * cell + 0.5, cell - 1, cell - 1),
              const Radius.circular(1.6),
            ),
            rng.nextDouble() < 0.12 ? brand : dark,
          );
        }
      }
    }

    // three finder squares
    for (final pos in [
      const Offset(0, 0),
      Offset(17 * cell, 0),
      Offset(0, 17 * cell),
    ]) {
      final r = RRect.fromRectAndRadius(
          (pos & Size(cell * 7, cell * 7)), const Radius.circular(10));
      canvas.drawRRect(r, dark);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
              pos.dx + cell, pos.dy + cell, cell * 5, cell * 5),
          const Radius.circular(7),
        ),
        Paint()..color = RzColors.background,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
              pos.dx + cell * 2, pos.dy + cell * 2, cell * 3, cell * 3),
          const Radius.circular(4.5),
        ),
        brand,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.seed != seed;
}
