import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/inventory.dart';
import 'package:cartboat/data/models/merchant.dart';
import 'package:cartboat/data/models/product_form.dart';
import 'package:cartboat/data/repositories/merchant_product_repository.dart';
import 'package:cartboat/data/repositories/merchant_repository.dart';
import 'package:cartboat/data/repositories/upload_repository.dart';
import 'package:cartboat/features/merchant/stock/new_product_screen.dart';
import 'package:cartboat/features/merchant/stock/new_variant_card.dart';
import 'package:cartboat/features/merchant/stock/product_edit_screen.dart';
import 'package:cartboat/features/merchant/stock/stock_fields.dart';
import 'package:cartboat/features/merchant/stock/stock_screen.dart';
import 'package:cartboat/shared/widgets/image_upload_button.dart';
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
  Future<int> lowStockCount() async => 2;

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

  @override
  Future<List<CategoryOption>> categories({String? search}) async =>
      (_fixture('category_tree')['data'] as List).map((e) => CategoryOption.fromJson(e as Map<String, dynamic>)).toList();

  /// Fails the first attempt after saving this many variants.
  int? failAfter;
  final attachedTo = <String?>[];

  @override
  Future<String> createProduct(NewProductDraft draft, {String? productId}) async {
    created.add(draft);
    attachedTo.add(productId);
    final n = failAfter;
    if (n != null) {
      failAfter = null;
      throw PartialProductException(productId: 'p-new', saved: n, cause: ApiException('Vendor not found'));
    }
    return 'p-new';
  }

  @override
  Future<List<Vendor>> vendors() async => const [Vendor(id: 'v1', name: 'Own stock')];

  @override
  Future<Vendor> createVendor(String name, {String phone = ''}) async => Vendor(id: 'v2', name: name);

  @override
  Future<void> saveProduct(InventoryProduct product, ProductEditDraft draft) async => saved.add((product, draft));

  @override
  Future<String> defaultVendorId() async => 'v1';

  @override
  Future<void> setActive(InventoryProduct product, bool active) async {}

  @override
  Future<void> setImages(String productId, List<String> images) async {}

  final deleted = <String>[];

  /// The server refuses: the product has sales or purchases on record.
  bool hasHistory = false;

  @override
  Future<void> deleteProduct(String productId) async {
    if (hasHistory) throw ApiException('This product has order or purchase history', statusCode: 409);
    deleted.add(productId);
  }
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

/// `POST /products`: [answer] returns the new product id or throws.
class _FakeApi implements ApiClient {
  _FakeApi(this.answer);
  final String Function(Map<String, dynamic> body) answer;
  final bodies = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> post(String path, {Object? body}) async {
    final json = body! as Map<String, dynamic>;
    bodies.add(json);
    return {
      'data': {
        'product': {'_id': answer(json)},
      },
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

    test('each variant row carries the shop\'s own offer', () {
      final p = _products('inventory_new_product').first;
      expect(p.sku, startsWith('CB-PROD-'));
      expect(p.description, 'Soft cotton');
      expect(p.isActive, isTrue);
      expect(p.listedOnline, isTrue);
      final v = p.variants.single;
      expect(v.offerId, isNotEmpty);
      expect(v.offerId, isNot(v.id));
      expect(v.key, v.offerId);
      expect(v.condition, 'NEW');
      expect(v.stock, 10);
      expect(v.lowStockAlert, 3);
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
      expect(applyStockQuery(all, StockQuery(search: _byName(all, 'Cotton Saree').variants.first.sku.toLowerCase())).map((p) => p.name), ['Cotton Saree']);
      final sarees = _byName(all, 'Cotton Saree').category!.id;
      expect(applyStockQuery(all, StockQuery(categoryId: sarees)), hasLength(2));
    });
  });

