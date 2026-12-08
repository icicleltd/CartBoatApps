import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/category.dart';
import '../models/product.dart';

class ProductPage extends Paged<ProductSummary> {
  const ProductPage({
    required super.items,
    required super.page,
    required super.total,
    required super.hasNext,
    this.categories = const [],
  });

  final List<FilterCategory> categories;
}

class CatalogRepository {
  CatalogRepository(this._api);
  final ApiClient _api;

  Future<ProductPage> products(ProductQuery query, {int page = 1, int limit = 20}) async {
    final res = await _api.get(
      '/public/products',
      query: query.toQuery(page: page, limit: limit),
    );
    final pagination = asJson(res['pagination']);
    final meta = asJson(res['meta']);
    return ProductPage(
      items: asJsonList(res['data']).map(ProductSummary.fromJson).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total']),
      hasNext: boolOf(pagination['hasNext']),
      categories: asJsonList(meta['categories']).map(FilterCategory.fromJson).toList(),
    );
  }

  Future<ProductDetail> productBySlug(String slug) async {
    final res = await _api.get('/public/products/slug/${Uri.encodeComponent(slug)}');
    return ProductDetail.fromJson(asJson(res['data']));
  }

  /// Fresh price/stock of every shop selling one variant (cheapest first).
  /// Throws a 404 [ApiException] when nobody sells it any more.
  Future<List<ProductOffer>> cartOffers({required String productId, required String variantId}) async {
    final res = await _api.get('/public/products/cart/view', query: {'productId': productId, 'variantId': variantId});
    return asJsonList(asJson(res['data'])['offers']).map(ProductOffer.fromJson).where((o) => o.id.isNotEmpty).toList();
  }

  Future<List<CategoryNode>> categoryMenu() async {
    final res = await _api.get('/public/categories/menu', query: {'limit': 100});
    return CategoryNode.buildTree(asJsonList(res['data']));
  }

  Future<List<FilterCategory>> filterCategories() async {
    final res = await _api.get('/public/product-filter-categories');
    return asJsonList(res['data']).map(FilterCategory.fromJson).toList();
  }

  Future<SearchSuggestions> suggest(String term) async {
    final res = await _api.get('/public/search/suggest', query: {'search': term});
    final data = asJson(res['data']);
    if (asJsonList(data['products']).isEmpty) {
      // the suggest route returns no products at the moment: take them from the list search
      try {
        final list = await _api.get('/public/products', query: {'search': term, 'limit': 6});
        data['products'] = asJsonList(list['data']);
      } catch (_) {
        // categories and shops are still worth showing
      }
    }
    return SearchSuggestions.fromJson(data);
  }
}

final catalogRepositoryProvider = Provider((ref) => CatalogRepository(ref.watch(apiClientProvider)));
