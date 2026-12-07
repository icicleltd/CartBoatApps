import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/product.dart';
import 'package:cartboat/data/models/shop.dart';
import 'package:cartboat/data/repositories/catalog_repository.dart';
import 'package:cartboat/data/repositories/shop_repository.dart';
import 'package:cartboat/features/home/widgets/promo_carousel.dart';
import 'package:cartboat/features/home/widgets/shop_hero.dart';
import 'package:cartboat/features/shops/shop_screen.dart';
import 'package:cartboat/features/shops/shops_screen.dart';
import 'package:cartboat/shared/widgets/net_image.dart';
import 'package:cartboat/shared/widgets/shop_visuals.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';


ProductSummary _product(int i) => ProductSummary(
  id: 'p$i',
  name: 'Handmade ceramic mug number $i',
  slug: 'mug-$i',
  images: const [],
  price: 450,
  discount: 0,
  priceMin: 450,
  priceMax: 450,
  totalStock: 9,
  variantCount: 1,
  condition: ProductCondition.brandNew,
  tags: const [],
  sellerId: 'shop1',
  sellerName: 'Shoroter Golpo',
  sellerSlug: 'shoroter-golpo',
  category: const CategoryRef(id: 'c1', name: 'Home', slug: 'home'),
);

const _rated = Shop(
  id: 'shop1',
  name: 'Shoroter Golpo',
  slug: 'shoroter-golpo',
  description: 'Handmade things from Dhaka. We ship every day and answer every message.',
  ratingAvg: 4.6,
  ratingCount: 12,
);
const _newShop = Shop(id: 'shop2', name: 'A very long shop name that keeps going and going', slug: 'long-name');

class _FakeShops implements ShopRepository {
  _FakeShops({this.shops_ = const [_rated, _newShop], this.fail = false});
  final List<Shop> shops_;
  final bool fail;

  @override
  Future<ShopPage> shops({int page = 1, int limit = 12, String? search}) async =>
      ShopPage(items: shops_, page: 1, total: shops_.length, hasNext: false);

  @override
  Future<List<ShopCategory>> categories(String slug) async => const [
    ShopCategory(id: 'c1', name: 'Home', slug: 'home', slugPath: ['home']),
    ShopCategory(id: 'c2', name: 'Kitchen', slug: 'kitchen', slugPath: ['home', 'kitchen'], depth: 1),
  ];

  @override
  Future<ProductPage> products(
    String slug, {
    String? categoryPath,
    ProductSort sort = ProductSort.newest,
    int page = 1,
    int limit = 20,
  }) async => ProductPage(items: [for (var i = 0; i < 4; i++) _product(i)], page: 1, total: 4, hasNext: false);

  @override
  Future<Shop> shop(String slug) async => fail ? throw Exception('boom') : _rated;
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required ShopRepository repo,
  double scale = 1,
  ThemeData? theme,
  List<String>? errors,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final previous = FlutterError.onError;
  if (errors != null) {
    FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(14).join('\n'));
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs), shopRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  // hand the handler back before the test body runs expect()
  FlutterError.onError = previous;
}

