import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/shop.dart';
import 'category_visuals.dart';
import 'net_image.dart';
import 'pressable.dart';

/// "Shoroter Golpo" -> "SG"; one word -> its first two letters.
String shopInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  final letters = words.length == 1
      ? words.first.characters.take(2).toString()
      : '${words.first.characters.first}${words[1].characters.first}';
  return letters.toUpperCase();
}

/// Round-cornered shop logo. A shop without a logo (or a broken link) shows its initials
/// on a tinted tile, so the slot never looks empty.
class ShopAvatar extends StatelessWidget {
  const ShopAvatar({super.key, required this.name, this.image, this.size = 48, this.radius});

  final String name;
  final String? image;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final tint = categoryTint(name);
    final r = radius ?? size * 0.3;
    final fallback = Container(
      color: tint.withValues(alpha: context.isDark ? 0.24 : 0.14),
      alignment: Alignment.center,
      child: Text(
        shopInitials(name),
        maxLines: 1,
        style: TextStyle(color: tint, fontWeight: FontWeight.w800, fontSize: size * 0.34, height: 1),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: NetImage(image, decodeWidth: size, fallback: fallback),
      ),
    );
  }
}

/// A shop's wide cover picture, or a soft tinted gradient with a storefront when it has none.
class ShopCover extends StatelessWidget {
  const ShopCover({super.key, required this.name, this.banner, this.decodeWidth});

  final String name;
  final String? banner;
  final double? decodeWidth;

  @override
  Widget build(BuildContext context) {
    final tint = categoryTint(name);
    final isDark = context.isDark;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tint.withValues(alpha: isDark ? 0.34 : 0.22), tint.withValues(alpha: isDark ? 0.12 : 0.06)],
        ),
      ),
      child: Center(child: AppIcon(PhosphorIconsDuotone.storefront, color: tint.withValues(alpha: 0.55), size: 34)),
    );
    return NetImage(banner, decodeWidth: decodeWidth, fallback: fallback);
  }
}

/// "4.6 (12)" with a star; "New" for a shop nobody has rated yet.
class ShopRating extends StatelessWidget {
  const ShopRating({super.key, required this.shop, this.style});

  final Shop shop;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = style ?? context.text.bodySmall;
    if (!shop.hasRating) return Text(context.tr('shop.new'), maxLines: 1, overflow: TextOverflow.ellipsis, style: s);
    // one line that shrinks instead of overflowing a narrow card at large text sizes
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, size: 14, color: p.warning),
          const SizedBox(width: 2),
          Text(shop.ratingAvg.toStringAsFixed(1), style: s?.copyWith(fontWeight: FontWeight.w700, color: p.ink)),
          Text(' (${shop.ratingCount})', style: s),
        ],
      ),
    );
  }
}

/// The card used in the home rail and the "All shops" grid.
class ShopCard extends StatelessWidget {
  const ShopCard({super.key, required this.shop, this.width});

  final Shop shop;
  final double? width;

  /// Height of everything except the (text-scale dependent) name and rating lines.
  static const coverHeight = 78.0;
  static const avatarSize = 46.0;

  /// Total height for a given text scale, so rails can size themselves.
  static double heightFor(double textScale) => coverHeight + avatarSize / 2 + 26 + 58 * textScale;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: () => context.push(Paths.shop(shop.slug)),
      semanticLabel: shop.name,
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  height: coverHeight,
                  width: double.infinity,
                  child: ShopCover(name: shop.name, banner: shop.banner, decodeWidth: 360),
                ),
                Positioned(
                  left: 12,
                  bottom: -avatarSize / 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(avatarSize * 0.3 + 3),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: ShopAvatar(name: shop.name, image: shop.image, size: avatarSize),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: avatarSize / 2 + 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                shop.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleSmall,
              ),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: ShopRating(shop: shop),
            ),
          ],
        ),
      ),
    );
  }
}
