import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/env.dart';
import '../core/storage/prefs.dart';
import '../data/models/cart_item.dart';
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
    final idx = items.indexWhere((i) => i.variantId == item.variantId);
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

  void setQuantity(String variantId, int quantity) {
    if (quantity <= 0) {
      remove(variantId);
      return;
    }
    _commit([
      for (final i in state)
        if (i.variantId == variantId) i.copyWith(quantity: quantity.clamp(1, i.maxQuantity)) else i,
    ]);
  }

  CartItem? remove(String variantId) {
    final removed = state.where((i) => i.variantId == variantId).firstOrNull;
    _commit(state.where((i) => i.variantId != variantId).toList());
    return removed;
  }

  void restore(CartItem item, int index) {
    final items = [...state];
    items.insert(index.clamp(0, items.length), item);
    _commit(items);
  }

  void clear() => _commit(const []);

  /// Re-syncs price and stock for every line from the server (in parallel).
  /// Merges into the CURRENT cart by variant id, so lines edited or removed while
  /// the requests were in flight are not resurrected. Returns true if anything changed.
  Future<bool> refreshPrices() async {
    final repo = ref.read(catalogRepositoryProvider);
    final snapshot = [...state];
    final fresh = await Future.wait(snapshot.map((i) => refreshedLine(repo, i)));
    final byVariant = {for (final f in fresh) f.variantId: f};
    var changed = false;
    final merged = <CartItem>[];
    for (final current in state) {
      final f = byVariant[current.variantId];
      if (f == null) {
        merged.add(current); // added after the snapshot
        continue;
      }
      // keep the quantity the user has NOW, but never above fresh stock
      final qty = f.stock > 0 ? current.quantity.clamp(1, f.stock) : current.quantity;
      final next = current.copyWith(price: f.price, stock: f.stock, quantity: qty);
      if (next.price != current.price || next.stock != current.stock || next.quantity != current.quantity) {
        changed = true;
      }
      merged.add(next);
    }
    _commit(merged);
    return changed;
  }
}

/// One line re-priced from the server; falls back to the old line on failure.
Future<CartItem> refreshedLine(CatalogRepository repo, CartItem item) async {
  try {
    final v = await repo.cartView(productId: item.productId, variantId: item.variantId);
    return item.copyWith(
      price: v.price,
      stock: v.stock,
      quantity: v.stock > 0 ? item.quantity.clamp(1, v.stock) : item.quantity,
    );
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
    if (state?.variantId != item.variantId) return false;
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
