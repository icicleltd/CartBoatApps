import 'dart:typed_data';

import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/category.dart';
import 'package:cartboat/features/account/account_screen.dart';
import 'package:cartboat/features/account/delete_account_screen.dart';
import 'package:cartboat/features/safety/blocked_shops_screen.dart';
import 'package:cartboat/features/categories/explore_screen.dart';
import 'package:cartboat/features/home/home_screen.dart';
import 'package:cartboat/state/catalog_providers.dart';
import 'package:dio/dio.dart';
import 'package:cartboat/features/auth/login_screen.dart';
import 'package:cartboat/features/auth/register_screen.dart';
import 'package:cartboat/features/cart/cart_screen.dart';
import 'package:cartboat/features/checkout/checkout_screen.dart';
import 'package:cartboat/features/chat/messages_screen.dart';
import 'package:cartboat/features/onboarding/onboarding_screen.dart';
import 'package:cartboat/features/rewards/rewards_screen.dart';
import 'package:cartboat/features/seller/become_seller_screen.dart';
import 'package:cartboat/features/support/support_screens.dart';
import 'package:cartboat/data/models/product.dart';
import 'package:cartboat/features/wishlist/wishlist_screen.dart';
import 'package:cartboat/shared/widgets/product_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// No network in tests: every request fails at once, like a phone in a tunnel.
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
);

/// Categories with deliberately long names, to stress the home strip and the Explore grid.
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

/// People with large system fonts (or accessibility settings) run the app at
/// 1.5–2x text. At 360x640 (a small phone) nothing may overflow.
///
/// The test font (Ahem) is wider than the real typeface, so a pass here is a conservative result that does
/// not depend on which font ships with the app.
void main() {
  final screens = <String, Widget Function()>{
    'home (promo banner, category strip, rails)': () => const HomeScreen(),
    'explore (hero, category grid)': () => const ExploreScreen(),
    'onboarding': () => const OnboardingScreen(),
    'login': () => const LoginScreen(),
    'register': () => const RegisterScreen(),
    'become seller': () => const BecomeSellerScreen(),
    'cart': () => const CartScreen(),
    'checkout': () => const CheckoutScreen(),
    'account': () => const AccountScreen(),
    'delete account': () => const DeleteAccountScreen(),
    'blocked shops (guest empty state)': () => const BlockedShopsScreen(),
    'wishlist (empty state)': () => const WishlistScreen(),
    'rewards (guest empty state)': () => const RewardsScreen(),
    'messages (guest empty state)': () => const MessagesScreen(),
    'support (guest empty state)': () => const SupportScreen(),
  };

  const seededCart =
      '[{"variantId":"v1","productId":"p1","sellerId":"s1","name":"Slim Fit Cargo Pants with a long descriptive name",'
      '"slug":"pants","price":1450,"originalPrice":1611,"stock":3,"quantity":2,"image":null,'
      '"attributes":[{"key":"color","value":"Olive Green"},{"key":"size","value":"32"}],"sellerName":"Rupbaan Shop"}]';

  productGridTests();

  for (final scale in [1.3, 1.5, 2.0]) {
    for (final entry in screens.entries) {
      testWidgets('${entry.key} has no overflow at ${scale}x text on 360x640', (tester) async {
        SharedPreferences.setMockInitialValues({'cb_cart': seededCart});
        final prefs = await SharedPreferences.getInstance();

        // Collect layout errors together with the widget that caused them, so a
        // failure names the exact Row/Column instead of just "overflowed by N px".
        final errors = <String>[];
        final previous = FlutterError.onError;
        FlutterError.onError = (details) {
          final info = details.informationCollector?.call().map((n) => n.toString()).join('\n') ?? '';
          errors.add('${details.exceptionAsString()}\n$info');
        };

        tester.view.physicalSize = const Size(1080, 1920);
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
              theme: AppTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: entry.value(),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 2));
        // flutter_test requires the original handler to be back before the test ends
        FlutterError.onError = previous;
        expect(errors, isEmpty, reason: errors.join('\n---\n'));
        expect(tester.takeException(), isNull);

        // let flutter_animate timers finish before the tree is torn down
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      });
    }
  }
}

/// The product grid reserves a fixed height per card for the name/price block.
/// That block grows with the font size, so the grid's row height must too.
void productGridTests() {
  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('product grid cards fit at ${scale}x text on 360x640', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final errors = <String>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        final info = details.informationCollector?.call().map((n) => n.toString()).join('\n') ?? '';
        errors.add('${details.exceptionAsString()}\n$info');
      };
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final products = [
        for (var i = 0; i < 4; i++)
          ProductSummary(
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
          ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [prefsProvider.overrideWithValue(prefs)],
          retry: (_, _) => null,
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: CustomScrollView(
                slivers: [ProductSliverGrid(products: products, heroScope: 'test')],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      FlutterError.onError = previous;
      expect(errors, isEmpty, reason: errors.join('\n---\n'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