  group('new product', () {
    const img = 'https://api.cartboat.com/uploads/products/a.webp';
    const red = NewVariantDraft(color: 'Red', size: 'M', photos: [img], sellingPrice: 800, buyingPrice: 500, discountPercent: 10, stock: 20, vendorId: 'v1');
    const blue = NewVariantDraft(
      color: 'Blue',
      size: 'L',
      photos: [img],
      sellingPrice: 850,
      buyingPrice: 520,
      stock: 30,
      vendorId: 'v2',
      payStatus: PayStatus.partial,
      partialAmount: 5000,
    );
    const ok = NewProductDraft(name: 'Cotton T-Shirt', categoryId: 'c1', brand: 'Nike', specifications: '100% cotton', tags: ['NEW_ARRIVAL'], variants: [red]);

    test('one variant is still sent as a variants list', () {
      expect(ok.validate().isEmpty, isTrue);
      expect(ok.toJson(), {
        'name': 'Cotton T-Shirt',
        'categoryId': 'c1',
        'brand': 'Nike',
        'specifications': '100% cotton',
        'tags': ['NEW_ARRIVAL'],
        'variants': [
          {
            'color': 'Red',
            'size': 'M',
            'images': [img],
            'condition': 'NEW',
            'isListedOnline': true,
            'sellingPrice': 800,
            'buyingPrice': 500,
            'discount': 10,
            'stock': 20,
            'lowStockAlert': 5,
            'vendorId': 'v1',
            'status': 'paid',
            'amount': 0,
          },
        ],
      });
    });

    test('each variant keeps its own supplier, payment and condition', () {
      final used = red.copyWith(color: 'Black', preOwned: true, listedOnline: false, payStatus: PayStatus.due);
      final rows = ok.copyWith(variants: [red, blue, used]).toJson()['variants'] as List;
      expect(rows.map((v) => (v as Map)['vendorId']), ['v1', 'v2', 'v1']);
      expect(rows.map((v) => (v as Map)['status']), ['paid', 'partial', 'due']);
      expect(rows.map((v) => (v as Map)['amount']), [0, 5000, 0]);
      expect((rows.last as Map)['condition'], 'PRE_OWNED');
      expect((rows.last as Map)['isListedOnline'], isFalse);
      // no stock, no purchase: no supplier is named
      final none = red.copyWith(stock: 0).toJson();
      expect(none.containsKey('vendorId'), isFalse);
      expect(none['amount'], 0);
    });

    test('a server without variant lists gets one flat body per variant', () {
      final d = ok.copyWith(variants: [red, blue]);
      final first = d.singleVariantJson(0);
      expect(first['name'], 'Cotton T-Shirt');
      expect(first['variantImages'], [img]);
      expect(first.containsKey('images'), isFalse);
      expect(first.containsKey('variants'), isFalse);
      final second = d.singleVariantJson(1, productId: 'p1');
      expect(second['productId'], 'p1');
      expect(second['vendorId'], 'v2');
      // the API refuses product details when attaching
      for (final k in ['name', 'categoryId', 'brand', 'description', 'specifications']) {
        expect(second.containsKey(k), isFalse, reason: k);
      }
      expect(second['tags'], isEmpty);
    });

    test('every tag has a label', () {
      for (final tag in kProductTags) {
        expect(kAllStrings.containsKey('m.stock.tag.$tag'), isTrue, reason: tag);
      }
    });

    test('the same rules as the server', () {
      final empty = const NewProductDraft().validate();
      expect(empty.product.keys, containsAll([ProductField.name, ProductField.category]));
      expect(empty.variants.single.keys, containsAll([VariantField.color, VariantField.photos, VariantField.sellingPrice]));

      String? of(NewVariantDraft v, VariantField f) => v.validate()[f];
      expect(of(red.copyWith(color: ' '), VariantField.color), 'm.stock.err.colorNeeded');
      expect(of(red.copyWith(buyingPrice: 0), VariantField.buyingPrice), 'm.stock.err.buyingNeeded');
      expect(red.copyWith(stock: 0, buyingPrice: 0).validate(), isEmpty);
      expect(of(const NewVariantDraft(color: 'Red', photos: [img], sellingPrice: 5, buyingPrice: 2, stock: 1), VariantField.vendor), 'm.stock.err.vendor');
      expect(of(red.copyWith(discountPercent: 120), VariantField.discount), isNotNull);
      expect(of(blue.copyWith(partialAmount: 0), VariantField.amount), 'm.stock.err.amount');
      expect(of(blue.copyWith(partialAmount: 15600), VariantField.amount), 'm.stock.err.amountHigh');
      expect(blue.totalCost, 15600);

      final twice = ok.copyWith(variants: [red, red.copyWith(color: 'red')]).validate();
      expect(twice.variants[1][VariantField.color], 'm.stock.err.duplicateVariant');
      expect(ok.copyWith(variants: [red, red.copyWith(preOwned: true)]).validate().isEmpty, isTrue);
      // once the product exists only its variants are checked
      expect(const NewProductDraft(variants: [red]).validate(productCreated: true).isEmpty, isTrue);
    });
  });

