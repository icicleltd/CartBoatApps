import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/category.dart';
import 'package:cartboat/data/models/product.dart';
import 'package:cartboat/features/categories/explore_screen.dart';
import 'package:cartboat/features/home/home_screen.dart';
import 'package:cartboat/shared/widgets/product_card.dart';
import 'package:cartboat/state/catalog_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Home and Explore at the DEFAULT text scale (1.0) and a mild one (1.3), in
/// both themes, with the REAL Plus Jakarta Sans loaded (the default test font,
/// Ahem, has different metrics and hid a 6px overflow in the product rail).
class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      Future.error(DioException.connectionError(requestOptions: options, reason: 'offline'));

  @override
  void close({bool force = false}) {}
}

ProductSummary _product(int i) => ProductSummary(
  id: 'p$i',
  name: 'Slim Fit Cargo Pants with a rather long descriptive name $i',
  slug: 'pants-$i',
  images: const [],
  price: 1450,
  discount: 10,
  priceMin: 1450,
  priceMax: 1890,
  totalStock: 5,
  variantCount: 3,
  condition: ProductCondition.values.first,
  tags: const [],
  sellerId: 's1',
  category: const CategoryRef(id: 'c1', name: 'Fashion', slug: 'fashion'),
);

List<CategoryNode> _categories() => [
  for (var i = 0; i < 8; i++)
    CategoryNode(
      name: i.isEven ? 'Electronics & Home Appliances $i' : 'Fashion $i',
      slug: 'cat-$i',
      slugPath: ['cat-$i'],
      depth: 0,
      sellerCount: 12,
    ),
];

Future<void> _loadRealFont() async {
  final loader = FontLoader('PlusJakartaSans');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    loader.addFont(rootBundle.load('assets/fonts/PlusJakartaSans-$w.ttf'));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadRealFont);
  final themes = {'light': AppTheme.light, 'dark': AppTheme.dark};

  group('ProductRail', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final theme in themes.entries) {
        testWidgets('cards fit their rail at ${scale}x (${theme.key}), real font', (tester) async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final errors = <String>[];
          final previous = FlutterError.onError;
          FlutterError.onError = (details) => errors.add(details.exceptionAsString());
          tester.view.physicalSize = const Size(1080, 1920);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [prefsProvider.overrideWithValue(prefs)],
              child: MaterialApp(
                theme: theme.value(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: ProductRail(products: [for (var i = 0; i < 4; i++) _product(i)], heroScope: 't'),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          FlutterError.onError = previous;
          expect(errors, isEmpty, reason: errors.join('\n---\n'));
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
        });
      }
    }
  });

  final screens = <String, Widget Function()>{'home': () => const HomeScreen(), 'explore': () => const ExploreScreen()};

  for (final scale in [1.0, 1.3, 2.0]) {
    for (final theme in themes.entries) {
      for (final screen in screens.entries) {
        testWidgets('${screen.key} (${theme.key}) has no overflow at ${scale}x text, real font, 360 wide', (
          tester,
        ) async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final errors = <String>[];
          final previous = FlutterError.onError;
          FlutterError.onError = (details) {
            final info = details.informationCollector?.call().map((n) => n.toString()).join('\n') ?? '';
            errors.add('${details.exceptionAsString()}\n$info');
          };
          // 360 wide, very tall: sliver lists only lay out what is on screen, so a
          // tall viewport makes every rail and grid on the screen get measured.
          tester.view.physicalSize = const Size(1080, 9000);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                prefsProvider.overrideWithValue(prefs),
                httpClientAdapterProvider.overrideWithValue(_OfflineAdapter()),
                categoryMenuProvider.overrideWith((ref) async => _categories()),
                productRailProvider.overrideWith((ref, query) async => [for (var i = 0; i < 6; i++) _product(i)]),
              ],
              retry: (_, _) => null,
              child: MaterialApp(
                theme: theme.value(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: screen.value(),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 2));
          await tester.pump(const Duration(seconds: 2));
          FlutterError.onError = previous;
          expect(errors, isEmpty, reason: errors.join('\n---\n'));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 2));
        });
      }
    }
  }
}
