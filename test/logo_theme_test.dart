import 'package:cartboat/core/theme/app_colors.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/shared/widgets/cartboat_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String _asset(WidgetTester tester) {
  final image = tester.widget<Image>(find.byType(Image));
  return (image.image as AssetImage).assetName;
}

void main() {
  testWidgets('the wordmark uses the ink artwork on light and the white artwork on dark', (tester) async {
    for (final dark in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: const Scaffold(body: CartBoatWordmark(fontSize: 17)),
        ),
      );
      await tester.pumpAndSettle(); // MaterialApp animates a theme change
      expect(_asset(tester), dark ? 'assets/brand/logo_full.png' : 'assets/brand/logo_full_light.png');
    }
  });

  testWidgets('an explicit onDark still wins (splash / about sit on brand blue in both themes)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: CartBoatWordmark(fontSize: 17, onDark: true)),
      ),
    );
    expect(_asset(tester), 'assets/brand/logo_full.png');
  });

  test('the empty-state mark is readable on both palettes', () {
    expect(MarkColors.onSurface(AppPalette.dark).asset, MarkColors.onTide.asset);
    expect(MarkColors.onSurface(AppPalette.light).asset, isNot(MarkColors.onTide.asset));
  });
}
