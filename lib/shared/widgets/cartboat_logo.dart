import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Which artwork variant of the cart mark to use.
///
/// All variants come from the one official CartBoat logo: [tile] is the app
/// icon (mark on the brand-blue tile), [onTide] keeps the original white and
/// yellow colours for dark or blue surfaces, [onSurface] swaps the white parts
/// for ink so it reads on light surfaces and [muted] is a quiet grey version
/// for empty states.
class MarkColors {
  const MarkColors._(this.asset, this.aspect);

  final String asset;
  final double aspect;

  static const _markAspect = 930 / 644;

  static const tile = MarkColors._('assets/brand/cartboat_icon.png', 1);
  static const onTide = MarkColors._('assets/brand/logo_mark.png', _markAspect);
  static const _light = MarkColors._('assets/brand/logo_mark_light.png', _markAspect);
  static const _muted = MarkColors._('assets/brand/logo_mark_muted.png', _markAspect);

  /// Ink version on light surfaces, the original white-and-yellow one on dark surfaces.
  static MarkColors onSurface(AppPalette p) => p.background.computeLuminance() < 0.5 ? onTide : _light;

  static MarkColors muted(AppPalette p) => _muted;
}

/// The CartBoat cart mark (the speeding yellow cart from the logo).
///
/// [size] is the bounding box; the artwork is fitted inside it.
class CartBoatMark extends StatelessWidget {
  const CartBoatMark({super.key, this.size = 48, this.colors = MarkColors.tile});

  final double size;
  final MarkColors colors;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Image.asset(
        colors.asset,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
      ),
    );
  }
}

/// The full CartBoat logo (wordmark + cart). [onDark] picks the original
/// white-and-yellow artwork, otherwise the ink version for light surfaces.
/// Left null it follows the current theme, so the dark "CART" letters never end up
/// on a dark background.
///
/// [fontSize] is kept as the sizing knob of the old text wordmark: the logo is
/// `fontSize * 1.7` tall.
class CartBoatWordmark extends StatelessWidget {
  const CartBoatWordmark({super.key, this.fontSize = 22, this.onDark});

  static const aspect = 1447 / 322;

  final double fontSize;
  final bool? onDark;

  @override
  Widget build(BuildContext context) {
    final height = fontSize * 1.7;
    final dark = onDark ?? context.isDark;
    return Semantics(
      label: 'CartBoat',
      image: true,
      child: Image.asset(
        dark ? 'assets/brand/logo_full.png' : 'assets/brand/logo_full_light.png',
        height: height,
        width: height * aspect,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
      ),
    );
  }
}

/// Horizontal lockup. It is now just the full logo, [markSize] tall.
class CartBoatLockup extends StatelessWidget {
  const CartBoatLockup({super.key, this.markSize = 34, this.fontSize = 21, this.onDark});

  final double markSize;
  final double fontSize;
  final bool? onDark;

  @override
  Widget build(BuildContext context) {
    return CartBoatWordmark(fontSize: markSize / 1.7, onDark: onDark);
  }
}
