import 'package:cartboat/core/theme/app_colors.dart';
import 'package:cartboat/features/home/widgets/promo_carousel.dart';
import 'package:cartboat/shared/widgets/category_visuals.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.x contrast of the theme tokens: text needs 4.5:1, UI component edges
/// (input borders, filled badges' text) need 3:1 (4.5:1 for text inside them).
double ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  final themes = {'light': AppPalette.light, 'dark': AppPalette.dark};

  // Selected ChoiceChips (review sort, ticket category, proof kind) sit on `primary`.
  // The default label colour was `ink` on `primary` (2.4:1 light, 1.9:1 dark).
  for (final entry in {'light': AppTheme.light, 'dark': AppTheme.dark}.entries) {
    testWidgets('ChoiceChip labels are readable when selected and not (${entry.key})', (tester) async {
      final theme = entry.value();
      final p = entry.key == 'light' ? AppPalette.light : AppPalette.dark;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Row(
              children: [
                ChoiceChip(label: const Text('on'), selected: true, onSelected: (_) {}),
                ChoiceChip(label: const Text('off'), selected: false, onSelected: (_) {}),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      // the colour Flutter actually paints the label with
      Color labelColor(String t) => DefaultTextStyle.of(tester.element(find.text(t))).style.color!;

      expect(ratio(labelColor('on'), p.primary), greaterThanOrEqualTo(4.5), reason: 'selected chip: label on primary');
      expect(
        ratio(labelColor('off'), p.surface),
        greaterThanOrEqualTo(4.5),
        reason: 'unselected chip: label on surface',
      );
    });
  }

  for (final entry in themes.entries) {
    final name = entry.key;
    final p = entry.value;

    group('$name theme', () {
      test('body and secondary text >= 4.5:1 on every surface they can sit on', () {
        final surfaces = {
          'background': p.background,
          'surface': p.surface,
          'surfaceAlt': p.surfaceAlt,
          'primarySoft': p.primarySoft,
          'accentSoft': p.accentSoft,
          'successSoft': p.successSoft,
          'warningSoft': p.warningSoft,
          'dangerSoft': p.dangerSoft,
        };
        final texts = {
          'ink': p.ink,
          'inkSoft': p.inkSoft,
          'muted': p.muted,
          'primary': p.primary,
          'accentInk': p.accentInk,
        };
        for (final s in surfaces.entries) {
          for (final t in texts.entries) {
            expect(ratio(t.value, s.value), greaterThanOrEqualTo(4.5), reason: '$name: ${t.key} on ${s.key}');
          }
        }
      });

      test('status text (success / warning / danger) >= 4.5:1 on page surfaces and its own tint', () {
        final pairs = {
          'success': (p.success, p.successSoft),
          'warning': (p.warning, p.warningSoft),
          'danger': (p.danger, p.dangerSoft),
        };
        for (final e in pairs.entries) {
          final (fg, soft) = e.value;
          for (final bg in [p.background, p.surface, p.surfaceAlt, soft]) {
            expect(ratio(fg, bg), greaterThanOrEqualTo(4.5), reason: '$name: ${e.key} text');
          }
        }
      });

      test('text on filled controls >= 4.5:1', () {
        expect(ratio(p.onPrimary, p.primary), greaterThanOrEqualTo(4.5), reason: '$name: onPrimary on primary');
        expect(ratio(p.onAccent, p.accent), greaterThanOrEqualTo(4.5), reason: '$name: onAccent on accent');
        // the dark quantity badge: background colour on ink
        expect(ratio(p.background, p.ink), greaterThanOrEqualTo(4.5), reason: '$name: badge');
        // accent used as text (countdown colon, discount price)
        expect(ratio(p.accent, p.surface), greaterThanOrEqualTo(3.0), reason: '$name: accent as large text/icon');
      });

      test('input and outlined-control borders >= 3:1 against the surfaces behind them', () {
        for (final bg in [p.surface, p.background, p.surfaceAlt]) {
          expect(ratio(p.fieldLine, bg), greaterThanOrEqualTo(3.0), reason: '$name: fieldLine');
        }
      });
    });
  }

  test('order status pills (info / violet) keep >= 4.5:1 on their own 12% tint', () {
    final variants = {
      'light': (const Color(0xFF1D63C4), const Color(0xFF5A3FD6), AppPalette.light),
      'dark': (const Color(0xFF8DBBFF), const Color(0xFFB9ADFF), AppPalette.dark),
    };
    for (final e in variants.entries) {
      final (info, violet, p) = e.value;
      for (final fg in [info, violet]) {
        final tint = Color.alphaBlend(fg.withValues(alpha: 0.12), p.surface);
        expect(ratio(fg, tint), greaterThanOrEqualTo(4.5), reason: '${e.key}: ${fg.toARGB32().toRadixString(16)}');
      }
    }
  });

  // ── gradients: text must pass against BOTH end stops (and the worst point is an end stop, because the
  // colours are blended linearly and luminance is monotonic between two stops of one hue family).
  group('gradients that carry text', () {
    const white = Color(0xFFFFFFFF);
    Color secondary(Color bg) => Color.alphaBlend(white.withValues(alpha: kBannerSecondaryAlpha), bg);

    test('white and secondary white text >= 4.5:1 on every promo banner stop', () {
      for (final promo in promos) {
        for (final stop in promo.colors) {
          final label = '${promo.listTitle} ${stop.toARGB32().toRadixString(16)}';
          expect(ratio(white, stop), greaterThanOrEqualTo(4.5), reason: 'title on $label');
          expect(ratio(secondary(stop), stop), greaterThanOrEqualTo(4.5), reason: 'body on $label');
          expect(ratio(promo.accent, stop), greaterThanOrEqualTo(4.5), reason: 'eyebrow (accent) on $label');
        }
      }
    });

    test('coral (account banner, promo) and teal (rewards card, about) banners', () {
      for (final colors in [kCoralBannerColors, kTealBannerColors]) {
        for (final stop in colors) {
          expect(ratio(white, stop), greaterThanOrEqualTo(4.5));
          expect(ratio(secondary(stop), stop), greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('category hero cards pass for every tint / slug', () {
      for (final key in [for (var i = 0; i < 60; i++) 'category-$i', 'electronics', 'fashion', 'grocery', 'a', 'zz']) {
        final (start, end) = categoryHeroColors(key);
        for (final stop in [start, end]) {
          expect(ratio(white, stop), greaterThanOrEqualTo(4.5), reason: 'hero $key');
          expect(ratio(secondary(stop), stop), greaterThanOrEqualTo(4.5), reason: 'hero $key secondary');
        }
      }
    });

    test('chat bubble timestamps (0.9 alpha) >= 4.5:1 in light and dark, mine and theirs', () {
      for (final p in [AppPalette.light, AppPalette.dark]) {
        final mine = (p.onPrimary, p.primary);
        final theirs = (p.ink, p.surface);
        for (final (fg, bubble) in [mine, theirs]) {
          final stamp = Color.alphaBlend(fg.withValues(alpha: 0.9), bubble);
          expect(ratio(stamp, bubble), greaterThanOrEqualTo(4.5));
        }
      }
    });
  });

  test('prints the gradient contrast table', () {
    const white = Color(0xFFFFFFFF);
    Color secondary(Color bg) => Color.alphaBlend(white.withValues(alpha: kBannerSecondaryAlpha), bg);
    String hex(Color c) => c.toARGB32().toRadixString(16).substring(2).toUpperCase();
    final rows = <(String, Color, Color)>[
      for (final promo in promos)
        for (final stop in promo.colors) ('promo "${promo.listTitle}"', white, stop),
      for (final stop in kCoralBannerColors) ('coral banner (account) white', white, stop),
      for (final stop in kCoralBannerColors) ('coral banner secondary', secondary(stop), stop),
      for (final stop in kTealBannerColors) ('teal rewards card white', white, stop),
      for (final stop in kTealBannerColors) ('teal rewards card secondary', secondary(stop), stop),
    ];
    for (final promo in promos) {
      for (final stop in promo.colors) {
        rows.add(('promo "${promo.listTitle}" eyebrow', promo.accent, stop));
      }
    }
    for (final key in ['electronics', 'fashion', 'grocery', 'category-1', 'category-2', 'category-3']) {
      final (a, b) = categoryHeroColors(key);
      rows
        ..add(('category hero "$key" start', white, a))
        ..add(('category hero "$key" end', white, b));
    }
    for (final p in [AppPalette.light, AppPalette.dark]) {
      final name = p == AppPalette.light ? 'light' : 'dark';
      rows
        ..add((
          'chat timestamp, mine ($name)',
          Color.alphaBlend(p.onPrimary.withValues(alpha: 0.9), p.primary),
          p.primary,
        ))
        ..add(('chat timestamp, theirs ($name)', Color.alphaBlend(p.ink.withValues(alpha: 0.9), p.surface), p.surface));
    }
    // ignore: avoid_print
    print('gradient pair'.padRight(40) + 'fg'.padLeft(9) + 'bg'.padLeft(9) + 'ratio'.padLeft(8));
    for (final (name, fg, bg) in rows) {
      // ignore: avoid_print
      print(name.padRight(40) + hex(fg).padLeft(9) + hex(bg).padLeft(9) + ratio(fg, bg).toStringAsFixed(2).padLeft(8));
    }
  });

  test('prints the contrast table', () {
    // ignore: avoid_print
    print('token pair'.padRight(34) + 'light'.padLeft(8) + 'dark'.padLeft(8));
    final rows = <String, double Function(AppPalette)>{
      'muted / surfaceAlt': (p) => ratio(p.muted, p.surfaceAlt),
      'muted / primarySoft': (p) => ratio(p.muted, p.primarySoft),
      'accentInk / surface': (p) => ratio(p.accentInk, p.surface),
      'success / successSoft': (p) => ratio(p.success, p.successSoft),
      'warning / warningSoft': (p) => ratio(p.warning, p.warningSoft),
      'danger / dangerSoft': (p) => ratio(p.danger, p.dangerSoft),
      'onAccent / accent (badges)': (p) => ratio(p.onAccent, p.accent),
      'onPrimary / primary (buttons)': (p) => ratio(p.onPrimary, p.primary),
      'fieldLine / surface (borders)': (p) => ratio(p.fieldLine, p.surface),
      'fieldLine / surfaceAlt (borders)': (p) => ratio(p.fieldLine, p.surfaceAlt),
    };
    for (final r in rows.entries) {
      // ignore: avoid_print
      print(
        r.key.padRight(34) +
            r.value(AppPalette.light).toStringAsFixed(2).padLeft(8) +
            r.value(AppPalette.dark).toStringAsFixed(2).padLeft(8),
      );
    }
  });
}
