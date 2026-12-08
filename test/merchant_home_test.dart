import 'dart:convert';
import 'dart:io';

import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/inventory.dart';
import 'package:cartboat/data/models/merchant.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/data/repositories/merchant_repository.dart';
import 'package:cartboat/features/merchant/home/merchant_home_screen.dart';
import 'package:cartboat/state/auth_controller.dart';
import 'package:cartboat/state/order_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Map<String, dynamic>;

class _FakeMerchant implements MerchantRepository {
  _FakeMerchant({this.products});

  final List<InventoryProduct>? products;

  @override
  Future<int> lowStockCount() async => 2;

  @override
  Future<MerchantShop> myShop() async => MerchantShop.fromJson(_fixture('my_company')['data'] as Map<String, dynamic>);

  @override
  Future<DashboardStats> dashboard() async =>
      DashboardStats.fromJson(_fixture('dashboard_stats_after')['data'] as Map<String, dynamic>);

  @override
  Future<InventoryPage> inventory({int page = 1, int limit = 50, InventoryQuery query = const InventoryQuery()}) async {
    final items = products ?? [for (final j in _fixture('inventory')['data'] as List) InventoryProduct.fromJson(j as Map<String, dynamic>)];
    return InventoryPage(items: items, page: 1, total: items.length, hasNext: false);
  }

  @override
  Future<InventoryTotals> inventoryTotals() async => const InventoryTotals();

  @override
  Future<void> updateStockAndPrice(String productId, List<StockPriceEdit> edits) async {}
}

AppUser _merchant() => AppUser.fromJson((_fixture('me')['data'] as Map<String, dynamic>));

Future<List<String>> _pump(WidgetTester tester, {_FakeMerchant? repo, double scale = 1, ThemeData? theme}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1080, 7000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final errors = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(14).join('\n'));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        merchantRepositoryProvider.overrideWithValue(repo ?? _FakeMerchant()),
        currentUserProvider.overrideWithValue(_merchant()),
        unreadNotificationsProvider.overrideWith((ref) async => 3),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: const MerchantHomeScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 900));
  FlutterError.onError = previous;
  return errors;
}

void main() {
  group('merchant models on the real API JSON', () {
    test('the signed-in user carries the shop (logo, slug, status) and is a merchant', () {
      final u = _merchant();
      expect(u.isMerchant, isTrue);
      expect(u.shopName, 'Blue Door Boutique');
      expect(u.shopSlug, 'blue-door');
      expect(u.shopLogo, endsWith('/shops/logo.webp'));
      expect(u.shopApproved, isTrue);
    });

    test('shoppers are not merchants', () {
      final u = AppUser.fromJson({'_id': '1', 'name': 'A', 'role': 'customer'});
      expect(u.isMerchant, isFalse);
      expect(u.shopId, isNull);
    });

    test('a pending shop is not approved', () {
      final u = AppUser.fromJson({
        '_id': '1',
        'name': 'A',
        'role': 'seller',
        'sellerId': {'_id': 's', 'name': 'Shop', 'status': 'pending'},
      });
      expect(u.isMerchant, isTrue);
      expect(u.shopApproved, isFalse);
    });

    test('my shop keeps every banner and the rating', () {
      final s = MerchantShop.fromJson(_fixture('my_company')['data'] as Map<String, dynamic>);
      expect(s.shop.name, 'Blue Door Boutique');
      expect(s.banners, hasLength(1));
      expect(s.shop.hasRating, isTrue);
      expect(s.approved, isTrue);
      expect(s.contactPhone, '01711000111');
    });

    test('dashboard stats', () {
      final d = DashboardStats.fromJson(_fixture('dashboard_stats_after')['data'] as Map<String, dynamic>);
      expect(d.lowStockAlerts, 2);
      expect(d.todayTotal, d.todayOnline + d.todayOffline);
    });

    test('inventory: variants, discounts and stock states', () {
      final items = [for (final j in _fixture('inventory')['data'] as List) InventoryProduct.fromJson(j as Map<String, dynamic>)];
      expect(items, hasLength(3));
      final cotton = items.firstWhere((p) => p.name == 'Cotton Saree');
      expect(cotton.variants.single.unitPrice, 1080); // 10% off 1200
      expect(cotton.category?.name, 'Sarees');
      final silk = items.firstWhere((p) => p.name == 'Silk Saree Red');
      expect(silk.hasVariants, isTrue);
      expect(silk.hasLow, isTrue); // the Blue variant has 3 left, alert at 5
      expect(silk.totalStock, 15);
      final speaker = items.firstWhere((p) => p.name == 'Bluetooth Speaker');
      expect(speaker.hasLow, isTrue);
    });

    test('stock edit derives the flags the API insists on', () {
      final v = InventoryVariant.fromJson({'_id': 'v', 'productId': 'p', 'stock': 5, 'buyingPrice': 10, 'sellingPrice': 20});
      final onlyStock = StockPriceEdit(variant: v, stock: 9, buyingPrice: 10, sellingPrice: 20);
      expect(onlyStock.toJson()['stockChanged'], isTrue);
      expect(onlyStock.toJson()['priceChanged'], isFalse);
      final none = StockPriceEdit(variant: v, stock: 5, buyingPrice: 10, sellingPrice: 20);
      expect(none.changed, isFalse);
    });
  });

  group('category grouping', () {
    test('only categories that have products, biggest first', () {
      final items = [for (final j in _fixture('inventory')['data'] as List) InventoryProduct.fromJson(j as Map<String, dynamic>)];
      final groups = groupByCategory(items);
      expect(groups.map((g) => g.name), ['Sarees', 'Electronics']);
      expect(groups.first.products, hasLength(2));
    });
  });

  group('store home', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('shows the shop, its numbers, categories and products (${scale}x)', (tester) async {
        final errors = await _pump(tester, scale: scale);
        expect(find.text('Blue Door Boutique'), findsWidgets);
        expect(find.text('Sarees'), findsWidgets);
        expect(find.text('Electronics'), findsWidgets);
        expect(find.text('Cotton Saree'), findsOneWidget);
        expect(find.text('Silk Saree Red'), findsOneWidget);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('picking a category lists only its products', (tester) async {
      await _pump(tester);
      await tester.ensureVisible(find.text('Electronics').first);
      await tester.pump();
      await tester.tap(find.text('Electronics').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Bluetooth Speaker'), findsOneWidget);
      expect(find.text('Cotton Saree'), findsNothing);
    });

    testWidgets('an empty shop invites the first product', (tester) async {
      await _pump(tester, repo: _FakeMerchant(products: const []));
      expect(find.text('Add your first product'), findsOneWidget);
    });

    testWidgets('dark mode renders without errors', (tester) async {
      final errors = await _pump(tester, theme: AppTheme.dark());
      expect(find.text('Blue Door Boutique'), findsWidgets);
      expect(errors, isEmpty, reason: errors.join('\n'));
    });
  });
}
