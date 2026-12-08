import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/merchant_reports.dart';
import '../models/product.dart' show Paged;
import 'merchant_repository.dart';

class CustomerPage extends Paged<ShopCustomer> {
  const CustomerPage({required super.items, required super.page, required super.total, required super.hasNext});
}

class EntryPage extends Paged<AccountEntry> {
  const EntryPage({required super.items, required super.page, required super.total, required super.hasNext});
}

/// Reports, accounts, customers, coupons and the shop profile: the "business" side of the
/// merchant app that is not POS, orders or stock.
class MerchantReportsRepository {
  MerchantReportsRepository(this._api, {DateTime Function()? clock}) : _now = clock ?? DateTime.now;
  final ApiClient _api;
  final DateTime Function() _now;

  // ── reports
  Future<SalesReport> salesReport(ReportPeriod period) async {
    final res = await _api.get('/sales/my-report', query: {'period': period.api});
    return SalesReport.fromEnvelope(res);
  }

  Future<AccountsSummary> accountsSummary(ReportPeriod period) async {
    final r = period.range(_now());
    final res = await _api.get(
      '/accounts/summary',
      query: {'from': r.from.toIso8601String(), 'to': r.to.toIso8601String()},
    );
    final summary = AccountsSummary.fromJson(asJson(res['data']));
    return summary.stockUnits > 0 ? summary : _withStock(summary);
  }

  /// The summary's stock figures stay at 0 since stock moved to offers: take them from
  /// the inventory report and the low-stock filter.
  Future<AccountsSummary> _withStock(AccountsSummary summary) async {
    try {
      final shop = MerchantRepository(_api);
      final totals = await shop.inventoryTotals();
      return summary.withStock(
        units: totals.totalStock,
        cost: totals.stockCost,
        retail: totals.stockValue,
        low: await shop.lowStockCount(),
      );
    } catch (_) {
      return summary;
    }
  }

  // ── manual income / expense entries
  Future<EntryPage> entries({int page = 1, int limit = 30, bool? income}) async {
    final res = await _api.get(
      '/accounts/entries',
      query: {'page': page, 'limit': limit, 'type': income == null ? null : (income ? 'income' : 'expense')},
    );
    final pagination = asJson(res['pagination']);
    return EntryPage(
      items: asJsonList(res['data']).map(AccountEntry.fromJson).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total']),
      hasNext: boolOf(pagination['hasNext']),
    );
  }

  Future<AccountEntry> addEntry({
    required bool income,
    required String category,
    required double amount,
    String? note,
  }) async {
    final res = await _api.post(
      '/accounts/entries',
      body: {
        'type': income ? 'income' : 'expense',
        'category': category.trim(),
        'amount': amount,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return AccountEntry.fromJson(asJson(res['data']));
  }

  Future<void> deleteEntry(String id) async {
    await _api.delete('/accounts/entries/${Uri.encodeComponent(id)}');
  }

  // ── customers
  Future<CustomerPage> customers({int page = 1, int limit = 30, String search = '', bool onlyDue = false}) async {
    final res = await _api.get(
      '/seller-customers/my',
      query: {
        'page': page,
        'limit': limit,
        'search': search.trim(),
        'hasDue': onlyDue ? 'true' : null,
        'sortBy': 'lastPurchasedAt',
        'sortOrder': 'desc',
      },
    );
    final pagination = asJson(res['pagination']);
    return CustomerPage(
      items: asJsonList(res['data']).map(ShopCustomer.fromJson).where((c) => c.id.isNotEmpty).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total']),
      hasNext: boolOf(pagination['hasNext']),
    );
  }

  /// A Bangladeshi mobile number is sent as typed; the API normalises `01…` / `+8801…`.
  Future<ShopCustomer> addCustomer({required String name, required String phone}) async {
    final res = await _api.post('/customer', body: {'name': name.trim(), 'phone': phone.trim()});
    return ShopCustomer.fromJson(asJson(res['data']));
  }

  /// Records money a customer paid against what they owe. The server checks the amount against
  /// the real due (so two phones cannot over-collect) and returns the customer as it now stands.
  /// [method] is `cash`, `mobile_banking` or `bank`.
  Future<ShopCustomer> settleDue({
    required String customerId,
    required double amount,
    String method = 'cash',
    String? note,
  }) async {
    final cleanNote = note?.trim() ?? '';
    final res = await _api.post(
      '/seller-customers/my/$customerId/settle',
      body: {'amount': amount, 'method': method, if (cleanNote.isNotEmpty) 'note': cleanNote},
    );
    return ShopCustomer.fromJson(asJson(res['data']));
  }

  // ── coupons
  Future<List<ShopCoupon>> coupons() async {
    final res = await _api.get('/coupons', query: {'limit': 100});
    return asJsonList(res['data']).map(ShopCoupon.fromJson).toList();
  }

  Future<ShopCoupon> createCoupon({
    required String code,
    required bool percent,
    required double value,
    double? maxDiscount,
    double minOrderAmount = 0,
    DateTime? expiresAt,
    int usageLimit = 0,
    int perUserLimit = 1,
  }) async {
    final res = await _api.post(
      '/coupons',
      body: {
        'code': code.trim().toUpperCase(),
        'type': percent ? 'percent' : 'flat',
        'value': value,
        if (maxDiscount != null && percent) 'maxDiscount': maxDiscount,
        'minOrderAmount': minOrderAmount,
        if (expiresAt != null) 'expiresAt': expiresAt.toUtc().toIso8601String(),
        'usageLimit': usageLimit,
        'perUserLimit': perUserLimit,
        'isActive': true,
      },
    );
    return ShopCoupon.fromJson(asJson(res['data']));
  }

  Future<ShopCoupon> setCouponActive(String id, bool active) async {
    final res = await _api.patch('/coupons/${Uri.encodeComponent(id)}', body: {'isActive': active});
    return ShopCoupon.fromJson(asJson(res['data']));
  }

  /// Removes it, or (when it was already used) only switches it off.
  Future<void> deleteCoupon(String id) async {
    await _api.delete('/coupons/${Uri.encodeComponent(id)}');
  }

  // ── shop profile
  Future<ShopProfile> profile() async {
    final res = await _api.get('/seller/my-company');
    return ShopProfile.fromJson(asJson(res['data']));
  }

  Future<void> updateProfile({
    required String name,
    required String description,
    required String address,
    required Map<String, String> socials,
    String? image,
  }) async {
    await _api.patch(
      '/seller/update-profile',
      body: {
        if (image != null && image.isNotEmpty) 'image': image,
        'name': name.trim(),
        'description': description.trim(),
        'address': address.trim(),
        'socialMedia': [
          for (final e in socials.entries)
            if (e.value.trim().isNotEmpty) {'platform': e.key, 'url': e.value.trim()},
        ],
      },
    );
  }
}

final merchantReportsRepositoryProvider = Provider((ref) => MerchantReportsRepository(ref.watch(apiClientProvider)));
