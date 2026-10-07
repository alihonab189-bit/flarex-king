import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/reelzo_theme.dart';
import '../../providers/auth_providers.dart';
import '../../providers/chat_providers.dart';
import '../../providers/feed_providers.dart';
import '../../providers/settings_providers.dart';
import '../settings/whats_new.dart';

/// 5-tab shell: Home · Explore · Create(+) · Reels · Profile
/// Floating frosted pill nav bar — the signature Reelzo chrome.
class MainShell extends ConsumerStatefulWidget {
  final String location;
  final Widget child;

  const MainShell({super.key, required this.location, required this.child});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  @override
  void initState() {
    super.initState();
    // WHAT'S NEW — one Bengali sheet per version, after the first frame
    // settles so it never races the router or the world restore.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) RzWhatsNew.maybeShow(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final child = widget.child;
    final me = ref.watch(meProvider);
    final unread = ref.watch(unreadCountProvider);
    final chatsUnread = ref
        .watch(chatListProvider)
        .fold<int>(0, (a, c) => a + c.unreadCount);
    final lang = ref.watch(settingsProvider).language;
    String t(String k) => RzL10n.tLang(lang, k);

    return Scaffold(
      extendBody: true,
      backgroundColor: RzColors.background,
      body: Stack(
        children: [
          Positioned.fill(child: child),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _NavBar(
                index: _indexOf(location),
                unreadBadge: unread,
                chatBadge: chatsUnread,
                avatar: me.avatar,
                lang: lang,
                onTap: (i) {
                  switch (i) {
                    case 0:
                      context.go('/home');
                    case 1:
                      context.go('/explore');
                    case 2:
                      openCreateSheet(context);
                    case 3:
                      context.go('/reels');
                    case 4:
                      context.go('/profile');
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _indexOf(String location) {
    if (location.startsWith('/explore')) return 1;
    if (location.startsWith('/reels')) return 3;
    if (location.startsWith('/profile')) return 4;
    return 0;
  }
}

class _NavBar extends StatelessWidget {
  final int index;
  final int unreadBadge;
  final int chatBadge;
  final String avatar;
  final String lang;
  final ValueChanged<int> onTap;

  const _NavBar({
    required this.index,
    required this.unreadBadge,
    required this.chatBadge,
    required this.avatar,
    required this.lang,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    String t(String k) => RzL10n.tLang(lang, k);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xE6101018),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: RzColors.stroke),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.5),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _Tab(
                icon: index == 0
                    ? Icons.home_rounded
                    : Icons.home_outlined,
                label: t('Home'),
                active: index == 0,
                badge: chatBadge > 0 ? chatBadge : 0,
                onTap: () => onTap(0),
              ),
              _Tab(
                icon: index == 1
                    ? Icons.search_rounded
                    : Icons.search_outlined,
                label: t('Explore'),
                active: index == 1,
                onTap: () => onTap(1),
              ),
              _CreateButton(onTap: () => onTap(2)),
              _Tab(
                icon: index == 3
                    ? Icons.play_circle_fill_rounded
                    : Icons.play_circle_outline_rounded,
                label: t('Reels'),
                active: index == 3,
                onTap: () => onTap(3),
              ),
              _ProfileTab(
                avatar: avatar,
                active: index == 4,
                onTap: () => onTap(4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  const _Tab({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: RzTheme.fast,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? RzColors.brandViolet.withValues(alpha: 0.16)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 23,
                    color: active ? RzColors.accent : RzColors.textSecondary),
                const SizedBox(height: 2),
                Text(label,
                    style: TextStyle(
                        fontFamily: ReelzoTheme.fontFamily,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: active
                            ? RzColors.accent
                            : RzColors.textSecondary)),
              ],
            ),
            if (badge > 0)
              Positioned(
                right: -6,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    gradient: RzColors.liveGradient,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text('$badge',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CreateButton extends StatelessWidget {
  final VoidCallback onTap;

  const _CreateButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          gradient: RzColors.brandGradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: RzColors.brandPink.withValues(alpha: 0.45),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
      ),
    );
  }
}

class _ProfileTab extends StatelessWidget {
  final String avatar;
  final bool active;
  final VoidCallback onTap;

  const _ProfileTab(
      {required this.avatar, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedOpacity(
        duration: RzTheme.fast,
        opacity: active ? 1 : 0.55,
        child: Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: active ? RzColors.brandGradient : null,
            border: active ? null : Border.all(color: RzColors.stroke, width: 1.4),
          ),
          child: CircleAvatar(
            radius: 14,
            backgroundColor: const Color(0xFF1A1826),
            // Avatar src can be an asset, an https URL or a LOCAL FILE
            // (the photo picked in Edit profile) — resolve all three.
            backgroundImage: avatar.startsWith('http')
                ? NetworkImage(avatar)
                : avatar.startsWith('/')
                    ? FileImage(File(avatar))
                    : AssetImage(avatar) as ImageProvider,
          ),
        ),
      ),
    );
  }
}
