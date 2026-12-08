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
    final stats = DashboardStats.fromJson(asJson(res['data']));
    try {
      return stats.withLowStock(await lowStockCount());
    } catch (_) {
      return stats;
    }
  }

  /// The server's own low-stock numbers stay at 0 since stock moved to offers, but the
  /// inventory filter counts correctly.
  Future<int> lowStockCount() async =>
      (await inventory(limit: 1, query: const InventoryQuery(filter: StockFilter.low))).total;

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
    try {
      await _api.patch('/product-variant/update-stock-price/$productId', body: {'variants': [for (final e in changed) e.toJson()]});
    } on ApiException catch (e) {
      // shop staff are not allowed on that route, but may update their offers
      if (e.statusCode != 403) rethrow;
      await _api.patch(
        '/product-variant/inventory/update/$productId',
        body: {
          'variants': [
            for (final c in changed)
              {
                '_id': c.variant.id,
                'offerId': c.variant.offerId,
                'offer': {
                  if (c.stockChanged) ...{'stock': c.stock, 'previousStock': c.variant.stock},
                  if (c.buyingPrice != c.variant.buyingPrice) 'buyingPrice': c.buyingPrice,
                  if (c.sellingPrice != c.variant.sellingPrice) 'sellingPrice': c.sellingPrice,
                },
              },
          ],
        },
      );
    }
  }
}

final merchantRepositoryProvider = Provider((ref) => MerchantRepository(ref.watch(apiClientProvider)));
