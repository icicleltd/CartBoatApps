import 'package:cartboat/core/theme/app_colors.dart';
import 'package:flutter/painting.dart';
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
