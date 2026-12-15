import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/product_form.dart';

/// The category list a shop owner manages (`/category`). The list is shared by every shop;
/// a shop may change only the categories it made.
class CategoryRepository {
  CategoryRepository(this._api);
  final ApiClient _api;

  /// Every active category, parents first ("Garments", then "Garments > Panjabi").
  Future<List<CategoryOption>> all({String? search}) async {
    final out = <CategoryOption>[];
    for (var page = 1; page <= 10; page++) {
      final res = await _api.get('/category/tree', query: {'page': page, 'limit': 100, 'search': search?.trim()});
      final rows = asJsonList(res['data']).map(CategoryOption.fromJson).where((c) => c.id.isNotEmpty).toList();
      out.addAll(rows);
      final total = intOf(asJson(res['pagination'])['total'], out.length);
      if (rows.length < 100 || out.length >= total) break;
    }
    return out;
  }

  Future<void> create({required String name, String? parentId, String? image}) =>
      _api.post('/category', body: {'name': name.trim(), 'parentId': parentId, 'isActive': true, 'image': ?image});

  Future<void> update(String id, {required String name, String? image}) =>
      _api.patch('/category/${Uri.encodeComponent(id)}', body: {'name': name.trim(), 'image': image});

  /// Hides the category. The API refuses while products or sub-categories still use it.
  Future<void> remove(String id) => _api.delete('/category/${Uri.encodeComponent(id)}');
}

final categoryRepositoryProvider = Provider((ref) => CategoryRepository(ref.watch(apiClientProvider)));

final manageCategoriesProvider = FutureProvider.autoDispose<List<CategoryOption>>(
  (ref) => ref.watch(categoryRepositoryProvider).all(),
);