  group('creating on the API', () {
    const img = 'https://api.cartboat.com/uploads/products/a.webp';
    const v = NewVariantDraft(color: 'Red', photos: [img], sellingPrice: 800);
    final draft = NewProductDraft(name: 'Tee', categoryId: 'c1', variants: [v, v.copyWith(color: 'Blue'), v.copyWith(color: 'Black')]);
    ApiException noVariants() => ApiException('Validation failed', statusCode: 400, fieldErrors: const {'': 'Unrecognized key: "variants"'});

    test('sends everything in one request when the server takes it', () async {
      final api = _FakeApi((body) => 'p1');
      expect(await MerchantProductRepository(api).createProduct(draft), 'p1');
      expect(api.bodies, hasLength(1));
      expect(api.bodies.single['variants'], hasLength(3));
    });

    test('otherwise creates the product, then attaches the other variants', () async {
      final api = _FakeApi((body) => body.containsKey('variants') ? throw noVariants() : 'p1');
      expect(await MerchantProductRepository(api).createProduct(draft), 'p1');
      expect(api.bodies.skip(1).map((b) => b['color']), ['Red', 'Blue', 'Black']);
      expect(api.bodies.skip(1).map((b) => b['productId']), [null, 'p1', 'p1']);
    });

    test('reports how far it got when a later variant is refused', () async {
      final api = _FakeApi((body) {
        if (body.containsKey('variants')) throw noVariants();
        if (body['color'] == 'Black') throw ApiException('Vendor not found', statusCode: 404);
        return 'p1';
      });
      await expectLater(
        MerchantProductRepository(api).createProduct(draft),
        throwsA(isA<PartialProductException>().having((e) => e.saved, 'saved', 2).having((e) => e.productId, 'productId', 'p1')),
      );
    });

    test('other refusals are passed on as they are', () async {
      final api = _FakeApi((body) => throw ApiException('Category not found', statusCode: 404));
      await expectLater(MerchantProductRepository(api).createProduct(draft), throwsA(isA<ApiException>()));
      expect(api.bodies, hasLength(1));
    });
  });

