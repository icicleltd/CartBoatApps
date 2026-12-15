import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/dropship.dart';

/// Dropshipping (`/dropship`): sell other shops' products (they pack and send), or let
/// other shops sell mine.
class DropshipRepository {
  DropshipRepository(this._api);
  final ApiClient _api;

  Future<DsPage<T>> _page<T>(String path, Map<String, Object?> query, T Function(Json) parse) async {
    final res = await _api.get(path, query: {'page': 1, 'limit': 100, ...query});
    return DsPage(
      asJsonList(res['data']).map(parse).toList(),
      total: intOf(asJson(res['pagination'])['total']),
      meta: asJson(res['meta']),
    );
  }

  // ── reselling
  Future<DsPage<DsCatalogItem>> catalog({String? search}) =>
      _page('/dropship/catalog', {'search': search?.trim()}, DsCatalogItem.fromJson);

  Future<DsCatalogDetail> catalogItem(String productId) async {
    final res = await _api.get('/dropship/catalog/${Uri.encodeComponent(productId)}');
    return DsCatalogDetail.fromJson(asJson(res['data']));
  }

  Future<void> request(String supplierOfferId, double resellerPrice) =>
      _api.post('/dropship/requests', body: {'supplierOfferId': supplierOfferId, 'resellerPrice': resellerPrice});

  Future<DsPage<DsListing>> listings() => _page('/dropship/listings', const {}, DsListing.fromJson);

  Future<void> updateListing(String offerId, {double? price, bool? isActive}) => _api.patch(
    '/dropship/listings/${Uri.encodeComponent(offerId)}',
    body: {'resellerPrice': ?price, 'isActive': ?isActive},
  );

  Future<void> removeListing(String offerId) => _api.delete('/dropship/listings/${Uri.encodeComponent(offerId)}');

  Future<DsPage<DsEarning>> earnings() => _page('/dropship/earnings', const {}, DsEarning.fromJson);

  // ── supplying
  Future<DsPage<DsSupplierOffer>> myOffers({String? search}) =>
      _page('/dropship/supplier/offers', {'search': search?.trim()}, DsSupplierOffer.fromJson);

  Future<void> setOffer(String offerId, {required bool enabled, double? wholesale, double? minResale}) => _api.patch(
    '/dropship/supplier/offers/${Uri.encodeComponent(offerId)}',
    body: {'enabled': enabled, 'wholesalePrice': ?wholesale, if (enabled) 'minResalePrice': minResale},
  );

  Future<DsPage<DsRequest>> incoming({String? status}) =>
      _page('/dropship/requests/incoming', {'status': status}, DsRequest.fromJson);

  Future<void> approve(String id) =>
      _api.patch('/dropship/requests/${Uri.encodeComponent(id)}/decision', body: {'action': 'approve'});

  Future<void> reject(String id, String reason) => _api.patch(
    '/dropship/requests/${Uri.encodeComponent(id)}/decision',
    body: {'action': 'reject', 'reason': reason.trim()},
  );
}

final dropshipRepositoryProvider = Provider((ref) => DropshipRepository(ref.watch(apiClientProvider)));

final dsCatalogProvider = FutureProvider.autoDispose.family<DsPage<DsCatalogItem>, String>(
  (ref, search) => ref.watch(dropshipRepositoryProvider).catalog(search: search),
);
final dsCatalogItemProvider = FutureProvider.autoDispose.family<DsCatalogDetail, String>(
  (ref, id) => ref.watch(dropshipRepositoryProvider).catalogItem(id),
);
final dsListingsProvider = FutureProvider.autoDispose<DsPage<DsListing>>(
  (ref) => ref.watch(dropshipRepositoryProvider).listings(),
);
final dsEarningsProvider = FutureProvider.autoDispose<DsPage<DsEarning>>(
  (ref) => ref.watch(dropshipRepositoryProvider).earnings(),
);
final dsMyOffersProvider = FutureProvider.autoDispose.family<DsPage<DsSupplierOffer>, String>(
  (ref, search) => ref.watch(dropshipRepositoryProvider).myOffers(search: search),
);
final dsIncomingProvider = FutureProvider.autoDispose<DsPage<DsRequest>>(
  (ref) => ref.watch(dropshipRepositoryProvider).incoming(),
);