void main() {
  group('Shop model', () {
    test('reads the current API shape', () {
      final s = Shop.fromJson({
        '_id': 'a1',
        'name': '  Blue Door  ',
        'slug': 'blue-door',
        'image': 'https://api.cartboat.com/uploads/shops/2026/12/x.webp',
        'banner': [
          {'image': 'https://api.cartboat.com/uploads/banners/2026/12/b.webp', 'title': 't'},
        ],
        'ratingAvg': 4.25,
        'ratingCount': 8,
        'createdAt': '2026-01-05T10:00:00.000Z',
      });
      expect(s.name, 'Blue Door');
      expect(s.image, endsWith('/x.webp'));
      expect(s.banner, endsWith('/b.webp'));
      expect(s.hasRating, isTrue);
      expect(s.memberSince?.year, 2026);
    });

    test('older shops keep the banner as one URL, or one object', () {
      expect(Shop.fromJson({'_id': '1', 'name': 'a', 'slug': 'a', 'banner': 'https://x.test/b.jpg'}).banner, 'https://x.test/b.jpg');
      expect(
        Shop.fromJson({
          '_id': '1',
          'name': 'a',
          'slug': 'a',
          'banner': {'url': 'https://x.test/c.jpg'},
        }).banner,
        'https://x.test/c.jpg',
      );
    });

    test('missing or unusable images become null, http is upgraded to https', () {
      final s = Shop.fromJson({'_id': '1', 'name': 'a', 'slug': 'a', 'image': 'blob:abc', 'banner': ''});
      expect(s.image, isNull);
      expect(s.banner, isNull);
      expect(Shop.fromJson({'_id': '1', 'name': 'a', 'slug': 'a', 'image': 'http://x.test/i.png'}).image, 'https://x.test/i.png');
      expect(s.hasRating, isFalse);
    });

    test('category path joins the slug chain the shop products endpoint expects', () {
      expect(ShopCategory.fromJson({'_id': '1', 'name': 'K', 'slug': 'kitchen', 'slugPath': ['home', 'kitchen']}).path, 'home/kitchen');
      expect(ShopCategory.fromJson({'_id': '1', 'name': 'K', 'slug': 'kitchen'}).path, 'kitchen');
    });

    test('a product that carries its shop slug can open the shop page', () {
      final p = ProductSummary.fromJson({
        '_id': 'p1',
        'name': 'Mug',
        'slug': 'mug',
        'sellerId': {'_id': 's1', 'name': 'Blue Door', 'slug': 'blue-door'},
      });
      expect(p.sellerSlug, 'blue-door');
      expect(p.sellerName, 'Blue Door');
      // routes that do not return the slug still parse
      expect(ProductSummary.fromJson({'_id': 'p1', 'name': 'Mug', 'slug': 'mug', 'sellerId': 's1'}).sellerSlug, isNull);
    });
  });

  group('initials', () {
    test('one or two letters, never empty', () {
      expect(shopInitials('Shoroter Golpo'), 'SG');
      expect(shopInitials('cartboat'), 'CA');
      expect(shopInitials('  '), '?');
    });
  });

  group('placeholders', () {
    testWidgets('a missing product photo shows the CartBoat mark, a tiny one an icon', (tester) async {
      await _pump(
        tester,
        const Scaffold(
          body: Column(
            children: [
              SizedBox(width: 160, height: 160, child: NetImage(null)),
              SizedBox(width: 40, height: 40, child: NetImage(null)),
            ],
          ),
        ),
        repo: _FakeShops(),
      );
      expect(find.byType(ImagePlaceholder), findsNWidgets(2));
      expect(find.byType(Image), findsOneWidget); // only the big slot draws the brand mark
    });

    testWidgets('a shop without a logo shows its initials', (tester) async {
      await _pump(tester, const Scaffold(body: ShopAvatar(name: 'Shoroter Golpo')), repo: _FakeShops());
      expect(find.text('SG'), findsOneWidget);
    });
  });

  group('home shop hero', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('lists the shops and fits at ${scale}x', (tester) async {
        final errors = <String>[];
        await _pump(
          tester,
          const Scaffold(body: SingleChildScrollView(child: ShopHeroSection())),
          repo: _FakeShops(),
          scale: scale,
          errors: errors,
        );
        expect(find.text('Shops on CartBoat'), findsOneWidget);
        expect(find.text('Shoroter Golpo'), findsOneWidget);
        expect(find.textContaining('4.6'), findsOneWidget);
        expect(find.text('New shop'), findsOneWidget);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('shows the promo banners instead when there are no shops', (tester) async {
      await _pump(
        tester,
        const Scaffold(body: SingleChildScrollView(child: ShopHeroSection())),
        repo: _FakeShops(shops_: const []),
      );
      expect(find.text('Shops on CartBoat'), findsNothing);
      expect(find.byType(PromoCarousel), findsOneWidget);
    });
  });

  group('shop page', () {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets('header, categories and products render (${dark ? 'dark' : 'light'}, ${scale}x)', (tester) async {
          final errors = <String>[];
          await _pump(
            tester,
            const ShopScreen(slug: 'shoroter-golpo'),
            repo: _FakeShops(),
            scale: scale,
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            errors: errors,
          );
          expect(find.text('Shoroter Golpo'), findsWidgets);
          expect(find.text('Home'), findsOneWidget); // category chip
          expect(find.text('Kitchen'), findsOneWidget);
          expect(find.textContaining('Handmade ceramic mug'), findsWidgets);
          expect(errors, isEmpty, reason: errors.join('\n'));
        });
      }
    }

    testWidgets('a shop that cannot load shows an error with retry', (tester) async {
      await _pump(tester, const ShopScreen(slug: 'x'), repo: _FakeShops(fail: true));
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  testWidgets('all-shops screen filters by name', (tester) async {
    final errors = <String>[];
    await _pump(tester, const ShopsScreen(), repo: _FakeShops(), errors: errors);
    expect(find.text('Shoroter Golpo'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text('No shop found'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'shoroter');
    await tester.pump();
    expect(find.text('Shoroter Golpo'), findsOneWidget);
    expect(errors, isEmpty, reason: errors.join('\n'));
  });
}