  group('product edit draft', () {
    final product = _byName(_products(), 'Silk Saree Red');
    final base = ProductEditDraft.of(product);
    ProductEditDraft edit({String? name, bool? listedOnline, List<VariantDraft>? variants}) => ProductEditDraft(
      name: name ?? base.name,
      description: base.description,
      listedOnline: listedOnline ?? base.listedOnline,
      images: base.images,
      variants: variants ?? base.variants,
    );
    Map<String, dynamic> offerOf(Map<String, dynamic> body, [int i = 0]) =>
        ((body['variants'] as List)[i] as Map)['offer'] as Map<String, dynamic>;

    test('no edit means nothing to save', () {
      expect(base.kindFor(product), SaveKind.none);
      expect(base.updateBody(product), isNull);
      expect(base.newVariants(product), isEmpty);
    });

    test('stock and price edits use the stock endpoint and send only the changed offers', () {
      final moved = edit(variants: [base.variants[0].copyWith(stock: base.variants[0].stock + 5), base.variants[1]]);
      expect(moved.kindFor(product), SaveKind.stockPrice);
      final edits = moved.stockEdits();
      expect(edits, hasLength(1));
      expect(edits.single.stock, product.variants[0].stock + 5);
      expect(edits.single.toJson()['offerId'], product.variants[0].offerId);
    });

    test('a discount goes into the changed offer only; the name is not resent', () {
      final d = edit(variants: [base.variants[0].copyWith(discountType: 'percentage', discountValue: 10), base.variants[1]]);
      expect(d.kindFor(product), SaveKind.full);
      final body = d.updateBody(product)!;
      expect(body.containsKey('name'), isFalse);
      expect(body.containsKey('description'), isFalse);
      expect(body['variants'], hasLength(1));
      final row = (body['variants'] as List).single as Map;
      expect(row['_id'], product.variants[0].id);
      expect(row['offerId'], product.variants[0].offerId);
      expect(offerOf(body), {'discountType': 'percentage', 'discountValue': 10});
    });

    test('a new name needs one row to carry it', () {
      final d = edit(name: 'Silk Saree Maroon');
      expect(d.kindFor(product), SaveKind.full);
      final body = d.updateBody(product)!;
      expect(body['name'], 'Silk Saree Maroon');
      final row = (body['variants'] as List).single as Map;
      expect(row.containsKey('offer'), isFalse);
    });

    test('there is no delete: an option is switched off', () {
      final d = edit(variants: [base.variants[0], base.variants[1].copyWith(isActive: false)]);
      expect(d.kindFor(product), SaveKind.full);
      final body = d.updateBody(product)!;
      expect(((body['variants'] as List).single as Map)['_id'], product.variants[1].id);
      expect(offerOf(body), {'isActive': false});
    });

    test('"sell online" is applied to every offer', () {
      final body = edit(listedOnline: false).updateBody(product)!;
      expect(body['variants'], hasLength(2));
      expect(offerOf(body, 0), {'isListedOnline': false});
      expect(offerOf(body, 1), {'isListedOnline': false});
    });

    test('a new option goes to the add endpoint, with the cover as its picture', () {
      const green = VariantDraft(
        attributes: [VariantAttribute(key: 'color', value: 'Green')],
        stock: 0,
        buyingPrice: 0,
        sellingPrice: 2600,
      );
      final d = edit(variants: [...base.variants, green]);
      expect(d.kindFor(product), SaveKind.full);
      expect(d.validate(), isNull);
      expect(d.updateBody(product), isNull); // nothing about the existing offers moved
      final added = d.newVariants(product).single;
      expect(added['attributes'], [
        {'key': 'color', 'value': 'Green'},
      ]);
      expect(added['image'], product.images.first);
      expect(added['sellingPrice'], 2600);
      expect(added['isListedOnline'], isTrue);
      const repeat = VariantDraft(
        attributes: [VariantAttribute(key: 'color', value: 'blue')],
        stock: 0,
        buyingPrice: 0,
        sellingPrice: 2600,
      );
      expect(edit(variants: [...base.variants, repeat]).validate(), 'm.stock.err.duplicateVariant');
    });

    test('validation catches the same mistakes as the API', () {
      ProductEditDraft one(VariantDraft v) => edit(variants: [v]);
      expect(one(base.variants[0].copyWith(sellingPrice: 0)).validate(), 'm.stock.err.sellingPrice');
      expect(one(base.variants[0].copyWith(discountType: 'percentage', discountValue: 150)).validate(), 'm.stock.err.discount');
      expect(one(base.variants[0].copyWith(discountType: 'flat', discountValue: 99999)).validate(), 'm.stock.err.discountFlat');
      expect(one(base.variants[0]).validate(), isNull);
      expect(edit(name: 'x').validate(), 'm.stock.err.name');
    });
  });

