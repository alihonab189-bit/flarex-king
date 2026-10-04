import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/reelzo_theme.dart';
import '../models/user_model.dart';
import 'rz_media.dart';

/// Reelzo avatar with gradient story-ring + online dot + verified tick.
class AppAvatar extends StatelessWidget {
  final String src;
  final double size;
  final bool ring; // story ring
  final bool ringSeen;
  final bool online;
  final VoidCallback? onTap;

  const AppAvatar({
    super.key,
    required this.src,
    this.size = 44,
    this.ring = false,
    this.ringSeen = false,
    this.online = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final inner = _Image(src: src, size: size);
    final body = ring
        ? Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: ringSeen
                  ? const LinearGradient(colors: [
                      RzColors.textTertiary,
                      RzColors.textTertiary
                    ])
                  : RzColors.storyRing,
            ),
            child: Container(
              padding: const EdgeInsets.all(2),
              color: RzColors.background,
              child: inner,
            ),
          )
        : inner;

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          body,
          if (online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: size * 0.3,
                height: size * 0.3,
                decoration: BoxDecoration(
                  color: RzColors.online,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: RzColors.background, width: size * 0.07),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Compact user row used in follow lists, likes, search.
class UserTile extends StatelessWidget {
  final RzUser user;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  const UserTile({
    super.key,
    required this.user,
    this.subtitle,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: AppAvatar(src: user.avatar, size: 46, online: user.isOnline),
      title: Row(
        children: [
          Flexible(
            child: Text(
              user.username,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: ReelzoTheme.fontFamily,
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: RzColors.textPrimary,
              ),
            ),
          ),
          if (user.verified) ...[
            const SizedBox(width: 4),
            const VerifiedBadge(size: 14),
          ],
        ],
      ),
      subtitle: Text(
        subtitle ?? user.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: trailing,
    );
  }
}

/// Gradient verified badge.
class VerifiedBadge extends StatelessWidget {
  final double size;

  const VerifiedBadge({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        gradient: RzColors.brandGradient,
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.check_rounded,
          size: size * 0.68, color: Colors.white, weight: 900),
    );
  }
}

class _Image extends StatelessWidget {
  final String src;
  final double size;

  const _Image({required this.src, required this.size});

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(size / 2);
    // FLAREX vault refs / base64 avatars — resolved through the media
    // layer (RzMediaImage) so vault:// avatars render from the 3GB vault.
    if (src.startsWith('vault://') ||
        src.startsWith('rtdb://') ||
        src.startsWith('data:')) {
      return ClipRRect(
        borderRadius: shape,
        child: RzMediaImage(
          src: src,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
    if (src.startsWith('http')) {
      return ClipRRect(
        borderRadius: shape,
        child: CachedNetworkImage(
          imageUrl: src,
          width: size,
          height: size,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
              color: RzColors.surfaceHigh), // avoid spinner flash
          errorWidget: (_, __, ___) => Container(
            color: RzColors.surfaceHigh,
            child: Icon(Icons.person_rounded,
                size: size * 0.5, color: RzColors.textTertiary),
          ),
        ),
      );
    }
    if (src.startsWith('/')) {
      // Local file avatar (picked photo saved to documents dir).
      return ClipRRect(
        borderRadius: shape,
        child: Image.file(
          File(src),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: RzColors.surfaceHigh,
            child: Icon(Icons.person_rounded,
                size: size * 0.5, color: RzColors.textTertiary),
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: shape,
      child: Image.asset(src, width: size, height: size, fit: BoxFit.cover),
    );
  }
}
