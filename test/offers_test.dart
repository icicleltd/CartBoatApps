import 'dart:convert';
import 'dart:io';

import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/utils/json.dart';
import 'package:cartboat/data/models/cart_item.dart';
import 'package:cartboat/data/models/product.dart';
import 'package:cartboat/data/repositories/catalog_repository.dart';
import 'package:cartboat/state/cart_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// Real responses of the shared-catalogue backend: one silk saree, two colours,
/// the Red one sold by two shops.
Json _data(String name) => asJson((jsonDecode(File('test/fixtures/shop/$name.json').readAsStringSync()) as Map<String, dynamic>)['data']);

class _FakeCatalog implements CatalogRepository {
  _FakeCatalog(this.offers, {this.error});
  final List<ProductOffer> offers;
  final Object? error;

  @override
  Future<List<ProductOffer>> cartOffers({required String productId, required String variantId}) async {
    if (error != null) throw error!;
    return offers;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final detail = ProductDetail.fromJson(_data('public_product_detail'));
  final red = detail.variants.firstWhere((v) => v.valueOf('color') == 'Red');
  final cartOffers = asJsonList(_data('public_cart_view')['offers']).map(ProductOffer.fromJson).toList();

  test('the list card reads the catalogue product', () {
    final raw = jsonDecode(File('test/fixtures/shop/public_products.json').readAsStringSync()) as Map<String, dynamic>;
    final all = asJsonList(raw['data']).map(ProductSummary.fromJson).toList();
    final silk = all.firstWhere((p) => p.name == 'Silk Saree Red');
    expect(silk.slug, isNotEmpty);
    expect(silk.price, greaterThan(0));
    expect(silk.inStock, isTrue);
  });

  test('a variant is priced by the best offer and can be bought from another shop', () {
    expect(red.offers, hasLength(2));
    expect(red.price, 2400);
    expect(red.offer!.sellerSlug, 'second-shop');
    final other = red.offers.firstWhere((o) => o.sellerSlug == 'blue-door');
    final picked = red.withOffer(other.id);
    expect(picked.price, 2500);
    expect(picked.stock, 12);
    expect(picked.offerId, other.id);
    expect(picked.id, red.id);
    expect(red.withOffer('unknown').offerId, red.offerId);
  });

  test('the cart line buys an offer and survives a restart', () {
    final line = CartItem.fromVariant(detail, red, 2);
    expect(line.offerId, red.offerId);
    expect(line.sellerId, red.sellerId);
    expect(line.sellerName, 'Second Shop');
    expect(line.key, line.offerId);
    final saved = CartItem.fromJson(jsonDecode(jsonEncode(line.toJson())) as Map<String, dynamic>);
    expect(saved.offerId, line.offerId);
    expect(saved.price, 2400);
  });

  test('re-pricing keeps the same shop; an old line finds its shop', () async {
    final line = CartItem.fromVariant(detail, red, 2);
    final stale = line.copyWith(price: 1);
    final fresh = await refreshedLine(_FakeCatalog(cartOffers), stale);
    expect(fresh.offerId, line.offerId);
    expect(fresh.price, 2400);

    // saved before offers existed: no offer id, only the shop
    final blueDoor = cartOffers.firstWhere((o) => o.sellerSlug == 'blue-door');
    final old = line.copyWith(offerId: '', sellerId: blueDoor.sellerId);
    expect(old.key, old.variantId);
    expect(offerFor(old, cartOffers)!.id, blueDoor.id);
    final upgraded = await refreshedLine(_FakeCatalog(cartOffers), old);
    expect(upgraded.offerId, blueDoor.id);
    expect(upgraded.price, 2500);
  });

  test('a line nobody sells any more is out of stock; a network error changes nothing', () async {
    final line = CartItem.fromVariant(detail, red, 1);
    final gone = await refreshedLine(_FakeCatalog(const []), line);
    expect(gone.stock, 0);
    final missing = await refreshedLine(_FakeCatalog(const [], error: ApiException('gone', statusCode: 404)), line);
    expect(missing.stock, 0);
    final offline = await refreshedLine(_FakeCatalog(const [], error: ApiException('offline')), line);
    expect(offline.stock, line.stock);
  });
}
