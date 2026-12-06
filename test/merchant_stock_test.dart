import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/inventory.dart';
import 'package:cartboat/data/models/merchant.dart';
import 'package:cartboat/data/models/product_form.dart';
import 'package:cartboat/data/repositories/merchant_product_repository.dart';
import 'package:cartboat/data/repositories/merchant_repository.dart';
import 'package:cartboat/data/repositories/upload_repository.dart';
import 'package:cartboat/features/merchant/stock/new_product_screen.dart';
import 'package:cartboat/features/merchant/stock/product_edit_screen.dart';
import 'package:cartboat/features/merchant/stock/stock_screen.dart';
import 'package:cartboat/state/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Map<String, dynamic>;

List<InventoryProduct> _products([String name = 'inventory']) =>
    (_fixture(name)['data'] as List).map((e) => InventoryProduct.fromJson(e as Map<String, dynamic>)).toList();

InventoryProduct _byName(List<InventoryProduct> all, String name) => all.firstWhere((p) => p.name == name);

// ───────────────────────────────────────────── fakes

class _FakeMerchant implements MerchantRepository {
  _FakeMerchant(this.products);
  final List<InventoryProduct> products;
  final updates = <(String, List<StockPriceEdit>)>[];

  @override
  Future<InventoryPage> inventory({int page = 1, int limit = 50, InventoryQuery query = const InventoryQuery()}) async =>
      InventoryPage(items: products, page: 1, total: products.length, hasNext: false);

  @override
  Future<InventoryTotals> inventoryTotals() async => InventoryTotals.fromReport(_fixture('inventory_report')['data'] as Map<String, dynamic>);

  @override
  Future<DashboardStats> dashboard() async => const DashboardStats(lowStockAlerts: 2);

  @override
  Future<void> updateStockAndPrice(String productId, List<StockPriceEdit> edits) async => updates.add((productId, edits));

  @override
  Future<MerchantShop> myShop() => throw UnimplementedError();
}

class _FakeProducts implements MerchantProductRepository {
  final saved = <(InventoryProduct, ProductEditDraft)>[];
  final created = <NewProductDraft>[];
  final categoriesCreated = <String>[];

  @override
  Future<List<CategoryOption>> categories({String? search}) async =>
      (_fixture('category_tree')['data'] as List).map((e) => CategoryOption.fromJson(e as Map<String, dynamic>)).toList();

  @override
  Future<CategoryOption> createCategory(String name, {String? parentId}) async {
    categoriesCreated.add(name);
    return CategoryOption(id: 'newcat', name: name, fullPath: name);
  }

  @override
  Future<String> createProduct(NewProductDraft draft) async {
    created.add(draft);
    return 'p-new';
  }

  @override
  Future<void> saveProduct(InventoryProduct product, ProductEditDraft draft) async => saved.add((product, draft));

  @override
  Future<String> defaultVendorId() async => 'v1';

  @override
  Future<void> setActive(String productId, bool active) async {}

  @override
  Future<void> setImages(String productId, List<String> images) async {}
}

class _FakePhotos implements PhotoSource {
  @override
  Future<PickedPhoto?> pick({required bool camera}) async => PickedPhoto(bytes: Uint8List.fromList([1, 2, 3]), name: 'p.jpg');
}

class _FakeUpload implements UploadRepository {
  var n = 0;
  @override
  Future<String> uploadImage(PickedPhoto photo, {String folder = 'products'}) async => 'https://api.cartboat.com/uploads/$folder/up${++n}.webp';
}

// ───────────────────────────────────────────── harness

// ignore: library_private_types_in_public_api
late _FakeMerchant merchant;
// ignore: library_private_types_in_public_api
late _FakeProducts products;

