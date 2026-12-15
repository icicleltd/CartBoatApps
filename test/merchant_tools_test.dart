import 'dart:convert';
import 'dart:io';

import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/core/utils/qr_labels.dart';
import 'package:cartboat/data/models/dropship.dart';
import 'package:cartboat/data/models/inventory.dart';
import 'package:cartboat/data/models/merchant.dart';
import 'package:cartboat/data/models/product_form.dart';
import 'package:cartboat/data/models/shop.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/data/repositories/category_repository.dart';
import 'package:cartboat/data/repositories/dropship_repository.dart';
import 'package:cartboat/features/merchant/more/categories_screen.dart';
import 'package:cartboat/features/merchant/more/dropship_screen.dart';
import 'package:cartboat/features/merchant/more/qr_screen.dart';
import 'package:cartboat/shared/widgets/common.dart' show PrimaryButton;
import 'package:cartboat/state/auth_controller.dart';
import 'package:cartboat/state/merchant_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _user = AppUser(
  id: 'u1',
  name: 'Rahim Uddin',
  phone: '+8801711000111',
  role: 'seller',
  shopName: 'Blue Door Boutique',
  shopSlug: 'blue-door',
  shopId: 's1',
  shopStatus: 'approved',
);

const _myShop = MerchantShop(
  shop: Shop(id: 's1', name: 'Blue Door Boutique', slug: 'blue-door', ratingAvg: 4.5, ratingCount: 8),
  contactPhone: '01711000111',
);

List<InventoryProduct> _products() =>
    (jsonDecode(File('test/fixtures/merchant/inventory.json').readAsStringSync())['data'] as List)
        .map((e) => InventoryProduct.fromJson(e as Map<String, dynamic>))
        .toList();

class _FakeCategories implements CategoryRepository {
  final rows = <CategoryOption>[
    const CategoryOption(id: 'c1', name: 'Garments', fullPath: 'Garments', hasChildren: true),
    const CategoryOption(id: 'c2', name: 'Panjabi', fullPath: 'Garments > Panjabi', depth: 1, parentId: 'c1'),
  ];
  final created = <String>[];
  final removed = <String>[];

  @override
  Future<List<CategoryOption>> all({String? search}) async => List.of(rows);

  @override
  Future<void> create({required String name, String? parentId, String? image}) async {
    created.add('$name|$parentId');
    rows.add(CategoryOption(id: 'c${rows.length + 1}', name: name, fullPath: name));
  }

  @override
  Future<void> update(String id, {required String name, String? image}) async {}

  @override
  Future<void> remove(String id) async => removed.add(id);
}

class _FakeDropship implements DropshipRepository {
  final requests = <String>[];
  final decisions = <String>[];
  final offers = <String>[];

  @override
  Future<DsPage<DsCatalogItem>> catalog({String? search}) async => const DsPage([
    DsCatalogItem(
      productId: 'p9',
      name: 'Jamdani Saree',
      supplierCount: 1,
      totalStock: 12,
      wholesaleFrom: 2000,
      suggestedFrom: 2600,
    ),
  ]);

  @override
  Future<DsCatalogDetail> catalogItem(String productId) async => const DsCatalogDetail(
    productId: 'p9',
    name: 'Jamdani Saree',
    choices: [
      DsSupplierChoice(
        offerId: 'o9',
        supplierName: 'Tangail House',
        variant: 'Red',
        wholesalePrice: 2000,
        minResalePrice: 2400,
        suggestedPrice: 2600,
        stock: 12,
      ),
    ],
  );

  @override
  Future<void> request(String supplierOfferId, double resellerPrice) async =>
      requests.add('$supplierOfferId@${resellerPrice.toStringAsFixed(0)}');

  @override
  Future<DsPage<DsListing>> listings() async => const DsPage([]);

  @override
  Future<void> updateListing(String offerId, {double? price, bool? isActive}) async {}

  @override
  Future<void> removeListing(String offerId) async {}

  @override
  Future<DsPage<DsEarning>> earnings() async => const DsPage([]);

  @override
  Future<DsPage<DsSupplierOffer>> myOffers({String? search}) async => const DsPage([
    DsSupplierOffer(offerId: 'o1', productName: 'Cotton Saree', stock: 5, buyingPrice: 800, sellingPrice: 1250),
  ]);

  @override
  Future<void> setOffer(String offerId, {required bool enabled, double? wholesale, double? minResale}) async =>
      offers.add('$offerId:$enabled:$wholesale:$minResale');

