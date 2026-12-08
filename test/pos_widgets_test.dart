// ignore_for_file: library_private_types_in_public_api
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/printing/print_flow.dart';
import 'package:cartboat/core/printing/printer_settings.dart';
import 'package:cartboat/core/printing/receipt_printer.dart';
import 'package:cartboat/core/printing/receipt_renderer.dart';
import 'package:cartboat/core/router/merchant_paths.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/core/utils/json.dart';
import 'package:cartboat/data/models/inventory.dart';
import 'package:cartboat/data/models/merchant.dart';
import 'package:cartboat/data/models/sale.dart';
import 'package:cartboat/data/repositories/merchant_repository.dart';
import 'package:cartboat/data/repositories/sales_repository.dart';
import 'package:cartboat/features/merchant/pos/checkout_screen.dart';
import 'package:cartboat/features/merchant/pos/pos_done_screen.dart';
import 'package:cartboat/features/merchant/pos/pos_screen.dart';
import 'package:cartboat/state/pos_cart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/merchant_fixtures.dart';

List<InventoryProduct> _stock() =>
    asJsonList(fixtureData('inventory')).map(InventoryProduct.fromJson).toList();

SaleReceipt _receipt({double paid = 4617, double change = 0, double due = 0}) {
  final j = Map<String, dynamic>.from(asJson(fixtureData('sale_cash')));
  j['paidAmount'] = paid;
  j['changeAmount'] = change;
  j['dueAmount'] = due;
  return SaleReceipt.fromCreateJson(j);
}

// ───────────────────────────────────────────── fakes

class _FakeMerchant implements MerchantRepository {
  _FakeMerchant(this.products);
  final List<InventoryProduct> products;

  @override
  Future<InventoryPage> inventory({int page = 1, int limit = 50, InventoryQuery query = const InventoryQuery()}) async =>
      InventoryPage(items: products, page: 1, total: products.length, hasNext: false);

  @override
  Future<InventoryTotals> inventoryTotals() async => const InventoryTotals();

  @override
  Future<DashboardStats> dashboard() async => const DashboardStats();

  @override
  Future<MerchantShop> myShop() => throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSales implements SalesRepository {
  _FakeSales({this.fail});
  final ApiException? fail;
  final requests = <SaleRequest>[];
  final emails = <(String, String)>[];

  @override
  Future<SaleReceipt> createSale(SaleRequest request) async {
    requests.add(request);
    if (fail != null) throw fail!;
    return _receipt();
  }

  @override
  Future<List<PosCustomer>> customers({String search = ''}) async => const [];

  @override
  Future<PosCustomer> createCustomer({required String name, required String phone}) async =>
      PosCustomer(id: 'sc1', customerId: 'cust1', name: name, phone: phone);

  @override
  Future<void> emailReceipt(String saleId, String email) async => emails.add((saleId, email));
}

class _FakePrinter implements ReceiptPrinter {
  _FakePrinter({this.available = true, this.failures = 0});
  final bool available;
  int failures;
  final printed = <Uint8List>[];

  @override
  Future<PrinterStatus> status() async => PrinterStatus(available: available, detail: 'READY');

  @override
  Future<void> print(Uint8List png, {required PrinterSettings settings}) async {
    await Future<void>.delayed(const Duration(milliseconds: 1500)); // the paper takes a moment
    if (failures > 0) {
      failures--;
      throw const PrintFailure('Out of paper');
    }
    printed.add(png);
  }
}

// ───────────────────────────────────────────── harness

late _FakeSales sales;
late _FakePrinter printer;
late ProviderContainer container;
late RenderedReceipt rendered;

Future<ui.Image> _blank() async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(const ui.Rect.fromLTWH(0, 0, 384, 700), ui.Paint()..color = const Color(0xFFFFFFFF));
  return rec.endRecording().toImage(384, 700);
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  required String start,
  _FakeSales? salesRepo,
  _FakePrinter? printerRepo,
  PosDoneArgs? doneArgs,
  List<(InventoryProduct, InventoryVariant, int)> cart = const [],
  Map<String, Object> prefsValues = const {},
  double scale = 1,
  List<String>? errors,
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();
  sales = salesRepo ?? _FakeSales();
  printer = printerRepo ?? _FakePrinter();
  rendered = (await tester.runAsync(() async => RenderedReceipt(image: await _blank(), png: Uint8List.fromList([137, 80, 78, 71]))))!;
  // the screen's PrintFlowController owns (and disposes) the picture it is given

  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final previous = FlutterError.onError;
  if (errors != null) FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(14).join('\n'));

  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(path: MPaths.pos, builder: (_, _) => const PosScreen()),
      GoRoute(path: MPaths.posCheckout, builder: (_, _) => const CheckoutScreen()),
      GoRoute(
        path: MPaths.posDone,
        builder: (_, s) => PosDoneScreen(args: (s.extra as PosDoneArgs?) ?? doneArgs ?? PosDoneArgs(receipt: _receipt())),
      ),
    ],
  );
  container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      merchantRepositoryProvider.overrideWithValue(_FakeMerchant(_stock())),
      salesRepositoryProvider.overrideWithValue(sales),
      receiptPrinterProvider.overrideWithValue(printer),
      receiptRenderProvider.overrideWithValue((doc, width) async => rendered),
    ],
  );
  addTearDown(container.dispose);
  for (final (p, v, n) in cart) {
    for (var i = 0; i < n; i++) {
      container.read(posCartProvider.notifier).add(p, v);
    }
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        routerConfig: router,
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  // hand the handler back before the test body runs expect()
  FlutterError.onError = previous;
  return router;
}

