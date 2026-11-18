import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../data/services/rz_node_db.dart';
import '../../data/services/rz_vault.dart';

/// WHAT'S NEW — the in-app update story.
///
/// The first time the app runs after an update, the shell shows one
/// Bengali sheet listing everything that changed. The seen version is
/// persisted in the node DB, so the sheet never nags twice for the same
/// build — and it never blocks onboarding (only signed-in users see it).
class RzWhatsNew {
  RzWhatsNew._();
  static bool _shownThisRun = false;

  /// Highlight rows shipped with this build. Each entry is real shipped
  /// work — nothing here is marketing fluff.
  static const List<({IconData icon, Color color, String title, String body})>
      items = [
    (
      icon: Icons.power_off_rounded,
      color: RzColors.textSecondary,
      title: 'MeSH networking puro sora',
      body: 'Peer discovery, relay, gossip — sob device-to-device networking '
          'sora hoye geche. App ekhon puro device-local: apnar kono data '
          'ar kothao jay na, kono socket khule na.',
    ),
    (
      icon: Icons.storage_rounded,
      color: RzColors.success,
      title: '3GB quota silo sora — storage ekhon free',
      body: '₹60 top-up, 3GB–5TB plan, quota gate — sob muche geche. '
          'Storage ekhon device er nijer disk er upor: joto dorkar toto '
          'nachon. Kichui kokhono auto-delete hoy na. Purano 3GB reserve '
          'file-o muche apnar jayga ferot diye deya hoyeche.',
    ),
    (
      icon: Icons.login_rounded,
      color: RzColors.accent,
      title: 'Login screen ar bare bare ashbe na',
      body: 'Ekbar login korlei thakbe — app theke gure giye ashleo, '
          'phone reboot holeo session thakbe. Login screen ashe sudhu '
          'jokhon apni nije logout koren.',
    ),
    (
      icon: Icons.call_end_rounded,
      color: RzColors.accentPink,
      title: 'Calls sora (mesh call engine chilo)',
      body: 'Call feature mesh er upor chilo — mesh sora hoyeche bole '
          'call-o sora. Chat, voice note, sob agey moto kaj kore.',
    ),
    (
      icon: Icons.credit_card_off_rounded,
      color: RzColors.info,
      title: 'Razorpay gateway sora',
      body: 'Storage top-up chhara Razorpay ar kichu korte na — setai '
          'sora. Sports subscription ar live tips agey moto UPI diye.',
    ),
  ];

  /// Show the sheet once per version, once per run, only for signed-in
  /// users. Safe to call on every shell mount.
  static Future<void> maybeShow(BuildContext context) async {
    if (_shownThisRun) return;
    _shownThisRun = true;
    try {
      // Never interrupt onboarding — the sheet is for updating users.
      final signedIn = await RzVault.I.hasPersistedIdentity();
      if (!signedIn) return;
      final seen = await RzNodeDB.I.get('whatsNew/seenVersion');
      if (seen == AppConstants.version) return;
      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isDismissible: true,
        enableDrag: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => const WhatsNewSheet(),
      );
      await RzNodeDB.I.put('whatsNew/seenVersion', AppConstants.version);
    } catch (_) {
      // The sheet is a delight, never a dependency — silence is honest here.
    }
  }
}

class WhatsNewSheet extends StatelessWidget {
  const WhatsNewSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: RzColors.backgroundElev,
        borderRadius: BorderRadius.circular(RzTheme.rXl),
        border: Border.all(color: RzColors.stroke),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: RzColors.textTertiary,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: RzColors.brandGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.celebration_rounded,
                      color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("WHAT'S NEW",
                          style: TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: RzColors.textPrimary,
                              letterSpacing: 0.4)),
                      Text(
                          'FLAREX KING v${AppConstants.version}'
                          ' (build ${AppConstants.build})',
                          style: const TextStyle(
                              fontFamily: ReelzoTheme.fontFamily,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: RzColors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: 10),
                itemCount: RzWhatsNew.items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (_, i) {
                  final it = RzWhatsNew.items[i];
                  final isNew = i == RzWhatsNew.items.length - 1;
                  return Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: RzColors.surface,
                      borderRadius: BorderRadius.circular(RzTheme.rMd),
                      border: Border.all(
                          color: isNew
                              ? RzColors.success.withValues(alpha: 0.35)
                              : RzColors.stroke),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: it.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(it.icon, color: it.color, size: 18),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(it.title,
                                        style: const TextStyle(
                                            fontFamily:
                                                ReelzoTheme.fontFamily,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: RzColors.textPrimary)),
                                  ),
                                  if (isNew)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        gradient: RzColors.liveGradient,
                                        borderRadius:
                                            BorderRadius.circular(100),
                                      ),
                                      child: const Text('NEW',
                                          style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.6)),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(it.body,
                                  style: const TextStyle(
                                      fontFamily: ReelzoTheme.fontFamily,
                                      fontSize: 12,
                                      height: 1.35,
                                      color: RzColors.textSecondary)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: RzColors.brandViolet,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(RzTheme.rMd)),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Bujhe niyechi — chalo kaj e',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
