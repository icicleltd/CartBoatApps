import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/inventory.dart';
import '../models/merchant.dart';

/// Shop-owner endpoints shared by several merchant screens: the shop profile, the dashboard
/// numbers and the inventory. (POS sales, orders, reports have their own repositories.)
class MerchantRepository {
  MerchantRepository(this._api);
  final ApiClient _api;

  Future<MerchantShop> myShop() async {
    final res = await _api.get('/seller/my-company');
    return MerchantShop.fromJson(asJson(res['data']));
  }

  Future<DashboardStats> dashboard() async {
    final res = await _api.get('/dashboard/stats');
    return DashboardStats.fromJson(asJson(res['data']));
  }

  /// The API caps `limit` at 100.
  Future<InventoryPage> inventory({int page = 1, int limit = 50, InventoryQuery query = const InventoryQuery()}) async {
    final res = await _api.get(
      '/product-variant/my-inventory',
      query: {
        'page': page,
        'limit': limit,
        'search': query.search.trim(),
        'status': query.filter.api,
        'categorySlug': query.categorySlug,
      },
    );
    final pagination = asJson(res['pagination']);
    return InventoryPage(
      items: asJsonList(res['data']).map(InventoryProduct.fromJson).where((p) => p.id.isNotEmpty).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total']),
      hasNext: boolOf(pagination['hasNext']),
    );
  }

  Future<InventoryTotals> inventoryTotals() async {
    final res = await _api.get('/product-variant/my-inventory/report');
    return InventoryTotals.fromReport(asJson(res['data']));
  }

  /// Changes stock and / or prices of some variants of one product. Unchanged rows are skipped.
  Future<void> updateStockAndPrice(String productId, List<StockPriceEdit> edits) async {
    final changed = edits.where((e) => e.changed).toList();
    if (changed.isEmpty) return;
    await _api.patch(
      '/product-variant/update-stock-price/$productId',
      body: {'productId': productId, 'variants': [for (final e in changed) e.toJson()]},
    );
  }
}

final merchantRepositoryProvider = Provider((ref) => MerchantRepository(ref.watch(apiClientProvider)));