Future<GoRouter> _pump(
  WidgetTester tester, {
  required Widget screen,
  List<InventoryProduct>? stock,
  double scale = 1,
  List<String>? errors,
}) async {
  merchant = _FakeMerchant(stock ?? _products());
  products = _FakeProducts();
  tester.view.physicalSize = const Size(1080, 6000); // tall, so lazy lists build every row
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final previous = FlutterError.onError;
  if (errors != null) FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(14).join('\n'));
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
      GoRoute(path: '/screen', builder: (_, _) => screen),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        merchantRepositoryProvider.overrideWithValue(merchant),
        merchantProductRepositoryProvider.overrideWithValue(products),
        photoSourceProvider.overrideWithValue(_FakePhotos()),
        uploadRepositoryProvider.overrideWithValue(_FakeUpload()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      ),
    ),
  );
  router.push('/screen');
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  // hand the handler back before the test body runs expect()
  FlutterError.onError = previous;
  return router;
}

void main() {
  // ─────────────────────────────────────────── models

  group('inventory models read the real API', () {
    final all = _products();

    test('products, variants and stock states', () {
      expect(all, hasLength(3));
      final cotton = _byName(all, 'Cotton Saree');
      expect(cotton.variants, hasLength(1));
      expect(cotton.variants.first.stock, 40);
      expect(cotton.variants.first.discountType, 'percentage');
      expect(cotton.variants.first.unitPrice, closeTo(1080, 0.001));
      expect(cotton.category?.name, 'Sarees');
      final silk = _byName(all, 'Silk Saree Red');
      expect(silk.variants, hasLength(2));
      expect(silk.hasLow, isTrue); // the Blue one has 3 left, alert at 5
      expect(silk.isOut, isFalse);
      expect(silk.totalStock, 15);
    });

    test('a created product carries what the full update needs', () {
      final p = _products('inventory_new_product').first;
      expect(p.vendorId, isNotEmpty);
      expect(p.productType, 'NEW');
      expect(p.description, isNotNull);
    });

    test('category and vendor lists', () {
      final cats = (_fixture('category_tree')['data'] as List).map((e) => CategoryOption.fromJson(e as Map<String, dynamic>)).toList();
      expect(cats.map((c) => c.fullPath), contains('Garments > Panjabi'));
      expect(cats.firstWhere((c) => c.name == 'Garments').hasChildren, isTrue);
      final vendors = (_fixture('vendors')['data'] as List).map((e) => Vendor.fromJson(e as Map<String, dynamic>)).toList();
      expect(vendors.single.name, 'Own stock');
    });
  });

  group('StockPriceEdit', () {
    final v = _byName(_products(), 'Cotton Saree').variants.first;

    test('derives the flags the API cross-checks', () {
      final stockOnly = StockPriceEdit(variant: v, stock: 45, buyingPrice: v.buyingPrice, sellingPrice: v.sellingPrice).toJson();
      expect(stockOnly['stockChanged'], isTrue);
      expect(stockOnly['priceChanged'], isFalse);
      expect(stockOnly['previousStock'], 40);
      expect(stockOnly['stock'], 45);
      final price = StockPriceEdit(variant: v, stock: 40, buyingPrice: v.buyingPrice, sellingPrice: 1300);
      expect(price.toJson()['priceChanged'], isTrue);
      expect(price.toJson()['stockChanged'], isFalse);
      expect(StockPriceEdit(variant: v, stock: 40, buyingPrice: v.buyingPrice, sellingPrice: v.sellingPrice).changed, isFalse);
    });
  });

  group('stock filters', () {
    final all = _products();

    test('low / out / in stock', () {
      List<String> names(StockFilter f) => applyStockQuery(all, StockQuery(filter: f)).map((p) => p.name).toList();
      expect(names(StockFilter.all), hasLength(3));
      expect(names(StockFilter.low), unorderedEquals(['Bluetooth Speaker', 'Silk Saree Red']));
      expect(names(StockFilter.out), isEmpty);
      expect(names(StockFilter.inStock), hasLength(3));
    });

    test('search matches name and SKU; category narrows', () {
      expect(applyStockQuery(all, const StockQuery(search: 'speaker')).map((p) => p.name), ['Bluetooth Speaker']);
      expect(applyStockQuery(all, const StockQuery(search: 'cottonsaree-v0')).map((p) => p.name), ['Cotton Saree']);
      final sarees = _byName(all, 'Cotton Saree').category!.id;
      expect(applyStockQuery(all, StockQuery(categoryId: sarees)), hasLength(2));
    });
  });

  group('new product validation', () {
    const ok = NewProductDraft(
      name: 'Cotton Panjabi',
      categoryId: 'c1',
      color: 'White',
      sellingPrice: 1500,
      buyingPrice: 900,
      stock: 10,
      photos: ['https://api.cartboat.com/uploads/products/a.webp'],
    );

    test('a complete form passes and becomes the body the API accepts', () {
      expect(ok.validate(), isEmpty);
      final body = ok.toJson(vendorId: 'v1');
      expect(body['name'], 'Cotton Panjabi');
      expect(body['categoryId'], 'c1');
      expect(body['color'], 'White');
      expect(body['sellingPrice'], 1500);
      expect(body['stock'], 10);
      expect(body['image'], 'https://api.cartboat.com/uploads/products/a.webp');
      expect(body['vendorId'], 'v1');
      expect(body['status'], 'paid');
      expect(body['productType'], 'NEW');
    });

    test('color or type is optional: left empty it is not sent, so the product has a single plain variant', () {
      final plain = ok.copyWith(color: '   ');
      expect(plain.validate(), isEmpty);
      expect(plain.validate().containsKey(ProductField.color), isFalse);
      expect(plain.toJson(vendorId: 'v1').containsKey('color'), isFalse);
      expect(ok.toJson(vendorId: 'v1')['color'], 'White');
    });

    test('editing: a lone variant may have no options, several need them to be told apart', () {
      VariantDraft v(String color) => VariantDraft(
        attributes: [if (color.isNotEmpty) VariantAttribute(key: 'color', value: color)],
        stock: 0,
        buyingPrice: 0,
        sellingPrice: 100,
      );
      ProductEditDraft draft(List<VariantDraft> vs) => ProductEditDraft(name: 'Soap', description: '', showOnHomepage: true, variants: vs);
      expect(draft([v('')]).validate(), isNull);
      expect(draft([v(''), v('Red')]).validate(), 'm.stock.err.color');
      expect(draft([v('Blue'), v('Red')]).validate(), isNull);
      expect(v('').toJson('x')['attributes'], isEmpty);
    });

    test('the same rules as the server', () {
      expect(const NewProductDraft().validate().keys, containsAll([ProductField.name, ProductField.category, ProductField.sellingPrice, ProductField.photos]));
      expect(ok.copyWith(name: 'x').validate()[ProductField.name], 'm.stock.err.name');
      expect(ok.copyWith(buyingPrice: 0).validate()[ProductField.buyingPrice], 'm.stock.err.buyingNeeded'); // stock needs a cost
      expect(ok.copyWith(stock: 0, buyingPrice: 0).validate(), isEmpty);
      expect(ok.copyWith(discountPercent: 120).validate()[ProductField.discount], isNotNull);
      expect(ok.copyWith(sellingPrice: 0).validate()[ProductField.sellingPrice], isNotNull);
      expect(ok.copyWith(preOwned: true).toJson(vendorId: 'v')['productType'], 'PRE_OWNED');
    });
  });

  group('product edit draft', () {
    final product = _byName(_products(), 'Silk Saree Red');

    test('no edit means nothing to save', () {
      expect(ProductEditDraft.of(product).kindFor(product), SaveKind.none);
    });

    test('stock and price edits use the stock endpoint and send only the changed variants', () {
      final d = ProductEditDraft.of(product);
      final moved = ProductEditDraft(
        name: d.name,
        description: d.description,
        showOnHomepage: d.showOnHomepage,
        images: d.images,
        variants: [d.variants[0].copyWith(stock: d.variants[0].stock + 5), d.variants[1]],
      );
      expect(moved.kindFor(product), SaveKind.stockPrice);
      final edits = moved.stockEdits();
      expect(edits, hasLength(1));
      expect(edits.single.variant.id, product.variants[0].id);
      expect(edits.single.stock, product.variants[0].stock + 5);
    });

    test('a new name, discount or variant needs the full update', () {
      final d = ProductEditDraft.of(product);
      expect(
        ProductEditDraft(name: 'Silk Saree Blue', description: d.description, showOnHomepage: d.showOnHomepage, variants: d.variants, images: d.images).kindFor(product),
        SaveKind.full,
      );
      final discounted = ProductEditDraft(
        name: d.name,
        description: d.description,
        showOnHomepage: d.showOnHomepage,
        images: d.images,
        variants: [d.variants[0].copyWith(discountType: 'percentage', discountValue: 10), d.variants[1]],
      );
      expect(discounted.kindFor(product), SaveKind.full);
      final body = discounted.fullBody(product, categoryId: product.category!.id, vendorId: 'v1');
      expect(body['productId'], product.id);
      expect(body['removedVariantIds'], isEmpty);
      final first = (body['variants'] as List).first as Map;
      expect(first['_id'], product.variants[0].id);
      expect(first['discountType'], 'percentage');
      expect(first['discountValue'], 10);
      expect(first['image'], isNotNull);
    });

    test('removing a variant is sent as removedVariantIds', () {
      final d = ProductEditDraft.of(product);
      final trimmed = ProductEditDraft(
        name: d.name,
        description: d.description,
        showOnHomepage: d.showOnHomepage,
        images: d.images,
        variants: [d.variants[0]],
        removed: [product.variants[1]],
      );
      expect(trimmed.kindFor(product), SaveKind.full);
      expect(trimmed.fullBody(product, categoryId: 'c', vendorId: 'v')['removedVariantIds'], [product.variants[1].id]);
    });

    test('validation catches the same mistakes as the API', () {
      final d = ProductEditDraft.of(product);
      ProductEditDraft with0(VariantDraft v) =>
          ProductEditDraft(name: d.name, description: d.description, showOnHomepage: d.showOnHomepage, variants: [v], images: d.images);
      expect(with0(d.variants[0].copyWith(sellingPrice: 0)).validate(), 'm.stock.err.sellingPrice');
      expect(with0(d.variants[0].copyWith(discountType: 'percentage', discountValue: 150)).validate(), 'm.stock.err.discount');
      expect(with0(d.variants[0].copyWith(discountType: 'flat', discountValue: 99999)).validate(), 'm.stock.err.discountFlat');
      expect(with0(d.variants[0]).validate(), isNull);
      expect(ProductEditDraft(name: 'x', description: '', showOnHomepage: false, variants: d.variants).validate(), 'm.stock.err.name');
    });
  });

  // ─────────────────────────────────────────── screens

  for (final scale in [1.0, 2.0]) {
    group('at ${scale}x text', () {
      testWidgets('the Stock tab lists products, counts the filters and narrows', (tester) async {
        final errors = <String>[];
        await _pump(tester, screen: const StockScreen(), scale: scale, errors: errors);
        expect(find.text('Cotton Saree'), findsOneWidget);
        expect(find.text('Bluetooth Speaker'), findsOneWidget);
        expect(find.text('Silk Saree Red'), findsOneWidget);
        expect(find.textContaining('Low stock · 2'), findsOneWidget);

        await tester.ensureVisible(find.textContaining('Low stock · 2'));
        await tester.pump();
        await tester.tap(find.textContaining('Low stock · 2'));
        await tester.pump();
        expect(find.text('Cotton Saree'), findsNothing);
        expect(find.text('Bluetooth Speaker'), findsOneWidget);

        // the chip row scrolls sideways; bring "Sold out" into view
        await tester.drag(find.ancestor(of: find.textContaining('Low stock · 2'), matching: find.byType(Scrollable)).first, const Offset(-700, 0));
        await tester.pump();
        await tester.tap(find.textContaining('Sold out · 0'));
        await tester.pump();
        expect(find.text('Nothing found'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('the product screen saves only what changed', (tester) async {
        final errors = <String>[];
        final silk = _byName(_products(), 'Silk Saree Red');
        await _pump(tester, screen: ProductEditScreen(productId: silk.id), scale: scale, errors: errors);
        expect(find.text('Silk Saree Red'), findsWidgets);
        expect(find.text('Save changes'), findsNothing); // clean form: no save bar

        final stockFields = find.widgetWithText(TextField, 'Stock');
        expect(stockFields, findsWidgets);
        await tester.enterText(stockFields.first, '20');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400)); // the save bar slides in
        expect(find.text('Save changes'), findsOneWidget);

        await tester.ensureVisible(find.text('Save changes'));
        await tester.tap(find.text('Save changes'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(products.saved, hasLength(1));
        final draft = products.saved.single.$2;
        expect(draft.kindFor(silk), SaveKind.stockPrice);
        expect(draft.stockEdits(), hasLength(1));
        expect(draft.stockEdits().single.stock, 20);
        await tester.pump(const Duration(seconds: 4)); // toast timer
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('the new-product form shows what is missing, then creates the product', (tester) async {
        final errors = <String>[];
        await _pump(tester, screen: const NewProductScreen(), scale: scale, errors: errors);
        await tester.tap(find.text('Add product').last);
        await tester.pump();
        expect(find.text('Enter a product name (at least 2 letters).'), findsOneWidget);
        expect(find.text('Choose a category.'), findsOneWidget);
        expect(find.text('Add at least one photo.'), findsOneWidget);
        expect(products.created, isEmpty);
        await tester.pump(const Duration(seconds: 4));

        // photo
        await tester.tap(find.text('Add photo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose from gallery'));
        await tester.pumpAndSettle();

        await tester.enterText(find.widgetWithText(TextField, 'Product name'), 'Cotton Panjabi');
        await tester.enterText(find.widgetWithText(TextField, 'Color or type (optional)'), 'White');
        await tester.enterText(find.widgetWithText(TextField, 'Selling price'), '1500');
        await tester.enterText(find.widgetWithText(TextField, 'Buying price (cost)'), '900');
        await tester.enterText(find.widgetWithText(TextField, 'Opening stock'), '10');

        // category
        await tester.ensureVisible(find.text('Category'));
        await tester.tap(find.byType(InputDecorator).at(1));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Panjabi').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add product').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(products.created, hasLength(1));
        final d = products.created.single;
        expect(d.name, 'Cotton Panjabi');
        expect(d.categoryPath, 'Garments > Panjabi');
        expect(d.sellingPrice, 1500);
        expect(d.buyingPrice, 900);
        expect(d.stock, 10);
        expect(d.photos, ['https://api.cartboat.com/uploads/products/up1.webp']);
        await tester.pump(const Duration(seconds: 4));
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    });
  }

  testWidgets('quick stock adjust waits a moment, saves once and offers undo', (tester) async {
    final errors = <String>[];
    final cotton = _byName(_products(), 'Cotton Saree');
    await _pump(tester, screen: const StockScreen(), errors: errors);
    final plus = find.bySemanticsLabel('One more').first;
    // Cotton Saree is the first tile
    await tester.tap(plus);
    await tester.pump();
    await tester.tap(plus);
    await tester.pump();
    expect(find.text('42'), findsOneWidget);
    expect(merchant.updates, isEmpty); // not yet: still debouncing
    await tester.pump(const Duration(milliseconds: 1400));
    expect(merchant.updates, hasLength(1));
    expect(merchant.updates.single.$1, cotton.id);
    expect(merchant.updates.single.$2.single.stock, 42);
    expect(merchant.updates.single.$2.single.variant.stock, 40);
    expect(find.text('Stock set to 42'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600)); // the toast slides in
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(merchant.updates, hasLength(2));
    expect(merchant.updates.last.$2.single.stock, 40);
    expect(merchant.updates.last.$2.single.variant.stock, 42); // undo is a normal, checked edit
    await tester.pump(const Duration(seconds: 4));
    expect(errors, isEmpty, reason: errors.join('\n'));
  });
}
