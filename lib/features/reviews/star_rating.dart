import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/widgets/pressable.dart';
import '../../core/l10n/strings.dart';

/// Read-only star row (supports half stars for averages).
class StarRow extends StatelessWidget {
  const StarRow(this.rating, {super.key, this.size = 16});

  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    final on = context.palette.warning;
    final off = context.palette.line;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i - 0.25
                ? Icons.star_rounded
                : (rating >= i - 0.75 ? Icons.star_half_rounded : Icons.star_rounded),
            size: size,
            color: rating >= i - 0.75 ? on : off,
          ),
      ],
    );
  }
}

/// Tappable 1–5 star input.
class StarPicker extends StatelessWidget {
  const StarPicker({super.key, required this.value, required this.onChanged, this.size = 40});

  final int value;
  final ValueChanged<int> onChanged;
  final double size;

  static const _labelKeys = [
    'g.star.tap',
    'g.star.poor',
    'g.star.fair',
    'g.star.good',
    'g.star.very_good',
    'g.star.excellent',
  ];

  /// Caption for a 0-5 rating in the user's language.
  static String label(BuildContext context, int rating) => context.tr(_labelKeys[rating.clamp(0, 5)]);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Pressable(
            scale: 0.85,
            semanticLabel: context.tr('f.out_of_5_stars', {'i': i}),
            selected: i <= value,
            minTapTarget: kMinTapTarget,
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(i);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Icon(Icons.star_rounded, size: size, color: i <= value ? p.warning : p.line),
            ),
          ),
      ],
    );
  }
}
