import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/inventory.dart';
import '../data/models/product.dart';
import '../data/models/product_form.dart';
import '../data/repositories/merchant_product_repository.dart';
import 'merchant_providers.dart';

/// What the Stock tab is narrowed to.
class StockQuery {
  const StockQuery({this.search = '', this.filter = StockFilter.all, this.categoryId});

  final String search;
  final StockFilter filter;

  /// A category id from the product rows; null = every category.
  final String? categoryId;

  StockQuery copyWith({String? search, StockFilter? filter, String? categoryId, bool clearCategory = false}) => StockQuery(
    search: search ?? this.search,
    filter: filter ?? this.filter,
    categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
  );

  @override
  bool operator ==(Object other) =>
      other is StockQuery && other.search == search && other.filter == filter && other.categoryId == categoryId;

  @override
  int get hashCode => Object.hash(search, filter, categoryId);
}

class StockQueryController extends Notifier<StockQuery> {
  @override
  StockQuery build() => const StockQuery();

  void setSearch(String v) => state = state.copyWith(search: v);
  void setFilter(StockFilter f) => state = state.copyWith(filter: f);
  void setCategory(String? id) => state = id == null ? state.copyWith(clearCategory: true) : state.copyWith(categoryId: id);
}

final stockQueryProvider = NotifierProvider<StockQueryController, StockQuery>(StockQueryController.new);

/// A product passes the state filter when one of its variants matches (the API filters per
/// variant, but the list shows whole products, so it is done here on the full list).
bool matchesStockFilter(InventoryProduct p, StockFilter f) => switch (f) {
  StockFilter.all => true,
  StockFilter.low => p.hasLow,
  StockFilter.out => p.variants.any((v) => v.isOut),
  StockFilter.inStock => p.variants.any((v) => !v.isOut),
};

List<InventoryProduct> applyStockQuery(List<InventoryProduct> all, StockQuery q) {
  final needle = q.search.trim().toLowerCase();
  return [
    for (final p in all)
      if (matchesStockFilter(p, q.filter) &&
          (q.categoryId == null || p.category?.id == q.categoryId) &&
          (needle.isEmpty ||
              p.name.toLowerCase().contains(needle) ||
              p.sku.toLowerCase().contains(needle) ||
              p.variants.any((v) => v.sku.toLowerCase().contains(needle))))
        p,
  ];
}

/// The Stock tab's list: every product of the shop (cached), narrowed by [stockQueryProvider].
/// While a reload runs the previous items stay, so the list never blinks empty after an edit.
class StockListView {
  const StockListView({this.items = const [], this.all = const [], this.loading = false, this.error});

  final List<InventoryProduct> items;

  /// Every product, before search and filters.
  final List<InventoryProduct> all;
  final bool loading;
  final Object? error;

  bool get hasData => all.isNotEmpty;

  int count(StockFilter f) => all.where((p) => matchesStockFilter(p, f)).length;
}

final stockListProvider = Provider.autoDispose<StockListView>((ref) {
  final q = ref.watch(stockQueryProvider);
  final async = ref.watch(allInventoryProvider);
  final all = async.value ?? const <InventoryProduct>[];
  return StockListView(
    items: applyStockQuery(all, q),
    all: all,
    loading: async.isLoading,
    error: async.hasError && all.isEmpty ? async.error : null,
  );
});

/// Categories that hold at least one product, for the chips (leaf names, by product count).
final stockCategoriesProvider = Provider.autoDispose<List<CategoryRef>>((ref) {
  final all = ref.watch(allInventoryProvider).value ?? const <InventoryProduct>[];
  final counts = <String, int>{};
  final byId = <String, CategoryRef>{};
  for (final p in all) {
    final c = p.category;
    if (c == null || c.id.isEmpty) continue;
    byId[c.id] = c;
    counts[c.id] = (counts[c.id] ?? 0) + 1;
  }
  final ids = byId.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  return [for (final id in ids) byId[id]!];
});

/// One product by id, from the cached stock list. Null when it is not there (any more).
final stockProductProvider = FutureProvider.autoDispose.family<InventoryProduct?, String>((ref, id) async {
  final all = await ref.watch(allInventoryProvider.future);
  for (final p in all) {
    if (p.id == id) return p;
  }
  return null;
});

/// The shop's categories for the picker.
final categoryOptionsProvider = FutureProvider.autoDispose<List<CategoryOption>>(
  (ref) => ref.watch(merchantProductRepositoryProvider).categories(),
);

final vendorsProvider = FutureProvider.autoDispose<List<Vendor>>(
  (ref) => ref.watch(merchantProductRepositoryProvider).vendors(),
);
