import 'package:flutter/material.dart';

/// CartBoat brand palette.
///
/// Tide (deep sea teal) carries the brand, Sail (coral) is reserved for
/// deals and moments of delight, Seafoam is a soft highlight, and the warm
/// Sand neutrals keep the UI calm so product photos stay the hero.
abstract final class BrandColors {
  // Tide — primary
  static const tide900 = Color(0xFF012A7A);
  static const tide800 = Color(0xFF013AA3);
  static const tide700 = Color(0xFF014FD3);
  static const tide600 = Color(0xFF1560E8);
  static const tide500 = Color(0xFF3B82F6);
  static const tide300 = Color(0xFF8DB8FF);
  static const tide100 = Color(0xFFD6E5FF);
  static const tide50 = Color(0xFFEEF4FF);

  // Sail — accent
  static const sail600 = Color(0xFFF0532A);
  static const sail500 = Color(0xFFFF6A3D);
  static const sail400 = Color(0xFFFF8A5C);
  static const sailInk = Color(0xFFC93D16);
  static const sail100 = Color(0xFFFFE3D9);
  static const sail50 = Color(0xFFFFF2EC);

  // Seafoam — highlight
  static const seafoam = Color(0xFFBBD6FF);
  static const seafoamSoft = Color(0xFFE3EEFF);

  // Ink & Sand — neutrals
  static const ink900 = Color(0xFF0F1B24);
  static const ink700 = Color(0xFF3A4752);
  static const ink500 = Color(0xFF6B7782);
  static const ink300 = Color(0xFFA9B2BA);
  static const sand200 = Color(0xFFE6E2DA);
  static const sand100 = Color(0xFFF2EEE7);
  static const sand50 = Color(0xFFFAF8F4);
  static const white = Color(0xFFFFFFFF);

  // Semantic
  static const success = Color(0xFF1F9D6B);
  static const warning = Color(0xFFE9A23B);
  static const danger = Color(0xFFE5484D);
  static const info = Color(0xFF2F80ED);
}

/// Gradient for self-contained banners that carry WHITE copy (the account
/// "Become a seller" card, the flash-sale promo): both stops stay >= 4.5:1 with
/// white, in light and dark mode (checked in `test/contrast_test.dart`).
const List<Color> kCoralBannerColors = [Color(0xFFCC3B14), Color(0xFFA82E0C)];

/// Same idea for the brand-blue cards (account hero, rewards).
const List<Color> kTealBannerColors = [Color(0xFF1560E8), Color(0xFF013AA3)];

/// Opacity used for secondary white text on those banners (>= 4.5:1 on every stop).
const double kBannerSecondaryAlpha = 0.97;

/// Theme-aware semantic colours, available through `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.line,
    required this.ink,
    required this.inkSoft,
    required this.muted,
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.accent,
    required this.accentInk,
    required this.accentSoft,
    required this.onAccent,
    required this.fieldLine,
    required this.seafoam,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.skeleton,
    required this.skeletonHighlight,
    required this.shadow,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color line;
  final Color ink;
  final Color inkSoft;
  final Color muted;
  final Color primary;
  final Color onPrimary;
  final Color primarySoft;
  final Color accent;
  final Color accentInk;
  final Color accentSoft;

  /// Text/icon colour that is readable on a filled [accent] surface (>= 4.5:1).
  final Color onAccent;

  /// Border of inputs and outlined controls (>= 3:1 against surface/background).
  final Color fieldLine;
  final Color seafoam;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color skeleton;
  final Color skeletonHighlight;
  final Color shadow;

  static const light = AppPalette(
    background: BrandColors.sand50,
    surface: BrandColors.white,
    surfaceAlt: BrandColors.sand100,
    line: BrandColors.sand200,
    ink: BrandColors.ink900,
    inkSoft: BrandColors.ink700,
    muted: Color(0xFF55606B), // 5.9:1 on every light surface (ink500 was 3.96:1 on sand100)
    primary: BrandColors.tide700,
    onPrimary: BrandColors.white,
    primarySoft: BrandColors.tide50,
    accent: Color(0xFFCC3B14), // white on it is 5.0:1 (sail500 was 2.85:1)
    accentInk: Color(0xFFB53410),
    accentSoft: BrandColors.sail50,
    onAccent: BrandColors.white,
    fieldLine: Color(0xFF7F8A91),
    seafoam: BrandColors.seafoam,
    success: Color(0xFF12754A),
    successSoft: Color(0xFFE3F5EC),
    warning: Color(0xFF8A5808),
    warningSoft: Color(0xFFFDF1DC),
    danger: Color(0xFFBE2329),
    dangerSoft: Color(0xFFFDE8E8),
    skeleton: Color(0xFFEDE9E2),
    skeletonHighlight: Color(0xFFF8F6F2),
    shadow: Color(0x140F1B24),
  );

  static const dark = AppPalette(
    background: Color(0xFF0A1226),
    surface: Color(0xFF111B33),
    surfaceAlt: Color(0xFF182544),
    line: Color(0xFF243357),
    ink: Color(0xFFEEF2FA),
    inkSoft: Color(0xFFC3CCDE),
    muted: Color(0xFF8D98B0),
    primary: BrandColors.tide300,
    onPrimary: Color(0xFF011A4D),
    primarySoft: Color(0xFF132A5A),
    accent: Color(0xFFFF7A50),
    accentInk: Color(0xFFFF9B78),
    accentSoft: Color(0xFF3A2019),
    onAccent: Color(0xFF1A0A04), // dark text on coral: 7.5:1 (white was 2.58:1)
    fieldLine: Color(0xFF5F6F91),
    seafoam: BrandColors.seafoam,
    success: Color(0xFF3CC48D),
    successSoft: Color(0xFF13302A),
    warning: Color(0xFFF2B85B),
    warningSoft: Color(0xFF3A2D16),
    danger: Color(0xFFFF6B6F),
    dangerSoft: Color(0xFF3A1A1C),
    skeleton: Color(0xFF182544),
    skeletonHighlight: Color(0xFF223259),
    shadow: Color(0x66000000),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceAlt: l(surfaceAlt, other.surfaceAlt),
      line: l(line, other.line),
      ink: l(ink, other.ink),
      inkSoft: l(inkSoft, other.inkSoft),
      muted: l(muted, other.muted),
      primary: l(primary, other.primary),
      onPrimary: l(onPrimary, other.onPrimary),
      primarySoft: l(primarySoft, other.primarySoft),
      accent: l(accent, other.accent),
      accentInk: l(accentInk, other.accentInk),
      accentSoft: l(accentSoft, other.accentSoft),
      onAccent: l(onAccent, other.onAccent),
      fieldLine: l(fieldLine, other.fieldLine),
      seafoam: l(seafoam, other.seafoam),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      warning: l(warning, other.warning),
      warningSoft: l(warningSoft, other.warningSoft),
      danger: l(danger, other.danger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      skeleton: l(skeleton, other.skeleton),
      skeletonHighlight: l(skeletonHighlight, other.skeletonHighlight),
      shadow: l(shadow, other.shadow),
    );
  }
}

extension PaletteX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
