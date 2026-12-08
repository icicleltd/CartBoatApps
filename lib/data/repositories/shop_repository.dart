import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/product.dart';
import '../models/shop.dart';
import 'catalog_repository.dart';

class ShopPage extends Paged<Shop> {
  const ShopPage({required super.items, required super.page, required super.total, required super.hasNext});
}

class ShopRepository {
  ShopRepository(this._api);
  final ApiClient _api;

  /// Public shops, newest first. The API caps `limit` at 200.
  Future<ShopPage> shops({int page = 1, int limit = 12, String? search}) async {
    final res = await _api.get(
      '/public/shops',
      query: {'page': page, 'limit': limit, 'search': search, 'sortBy': 'createdAt', 'sortOrder': 'desc'},
    );
    final pagination = asJson(res['pagination']);
    return ShopPage(
      items: asJsonList(res['data']).map(Shop.fromJson).where((s) => s.slug.isNotEmpty && s.name.isNotEmpty).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total']),
      hasNext: boolOf(pagination['hasNext']),
    );
  }

  Future<Shop> shop(String slug) async {
    final res = await _api.get('/public/shops/${Uri.encodeComponent(slug)}');
    return Shop.fromJson(asJson(res['data']));
  }

  // The shop's own `/products` and `/categories` routes still look for a seller on the
  // product itself and come back empty, so both go through the public list by seller id.
  final _ids = <String, String>{};

  Future<String> _idOf(String slug) async => _ids[slug] ??= (await shop(slug)).id;

  Future<List<ShopCategory>> categories(String slug) async {
    final res = await _api.get('/public/product-filter-categories', query: {'sellerId': await _idOf(slug)});
    return asJsonList(res['data']).map(ShopCategory.fromJson).where((c) => c.slug.isNotEmpty).toList();
  }

  Future<ProductPage> products(
    String slug, {
    String? categoryPath,
    ProductSort sort = ProductSort.newest,
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _api.get(
      '/public/products',
      query: {
        'sellerId': await _idOf(slug),
        'page': page,
        'limit': limit,
        // the list matches one category slug (and everything under it), not a path
        'categorySlug': categoryPath?.split('/').last,
        'sortBy': sort.field,
        'sortOrder': sort.order,
      },
    );
    final pagination = asJson(res['pagination']);
    return ProductPage(
      items: asJsonList(res['data']).map(ProductSummary.fromJson).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total']),
      hasNext: boolOf(pagination['hasNext']),
    );
  }
}

final shopRepositoryProvider = Provider((ref) => ShopRepository(ref.watch(apiClientProvider)));
