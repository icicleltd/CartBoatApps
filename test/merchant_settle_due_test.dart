import 'dart:convert';
import 'dart:io';

import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/merchant.dart';
import 'package:cartboat/data/models/merchant_reports.dart';
import 'package:cartboat/data/models/shop.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/data/repositories/merchant_reports_repository.dart';
import 'package:cartboat/features/merchant/more/customers_screen.dart';
import 'package:cartboat/state/auth_controller.dart';
import 'package:cartboat/state/merchant_providers.dart';
import 'package:cartboat/state/order_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Responses recorded from a real backend (`POST /seller-customers/my/:id/settle`).
Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Map<String, dynamic>;

List<ShopCustomer> _customers(String fixture) =>
    (_fixture(fixture)['data'] as List).map((e) => ShopCustomer.fromJson(e as Map<String, dynamic>)).toList();

/// Only the two calls this feature makes; anything else is a test mistake and throws.
class _FakeRepo implements MerchantReportsRepository {
  _FakeRepo({this.failWith});

  final ApiException? failWith;
  var settled = false;
  var listCalls = 0;
  final settleCalls = <Map<String, Object?>>[];
  ShopCustomer? lastReturned;

  @override
  Future<CustomerPage> customers({int page = 1, int limit = 30, String search = '', bool onlyDue = false}) async {
    listCalls++;
    final items = _customers(settled ? 'settle_list_after' : 'settle_list_due');
    return CustomerPage(items: items, page: 1, total: items.length, hasNext: false);
  }

