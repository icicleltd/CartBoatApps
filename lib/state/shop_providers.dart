import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_client.dart';
import '../data/models/product.dart';
import '../data/models/shop.dart';
import '../data/repositories/shop_repository.dart';
import 'catalog_providers.dart' show ProductListState;

/// A short, horizontally-scrolling list of shops for the home screen.
final shopsRailProvider = FutureProvider<List<Shop>>((ref) async {
  final page = await ref.watch(shopRepositoryProvider).shops(limit: 12);
  return page.items;
});

/// Every public shop (the "All shops" screen). The API allows up to 200 per page.
final allShopsProvider = FutureProvider.autoDispose<List<Shop>>((ref) async {
  final page = await ref.watch(shopRepositoryProvider).shops(limit: 100);
  return page.items;
});

final shopProvider = FutureProvider.autoDispose.family<Shop, String>(
  (ref, slug) => ref.watch(shopRepositoryProvider).shop(slug),
);

final shopCategoriesProvider = FutureProvider.autoDispose.family<List<ShopCategory>, String>(
  (ref, slug) => ref.watch(shopRepositoryProvider).categories(slug),
);

/// What a shop page lists: one shop, optionally one category, in a sort order.
class ShopProductsQuery {
  const ShopProductsQuery(this.slug, {this.categoryPath, this.sort = ProductSort.newest});

  final String slug;
  final String? categoryPath;
  final ProductSort sort;

  @override
  bool operator ==(Object other) =>
      other is ShopProductsQuery && other.slug == slug && other.categoryPath == categoryPath && other.sort == sort;

  @override
  int get hashCode => Object.hash(slug, categoryPath, sort);
}

/// Infinite, paginated product listing for one shop.
class ShopProductsController extends Notifier<ProductListState> {
  ShopProductsController(this.query);
  final ShopProductsQuery query;

  static const pageSize = 20;

  @override
  ProductListState build() {
    Future.microtask(refresh);
    return const ProductListState();
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final page = await ref
          .read(shopRepositoryProvider)
          .products(query.slug, categoryPath: query.categoryPath, sort: query.sort, page: 1, limit: pageSize);
      if (!ref.mounted) return;
      state = ProductListState(
        items: page.items,
        page: 1,
        total: page.total,
        hasNext: page.hasNext,
        loading: false,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: ApiException.from(e));
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasNext || state.error != null) return;
    state = state.copyWith(loadingMore: true);
    try {
      final next = state.page + 1;
      final page = await ref
          .read(shopRepositoryProvider)
          .products(query.slug, categoryPath: query.categoryPath, sort: query.sort, page: next, limit: pageSize);
      if (!ref.mounted) return;
      final seen = state.items.map((p) => p.id).toSet();
      state = state.copyWith(
        items: [...state.items, ...page.items.where((p) => !seen.contains(p.id))],
        page: next,
        hasNext: page.hasNext,
        loadingMore: false,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loadingMore: false, hasNext: false);
    }
  }
}

final shopProductsProvider = NotifierProvider.autoDispose.family<ShopProductsController, ProductListState, ShopProductsQuery>(
  ShopProductsController.new,
);
