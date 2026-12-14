import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/router/merchant_paths.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/sale.dart';
import 'package:cartboat/data/models/seller_order.dart';
import 'package:cartboat/data/repositories/seller_order_repository.dart';
import 'package:cartboat/features/merchant/orders/merchant_order_detail_screen.dart';
import 'package:cartboat/features/merchant/orders/merchant_orders_screen.dart';
import 'package:cartboat/features/merchant/orders/sale_detail_screen.dart';
import 'package:cartboat/shared/launchers.dart';
import 'package:cartboat/shared/widgets/common.dart' show PrimaryButton;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Map<String, dynamic>;

SellerOrderDetail _detail({String status = 'pending', Map<String, dynamic>? patch}) {
  final data = Map<String, dynamic>.from(_fixture('sub_order_one')['data'] as Map)..['status'] = status;
  if (patch != null) data.addAll(patch);
  return SellerOrderDetail.fromJson(data);
}

class _FakeRepo implements SellerOrderRepository {
  _FakeRepo({this.failUpdate = false, SellerOrderDetail? detail}) : detail = detail ?? _detail();

  final bool failUpdate;
  SellerOrderDetail detail;
  final orderQueries = <({String? status, String? search})>[];
  final salePeriods = <SalesPeriod>[];
  final updates = <Map<String, Object?>>[];
  var restocks = 0;

  @override
  Future<SellerOrderPage> orders({int page = 1, int limit = 20, String? status, String? search}) async {
    orderQueries.add((status: status, search: search));
    final body = _fixture('sub_orders');
    final counts = Map<String, dynamic>.from((body['meta'] as Map)['statusCounts'] as Map);
    final all = (body['data'] as List).map((e) => SellerOrder.fromJson(e as Map<String, dynamic>)).toList();
    final items = status == null || status == 'pending' ? all : <SellerOrder>[];
    return SellerOrderPage(
      items: items,
      page: 1,
      total: items.length,
      hasNext: false,
      statusCounts: {for (final e in counts.entries) e.key: e.value as int},
    );
  }

  @override
  Future<SellerOrderDetail> order(String orderId) async => detail;

  @override
  Future<void> updateStatus(
    String subOrderId,
    String status, {
    String? note,
    ShipDetails? ship,
    bool restock = false,
  }) async {
    if (failUpdate) throw ApiException('Payment pending: an online order cannot be processed yet', statusCode: 409);
    updates.add({'id': subOrderId, 'status': status, 'note': note, 'courier': ship?.courierName, 'tracking': ship?.trackingNumber, 'restock': restock});
  }

  @override
  Future<bool> restock(String subOrderId) async {
    restocks++;
    return true;
  }

  @override
  Future<SalesHistoryPage> sales({
    SalesPeriod period = SalesPeriod.today,
    String channel = 'pos',
    String? search,
    int page = 1,
    int limit = 20,
  }) async {
    salePeriods.add(period);
    final body = _fixture('sales_my_pos');
    return SalesHistoryPage(
      items: (body['data'] as List).map((e) => SaleHistoryRow.fromJson(e as Map<String, dynamic>)).toList(),
      page: 1,
      total: (body['pagination'] as Map)['total'] as int,
      hasNext: false,
      summary: SalesSummary.fromJson(((body['meta'] as Map)['summary']) as Map<String, dynamic>),
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required _FakeRepo repo,
  double scale = 1,
  bool bangla = false,
  ThemeData? theme,
  List<String>? errors,
  GoRouter? router,
  bool tall = false,
  PhoneLauncher? launcher,
}) async {
  // `tall`: a detail page is a long list; build all of it so every section can be checked
  tester.view.physicalSize = Size(1080, tall ? 14000 : 1920);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final previous = FlutterError.onError;
  if (errors != null) {
    FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(14).join('\n'));
  }
  Widget builder(BuildContext context, Widget? child) => StringsScope(
    strings: Strings(bangla ? AppLang.bn : AppLang.en),
    child: MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sellerOrderRepositoryProvider.overrideWithValue(repo), if (launcher != null) phoneLauncherProvider.overrideWithValue(launcher)],
      child: router == null
          ? MaterialApp(theme: theme ?? AppTheme.light(), builder: builder, home: home)
          : MaterialApp.router(theme: theme ?? AppTheme.light(), builder: builder, routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 900));
  // hand the handler back before the test body runs expect()
  FlutterError.onError = previous;
}

