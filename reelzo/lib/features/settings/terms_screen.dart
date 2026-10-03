import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';

/// Terms & Privacy Policy — the REAL reader (no router entry needed; it is
/// pushed directly with MaterialPageRoute from settings, signup & about).
///
/// Full-screen document with ~10 short sections describing how FLAREX KING the
/// app actually behaves: device-local accounts, content ownership, on-device
/// data, conduct, real UPI deep-link payments.
void openTermsReader(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const TermsScreen()),
  );
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const String _version = '3.1.0';
  static const String _updated = 'October 2026';

  static const List<(String, String)> _sections = [
    (
      '1. About these terms',
      'FLAREX KING is a social app built by FLAREX KING Labs. These terms apply every '
          'time you open, use or contribute to FLAREX KING. By creating an account '
          'you accept them. If you do not agree, please stop using the app '
          'and delete your account from Settings → Login.',
    ),
    (
      '2. Your account',
      'Accounts on FLAREX KING live on your device. Your username must be 3–30 '
          'characters and may only contain lowercase letters, numbers, dots '
          'and underscores. You are responsible for the activity on your '
          'account and for keeping your password safe. You can change your '
          'password any time from Security settings, and you may add up to 5 '
          'accounts on one device.',
    ),
    (
      '3. Your content',
      'You keep ownership of everything you post — photos, reels, stories, '
          'comments and captions. By posting you allow other FLAREX KING users to '
          'view, like, comment on and (where enabled) remix or reshare your '
          'content inside the app. Content you archive stays yours and can '
          'be restored; deleting it removes it permanently.',
    ),
    (
      '4. Privacy & your data',
      'We do not sell your data and we do not run ad tracking. Private '
          'accounts only show their posts, reels and stories to approved '
          'followers. You control mentions, tags, comments, activity status '
          'and hidden words from Privacy settings, and you can export your '
          'profile data as a JSON file from Settings → Download your '
          'information.',
    ),
    (
      '5. Data stored on your device',
      'FLAREX KING runs device-local: your profile, follows, chats, saved '
          'collections, coins, reports and settings are stored on this '
          'device and are not uploaded to a server. Clearing the app\u2019s '
          'storage or uninstalling removes them. The optional cloud backend '
          'is currently disabled; if it is ever enabled, this policy will be '
          'updated and you will be asked to opt in.',
    ),
    (
      '6. Community conduct',
      'Be decent. Do not harass, impersonate, threaten, spam or post illegal '
          'content. Restricted accounts need comment approval; blocked '
          'accounts cannot follow or interact with you. Reports you submit '
          'are recorded locally and reviewed against these rules. Serious '
          'violations can lead to account deactivation.',
    ),
    (
      '7. Hidden words & moderation',
      'The hidden-words feature filters comments on your posts that contain '
          'words or phrases you list. It only works while the master toggle '
          'is on. Moderation on FLAREX KING is assistive — review what was '
          'filtered, because automated filters can over- or under-block.',
    ),
    (
      '8. Coins, gifts & subscriptions',
      'FLAREX KING coins are an in-app balance used for live gifts and creator '
          'support. When you buy coins or subscribe to FLAREX KING Sports, '
          'checkout opens YOUR UPI app — Google Pay, PhonePe, Paytm, Navi '
          'or any other UPI app installed on this device — and the payment '
          'happens entirely inside that app. FLAREX KING never sees or stores '
          'your bank account, UPI PIN or card details. After paying you '
          'confirm the purchase in FLAREX KING: coins are credited and '
          'subscriptions activate immediately, and a receipt is saved in '
          'your on-device payment history. If you did not pay, cancel the '
          'confirmation and nothing is activated.',
    ),
    (
      '9. Health & wellbeing',
      'Wellness tools (quiet mode, daily limit, break & sleep reminders, '
          'pause feeds and the breathing exercise) are helpers, not medical '
          'advice. Usage and session charts are computed from your real '
          'in-app activity on this device.',
    ),
    (
      '10. Changes, contact & liability',
      'These terms may change with app updates; the version and date below '
          'always describe the build you are running. FLAREX KING is provided "as '
          'is" — to the extent permitted by law FLAREX KING Labs is not liable '
          'for indirect damages arising from use of the app. Questions: '
          'Settings → Help & Support → Contact us, or visit flarex.app.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Terms & Privacy Policy')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 40),
        children: [
          ShaderMask(
            shaderCallback: (b) =>
                RzColors.brandTriGradient.createShader(Rect.fromLTWH(0, 0, 160, 40)),
            child: const Text('FLAREX KING',
                style: TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 4,
                    color: Colors.white)),
          ),
          const SizedBox(height: 4),
          Text('Terms of Service & Privacy Policy · v$_version · $_updated',
              style: const TextStyle(
                  fontSize: 11.5, color: RzColors.textTertiary)),
          const SizedBox(height: 18),
          Text(
            'The short version: your account and your data live on YOUR '
            'device, you own what you post, and the rules below keep FLAREX KING '
            'a safe, fun place.',
            style: TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: RzColors.textSecondary,
                height: 1.6),
          ),
          const SizedBox(height: 10),
          for (final (title, body) in _sections) ...[
            const SizedBox(height: 20),
            Text(title,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            const SizedBox(height: 6),
            Text(body,
                style: const TextStyle(
                    fontSize: 12.5,
                    color: RzColors.textSecondary,
                    height: 1.65)),
          ],
          const Divider(color: RzColors.stroke, height: 40),
          const Center(
            child: Text('© FLAREX KING Labs — made with 💜',
                style: TextStyle(fontSize: 11.5, color: RzColors.textTertiary)),
          ),
        ],
      ),
    );
  }
}