  @override
  Future<DsPage<DsRequest>> incoming({String? status}) async => const DsPage(
    [
      DsRequest(
        id: 'r1',
        status: 'pending',
        shop: 'Corner Shop',
        productName: 'Cotton Saree',
        wholesalePrice: 1000,
        resellerPrice: 1300,
      ),
    ],
    meta: {'pendingCount': 1},
  );

  @override
  Future<void> approve(String id) async => decisions.add('approve:$id');

  @override
  Future<void> reject(String id, String reason) async => decisions.add('reject:$id:$reason');
}

Future<void> _pump(WidgetTester tester, Widget home, {List<Override> overrides = const [], double scale = 1}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1080, 2200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        currentUserProvider.overrideWithValue(_user),
        myShopProvider.overrideWith((ref) async => _myShop),
        ...overrides,
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  test('QR links match the web', () {
    expect(shopLink('https://cartboat.com/', 'blue-door'), 'https://cartboat.com/blue-door');
    expect(productLink('https://cartboat.com', 'silk-saree', 'v1'), 'https://cartboat.com/product/silk-saree?v=v1');
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('categories: list, add one inside another, remove (${scale}x)', (tester) async {
      final repo = _FakeCategories();
      await _pump(
        tester,
        const CategoriesScreen(),
        overrides: [categoryRepositoryProvider.overrideWithValue(repo)],
        scale: scale,
      );
      expect(find.text('Garments'), findsOneWidget);
      expect(find.text('Panjabi'), findsOneWidget);

      // add inside "Garments" from its menu
      await tester.tap(find.byTooltip('Category options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a category inside'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Kurta');
      await tester.ensureVisible(find.widgetWithText(PrimaryButton, 'Add category'));
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add category'));
      await tester.pumpAndSettle();
      expect(repo.created, ['Kurta|c1']);

      // remove asks first
      await tester.tap(find.byTooltip('Category options').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(repo.removed, hasLength(1));
    });

    testWidgets('QR: shop code and product labels (${scale}x)', (tester) async {
      await _pump(
        tester,
        const QrScreen(),
        overrides: [allInventoryProvider.overrideWith((ref) async => _products())],
        scale: scale,
      );
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
      await tester.scrollUntilVisible(find.text('https://cartboat.com/blue-door'), 200, scrollable: list);
      await tester.scrollUntilVisible(find.text('Shop QR poster'), 200, scrollable: list);

      await tester.tap(find.text('Product labels'));
      await tester.pumpAndSettle();
      expect(find.text('Make labels (0)'), findsOneWidget);
      await tester.tap(find.text('Pick all'));
      await tester.pump();
      expect(find.textContaining(RegExp(r'Make labels \([1-9]')), findsOneWidget);
    });

    testWidgets('dropship: ask to resell, accept a request, turn on for my product (${scale}x)', (tester) async {
      final repo = _FakeDropship();
      await _pump(
        tester,
        const DropshipScreen(),
        overrides: [dropshipRepositoryProvider.overrideWithValue(repo)],
        scale: scale,
      );
      expect(find.text('Jamdani Saree'), findsOneWidget);
      expect(find.text('Requests (1)'), findsOneWidget);

      await tester.tap(find.text('Jamdani Saree'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Ask'));
      await tester.pumpAndSettle();
      // below the supplier's lowest price is refused
      await tester.enterText(find.byType(TextField).last, '2300');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
      await tester.pump();
      expect(find.textContaining('The lowest allowed is'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '2700');
      await tester.pump();
      expect(find.textContaining('You keep'), findsOneWidget);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
      await tester.pumpAndSettle();
      expect(repo.requests, ['o9@2700']);
      // close the suppliers sheet and let the toast go
      Navigator.of(tester.element(find.text('Tangail House'))).pop();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('Tangail House'), findsNothing);

      await tester.ensureVisible(find.text('Requests (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Requests (1)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Accept'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
      await tester.pumpAndSettle();
      expect(repo.decisions, ['approve:r1']);

      await tester.ensureVisible(find.text('My products'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My products'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Price other shops pay you'), '1500');
      await tester.ensureVisible(find.widgetWithText(PrimaryButton, 'Turn on dropshipping'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Turn on dropshipping'));
      await tester.pump();
      expect(find.textContaining('between'), findsOneWidget); // above my selling price
      await tester.enterText(find.widgetWithText(TextField, 'Price other shops pay you'), '1000');
      await tester.ensureVisible(find.widgetWithText(PrimaryButton, 'Turn on dropshipping'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Turn on dropshipping'));
      await tester.pumpAndSettle();
      expect(repo.offers, ['o1:true:1000.0:null']);
    });
  }
}
