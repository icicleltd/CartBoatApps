import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/theme/app_colors.dart';
import 'cartboat_logo.dart';

/// What every image slot shows when the picture is missing or fails to load: a quiet
/// tile with the CartBoat cart mark (or a plain picture icon when the slot is tiny).
class ImagePlaceholder extends StatelessWidget {
  const ImagePlaceholder({super.key, this.background, this.icon});

  final Color? background;

  /// Overrides the cart mark with a specific icon (e.g. a storefront for a shop).
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: background ?? p.surfaceAlt,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 120.0;
          final h = constraints.maxHeight.isFinite ? constraints.maxHeight : w;
          final side = w < h ? w : h;
          // tiny slots (a 42dp thumbnail) get an icon, bigger ones the brand mark
          if (icon != null || side < 56) {
            return Center(
              child: AppIcon(
                icon ?? PhosphorIconsRegular.image,
                color: p.muted.withValues(alpha: 0.6),
                size: (side * 0.45).clamp(16.0, 30.0),
              ),
            );
          }
          return Center(
            child: Opacity(
              opacity: 0.85,
              child: CartBoatMark(size: (side * 0.42).clamp(28.0, 72.0), colors: MarkColors.muted(p)),
            ),
          );
        },
      ),
    );
  }
}

/// Network image with a calm placeholder, a soft fade-in, decode-size hints
/// (keeps scrolling smooth) and a graceful fallback for missing or broken URLs.
class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.fallbackIcon,
    this.background,
    this.decodeWidth,
    this.fallback,
  });

  final String? url;
  final BoxFit fit;
  final IconData? fallbackIcon;
  final Color? background;

  /// Logical width hint used to downsample the decoded bitmap.
  final double? decodeWidth;

  /// Shown when the URL is missing or fails to load.
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final bg = background ?? context.palette.surfaceAlt;
    final fallback = this.fallback ?? ImagePlaceholder(background: bg, icon: fallbackIcon);
    final u = url;
    if (u == null || u.isEmpty) return fallback;

    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final w = decodeWidth ?? (constraints.maxWidth.isFinite ? constraints.maxWidth : 400);
        final cacheW = (w * dpr).clamp(64, 1600).round();
        return CachedNetworkImage(
          imageUrl: u,
          fit: fit,
          memCacheWidth: cacheW,
          fadeInDuration: const Duration(milliseconds: 240),
          fadeOutDuration: const Duration(milliseconds: 120),
          placeholder: (_, _) => this.fallback ?? ColoredBox(color: bg),
          errorWidget: (_, _, _) => fallback,
        );
      },
    );
  }
}
