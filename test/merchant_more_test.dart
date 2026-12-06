import 'dart:convert';
import 'dart:io';

import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/merchant.dart';
import 'package:cartboat/data/models/merchant_reports.dart';
import 'package:cartboat/data/models/shop.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/data/repositories/merchant_reports_repository.dart';
import 'package:cartboat/data/repositories/shop_banner_repository.dart';
import 'package:cartboat/features/merchant/more/accounts_screen.dart';
import 'package:cartboat/features/merchant/more/coupons_screen.dart';
import 'package:cartboat/features/merchant/more/customers_screen.dart';
import 'package:cartboat/features/merchant/more/merchant_more_screen.dart';
import 'package:cartboat/features/merchant/more/reports_screen.dart';
import 'package:cartboat/features/merchant/more/shop_profile_screen.dart';
import 'package:cartboat/state/auth_controller.dart';
import 'package:cartboat/state/merchant_providers.dart';
import 'package:cartboat/state/order_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Map<String, dynamic>;

class _FakeRepo implements MerchantReportsRepository {
  _FakeRepo({this.failReports = false});

  final bool failReports;
  final salesPeriods = <ReportPeriod>[];
  final searches = <String>[];
  final addedCustomers = <String>[];
  final toggled = <String, bool>{};

  @override
  Future<SalesReport> salesReport(ReportPeriod period) async {
    salesPeriods.add(period);
    if (failReports) throw Exception('boom');
    final r = SalesReport.fromEnvelope(_fixture('sales_my_report_week'));
    return period == ReportPeriod.today ? const SalesReport() : r;
  }

  @override
  Future<AccountsSummary> accountsSummary(ReportPeriod period) async =>
      AccountsSummary.fromJson(_fixture('accounts_summary_week')['data'] as Map<String, dynamic>);

  @override
  Future<EntryPage> entries({int page = 1, int limit = 30, bool? income}) async => EntryPage(
    items: (_fixture('account_entries')['data'] as List)
        .map((e) => AccountEntry.fromJson(e as Map<String, dynamic>))
        .toList(),
    page: 1,
    total: 2,
    hasNext: false,
  );

  @override
  Future<AccountEntry> addEntry({required bool income, required String category, required double amount, String? note}) =>
      throw UnimplementedError();

  @override
  Future<void> deleteEntry(String id) async {}

  @override
  Future<CustomerPage> customers({int page = 1, int limit = 30, String search = '', bool onlyDue = false}) async {
    searches.add(search);
    final all = (_fixture('seller_customers_my')['data'] as List)
        .map((e) => ShopCustomer.fromJson(e as Map<String, dynamic>))
        .toList();
    final items = all.where((c) => search.isEmpty || c.name.toLowerCase().contains(search.toLowerCase())).toList();
    return CustomerPage(items: items, page: 1, total: items.length, hasNext: false);
  }

  @override
  Future<ShopCustomer> addCustomer({required String name, required String phone}) async {
    addedCustomers.add('$name|$phone');
    return ShopCustomer(id: 'new', name: name, phone: phone);
  }

  @override
  Future<ShopCustomer> settleDue({required String customerId, required double amount, String method = 'cash', String? note}) =>
      throw UnimplementedError();

  @override
  Future<List<ShopCoupon>> coupons() async =>
      (_fixture('coupons')['data'] as List).map((e) => ShopCoupon.fromJson(e as Map<String, dynamic>)).toList();

  @override
  Future<ShopCoupon> createCoupon({
    required String code,
    required bool percent,
    required double value,
    double? maxDiscount,
    double minOrderAmount = 0,
    DateTime? expiresAt,
    int usageLimit = 0,
    int perUserLimit = 1,
  }) => throw UnimplementedError();

  @override
  Future<ShopCoupon> setCouponActive(String id, bool active) async {
    toggled[id] = active;
    return (await coupons()).first.copyWith(isActive: active);
  }

  @override
  Future<void> deleteCoupon(String id) async {}

  @override
  Future<ShopProfile> profile() async => ShopProfile.fromJson(_fixture('update_profile')['data'] as Map<String, dynamic>);

