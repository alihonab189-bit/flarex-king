import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import '../models/post_model.dart';
import 'rz_media.dart';

/// Media resolver — handles network URLs, local file paths and assets.
Widget mediaImage(String src,
    {BoxFit fit = BoxFit.cover, double? width, double? height}) {
  return RzMediaImage(src: src, fit: fit, width: width, height: height);
}

/// 3-column profile media grid with carousel badges & view overlays.
class MediaGrid extends StatelessWidget {
  final List<Post> posts;
  final void Function(Post)? onTap;

  const MediaGrid({super.key, required this.posts, this.onTap});

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.all(1),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 1,
          crossAxisSpacing: 1,
          childAspectRatio: 1,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) {
            final p = posts[i];
            return GestureDetector(
              onTap: () {
                if (onTap != null) {
                  onTap!(p);
                } else {
                  context.push('/post/${p.id}'); // default: post detail
                }
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  mediaImage(p.media.first.src),
                  if (p.isCarousel)
                    const Positioned(
                      top: 7,
                      right: 7,
                      child: Icon(Icons.collections_rounded,
                          size: 15, color: Colors.white, shadows: [
                        Shadow(blurRadius: 6, color: Colors.black54)
                      ]),
                    ),
                ],
              ),
            );
          },
          childCount: posts.length,
        ),
      ),
    );
  }
}
