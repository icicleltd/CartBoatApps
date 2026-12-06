import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/inventory.dart';

double round2(double v) => (v * 100).roundToDouble() / 100;

/// One variant in the POS cart. The product and variant are snapshots taken when the
/// line was added; the server re-prices and re-checks stock when the sale is made.
class PosCartLine {
  const PosCartLine({required this.product, required this.variant, required this.quantity});

  final InventoryProduct product;
  final InventoryVariant variant;
  final int quantity;

  String get key => variant.id;

  /// Shelf price × quantity.
  double get gross => round2(variant.sellingPrice * quantity);

  /// The variant's own discount, worked out the way the server does (flat is per unit,
  /// percentage is capped at 100, never more than the line).
  double get discount {
    final v = variant;
    var amount = 0.0;
    if (v.discountType == 'percentage') {
      amount = gross * v.discountValue.clamp(0, 100) / 100;
    } else if (v.discountType == 'flat') {
      amount = v.discountValue * quantity;
    }
    return round2(amount.clamp(0, gross));
  }

  double get total => round2(gross - discount);

  PosCartLine withQuantity(int q) => PosCartLine(product: product, variant: variant, quantity: q);
}

enum CartAdd { added, outOfStock, maxReached }

/// The sale being rung up. Lives for the whole session, so switching tabs keeps it.
class PosCartNotifier extends Notifier<List<PosCartLine>> {
  @override
  List<PosCartLine> build() => const [];

  int quantityOf(String variantId) {
    for (final l in state) {
      if (l.key == variantId) return l.quantity;
    }
    return 0;
  }

  /// Adds one unit of [variant]. Never goes over the stock on hand.
  CartAdd add(InventoryProduct product, InventoryVariant variant) {
    if (variant.stock <= 0) return CartAdd.outOfStock;
    final i = state.indexWhere((l) => l.key == variant.id);
    if (i < 0) {
      state = [...state, PosCartLine(product: product, variant: variant, quantity: 1)];
      return CartAdd.added;
    }
    final line = state[i];
    if (line.quantity >= variant.stock) return CartAdd.maxReached;
    state = [...state]..[i] = PosCartLine(product: product, variant: variant, quantity: line.quantity + 1);
    return CartAdd.added;
  }

  /// Sets the quantity (clamped to 1..stock); use [remove] to delete a line.
  void setQuantity(String variantId, int quantity) {
    final i = state.indexWhere((l) => l.key == variantId);
    if (i < 0) return;
    final max = state[i].variant.stock;
    final q = quantity.clamp(1, max < 1 ? 1 : max);
    state = [...state]..[i] = state[i].withQuantity(q);
  }

  void remove(String variantId) => state = [
    for (final l in state)
      if (l.key != variantId) l,
  ];

  void clear() => state = const [];
}

final posCartProvider = NotifierProvider<PosCartNotifier, List<PosCartLine>>(PosCartNotifier.new);

/// Number of units (not lines) in the cart.
final posCartCountProvider = Provider<int>((ref) => ref.watch(posCartProvider).fold(0, (a, l) => a + l.quantity));

/// Amount after item discounts: what the cart bar shows.
final posCartTotalProvider = Provider<double>((ref) => round2(ref.watch(posCartProvider).fold(0.0, (a, l) => a + l.total)));

/// Totals of a sale as the server will compute them.
class PosTotals {
  const PosTotals({required this.gross, required this.itemDiscount, required this.posDiscount, required this.net});

  final double gross;
  final double itemDiscount;

  /// The cashier's discount on top of the item discounts.
  final double posDiscount;
  final double net;

  double get discountTotal => round2(itemDiscount + posDiscount);
}

/// How much was paid and what is left over.
class PosPayment {
  const PosPayment({required this.paid, required this.change, required this.due});

  final double paid;
  final double change;
  final double due;
}

abstract final class PosMath {
  /// `discountType` is `flat` or `percentage`; the discount applies to what is left after
  /// the item discounts and can never take the total below zero.
  static PosTotals totals(List<PosCartLine> lines, {String discountType = 'flat', double discountValue = 0}) {
    final gross = round2(lines.fold(0.0, (a, l) => a + l.gross));
    final itemDiscount = round2(lines.fold(0.0, (a, l) => a + l.discount));
    final after = round2(gross - itemDiscount);
    var pos = 0.0;
    if (discountValue > 0) {
      pos = discountType == 'percentage' ? after * discountValue.clamp(0, 100) / 100 : discountValue;
    }
    pos = round2(pos.clamp(0, after));
    final net = round2((gross - itemDiscount - pos).clamp(0, double.infinity));
    return PosTotals(gross: gross, itemDiscount: itemDiscount, posDiscount: pos, net: net);
  }

  /// `credit` collects nothing now (the whole sale goes on the customer's account);
  /// with cash, paying less than the total leaves the rest due.
  static PosPayment payment(double net, {required String method, required double paid}) {
    final effective = method == 'cash' ? paid : 0.0;
    return PosPayment(
      paid: round2(effective > net ? net : effective),
      change: round2(effective > net ? effective - net : 0),
      due: round2(net > effective ? net - effective : 0),
    );
  }

  /// Cash amounts worth a quick tap: the exact total, then the next 50 / 100 / 500 / 1000 above it.
  static List<double> quickAmounts(double net) {
    if (net <= 0) return const [];
    final out = <double>[net];
    for (final step in const [50, 100, 500, 1000]) {
      final up = ((net / step).floor() + 1) * step.toDouble(); // strictly above the total
      if (up > net && !out.contains(up)) out.add(up);
    }
    return out;
  }
}
