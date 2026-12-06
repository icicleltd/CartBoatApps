import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/inventory.dart';
import '../models/product_form.dart';

/// Create / edit products of the signed-in shop.
class MerchantProductRepository {
  MerchantProductRepository(this._api);
  final ApiClient _api;

  /// The shop's own categories as a flat list (parents first), searchable by name.
  Future<List<CategoryOption>> categories({String? search}) async {
    final res = await _api.get('/category/tree', query: {'limit': 200, 'page': 1, 'search': search?.trim()});
    return asJsonList(res['data']).map(CategoryOption.fromJson).where((c) => c.id.isNotEmpty).toList();
  }

  Future<CategoryOption> createCategory(String name, {String? parentId}) async {
    final res = await _api.post('/category', body: {'name': name.trim(), 'isActive': true, 'parentId': ?parentId});
    final j = asJson(res['data']);
    return CategoryOption(id: str(j['_id']), name: str(j['name'], name.trim()), fullPath: str(j['name'], name.trim()));
  }

  /// The supplier a new product's opening stock is booked against. Uses the shop's first
  /// active supplier, or creates one called "Own stock" so the owner never has to think about it.
  Future<String> defaultVendorId() async {
    final res = await _api.get('/vendor', query: {'limit': 50, 'page': 1});
    final vendors = asJsonList(res['data']).map(Vendor.fromJson).where((v) => v.isActive && v.id.isNotEmpty).toList();
    if (vendors.isNotEmpty) return vendors.first.id;
    final created = await _api.post('/vendor', body: {'name': Strings.active.t('m.stock.defaultVendor')});
    return str(asJson(created['data'])['_id']);
  }

  /// Creates the product with its first variant; returns the new product id.
  Future<String> createProduct(NewProductDraft draft) async {
    final vendorId = await defaultVendorId();
    final res = await _api.post('/products', body: draft.toJson(vendorId: vendorId));
    final id = str(asJson(res['data'])['_id']);
    // the create call takes one cover picture; the others are attached right after
    if (id.isNotEmpty && draft.photos.length > 1) {
      try {
        await setImages(id, draft.photos);
      } catch (_) {
        // the product exists with its cover; extra pictures can be added from the product screen
      }
    }
    return id;
  }

  /// Replaces the picture list (the first one is the cover). 1 to 8 pictures.
  Future<void> setImages(String productId, List<String> images) =>
      _api.patch('/product-variant/switch-cover/$productId', body: {'productId': productId, 'images': images});

  /// Hides (false) or shows (true) a product. The API has no separate delete: this is it.
  Future<void> setActive(String productId, bool active) => _api.patch('/products/$productId', body: {'isActive': active});

  /// Saves a product-screen edit. Returns normally on success; throws [ApiException].
  Future<void> saveProduct(InventoryProduct product, ProductEditDraft draft) async {
    var kind = draft.kindFor(product);
    if (kind == SaveKind.stockPrice) {
      final edits = draft.stockEdits();
      try {
        await _api.patch(
          '/product-variant/update-stock-price/${product.id}',
          body: {'productId': product.id, 'variants': [for (final e in edits) e.toJson()]},
        );
        kind = SaveKind.none;
      } on ApiException catch (e) {
        // a product made before variants existed: the full endpoint is the only one that takes it
        if (e.statusCode != 400 || !e.message.toLowerCase().contains('variants')) rethrow;
        kind = SaveKind.full;
      }
    }
    if (kind == SaveKind.full) {
      final categoryId = product.category?.id ?? '';
      final vendorId = product.vendorId ?? await defaultVendorId();
      await _api.patch(
        '/product-variant/inventory/update/${product.id}',
        body: draft.fullBody(product, categoryId: categoryId, vendorId: vendorId),
      );
    }
    if (draft.imagesChanged(product) && draft.images.isNotEmpty) {
      await setImages(product.id, draft.images);
    }
  }
}

final merchantProductRepositoryProvider = Provider((ref) => MerchantProductRepository(ref.watch(apiClientProvider)));
