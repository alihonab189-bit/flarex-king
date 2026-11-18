import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/rz_upi.dart';
import '../../widgets/common.dart';
import '../../core/router/app_router.dart';
import 'terms_screen.dart';

/// About Reelzo — version, build info, credits, community links.
/// All version/build rows read ONE source: [_version] / [_build].
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const String _version = '4.7.2';
  static const String _build = '41';

  Future<void> _openWebsite(BuildContext context) async {
    final uri = Uri.parse('https://flarex.app');
    try {
      final launched = await launchUrl(uri,
          mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) throw 'not launched';
    } catch (_) {
      // No browser available — copy the link instead (still useful).
      await Clipboard.setData(const ClipboardData(text: 'https://flarex.app'));
      if (context.mounted) {
        snackbar(context, 'flarex.app copied to clipboard 🔗');
      }
    }
  }

  /// Rate row — opens the Play Store listing (external app); when no
  /// store/browser is available the request is shared instead so the user
  /// always gets a working path (Share sheet is a real device surface).
  Future<void> _rateApp(BuildContext context) async {
    try {
      final ok = await launchUrl(
          Uri.parse('https://play.google.com/store/apps'),
          mode: LaunchMode.externalApplication);
      if (!ok) throw 'not launched';
    } catch (_) {
      await Share.share('Rate FLAREX KING ⭐ https://flarex.app');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  width: 86,
                  height: 86,
                  decoration: BoxDecoration(
                    gradient: RzColors.brandTriGradient,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: RzColors.brandViolet.withValues(alpha: 0.45),
                        blurRadius: 26,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 52),
                ),
                const SizedBox(height: 14),
                ShaderMask(
                  shaderCallback: (b) =>
                      RzColors.brandTriGradient.createShader(b),
                  child: const Text('FLAREX KING',
                      style: TextStyle(
                          fontFamily: ReelzoTheme.fontFamily,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          color: Colors.white)),
                ),
                const SizedBox(height: 4),
                Text('FLAREX KING v$_version ($_build) · Flutter',
                    style: TextStyle(
                        fontSize: 12,
                        color: RzColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'FLAREX KING is a full-featured social universe — feed, reels, stories, real-time chat with voice & video calls, live streams, audio rooms, marketplace, events and creator tools. Built dark, fast and made for creators.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 12.5,
                color: RzColors.textSecondary,
                height: 1.6),
          ),
          const SizedBox(height: 26),
          const SectionHeader(title: 'Build info'),
          _OwnerVersionRow(version: _version),
          _Row(label: 'Build number', value: _build),
          _Row(label: 'Package', value: 'com.reelzo.reelzo'),
          _Row(label: 'Min Android', value: '7.0 (API 24)'),
          _Row(label: 'Target SDK', value: '36'),
          _Row(label: 'Mode', value: 'FLAREX — local-first, no mesh'),
          const SectionHeader(title: 'Community'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                const Icon(Icons.public_rounded, color: RzColors.accent),
            title: const Text('flarex.app'),
            subtitle: const Text('Opens in your browser'),
            onTap: () => _openWebsite(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                const Icon(Icons.favorite_outline_rounded, color: RzColors.accent),
            title: const Text('Rate FLAREX KING on Play Store'),
            subtitle: const Text('Opens the store — or shares the link'),
            onTap: () => _rateApp(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                const Icon(Icons.copyright_rounded, color: RzColors.accent),
            title: const Text('© FLAREX KING Labs — made with 💜'),
            subtitle: const Text('Tap to read the Terms & Privacy Policy'),
            onTap: () => openTermsReader(context),
          ),
        ],
      ),
    );
  }
}

/// v4.6.4 — the Version row IS the owner gate: five taps within
/// two minutes opens the Owner Setup sheet (merchant UPI payee for
/// subscription and tip payments). v4.8.0 — the Razorpay gateway and the
/// ₹60 storage top-up it served are REMOVED with the 3GB vault silo.
/// Invisible to normal users — the row just looks like build info. No
/// PIN needed: the phone itself is the owner's key.
class _OwnerVersionRow extends StatefulWidget {
  final String version;
  const _OwnerVersionRow({required this.version});

  @override
  State<_OwnerVersionRow> createState() => _OwnerVersionRowState();
}

class _OwnerVersionRowState extends State<_OwnerVersionRow> {
  int _taps = 0;
  DateTime _firstTap = DateTime.now();

  void _tap() {
    final now = DateTime.now();
    if (now.difference(_firstTap).inMinutes >= 2) {
      _taps = 0;
    }
    _firstTap = now;
    _taps++;
    if (_taps >= 5) {
      _taps = 0;
      _openOwnerSetup(context);
    }
  }

  Future<void> _openOwnerSetup(BuildContext context) async {
    final payee = await RzUpi.merchantPayee();
    if (!context.mounted) return;
    final ctl = TextEditingController(text: payee);
    var error = '';
    await showModalBottomSheet(
      context: context,
      backgroundColor: RzColors.backgroundElev,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(RzTheme.rXl)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20,
                16 + MediaQuery.of(sheetCtx).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.admin_panel_settings_rounded,
                      color: RzColors.accent, size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Owner Setup',
                        style: TextStyle(
                            fontFamily: ReelzoTheme.fontFamily,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: RzColors.textPrimary)),
                  ),
                ]),
                const SizedBox(height: 6),
                const Text(
                  'Merchant UPI payee — subscription and tip payments land '
                  'in THIS UPI ID. Double-check the handle: money sent to a '
                  'wrong VPA cannot be recalled by the app.',
                  style: TextStyle(
                      fontSize: 11.5,
                      color: RzColors.textSecondary,
                      height: 1.5),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctl,
                  autofocus: payee.isEmpty,
                  autocorrect: false,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(
                      color: RzColors.textPrimary, fontSize: 15),
                  decoration: InputDecoration(
                    hintText: 'flarexking@okhdfcbank',
                    errorText: error.isEmpty ? null : error,
                  ),
                  onChanged: (_) {
                    if (error.isNotEmpty) setSheet(() => error = '');
                  },
                ),
                const Divider(height: 28, color: RzColors.textTertiary),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: RzColors.accent,
                        foregroundColor: Colors.white),
                    onPressed: () async {
                      try {
                        await RzUpi.setMerchantPayee(ctl.text);
                      } on RzUpiException catch (e) {
                        setSheet(() => error = e.message);
                        return;
                      }
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                    },
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    label: const Text('Save payment config',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
                if (payee.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () async {
                        await RzUpi.clearMerchantPayee();
                        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      },
                      child: const Text('Remove payee (payments refuse again)',
                          style: TextStyle(
                              color: RzColors.textTertiary,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: _Row(label: 'Version', value: widget.version),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;

  const _Row({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 12.5, color: RzColors.textSecondary)),
          const Spacer(),
          Text(value,
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: RzColors.textPrimary)),
        ],
      ),
    );
  }
}