/// Pumps in small steps so chained animations (feed → tear-off) each get their frames.
Future<void> _run(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 10).round(); i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

InventoryProduct _p(String name) => _stock().firstWhere((p) => p.name == name);

void main() {
  group('POS screen', () {
    testWidgets('lists the shop stock and a scanned SKU goes straight to the cart', (tester) async {
      final errors = <String>[];
      await _pump(tester, start: MPaths.pos, errors: errors);
      expect(find.text('Cotton Saree'), findsWidgets);
      expect(find.text('Bluetooth Speaker'), findsWidgets);

      final sku = _p('Cotton Saree').variants.first.sku;
      await tester.enterText(find.byKey(const Key('pos.search')), sku.toLowerCase());
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      final cart = container.read(posCartProvider);
      expect(cart, hasLength(1));
      expect(cart.single.variant.sku, sku);
      expect(cart.single.quantity, 1);
      // scanning the same code again adds one more
      await tester.enterText(find.byKey(const Key('pos.search')), sku);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(container.read(posCartProvider).single.quantity, 2);
      expect(errors, isEmpty, reason: errors.join('\n'));
    });

    testWidgets('an unknown code adds nothing', (tester) async {
      await _pump(tester, start: MPaths.pos);
      await tester.enterText(find.byKey(const Key('pos.search')), 'NOPE-123');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(container.read(posCartProvider), isEmpty);
      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets('a product with options opens the variant sheet; Add puts that variant in the cart', (tester) async {
      await _pump(tester, start: MPaths.pos);
      await tester.tap(find.text('Silk Saree Red').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Red'), findsWidgets);
      expect(find.text('Blue'), findsWidgets);
      await tester.tap(find.text('Add').first);
      await tester.pump();
      final cart = container.read(posCartProvider);
      expect(cart, hasLength(1));
      expect(cart.single.product.name, 'Silk Saree Red');
    });

    testWidgets('stock is the limit: the third speaker is refused (only 2 in stock)', (tester) async {
      await _pump(tester, start: MPaths.pos);
      final speaker = _p('Bluetooth Speaker');
      final notifier = container.read(posCartProvider.notifier);
      expect(notifier.add(speaker, speaker.variants.first), CartAdd.added);
      expect(notifier.add(speaker, speaker.variants.first), CartAdd.added);
      expect(notifier.add(speaker, speaker.variants.first), CartAdd.maxReached);
      expect(container.read(posCartProvider).single.quantity, 2);
    });
  });

  group('checkout', () {
    List<(InventoryProduct, InventoryVariant, int)> twoItems() {
      final silk = _p('Silk Saree Red');
      final cotton = _p('Cotton Saree');
      return [(silk, silk.variants.firstWhere((v) => v.label == 'Red'), 1), (cotton, cotton.variants.first, 2)];
    }

    testWidgets('cash sale: sends the right request, plays the success animation, opens the done screen and empties the cart', (tester) async {
      final errors = <String>[];
      final router = await _pump(tester, start: MPaths.posCheckout, cart: twoItems(), errors: errors);
      expect(find.byKey(const Key('pos.charge')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pos.charge')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(sales.requests, hasLength(1));
      final r = sales.requests.single;
      expect(r.paymentMethod, 'cash');
      expect(r.customerId, isNull);
      expect(r.discountType, 'flat');
      expect(r.discountValue, 0);
      expect(r.items, hasLength(2));
      expect(r.items.map((i) => i['quantity']), containsAll([1, 2]));
      // the sale names the offer each line comes from
      expect(r.items.map((i) => i['offerId']), twoItems().map((e) => e.$2.offerId));
      // exact money: 2500 + 2 × (1200 − 10%) = 4660
      expect(r.paidAmount, 2500 + 2 * 1080);
      expect(find.byKey(const Key('pos.successOverlay')), findsOneWidget);
      expect(container.read(posCartProvider), isEmpty);

      await _run(tester, 2.2);
      expect(router.state.uri.path, MPaths.posDone);
      expect(find.byKey(const Key('pos.newSale')), findsOneWidget);
      // the receipt starts printing on its own
      await _run(tester, 3);
      expect(printer.printed, hasLength(1));
      await _run(tester, 6);
      expect(errors, isEmpty, reason: errors.join('\n'));
    });

    testWidgets('a server error keeps the cart and says why', (tester) async {
      await _pump(
        tester,
        start: MPaths.posCheckout,
        cart: twoItems(),
        salesRepo: _FakeSales(fail: ApiException('Only 1 left of Cotton Saree', statusCode: 400)),
      );
      await tester.tap(find.byKey(const Key('pos.charge')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('pos.error')), findsOneWidget);
      expect(find.textContaining('Only 1 left'), findsOneWidget);
      expect(find.byKey(const Key('pos.successOverlay')), findsNothing);
      expect(container.read(posCartProvider), hasLength(2));
    });

    testWidgets('a sale with money still owed needs a customer', (tester) async {
      await _pump(tester, start: MPaths.posCheckout, cart: twoItems());
      await tester.enterText(find.byKey(const Key('pos.paid')), '1000');
      await tester.pump();
      await tester.tap(find.byKey(const Key('pos.charge')));
      await tester.pump();
      expect(sales.requests, isEmpty);
      expect(find.byKey(const Key('pos.error')), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('fits at ${scale}x text', (tester) async {
        final errors = <String>[];
        await _pump(tester, start: MPaths.posCheckout, cart: twoItems(), scale: scale, errors: errors);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await tester.pump();
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }
  });

  group('done screen', () {
    testWidgets('prints on its own: printing → printed with the badge, then New sale leaves', (tester) async {
      final errors = <String>[];
      await _pump(tester, start: MPaths.posDone, errors: errors);
      expect(find.byKey(const Key('pos.status.printing')), findsOneWidget);
      await _run(tester, 3);
      await _run(tester, 3);
      expect(find.byKey(const Key('pos.status.printed')), findsOneWidget);
      expect(find.byKey(const Key('print.badge')), findsOneWidget);
      expect(printer.printed, hasLength(1));
      expect(errors, isEmpty, reason: errors.join('\n'));
    });

    testWidgets('a failed print can be retried and then succeeds', (tester) async {
      await _pump(tester, start: MPaths.posDone, printerRepo: _FakePrinter(failures: 1));
      await _run(tester, 2);
      expect(find.byKey(const Key('pos.status.failed')), findsOneWidget);
      expect(find.text('Out of paper'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pos.printAgain')));
      await tester.pump();
      await _run(tester, 3);
      await _run(tester, 3);
      expect(find.byKey(const Key('pos.status.printed')), findsOneWidget);
      expect(printer.printed, hasLength(1));
    });

    testWidgets('a device without a printer shows the receipt preview and keeps email', (tester) async {
      await _pump(tester, start: MPaths.posDone, printerRepo: _FakePrinter(available: false));
      await _run(tester, 3);
      expect(find.byKey(const Key('pos.status.unavailable')), findsOneWidget);
      expect(printer.printed, isEmpty);
      expect(find.byKey(const Key('pos.email')), findsOneWidget);
    });

    testWidgets('auto print off: waits for the cashier to press Print', (tester) async {
      await _pump(tester, start: MPaths.posDone, prefsValues: {PrinterPrefKeys.autoPrint: false});
      await _run(tester, 1);
      expect(find.byKey(const Key('pos.status.ready')), findsOneWidget);
      expect(printer.printed, isEmpty);
      await tester.tap(find.byKey(const Key('pos.printAgain')));
      await tester.pump();
      await _run(tester, 3);
      await _run(tester, 3);
      expect(printer.printed, hasLength(1));
    });

    testWidgets('a reprint of an old sale never prints by itself', (tester) async {
      await _pump(
        tester,
        start: MPaths.posDone,
        doneArgs: PosDoneArgs(receipt: _receipt(), reprint: true),
      );
      await _run(tester, 2);
      expect(printer.printed, isEmpty);
      expect(find.byKey(const Key('pos.status.ready')), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('fits at ${scale}x text, with change and due shown', (tester) async {
        final errors = <String>[];
        await _pump(
          tester,
          start: MPaths.posDone,
          doneArgs: PosDoneArgs(receipt: _receipt(paid: 6000, change: 1383)),
          scale: scale,
          errors: errors,
        );
        await _run(tester, 3);
        await _run(tester, 4);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }
  });
}