  @override
  Future<void> updateProfile({
    required String name,
    required String description,
    required String address,
    required Map<String, String> socials,
    String? image,
  }) async {}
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

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required _FakeRepo repo,
  double scale = 1,
  ThemeData? theme,
  List<String>? errors,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1080, 2200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final previous = FlutterError.onError;
  if (errors != null) {
    FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(14).join('\n'));
  }
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        merchantReportsRepositoryProvider.overrideWithValue(repo),
        currentUserProvider.overrideWithValue(_user),
        myShopProvider.overrideWith((ref) async => _myShop),
        shopBannersProvider.overrideWith((ref) async => const <ShopBanner>[]),
        unreadNotificationsProvider.overrideWith((ref) async => 3),
        dashboardStatsProvider.overrideWith(
          (ref) async => DashboardStats.fromJson(_fixture('dashboard_stats_final')['data'] as Map<String, dynamic>),
        ),
      ],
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
  group('models on the real API responses', () {
    test('sales report', () {
      final r = SalesReport.fromEnvelope(_fixture('sales_my_report'));
      expect(r.lines, hasLength(3));
      expect(r.grandAmount, 7740);
      expect(r.grandQuantity, 5);
      expect(r.productCount, 3);
      expect(r.pos.amount, 7740);
      expect(r.online.amount, 0);
      expect(r.posShare, 1);
      expect(r.lines.first.isPos, isTrue);
      expect(const SalesReport().isEmpty, isTrue);
    });

    test('accounts summary and daily points', () {
      final s = AccountsSummary.fromJson(_fixture('accounts_summary_week')['data'] as Map<String, dynamic>);
      expect(s.incomeTotal, 7117);
      expect(s.incomePos, 6417);
      expect(s.incomeManual, 700);
      expect(s.expenseTotal, 5000);
      expect(s.profit, 2117);
      expect(s.expenseByCategory.single.category, 'rent');
      expect(s.stockUnits, greaterThan(0));
      expect(s.daily, isNotEmpty);
    });

    test('entries, customers and coupons', () {
      final e = (_fixture('account_entries')['data'] as List).map((j) => AccountEntry.fromJson(j as Map<String, dynamic>));
      expect(e.first.isIncome, isTrue);
      expect(e.last.category, 'Rent');
      expect(e.last.note, 'December shop rent');

      final c = ShopCustomer.fromJson((_fixture('seller_customers_my')['data'] as List).first as Map<String, dynamic>);
      expect(c.name, 'Karim Ahmed');
      expect(c.due, 1080);
      expect(c.hasDue, isTrue);
      expect(c.lastPurchasedAt, isNotNull);

      final cp = ShopCoupon.fromJson((_fixture('coupons')['data'] as List).first as Map<String, dynamic>);
      expect(cp.code, 'EID10');
      expect(cp.isPercent, isTrue);
      expect(cp.maxDiscount, 200);
      expect(cp.isActive, isTrue);
      expect(cp.isExpired(DateTime.now()), isFalse);
      expect(cp.copyWith(isActive: true).isActive, isTrue);
    });

    test('shop profile reads the editable fields', () {
      final p = ShopProfile.fromJson(_fixture('update_profile')['data'] as Map<String, dynamic>);
      expect(p.name, 'Blue Door Boutique');
      expect(p.address, contains('Dhanmondi'));
      expect(p.description, contains('sarees'));
      expect(p.socials, isEmpty);
    });

    test('periods cut at Dhaka midnight, Saturday and the 1st', () {
      // Friday 4 Dec 2026, 20:00 UTC = Saturday 5 Dec 02:00 in Dhaka
      final now = DateTime.utc(2026, 12, 4, 20);
      expect(ReportPeriod.today.range(now).from, DateTime.utc(2026, 12, 4, 18));
      expect(ReportPeriod.week.range(now).from, DateTime.utc(2026, 12, 4, 18)); // Saturday itself
      expect(ReportPeriod.month.range(now).from, DateTime.utc(2026, 11, 30, 18));
      // Wednesday 9 Dec 2026, noon UTC -> the week began Saturday 5 Dec
      final wed = DateTime.utc(2026, 12, 9, 12);
      expect(ReportPeriod.week.range(wed).from, DateTime.utc(2026, 12, 4, 18));
      expect(ReportPeriod.today.range(wed).to, wed);
    });

    test('phone and coupon code checks mirror the API', () {
      expect(isValidBdPhone('01712345678'), isTrue);
      expect(isValidBdPhone('+8801712345678'), isTrue);
      expect(isValidBdPhone('017 1234 5678'), isTrue);
      expect(isValidBdPhone('01212345678'), isFalse);
      expect(isValidBdPhone('1712345678'), isFalse);
      expect(isValidCouponCode('eid10'), isTrue);
      expect(isValidCouponCode('A'), isFalse);
      expect(isValidCouponCode('no spaces'), isFalse);
    });
  });

  group('More tab', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('shows the shop and the business tools at ${scale}x', (tester) async {
        final errors = <String>[];
        await _pump(tester, const Scaffold(body: MerchantMoreScreen()), repo: _FakeRepo(), scale: scale, errors: errors);
        expect(find.text('Blue Door Boutique'), findsWidgets);
        expect(find.text('Reports'), findsOneWidget);
        expect(find.text('Customers'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Notifications'), 300, scrollable: find.byType(Scrollable).first);
        expect(find.text('3'), findsOneWidget); // unread notifications badge
        await tester.scrollUntilVisible(find.text('Sign out'), 400, scrollable: find.byType(Scrollable).first);
        expect(find.text('Sign out'), findsOneWidget);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('renders in dark mode too', (tester) async {
      final errors = <String>[];
      await _pump(
        tester,
        const Scaffold(body: MerchantMoreScreen()),
        repo: _FakeRepo(),
        theme: AppTheme.dark(),
        errors: errors,
      );
      expect(find.text('Printer & receipt'), findsOneWidget);
      expect(errors, isEmpty, reason: errors.join('\n'));
    });
  });

  group('Reports', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('switching the period reloads the report (${scale}x)', (tester) async {
        final errors = <String>[];
        final repo = _FakeRepo();
        await _pump(tester, const ReportsScreen(), repo: repo, scale: scale, errors: errors);
        // today is empty in the fake
        expect(find.text('No sales in this period'), findsOneWidget);
        expect(repo.salesPeriods, [ReportPeriod.today]);

        await tester.tap(find.text('This week'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(repo.salesPeriods.last, ReportPeriod.week);
        expect(find.text('No sales in this period'), findsNothing);
        expect(find.text('Best sellers'), findsOneWidget);
        expect(find.text('Silk Saree Red'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Profit & loss'), 400, scrollable: find.byType(Scrollable).first);
        expect(find.text('Profit & loss'), findsOneWidget);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('a failing report shows a retry, not a blank screen', (tester) async {
      await _pump(tester, const ReportsScreen(), repo: _FakeRepo(failReports: true));
      expect(find.text('Retry'), findsWidgets);
    });
  });

  group('Customers', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('lists, searches and adds a customer (${scale}x)', (tester) async {
        final errors = <String>[];
        final repo = _FakeRepo();
        await _pump(tester, const CustomersScreen(), repo: repo, scale: scale, errors: errors);
        expect(find.text('Karim Ahmed'), findsOneWidget);
        expect(find.textContaining('Due'), findsWidgets);

        await tester.enterText(find.byType(TextField).first, 'zzz');
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump(const Duration(milliseconds: 100));
        expect(repo.searches.last, 'zzz');
        expect(find.text('No customer found'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, '');
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Karim Ahmed'), findsOneWidget);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('the add form validates the number before saving', (tester) async {
      final repo = _FakeRepo();
      await _pump(
        tester,
        const Scaffold(body: SingleChildScrollView(child: AddCustomerForm())),
        repo: repo,
      );
      await tester.tap(find.text('Save customer'));
      await tester.pump();
      expect(find.text('Enter at least 3 letters'), findsOneWidget);
      expect(find.text('Enter a valid mobile number'), findsOneWidget);
      expect(repo.addedCustomers, isEmpty);

      await tester.enterText(find.byType(TextFormField).at(0), 'Sumi Akter');
      await tester.enterText(find.byType(TextFormField).at(1), '01712345678');
      await tester.tap(find.text('Save customer'));
      await tester.pump();
      expect(repo.addedCustomers, ['Sumi Akter|01712345678']);
    });
  });

  group('Coupons, accounts and shop profile', () {
    testWidgets('coupon list shows the offer and its limits at 2x', (tester) async {
      final errors = <String>[];
      final repo = _FakeRepo();
      await _pump(tester, const CouponsScreen(), repo: repo, scale: 2, errors: errors);
      expect(find.text('EID10'), findsOneWidget);
      expect(find.textContaining('10% off'), findsOneWidget);
      expect(find.textContaining('0 of 50 used'), findsOneWidget);
      expect(errors, isEmpty, reason: errors.join('\n'));

      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(repo.toggled.values.single, isFalse);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('accounts show profit and entries (${scale}x)', (tester) async {
        final errors = <String>[];
        await _pump(tester, const AccountsScreen(), repo: _FakeRepo(), scale: scale, errors: errors);
        await tester.scrollUntilVisible(find.text('Add income'), 300, scrollable: find.byType(Scrollable).first);
        expect(find.text('Add income'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Recent entries'), 300, scrollable: find.byType(Scrollable).first);
        expect(find.text('Recent entries'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Rent').last, 300, scrollable: find.byType(Scrollable).first);
        expect(find.text('Rent'), findsWidgets);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }

    testWidgets('shop profile is prefilled and checks the name', (tester) async {
      final errors = <String>[];
      await _pump(tester, const ShopProfileScreen(), repo: _FakeRepo(), scale: 1.5, errors: errors);
      expect(find.text('Shop logo'), findsOneWidget); // the logo picker is there
      expect(find.text('Shop banners'), findsOneWidget); // and the banner manager, below it
      await tester.scrollUntilVisible(find.textContaining('Dhanmondi'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Blue Door Boutique'), findsWidgets);
      expect(find.textContaining('Dhanmondi'), findsOneWidget);
      expect(errors, isEmpty, reason: errors.join('\n'));
    });
  });
}