  testWidgets('a number field clears a default 0 when tapped, and puts it back if left empty', (tester) async {
    final c = TextEditingController(text: '0');
    final other = TextEditingController(text: '7');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              NumberField(controller: c, label: 'Inventory'),
              NumberField(controller: other, label: 'Low alert'),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.widgetWithText(TextField, 'Inventory'));
    await tester.pump();
    expect(c.text, isEmpty);
    await tester.enterText(find.widgetWithText(TextField, 'Inventory'), '12');
    await tester.tap(find.widgetWithText(TextField, 'Low alert'));
    await tester.pump();
    expect(c.text, '12');
    expect(other.text, '7'); // a real number is left alone

    await tester.tap(find.widgetWithText(TextField, 'Inventory'));
    await tester.enterText(find.widgetWithText(TextField, 'Inventory'), '0');
    await tester.tap(find.widgetWithText(TextField, 'Low alert'));
    await tester.pump();
    await tester.tap(find.widgetWithText(TextField, 'Inventory'));
    await tester.pump();
    expect(c.text, isEmpty);
    await tester.tap(find.widgetWithText(TextField, 'Low alert'));
    await tester.pump();
    expect(c.text, '0');
  });

  test('the low-stock alert starts empty, and empty means no alert', () {
    final f = NewVariantForm();
    expect(f.lowAlert.text, isEmpty);
    expect(f.toDraft().lowStockAlert, 0);
    f.lowAlert.text = '3';
    expect(f.toDraft().lowStockAlert, 3);
    expect(NewVariantForm.like(f).lowAlert.text, '3'); // "add another variant" copies it
    f.dispose();
  });

  // ─────────────────────────────────────────── screens

  for (final scale in [1.0, 2.0]) {
    group('at ${scale}x text', () {
      testWidgets('the Stock tab lists products, counts the filters and narrows', (tester) async {
        final errors = <String>[];
        await _pump(tester, screen: const StockScreen(), scale: scale, errors: errors);
        final list = find.byType(Scrollable).first;
        // the money is written out as a sum: selling total − buying total = profit
        expect(find.text('Selling price total'), findsOneWidget);
        expect(find.text('Buying price total'), findsOneWidget);
        expect(find.text('Profit if all of it sells'), findsOneWidget);
        for (final name in ['Cotton Saree', 'Bluetooth Speaker', 'Silk Saree Red']) {
          await tester.drag(list, const Offset(0, 3000)); // back to the top
          await tester.pump();
          await tester.scrollUntilVisible(find.text(name), 250, scrollable: list);
        }
        // each product has the coloured per-variant table
        expect(find.text('Shop sale today'), findsWidgets);
        expect(find.text('Online today'), findsWidgets);
        await tester.drag(list, const Offset(0, 3000));
        await tester.pump();
        await tester.scrollUntilVisible(find.textContaining('Low stock · 2'), 250, scrollable: list);
        expect(find.textContaining('Low stock · 2'), findsOneWidget);

        await tester.ensureVisible(find.textContaining('Low stock · 2'));
        await tester.pump();
        await tester.tap(find.textContaining('Low stock · 2'));
        await tester.pump();
        expect(find.text('Cotton Saree'), findsNothing);
        await tester.scrollUntilVisible(find.text('Bluetooth Speaker'), 250, scrollable: list);
        await tester.drag(list, const Offset(0, 3000));
        await tester.pump();
        await tester.scrollUntilVisible(find.textContaining('Low stock · 2'), 250, scrollable: list);

        // the chip row scrolls sideways; bring "Sold out" into view
        await tester.drag(find.ancestor(of: find.textContaining('Low stock · 2'), matching: find.byType(Scrollable)).first, const Offset(-700, 0));
        await tester.pump();
        await tester.tap(find.textContaining('Sold out · 0'));
        await tester.pump();
        expect(find.text('Nothing found'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('a new variant on an old product gets its own photo picker', (tester) async {
        final errors = <String>[];
        final silk = _byName(_products(), 'Silk Saree Red');
        await _pump(tester, screen: ProductEditScreen(productId: silk.id), scale: scale, errors: errors);
        await tester.scrollUntilVisible(find.text('Add a variant'), 300, scrollable: find.byType(Scrollable).first);
        await tester.tap(find.text('Add a variant'));
        await tester.pumpAndSettle();
        // one photo per new variant (the API takes one)
        expect(find.byWidgetPredicate((w) => w is PhotoStrip && w.max == 1, skipOffstage: false), findsOneWidget);
        expect(find.textContaining('Without one, the product cover is used', skipOffstage: false), findsOneWidget);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('the product screen deletes the product after asking', (tester) async {
        final errors = <String>[];
        final silk = _byName(_products(), 'Silk Saree Red');
        final router = await _pump(tester, screen: ProductEditScreen(productId: silk.id), scale: scale, errors: errors);
        await tester.tap(find.byTooltip('Delete product'));
        await tester.pumpAndSettle();
        expect(find.text('Delete this product?'), findsOneWidget);
        // say no first: nothing happens
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(products.deleted, isEmpty);

        await tester.tap(find.byTooltip('Delete product'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete product'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(products.deleted, [silk.id]);
        expect(router.state.uri.path, '/'); // back to the list
        await tester.pump(const Duration(seconds: 4)); // toast timer
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('a product with sales on record cannot be deleted and says how to hide it', (tester) async {
        final errors = <String>[];
        final silk = _byName(_products(), 'Silk Saree Red');
        await _pump(tester, screen: ProductEditScreen(productId: silk.id), scale: scale, errors: errors);
        products.hasHistory = true;
        await tester.tap(find.byTooltip('Delete product'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete product'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.textContaining('cannot be deleted'), findsOneWidget);
        expect(find.text('Delete this product?'), findsNothing);
        expect(find.byTooltip('Delete product'), findsOneWidget); // still on the screen
        await tester.pump(const Duration(seconds: 5)); // toast timer
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('the product screen saves only what changed', (tester) async {
        final errors = <String>[];
        final silk = _byName(_products(), 'Silk Saree Red');
        await _pump(tester, screen: ProductEditScreen(productId: silk.id), scale: scale, errors: errors);
        expect(find.text('Silk Saree Red'), findsWidgets);
        expect(find.text('Save changes'), findsNothing); // clean form: no save bar

        final stockFields = find.widgetWithText(TextField, 'Inventory');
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
        await tester.ensureVisible(find.text('Add photo'));
        await tester.tap(find.text('Add photo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose from gallery'));
        await tester.pumpAndSettle();

        Future<void> type(String label, String value, {int at = 0}) async {
          final field = find.widgetWithText(TextField, label).at(at);
          await tester.ensureVisible(field);
          await tester.enterText(field, value);
          await tester.pump();
        }

        await type('Product name', 'Cotton Panjabi');
        await type('Brand (optional)', 'Deshi');
        await type('Color or type', 'White');
        await type('Selling price', '1500');
        await type('Buying price (cost)', '900');
        await type('Opening inventory', '10');

        // category
        await tester.ensureVisible(find.text('Category'));
        await tester.tap(find.byType(InputDecorator).at(1));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Panjabi').last);
        await tester.pumpAndSettle();

        // a second variant copies price and supplier, not colour or photos
        await tester.ensureVisible(find.text('Add another variant'));
        await tester.tap(find.text('Add another variant'));
        await tester.pumpAndSettle();
        expect(find.text('Variant 2'), findsOneWidget);
        await type('Color or type', 'Blue'); // the first card is folded away
        await tester.ensureVisible(find.text('Add photo'));
        await tester.tap(find.text('Add photo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose from gallery'));
        await tester.pumpAndSettle();

        // the server saves the first variant only: the second stays on the form
        products.failAfter = 1;
        await tester.tap(find.text('Add product').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(products.created, hasLength(1));
        final d = products.created.single;
        expect(d.name, 'Cotton Panjabi');
        expect(d.brand, 'Deshi');
        expect(d.categoryPath, 'Garments > Panjabi');
        expect(d.variants.map((v) => v.color), ['White', 'Blue']);
        expect(d.variants.map((v) => v.sellingPrice), [1500, 1500]);
        expect(d.variants.map((v) => v.stock), [10, 0]);
        expect(d.variants.map((v) => v.vendorId), ['v1', 'v1']); // the shop's only supplier
        expect(d.variants[0].photos, ['https://api.cartboat.com/uploads/products/up1.webp']);
        expect(d.variants[1].photos, ['https://api.cartboat.com/uploads/products/up2.webp']);
        await tester.pump(const Duration(seconds: 4));
        expect(find.text('Variant 2'), findsNothing);
        expect(find.text('Product name'), findsNothing); // already created

        await tester.tap(find.text('Add product').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(products.attachedTo.last, 'p-new');
        expect(products.created.last.variants.single.color, 'Blue');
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
    expect(find.text('Inventory set to 42'), findsOneWidget);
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