/// Lets list items that mount after a reload finish their entrance animations (no timers left).
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  group('parsing the real API answers', () {
    test('order list row', () {
      final page = _fixture('sub_orders');
      final o = SellerOrder.fromJson((page['data'] as List).first as Map<String, dynamic>);
      expect(o.id, '6b129dcedd64f210dba62b18');
      expect(o.orderId, '6b129dcedd64f210dba62b13');
      expect(o.subOrderNumber, 'ORD-20261204-00001-1');
      expect(o.status, 'pending');
      expect(o.total, 2220);
      expect(o.sellerEarning, 2004);
      expect(o.itemCount, 1);
      expect(o.totalQuantity, 2);
      expect(o.items.single.name, 'Cotton Saree');
      expect(o.items.single.image, endsWith('p1.webp'));
      expect(o.customerName, 'Nila Akter');
      expect(o.customerPhone, '01911223344');
      expect(o.city, 'Dhaka');
      expect(o.paymentMethod, 'cash_on_delivery');
      expect(o.isCod, isTrue);
      expect(o.cashToCollect, isTrue);
      expect(o.createdAt?.year, 2026);
    });

    test('status counts and paging come from the envelope', () async {
      final adapter = _Adapter((o) => _fixture('sub_orders'));
      final repo = SellerOrderRepository(ApiClient(Dio()..httpClientAdapter = adapter));
      final page = await repo.orders(status: 'pending', search: ' ORD ');
      expect(page.statusCounts['all'], 1);
      expect(page.statusCounts['pending'], 1);
      expect(page.statusCounts['shipped'], 0);
      expect(page.hasNext, isFalse);
      expect(adapter.seen.single.path, '/sub-orders');
      expect(adapter.seen.single.queryParameters, {'page': 1, 'limit': 20, 'status': 'pending', 'search': 'ORD'});
    });

    test('order detail', () {
      final d = SellerOrderDetail.fromJson(_fixture('sub_order_one')['data'] as Map<String, dynamic>);
      expect(d.orderId, '6b129dcedd64f210dba62b13');
      expect(d.subOrderId, '6b129dcedd64f210dba62b18');
      expect(d.status, 'processing');
      expect(d.history.map((e) => e.status), ['pending', 'processing']);
      expect(d.history.first.note, 'Order placed');
      expect(d.buyerName, 'Nila Akter');
      expect(d.buyerPhone, '+8801911223344');
      expect(d.address, 'House 7, Road 3, Mirpur');
      expect(d.isCod, isTrue);
      expect(d.cashToCollect, 2220);
      expect(d.subtotal, 2160);
      expect(d.discountAmount, 240);
      expect(d.shippingCharge, 60);
      expect(d.total, 2220);
      expect(d.commissionRate, 10);
      expect(d.commissionAmount, 216);
      expect(d.sellerEarning, 2004);
      expect(d.payoutStatus, 'held');
      expect(d.items.single.totalPrice, 2160);
      expect(d.courierName, isNull);
      expect(d.totalQuantity, 2);
    });

    test('POS sales history rows and summary', () {
      final body = _fixture('sales_my_pos');
      final rows = (body['data'] as List).map((e) => SaleHistoryRow.fromJson(e as Map<String, dynamic>)).toList();
      expect(rows, hasLength(2));
      expect(rows.first.isPos, isTrue);
      expect(rows.first.code, startsWith('SL-'));
      expect(rows.first.lines.first.name, 'Cotton Saree');
      final summary = SalesSummary.fromJson(((body['meta'] as Map)['summary']) as Map<String, dynamic>);
      expect(summary.revenue, greaterThan(0));
      // reprint receipt rebuilt from the row
      final receipt = rows.first.toReceipt();
      expect(receipt.netAmount, rows.first.amount);
      expect(receipt.hasPaymentDetails, isFalse);
      expect(receipt.lines, hasLength(rows.first.lines.length));
    });
  });

  group('what a shop may do to a package', () {
    test('mirrors the backend status machine', () {
      expect(orderActionsFor('pending'), [OrderAction.accept, OrderAction.cancel]);
      expect(orderActionsFor('processing'), [OrderAction.ship, OrderAction.cancel]);
      expect(orderActionsFor('shipped'), [OrderAction.deliver, OrderAction.markReturned]);
      expect(orderActionsFor('delivered'), [OrderAction.markReturned]);
      expect(orderActionsFor('cancelled'), isEmpty);
      expect(orderActionsFor('returned'), [OrderAction.restock]);
      expect(orderActionsFor('something_new'), isEmpty);
    });

    test('every action maps to the status the API expects', () {
      expect(OrderAction.accept.target, 'processing');
      expect(OrderAction.ship.target, 'shipped');
      expect(OrderAction.deliver.target, 'delivered');
      expect(OrderAction.cancel.target, 'cancelled');
      expect(OrderAction.markReturned.target, 'returned');
      expect(OrderAction.restock.target, isNull);
    });

    test('shipping details: both optional, 80 characters at most', () {
      expect(const ShipDetails().error, isNull);
      expect(const ShipDetails(courierName: 'Pathao', trackingNumber: 'PT-1').error, isNull);
      expect(ShipDetails(courierName: 'x' * 80).error, isNull);
      expect(ShipDetails(courierName: 'x' * 81).error, 'm.orders.ship.tooLong');
      expect(ShipDetails(trackingNumber: ' ${'y' * 81} ').error, 'm.orders.ship.tooLong');
    });

    test('status update sends only what the API accepts', () async {
      final adapter = _Adapter((o) => _fixture('sub_order_status_processing'));
      final repo = SellerOrderRepository(ApiClient(Dio()..httpClientAdapter = adapter));
      await repo.updateStatus('abc', 'shipped', ship: const ShipDetails(courierName: ' Pathao ', trackingNumber: ''));
      await repo.updateStatus('abc', 'cancelled', note: 'Out of stock');
      await repo.updateStatus('abc', 'returned', restock: true);
      await repo.updateStatus('abc', 'processing');
      expect(adapter.bodies, [
        {'status': 'shipped', 'courierName': 'Pathao'},
        {'status': 'cancelled', 'note': 'Out of stock'},
        {'status': 'returned', 'restock': true},
        {'status': 'processing'},
      ]);
      expect(adapter.seen.first.path, '/sub-orders/abc/status');
      expect(adapter.seen.first.method, 'PATCH');
    });
  });

  group('orders tab', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('lists online orders with counts and fits at ${scale}x', (tester) async {
        final errors = <String>[];
        await _pump(tester, const MerchantOrdersScreen(), repo: _FakeRepo(), scale: scale, errors: errors);
        expect(find.text('#ORD-20261204-00001-1'), findsOneWidget);
        expect(find.text('Nila Akter · Dhaka'), findsOneWidget);
        expect(find.text('Collect ৳2,220 in cash'), findsOneWidget);
        expect(find.text('Pending'), findsWidgets);
        expect(find.text('All  1'), findsOneWidget); // count on the chip
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('a status chip filters the list through the API', (tester) async {
      final repo = _FakeRepo();
      await _pump(tester, const MerchantOrdersScreen(), repo: repo);
      await tester.ensureVisible(find.text('Processing'));
      await tester.pump();
      await tester.tap(find.text('Processing'));
      await _settle(tester);
      expect(repo.orderQueries.last.status, 'processing');
      expect(find.text('No processing orders'), findsOneWidget);
    });

    testWidgets('typing in search waits for a pause, then asks the API', (tester) async {
      final repo = _FakeRepo();
      await _pump(tester, const MerchantOrdersScreen(), repo: repo);
      final before = repo.orderQueries.length;
      await tester.enterText(find.byType(TextField), 'ORD-2026');
      await tester.pump(const Duration(milliseconds: 100));
      expect(repo.orderQueries.length, before, reason: 'debounced');
      await tester.pump(const Duration(milliseconds: 500));
      await _settle(tester);
      expect(repo.orderQueries.last.search, 'ORD-2026');
    });

    testWidgets('tapping an order opens it by its PARENT order id', (tester) async {
      String? opened;
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const MerchantOrdersScreen()),
          GoRoute(
            path: '/m/orders/:id',
            builder: (_, state) {
              opened = state.pathParameters['id'];
              return const Scaffold(body: Text('detail'));
            },
          ),
        ],
      );
      await _pump(tester, const SizedBox(), repo: _FakeRepo(), router: router);
      await tester.tap(find.text('#ORD-20261204-00001-1'));
      await tester.pumpAndSettle();
      expect(opened, '6b129dcedd64f210dba62b13');
    });

    testWidgets('POS segment shows the sales, the summary and reacts to the period', (tester) async {
      final repo = _FakeRepo();
      final errors = <String>[];
      await _pump(tester, const MerchantOrdersScreen(initialSegment: OrdersSegment.pos), repo: repo, scale: 2, errors: errors);
      expect(find.textContaining('SL-'), findsWidgets);
      expect(find.text('Revenue'), findsOneWidget);
      await tester.tap(find.text('This week'));
      await _settle(tester);
      expect(repo.salePeriods.last, SalesPeriod.week);
      expect(errors, isEmpty, reason: errors.join('\n'));
    });

    testWidgets('Bangla labels', (tester) async {
      await _pump(tester, const MerchantOrdersScreen(), repo: _FakeRepo(), bangla: true);
      expect(find.text('অনলাইন অর্ডার'), findsOneWidget);
      expect(find.text('অপেক্ষমাণ'), findsWidgets);
    });
  });

  group('order detail', () {
    const id = '6b129dcedd64f210dba62b13';

    for (final dark in [false, true]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('shows everything (${dark ? 'dark' : 'light'}, ${scale}x)', (tester) async {
          final errors = <String>[];
          await _pump(
            tester,
            const MerchantOrderDetailScreen(orderId: id),
            repo: _FakeRepo(detail: _detail(status: 'processing')),
            tall: true,
            scale: scale,
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            errors: errors,
          );
          expect(find.text('Order ORD-20261204-00001-1'), findsOneWidget);
          expect(find.text('Cotton Saree'), findsOneWidget);
          expect(find.text('Nila Akter'), findsWidgets);
          expect(find.text('+8801911223344'), findsOneWidget);
          expect(find.text('Mark as shipped'), findsOneWidget);
          expect(find.text('Cancel order'), findsOneWidget);
          expect(errors, isEmpty, reason: errors.join('\n'));
        });
      }
    }

    testWidgets('the buyer can be called or WhatsApped from the order, and the number can still be copied', (tester) async {
      final opened = <Uri>[];
      final errors = <String>[];
      await _pump(
        tester,
        const MerchantOrderDetailScreen(orderId: id),
        repo: _FakeRepo(detail: _detail(status: 'processing')),
        tall: true,
        scale: 2,
        errors: errors,
        launcher: PhoneLauncher(open: (u) async { opened.add(u); return true; }),
      );
      await tester.tap(find.byTooltip('Call'));
      await tester.pump();
      await tester.tap(find.byTooltip('WhatsApp'));
      await tester.pump();
      expect(opened.map((u) => u.toString()), ['tel:+8801911223344', 'https://wa.me/8801911223344']);
      expect(find.byTooltip('Copy phone number'), findsOneWidget);
      expect(errors, isEmpty, reason: errors.join('\n'));
    });

    testWidgets('a pending order is accepted with one tap', (tester) async {
      final repo = _FakeRepo();
      await _pump(tester, const MerchantOrderDetailScreen(orderId: id), repo: repo);
      expect(find.text('Accept order'), findsOneWidget);
      await tester.tap(find.text('Accept order'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(repo.updates.single['status'], 'processing');
      expect(repo.updates.single['id'], '6b129dcedd64f210dba62b18', reason: 'the PACKAGE id, not the order id');
    });

    testWidgets('shipped sheet rejects too-long text and sends the courier + tracking', (tester) async {
      final repo = _FakeRepo(detail: _detail(status: 'processing'));
      await _pump(tester, const MerchantOrderDetailScreen(orderId: id), repo: repo);
      await tester.tap(find.text('Mark as shipped'));
      await tester.pumpAndSettle();
      expect(find.text('Hand over the parcel'), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(1), 'T' * 81);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Mark as shipped').last);
      await tester.pump();
      expect(find.text('Keep each field under 80 characters.'), findsOneWidget);
      expect(repo.updates, isEmpty);

      await tester.enterText(fields.at(0), 'Pathao');
      await tester.enterText(fields.at(1), 'PT-5521');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Mark as shipped').last);
      await tester.pumpAndSettle();
      expect(repo.updates.single['status'], 'shipped');
      expect(repo.updates.single['courier'], 'Pathao');
      expect(repo.updates.single['tracking'], 'PT-5521');
    });

    testWidgets('cancelling asks for a reason first', (tester) async {
      final repo = _FakeRepo();
      await _pump(tester, const MerchantOrderDetailScreen(orderId: id), repo: repo);
      await tester.tap(find.text('Cancel order'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel this order?'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Out of stock');
      await tester.tap(find.text('Cancel order').last);
      await tester.pumpAndSettle();
      expect(repo.updates.single['status'], 'cancelled');
      expect(repo.updates.single['note'], 'Out of stock');
    });

    testWidgets('delivered needs a confirmation; a shipped order can also be marked returned', (tester) async {
      final repo = _FakeRepo(detail: _detail(status: 'shipped'));
      await _pump(tester, const MerchantOrderDetailScreen(orderId: id), repo: repo);
      expect(find.text('Mark as returned'), findsOneWidget);
      await tester.tap(find.text('Mark as delivered'));
      await tester.pumpAndSettle();
      expect(find.text('Mark as delivered?'), findsOneWidget);
      expect(repo.updates, isEmpty);
      await tester.tap(find.text('Yes, delivered'));
      await tester.pumpAndSettle();
      expect(repo.updates.single['status'], 'delivered');
    });

    testWidgets('marking returned can put the goods back in stock', (tester) async {
      final repo = _FakeRepo(detail: _detail(status: 'shipped'));
      await _pump(tester, const MerchantOrderDetailScreen(orderId: id), repo: repo);
      await tester.tap(find.text('Mark as returned'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark returned'));
      await tester.pumpAndSettle();
      expect(repo.updates.single['status'], 'returned');
      expect(repo.updates.single['restock'], isTrue);
    });

    testWidgets('a returned order offers the stock action, a cancelled one nothing', (tester) async {
      final repo = _FakeRepo(detail: _detail(status: 'returned'));
      await _pump(tester, const MerchantOrderDetailScreen(orderId: id), repo: repo);
      await tester.tap(find.text('Add goods back to inventory'));
      await tester.pumpAndSettle();
      expect(repo.restocks, 1);

      final cancelled = _FakeRepo(detail: _detail(status: 'cancelled'));
      await _pump(tester, const MerchantOrderDetailScreen(orderId: id), repo: cancelled);
      expect(find.text('Accept order'), findsNothing);
      expect(find.text('Cancel order'), findsNothing);
    });

    testWidgets('a server refusal is shown and nothing breaks', (tester) async {
      final repo = _FakeRepo(failUpdate: true);
      final errors = <String>[];
      await _pump(tester, const MerchantOrderDetailScreen(orderId: id), repo: repo, errors: errors);
      await tester.tap(find.text('Accept order'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Payment pending'), findsOneWidget);
      expect(find.text('Accept order'), findsOneWidget, reason: 'the button is usable again');
    });
  });

  group('POS sale detail', () {
    testWidgets('shows the lines and sends a reprint to the receipt screen', (tester) async {
      final row = SaleHistoryRow.fromJson(((_fixture('sales_my_pos')['data']) as List).first as Map<String, dynamic>);
      PosDoneArgs? args;
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => SaleDetailScreen(row: row)),
          GoRoute(
            path: MPaths.posDone,
            builder: (_, state) {
              args = state.extra as PosDoneArgs?;
              return const Scaffold(body: Text('receipt screen'));
            },
          ),
        ],
      );
      final errors = <String>[];
      final opened = <Uri>[];
      await _pump(
        tester,
        const SizedBox(),
        repo: _FakeRepo(),
        router: router,
        scale: 2,
        errors: errors,
        tall: true,
        launcher: PhoneLauncher(open: (u) async { opened.add(u); return true; }),
      );
      expect(find.text('Cotton Saree'), findsWidgets);
      expect(errors, isEmpty, reason: errors.join('\n'));
      await tester.tap(find.byTooltip('Call'));
      await tester.pump();
      expect(opened.single.toString(), 'tel:+8801812345678'); // the customer of that sale
      await tester.tap(find.text('Reprint receipt'));
      await tester.pumpAndSettle();
      expect(args?.reprint, isTrue);
      expect(args?.receipt.code, row.code);
    });
  });
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.answer);
  final Map<String, dynamic> Function(RequestOptions) answer;
  final seen = <RequestOptions>[];
  final bodies = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    seen.add(options);
    final data = options.data;
    if (data is Map) bodies.add(Map<String, dynamic>.from(data));
    return ResponseBody.fromString(
      jsonEncode(answer(options)),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
