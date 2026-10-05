import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../core/utils/rz_toast.dart';
import '../../data/demo/demo_data.dart';
import '../../models/message_model.dart';
import '../../models/user_model.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/common.dart';
import '../../core/router/app_router.dart';

/// Help & Support — searchable FAQ topics with real inline answers, and
/// contact channels that actually work: a support DM thread, a mailto:
/// composer and the report flow.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const _topics = [
    (
      Icons.account_circle_outlined,
      'Account & profile',
      'Bio, links, username changes, account types',
      'Open Profile ▸ Edit to change your bio, links and username — changes '
          'are validated and saved on this device. Switch between personal '
          'and creator from Settings ▸ Account, make your account private '
          'from Settings ▸ Privacy, and request the blue check from your '
          'profile menu. Follow requests from private-account visitors land '
          'in your notification tray where you accept or decline them.',
    ),
    (
      Icons.movie_creation_outlined,
      'Reels & camera',
      'Recording, audio, filters, covers and trimming',
      'Record from the camera (countdown timer, speed, effects) or pick from '
          'your gallery. The editor supports trimming, filters, text and '
          'covers — anything you are not ready to post can be saved with '
          '⋯ ▸ Save draft and lives in Creator ▸ Scheduled & drafts until '
          'you publish or delete it. Attached tracks play with your clip; '
          'uploaded audio stays preview-only if the file is missing on this '
          'device.',
    ),
    (
      Icons.chat_bubble_outline_rounded,
      'Messages & calls',
      'Chats, groups, voice notes, voice & video calls',
      'Chats support photos, voice notes, swipe-to-reply, disappearing '
          'messages, mute and archive — long-press or swipe a thread to '
          'manage it. Group admins can add or remove people. Voice and '
          'video calls are an internet-calling preview and run in demo mode '
          'on this build.',
    ),
    (
      Icons.podcasts_rounded,
      'Live & audio rooms',
      'Going live, guests, moderation and gifts',
      'Go live from the Create sheet — your followers get a notification '
          'and the room appears in Live discovery. Viewers can request to '
          'join the stage; as host you invite, mute or block from the '
          'guests sheet. Gifts sent during your live spend the sender\u2019s '
          'coins and credit your wallet at 10%.',
    ),
    (
      Icons.storefront_outlined,
      'Marketplace & events',
      'Listings, RSVPs, fundraisers and payouts',
      'List an item with up to 4 photos from Marketplace ▸ Sell — manage '
          'price, description and Sold status from My listings. Host an '
          'event with a name and venue; your followers receive the invite '
          'in their notification tray. Fundraiser donations go to the '
          'organization in full — FLAREX KING takes no cut.',
    ),
    (
      Icons.shield_outlined,
      'Safety & privacy',
      'Blocking, restricting, hidden words, reporting',
      'Block or restrict anyone from their profile or the ⋯ menu on their '
          'comment — blocking cuts both follow edges and hides your stories '
          'from them; restricted people\u2019s comments stay pending until you '
          'approve them. Report posts with a reason and the report is kept '
          'on this device. Hidden words and pause-all notifications live in '
          'Settings ▸ Notifications.',
    ),
  ];

  /// REAL support chat — opens (or creates) the DM thread with the support
  /// v4.4.0 FIX: "Live support chat" used to drop you into a DM with a
  /// RANDOM peer (or a random contact) under a 24-hour-reply promise —
  /// pure misdirection. Support is now a REAL on-device assistant thread:
  /// the FLAREX Assistant (your device's smart AI agent) answers common
  /// questions instantly, offline. Escalation stays via the email rows.
  void _openSupportChat(BuildContext context, WidgetRef ref) {
    final me = DemoData.I.currentUserId;
    final assistant = DemoData.I.users.firstWhere(
      (u) => u.id == 'flarex_assistant',
      orElse: () => RzUser(
        id: 'flarex_assistant',
        username: 'flarex.assistant',
        name: 'FLAREX Assistant',
        avatar: '',
        bio: 'On-device help agent · answers instantly, offline',
        verified: true,
      ),
    );
    if (!DemoData.I.users.contains(assistant)) {
      DemoData.I.users.insert(0, assistant);
    }
    final convId =
        ref.read(chatRepoProvider).ensureDirectConversation(assistant.id);
    // Greet on first open so the thread is never empty (written to the
    // real store, not a copy).
    const conv0 = Conversation(id: '', participantIds: []);
    final stored = DemoData.I.conversations
        .firstWhere((c) => c.id == convId, orElse: () => conv0);
    if (stored.messages.isEmpty) {
      final idx = DemoData.I.conversations.indexWhere((c) => c.id == convId);
      if (idx >= 0) {
        DemoData.I.conversations[idx] = stored.copyWith(messages: [
          const Message(
            id: 'asst_welcome',
            senderId: 'flarex_assistant',
            type: MessageType.text,
            text:
                'Hi! I am the FLAREX Assistant on your device. Ask me how calls, '
                'chats, reels, stories or the storage pool work. For account '
                'issues, use the email options below — a human replies there.',
            minutesAgo: 0,
          )
        ]);
      }
    }
    context.push('/chat/$convId');
  }

  /// REAL mailto — opens the device email app with a pre-filled subject.
  Future<void> _sendEmail(String subject) async {
    final uri =
        Uri.parse('mailto:support@flarex.app?subject=$subject');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) throw 'no email app';
    } catch (_) {
      rzToast('No email app found', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: RzColors.brandTint(0.10),
              borderRadius: BorderRadius.circular(RzTheme.rLg),
              border: Border.all(
                  color: RzColors.brandViolet.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                      gradient: RzColors.brandGradient,
                      shape: BoxShape.circle),
                  child: const Icon(Icons.support_agent_rounded,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Need a hand? Tap a topic below for the answer, or reach the team — we usually reply within 24 hours.',
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 12.5,
                        color: RzColors.textPrimary,
                        height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionHeader(title: 'Popular topics'),
          for (final t in _topics) _TopicTile(t: t),
          const SectionHeader(title: 'Contact us'),
          Consumer(builder: (context, cref, _) {
            return ListTile(
              onTap: () => _openSupportChat(context, cref),
              leading: const Icon(Icons.chat_outlined, color: RzColors.accent),
              title: const Text('Live support chat'),
              subtitle: const Text('Opens a real chat thread'),
              trailing: const Icon(Icons.chevron_right_rounded,
                  color: RzColors.textTertiary),
            );
          }),
          ListTile(
            onTap: () => _sendEmail('FLAREX KING%20Support'),
            leading: const Icon(Icons.mail_outline_rounded,
                color: RzColors.accent),
            title: const Text('Email support'),
            subtitle: const Text('support@flarex.app'),
            trailing: const Icon(Icons.open_in_new_rounded,
                color: RzColors.textTertiary),
          ),
          ListTile(
            onTap: () => _sendEmail('FLAREX KING%20Problem%20Report'),
            leading:
                const Icon(Icons.bug_report_outlined, color: RzColors.accent),
            title: const Text('Report a problem'),
            subtitle: const Text('Email us what went wrong'),
            trailing: const Icon(Icons.chevron_right_rounded,
                color: RzColors.textTertiary),
          ),
          ListTile(
            onTap: () => context.push('/settings/privacy'),
            leading: const Icon(Icons.gavel_rounded, color: RzColors.accent),
            title: const Text('Terms & privacy policy'),
            trailing: const Icon(Icons.chevron_right_rounded,
                color: RzColors.textTertiary),
          ),
          ListTile(
            onTap: () => context.push('/settings/about'),
            leading:
                const Icon(Icons.info_outline_rounded, color: RzColors.accent),
            title: const Text('About FLAREX KING'),
            trailing: const Icon(Icons.chevron_right_rounded,
                color: RzColors.textTertiary),
          ),
        ],
      ),
    );
  }
}

/// Expandable FAQ row — tapping reveals the real answer inline (no dead
/// "articles opening" toasts).
class _TopicTile extends StatefulWidget {
  final (IconData, String, String, String) t;

  const _TopicTile({required this.t});

  @override
  State<_TopicTile> createState() => _TopicTileState();
}

class _TopicTileState extends State<_TopicTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return Container(
      margin: const EdgeInsets.only(top: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: _open ? RzColors.surface : Colors.transparent,
      ),
      child: Column(
        children: [
          ListTile(
            onTap: () => setState(() => _open = !_open),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            leading: Icon(t.$1, color: RzColors.accent, size: 22),
            title: Text(t.$2,
                style: const TextStyle(
                    fontFamily: ReelzoTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: RzColors.textPrimary)),
            subtitle: Text(t.$3,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11)),
            trailing: AnimatedRotation(
              turns: _open ? 0.25 : 0,
              duration: const Duration(milliseconds: 180),
              child: const Icon(Icons.chevron_right_rounded,
                  color: RzColors.textTertiary),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 180),
            crossFadeState:
                _open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                t.$4,
                style: const TextStyle(
                    fontSize: 12,
                    height: 1.55,
                    color: RzColors.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
