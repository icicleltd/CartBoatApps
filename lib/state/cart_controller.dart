import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/env.dart';
import '../core/network/api_client.dart';
import '../core/storage/prefs.dart';
import '../data/models/cart_item.dart';
import '../data/models/product.dart';
import '../data/repositories/catalog_repository.dart';

class CartController extends Notifier<List<CartItem>> {
  @override
  List<CartItem> build() {
    final prefs = ref.read(prefsProvider);
    return prefs.readJsonList(PrefKeys.cart).map(CartItem.fromJson).where((i) => i.variantId.isNotEmpty).toList();
  }

  void _commit(List<CartItem> items) {
    state = items;
    ref.read(prefsProvider).writeJsonList(PrefKeys.cart, items.map((e) => e.toJson()).toList());
  }

  /// Adds (or merges) a line. Returns the resulting quantity.
  int add(CartItem item) {
    final items = [...state];
    final idx = items.indexWhere((i) => i.key == item.key);
    int qty;
    if (idx >= 0) {
      final existing = items[idx];
      qty = (existing.quantity + item.quantity).clamp(1, item.maxQuantity);
      items[idx] = existing.copyWith(quantity: qty, price: item.price, stock: item.stock);
    } else {
      qty = item.quantity.clamp(1, item.maxQuantity);
      items.insert(0, item.copyWith(quantity: qty));
    }
    _commit(items);
    return qty;
  }

  void setQuantity(String key, int quantity) {
    if (quantity <= 0) {
      remove(key);
      return;
    }
    _commit([
      for (final i in state)
        if (i.key == key) i.copyWith(quantity: quantity.clamp(1, i.maxQuantity)) else i,
    ]);
  }

  CartItem? remove(String key) {
    final removed = state.where((i) => i.key == key).firstOrNull;
    _commit(state.where((i) => i.key != key).toList());
    return removed;
  }

  void restore(CartItem item, int index) {
    final items = [...state];
    items.insert(index.clamp(0, items.length), item);
    _commit(items);
  }

  void clear() => _commit(const []);

  /// Re-syncs price and stock for every line from the server (in parallel).
  /// Merges into the CURRENT cart by line key, so lines edited or removed while
  /// the requests were in flight are not resurrected. Returns true if anything changed.
  Future<bool> refreshPrices() async {
    final repo = ref.read(catalogRepositoryProvider);
    final snapshot = [...state];
    final fresh = await Future.wait(snapshot.map((i) => refreshedLine(repo, i)));
    final byKey = {for (var i = 0; i < snapshot.length; i++) snapshot[i].key: fresh[i]};
    var changed = false;
    final merged = <CartItem>[];
    for (final current in state) {
      final f = byKey[current.key];
      if (f == null) {
        merged.add(current); // added after the snapshot
        continue;
      }
      // keep the quantity the user has NOW, but never above fresh stock
      final qty = f.stock > 0 ? current.quantity.clamp(1, f.stock) : current.quantity;
      final next = current.copyWith(
        offerId: f.offerId,
        sellerId: f.sellerId,
        sellerName: f.sellerName,
        price: f.price,
        originalPrice: f.originalPrice,
        stock: f.stock,
        quantity: qty,
      );
      if (next.price != current.price || next.stock != current.stock || next.quantity != current.quantity) {
        changed = true;
      }
      merged.add(next);
    }
    _commit(merged);
    return changed;
  }
}

/// The offer this cart line is buying. A line saved before offers existed takes the
/// same shop's offer. Null when that shop no longer sells it.
ProductOffer? offerFor(CartItem item, List<ProductOffer> offers) {
  if (item.offerId.isNotEmpty) return offers.where((o) => o.id == item.offerId).firstOrNull;
  if (item.sellerId.isEmpty) return offers.firstOrNull;
  return offers.where((o) => o.sellerId == item.sellerId).firstOrNull;
}

/// One line re-priced from the server. A line that can no longer be bought comes back
/// with no stock; on any other failure the old line is kept.
Future<CartItem> refreshedLine(CatalogRepository repo, CartItem item) async {
  try {
    final offers = await repo.cartOffers(productId: item.productId, variantId: item.variantId);
    final offer = offerFor(item, offers);
    if (offer == null) return item.copyWith(stock: 0);
    return item.copyWith(
      offerId: offer.id,
      sellerId: offer.sellerId,
      sellerName: offer.sellerName,
      price: offer.price,
      originalPrice: offer.listPrice > offer.price ? offer.listPrice : offer.price,
      stock: offer.stock,
      quantity: offer.stock > 0 ? item.quantity.clamp(1, offer.stock) : item.quantity,
    );
  } on ApiException catch (e) {
    return e.statusCode == 404 ? item.copyWith(stock: 0) : item;
  } catch (_) {
    return item;
  }
}

/// "Buy now": a single item checked out on its own, leaving the cart untouched.
/// `null` means checkout uses the normal cart.
class BuyNowController extends Notifier<CartItem?> {
  @override
  CartItem? build() => null;

  void start(CartItem item) => state = item;
  void clear() => state = null;

  Future<bool> refreshPrice() async {
    final item = state;
    if (item == null) return false;
    final fresh = await refreshedLine(ref.read(catalogRepositoryProvider), item);
    if (state?.key != item.key) return false;
    final changed = fresh.price != item.price || fresh.stock != item.stock || fresh.quantity != item.quantity;
    state = fresh;
    return changed;
  }
}

final buyNowProvider = NotifierProvider<BuyNowController, CartItem?>(BuyNowController.new);

final cartProvider = NotifierProvider<CartController, List<CartItem>>(CartController.new);

final cartCountProvider = Provider<int>((ref) => ref.watch(cartProvider).fold(0, (s, i) => s + i.quantity));

class SellerGroup {
  const SellerGroup(this.sellerId, this.sellerName, this.items);
  final String sellerId;
  final String? sellerName;
  final List<CartItem> items;

  double get subtotal => items.fold(0, (s, i) => s + i.lineTotal);
}

class CartSummary {
  const CartSummary({required this.groups, required this.subtotal, required this.savings});

  final List<SellerGroup> groups;
  final double subtotal;
  final double savings;

  double get shipping => groups.isEmpty ? 0 : groups.length * Env.shippingPerSeller;
  double get total => subtotal + shipping;
  int get itemCount => groups.fold(0, (s, g) => s + g.items.fold(0, (a, i) => a + i.quantity));
}

CartSummary summarize(List<CartItem> items) {
  final map = <String, List<CartItem>>{};
  for (final i in items) {
    map.putIfAbsent(i.sellerId, () => []).add(i);
  }
  final groups = map.entries
      .map((e) => SellerGroup(e.key, e.value.map((i) => i.sellerName).whereType<String>().firstOrNull, e.value))
      .toList();
  final subtotal = items.fold<double>(0, (s, i) => s + i.lineTotal);
  final savings = items.fold<double>(
    0,
    (s, i) => s + (i.originalPrice - i.price).clamp(0, double.infinity) * i.quantity,
  );
  return CartSummary(groups: groups, subtotal: subtotal, savings: savings);
}

final cartSummaryProvider = Provider<CartSummary>((ref) => summarize(ref.watch(cartProvider)));

/// What checkout is paying for: the "Buy now" item if there is one, else the cart.
final checkoutSummaryProvider = Provider<CartSummary>((ref) {
  final buyNow = ref.watch(buyNowProvider);
  return summarize(buyNow != null ? [buyNow] : ref.watch(cartProvider));
});