  @override
  Future<ShopCustomer> settleDue({required String customerId, required double amount, String method = 'cash', String? note}) async {
    settleCalls.add({'id': customerId, 'amount': amount, 'method': method, 'note': note});
    if (failWith != null) throw failWith!;
    final full = amount >= 1080;
    settled = full;
    return lastReturned = ShopCustomer.fromJson(_fixture(full ? 'settle_full' : 'settle_partial')['data'] as Map<String, dynamic>);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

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

Future<void> _pump(WidgetTester tester, _FakeRepo repo, {double scale = 1, List<String>? errors}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final previous = FlutterError.onError;
  if (errors != null) FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(14).join('\n'));
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        merchantReportsRepositoryProvider.overrideWithValue(repo),
        currentUserProvider.overrideWithValue(_user),
        myShopProvider.overrideWith((ref) async => _myShop),
        unreadNotificationsProvider.overrideWith((ref) async => 0),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: const CustomersScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  FlutterError.onError = previous;
}

Future<void> _openCollect(WidgetTester tester) async {
  await tester.tap(find.text('Karim Ahmed'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Collect payment').first);
  await tester.tap(find.text('Collect payment').first);
  await tester.pumpAndSettle();
}

void main() {
  group('the recorded responses', () {
    test('a partial and a full settlement read as the customer they return', () {
      final partial = ShopCustomer.fromJson(_fixture('settle_partial')['data'] as Map<String, dynamic>);
      expect(partial.due, 999.5);
      expect(partial.totalPaid, 4697.5);
      expect(partial.hasDue, isTrue);
      final full = ShopCustomer.fromJson(_fixture('settle_full')['data'] as Map<String, dynamic>);
      expect(full.due, 0);
      expect(full.hasDue, isFalse);
      expect(full.id, partial.id, reason: 'the same SellerCustomer row, not the linked customer id');
      expect(_customers('settle_list_due').single.due, 1080);
      expect(_customers('settle_list_after').single.due, 0);
    });

    test('the server explains each refusal in plain words', () {
      expect(_fixture('settle_error_over')['message'], contains('more than the due'));
      expect(_fixture('settle_error_nothing_due')['message'], 'This customer has nothing due');
      expect(_fixture('settle_error_other_shop')['message'], 'Customer not found');
      expect(_fixture('settle_error_zero')['success'], isFalse);
    });
  });

  group('Collect payment', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('collects the whole due and the customer stops owing (${scale}x)', (tester) async {
        final errors = <String>[];
        final repo = _FakeRepo();
        await _pump(tester, repo, scale: scale, errors: errors);
        final listedBefore = repo.listCalls;
        expect(find.textContaining('Due ৳1,080'), findsOneWidget);

        await _openCollect(tester);
        expect(find.textContaining('owes ৳1,080'), findsOneWidget);
        await tester.tap(find.textContaining('Full due'));
        await tester.pump();
        expect(tester.widget<TextFormField>(find.byType(TextFormField).first).controller!.text, '1080');
        await tester.ensureVisible(find.text('bKash / Nagad'));
        await tester.tap(find.text('bKash / Nagad'));
        await tester.pump();
        await tester.enterText(find.byType(TextFormField).last, 'Eid dues');
        await tester.ensureVisible(find.text('Record payment'));
        await tester.tap(find.text('Record payment'));
        await tester.pumpAndSettle();

        expect(repo.settleCalls.single, {
          'id': '6b129dcedd64f210dba62b12',
          'amount': 1080.0,
          'method': 'mobile_banking',
          'note': 'Eid dues',
        });
        expect(find.textContaining('nothing due now'), findsOneWidget);
        expect(find.text('Collect payment'), findsNothing, reason: 'nothing left to collect');
        expect(repo.listCalls, greaterThan(listedBefore), reason: 'the list is reloaded');
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('a part payment keeps the rest due and the button available', (tester) async {
      final repo = _FakeRepo();
      await _pump(tester, repo);
      await _openCollect(tester);
      await tester.enterText(find.byType(TextFormField).first, '80.5');
      await tester.ensureVisible(find.text('Record payment'));
      await tester.tap(find.text('Record payment'));
      await tester.pumpAndSettle();

      expect(repo.settleCalls.single['amount'], 80.5);
      expect(repo.settleCalls.single['method'], 'cash');
      expect(repo.settleCalls.single['note'], '', reason: 'the repository drops an empty note');
      expect(find.textContaining('৳999.50 still due'), findsOneWidget);
      expect(find.text('Collect payment'), findsOneWidget);
    });

    testWidgets('amounts the server would refuse are caught before sending', (tester) async {
      final repo = _FakeRepo();
      await _pump(tester, repo);
      await _openCollect(tester);
      Future<void> tryAmount(String v) async {
        await tester.enterText(find.byType(TextFormField).first, v);
        await tester.ensureVisible(find.text('Record payment'));
        await tester.tap(find.text('Record payment'));
        await tester.pump();
      }

      await tryAmount('0');
      expect(find.text('Enter an amount above zero'), findsOneWidget);
      await tryAmount('2000');
      expect(find.text('More than the due (৳1,080)'), findsOneWidget);
      await tryAmount('10.555');
      expect(find.text('Use at most 2 decimal places'), findsOneWidget);
      await tryAmount('');
      expect(find.text('Enter an amount above zero'), findsOneWidget);
      expect(repo.settleCalls, isEmpty);
    });

    testWidgets('a server refusal keeps the form open with the message', (tester) async {
      final repo = _FakeRepo(failWith: ApiException('This customer has nothing due', statusCode: 400));
      await _pump(tester, repo);
      await _openCollect(tester);
      await tester.enterText(find.byType(TextFormField).first, '100');
      await tester.ensureVisible(find.text('Record payment'));
      await tester.tap(find.text('Record payment'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.settleCalls, hasLength(1));
      expect(find.text('Record payment'), findsOneWidget, reason: 'the sheet stays so it can be retried');
      expect(find.textContaining('nothing due'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a customer who owes nothing has no collect button', (tester) async {
      final repo = _FakeRepo()..settled = true;
      await _pump(tester, repo);
      await tester.tap(find.text('Karim Ahmed'));
      await tester.pumpAndSettle();
      expect(find.text('Collect payment'), findsNothing);
    });
  });
}
