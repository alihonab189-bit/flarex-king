import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../widgets/common.dart';
import '../../core/router/app_router.dart';
import 'terms_screen.dart';

/// About Reelzo — version, build info, credits, community links.
/// All version/build rows read ONE source: [_version] / [_build].
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const String _version = '4.5.0';
  static const String _build = '30';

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
          _Row(label: 'Version', value: _version),
          _Row(label: 'Build number', value: _build),
          _Row(label: 'Package', value: 'com.reelzo.reelzo'),
          _Row(label: 'Min Android', value: '7.0 (API 24)'),
          _Row(label: 'Target SDK', value: '36'),
          _Row(label: 'Mode', value: 'FLAREX NET — offline mesh'),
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
