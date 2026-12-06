import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../data/models/inventory.dart';
import '../data/models/merchant.dart';
import '../data/repositories/merchant_repository.dart';
import 'auth_controller.dart';

/// The merchant's own shop. Null for shoppers (nothing is requested for them).
final myShopProvider = FutureProvider<MerchantShop?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null || !user.isMerchant) return null;
  return ref.watch(merchantRepositoryProvider).myShop();
});

final dashboardStatsProvider = FutureProvider.autoDispose<DashboardStats>((ref) {
  return ref.watch(merchantRepositoryProvider).dashboard();
});

final inventoryTotalsProvider = FutureProvider.autoDispose<InventoryTotals>((ref) {
  return ref.watch(merchantRepositoryProvider).inventoryTotals();
});

/// First page of the stock list for a search / filter (up to 100 products).
/// POS, the store home and the stock screen all read it.
final inventoryProvider = FutureProvider.autoDispose.family<InventoryPage, InventoryQuery>((ref, query) {
  return ref.watch(merchantRepositoryProvider).inventory(limit: 100, query: query);
});

/// Every product (hidden ones too), for screens that group by category or look products up
/// by SKU. Keeps the result while a screen is open and is refreshed with `ref.invalidate`.
final allInventoryProvider = FutureProvider.autoDispose<List<InventoryProduct>>((ref) async {
  final repo = ref.watch(merchantRepositoryProvider);
  final all = <InventoryProduct>[];
  var page = 1;
  while (true) {
    final res = await repo.inventory(page: page, limit: 100);
    all.addAll(res.items);
    if (!res.hasNext || page >= 10) break;
    page++;
  }
  return all;
});

/// Drops every cached stock number so lists refetch (after a sale, a stock edit...).
///
/// Call it as `refreshInventory(ref.invalidate)` from a widget or a notifier.
void refreshInventory(void Function(ProviderOrFamily provider) invalidate) {
  invalidate(allInventoryProvider);
  invalidate(inventoryProvider);
  invalidate(inventoryTotalsProvider);
  invalidate(dashboardStatsProvider);
}
