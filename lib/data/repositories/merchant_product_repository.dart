import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/strings.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/inventory.dart';
import '../models/product_form.dart';
import 'merchant_repository.dart';

/// Create / edit products of the signed-in shop.
/// The product and its first [saved] variants exist; the next one was refused.
class PartialProductException implements Exception {
  const PartialProductException({required this.productId, required this.saved, required this.cause});

  final String productId;
  final int saved;
  final ApiException cause;

  @override
  String toString() => cause.message;
}

class MerchantProductRepository {
  MerchantProductRepository(this._api);
  final ApiClient _api;

  /// The platform's categories as a flat list (parents first), searchable by name.
  Future<List<CategoryOption>> categories({String? search}) async {
    try {
      final res = await _api.get('/category/tree', query: {'limit': 200, 'page': 1, 'search': search?.trim()});
      return asJsonList(res['data']).map(CategoryOption.fromJson).where((c) => c.id.isNotEmpty).toList();
    } on ApiException catch (e) {
      if (e.statusCode != 403) rethrow;
    }
    // shop staff may not read the tree: build the same list from the public menu
    final res = await _api.get('/public/categories/menu');
    final rows = asJsonList(res['data']);
    final names = {for (final r in rows) strList(r['slugPath']).join('/'): str(r['name'])};
    String fullPath(List<String> path) =>
        [for (var i = 1; i <= path.length; i++) names[path.take(i).join('/')]].nonNulls.join(' > ');
    return [
      for (final r in rows) CategoryOption.fromJson({...r, 'fullPath': fullPath(strList(r['slugPath']))}),
    ].where((c) => c.id.isNotEmpty).toList();
  }

  /// The supplier a new product's opening stock is booked against. Uses the shop's first
  /// active supplier, or creates one called "Own inventory" so the owner never has to think about it.
  Future<String> defaultVendorId() async {
    final res = await _api.get('/vendor', query: {'limit': 50, 'page': 1});
    final vendors = asJsonList(res['data']).map(Vendor.fromJson).where((v) => v.isActive && v.id.isNotEmpty).toList();
    if (vendors.isNotEmpty) return vendors.first.id;
    final created = await _api.post('/vendor', body: {'name': Strings.active.t('m.stock.defaultVendor')});
    return str(asJson(created['data'])['_id']);
  }

  /// The shop's active suppliers (the API gives at most 50 a page).
  Future<List<Vendor>> vendors() async {
    final all = <Vendor>[];
    for (var page = 1; page <= 10; page++) {
      final res = await _api.get('/vendor', query: {'limit': 50, 'page': page});
      all.addAll(asJsonList(res['data']).map(Vendor.fromJson).where((v) => v.isActive && v.id.isNotEmpty));
      if (!boolOf(asJson(res['pagination'])['hasNext'])) break;
    }
    return all;
  }

  Future<Vendor> createVendor(String name, {String phone = ''}) async {
    final res = await _api.post(
      '/vendor',
      body: {'name': name.trim(), if (phone.trim().isNotEmpty) 'phone': phone.trim()},
    );
    return Vendor.fromJson(asJson(res['data']));
  }

  /// Creates the product with all its variants; returns the product id. Pass [productId] to
  /// add the variants that an earlier attempt could not save.
  ///
  /// Throws [PartialProductException] when only some of the variants were saved.
  Future<String> createProduct(NewProductDraft draft, {String? productId}) async {
    String idOf(Json res) => str(asJson(asJson(res['data'])['product'])['_id']);
    try {
      return idOf(await _api.post('/products', body: draft.toJson(productId: productId)));
    } on ApiException catch (e) {
      if (!_variantsNotSupported(e)) rethrow;
    }
    // This server still takes one variant per request: the first makes the product, the
    // others are attached to it.
    var id = productId;
    for (var i = 0; i < draft.variants.length; i++) {
      try {
        final res = await _api.post('/products', body: draft.singleVariantJson(i, productId: id));
        id ??= idOf(res);
      } on ApiException catch (e) {
        if (i == 0) rethrow;
        throw PartialProductException(productId: id!, saved: i, cause: e);
      }
    }
    return id ?? '';
  }

  static bool _variantsNotSupported(ApiException e) =>
      e.statusCode == 400 &&
      [e.message, ...e.fieldErrors.values].any((m) => m.contains('Unrecognized key') && m.contains('"variants"'));

  /// Replaces the picture list (the first one is the cover). 1 to 8 pictures.
  Future<void> setImages(String productId, List<String> images) =>
      _api.patch('/product-variant/switch-cover/$productId', body: {'productId': productId, 'images': images});

  /// Stops (false) or restarts (true) selling: switches every offer of this shop.
  Future<void> setActive(InventoryProduct product, bool active) => _api.patch(
    '/product-variant/inventory/update/${product.id}',
    body: {
      'variants': [
        for (final v in product.variants)
          {'_id': v.id, 'offerId': v.offerId, 'offer': {'isActive': active}},
      ],
    },
  );

  /// Deletes the product with all its variants for good. Only the shop that made it
  /// can; one with past orders or purchases is refused (409) and can only be hidden.
  Future<void> deleteProduct(String productId) => _api.delete('/products/$productId');

  /// Saves a product-screen edit. Returns normally on success; throws [ApiException].
  Future<void> saveProduct(InventoryProduct product, ProductEditDraft draft) async {
    final kind = draft.kindFor(product);
    if (kind == SaveKind.stockPrice) {
      await MerchantRepository(_api).updateStockAndPrice(product.id, draft.stockEdits());
    }
    if (kind == SaveKind.full) {
      final body = draft.updateBody(product);
      if (body != null) await _api.patch('/product-variant/inventory/update/${product.id}', body: body);
      final added = draft.newVariants(product);
      if (added.isNotEmpty) {
        final needsVendor = added.any((v) => (v['stock'] as int) > 0);
        await _api.post(
          '/product-variant/my-inventory/add/${product.id}',
          body: {
            if (needsVendor) 'vendorId': await defaultVendorId(),
            'status': 'paid',
            'amount': 0,
            'variants': added,
          },
        );
      }
    }
    if (draft.imagesChanged(product) && draft.images.isNotEmpty) {
      await setImages(product.id, draft.images);
    }
  }
}

final merchantProductRepositoryProvider = Provider((ref) => MerchantProductRepository(ref.watch(apiClientProvider)));
