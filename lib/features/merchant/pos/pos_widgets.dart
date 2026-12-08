import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/inventory.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/pos_cart.dart';

/// Adds one unit and tells the cashier when the stock is the limit. Returns whether it was added.
bool addToPosCart(BuildContext context, WidgetRef ref, InventoryProduct product, InventoryVariant variant) {
  final result = ref.read(posCartProvider.notifier).add(product, variant);
  switch (result) {
    case CartAdd.added:
      HapticFeedback.selectionClick();
      return true;
    case CartAdd.outOfStock:
      HapticFeedback.heavyImpact();
      AppToast.show(
        context,
        message: context.tr('m.pos.outOfStockToast', {'name': product.name}),
        icon: PhosphorIconsFill.warningCircle,
        tone: ToastTone.error,
        bottomOffset: 170,
      );
    case CartAdd.maxReached:
      HapticFeedback.heavyImpact();
      AppToast.show(
        context,
        message: context.tr('m.pos.maxStockToast', {'n': variant.stock}),
        icon: PhosphorIconsFill.warningCircle,
        bottomOffset: 170,
      );
  }
  return false;
}

/// "12 in stock" / "3 left" / "Out of stock" with the colour of how urgent it is.
class StockBadge extends StatelessWidget {
  const StockBadge({super.key, required this.stock, required this.low});

  final int stock;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final out = stock <= 0;
    final bg = out ? p.dangerSoft : (low ? p.warningSoft : p.successSoft);
    final text = out
        ? context.tr('m.pos.outOfStock')
        : (low ? context.tr('m.pos.leftCount', {'n': stock}) : context.tr('m.pos.inStock', {'n': stock}));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: out ? p.danger : p.ink,
          height: 1.2,
        ),
      ),
    );
  }
}

/// One product on the POS grid.
class PosProductTile extends ConsumerWidget {
  const PosProductTile({super.key, required this.product, required this.onTap, required this.inCart});

  final InventoryProduct product;
  final VoidCallback? onTap;
  final int inCart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final out = product.isOut;
    final fromPrice = product.fromPrice;
    final varies = product.variants.length > 1 && product.variants.any((v) => v.unitPrice != fromPrice);
    return Pressable(
      onTap: out ? null : onTap,
      scale: 0.97,
      semanticLabel: product.name,
      child: Opacity(
        opacity: out ? 0.55 : 1,
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: inCart > 0 ? p.primary : p.line, width: inCart > 0 ? 1.8 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1.25,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetImage(product.image, decodeWidth: 240),
                    if (inCart > 0)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(13)),
                          alignment: Alignment.center,
                          child: Text(
                            '$inCart',
                            style: TextStyle(
                              fontFamily: 'PlusJakartaSans',
                              color: p.onPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        varies ? context.tr('m.pos.fromPrice', {'price': money(fromPrice)}) : money(fromPrice),
                        maxLines: 1,
                        style: context.text.titleMedium?.copyWith(color: p.primary, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 6),
                    StockBadge(stock: product.totalStock, low: product.hasLow),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pick which variant (size / colour...) of a product to add; stays open so several can be added.
Future<void> showVariantSheet(BuildContext context, InventoryProduct product) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _VariantSheet(product: product),
  );
}

class _VariantSheet extends ConsumerWidget {
  const _VariantSheet({required this.product});
  final InventoryProduct product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final cart = ref.watch(posCartProvider);
    int qty(String id) => cart.where((l) => l.key == id).fold(0, (a, l) => a + l.quantity);
    final variants = product.variants.where((v) => v.isActive).toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(dimension: 56, child: NetImage(product.image, decodeWidth: 120)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                      Text(context.tr('m.pos.pickVariant'), style: context.text.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: variants.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: p.line),
                itemBuilder: (context, i) {
                  final v = variants[i];
                  final n = qty(v.key);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                v.label.isEmpty ? v.sku : v.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.titleSmall,
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Text(money(v.unitPrice), style: context.text.bodyMedium?.copyWith(color: p.primary)),
                                  if (v.hasDiscount) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      money(v.sellingPrice),
                                      style: context.text.bodySmall?.copyWith(decoration: TextDecoration.lineThrough),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              StockBadge(stock: v.stock, low: v.isLow),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (v.isOut)
                          const SizedBox.shrink()
                        else if (n == 0)
                          _SheetButton(
                            label: context.tr('m.pos.add'),
                            onTap: () => addToPosCart(context, ref, product, v),
                          )
                        else
                          _SheetStepper(
                            value: n,
                            max: v.stock,
                            onMinus: () => n <= 1
                                ? ref.read(posCartProvider.notifier).remove(v.key)
                                : ref.read(posCartProvider.notifier).setQuantity(v.key, n - 1),
                            onPlus: () => addToPosCart(context, ref, product, v),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      minTapTarget: kMinTapTarget,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(14)),
        alignment: Alignment.center,
        child: Text(label, style: context.text.labelLarge?.copyWith(color: p.onPrimary)),
      ),
    );
  }
}

class _SheetStepper extends StatelessWidget {
  const _SheetStepper({required this.value, required this.max, required this.onMinus, required this.onPlus});
  final int value;
  final int max;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget btn(IconData icon, String label, VoidCallback? onTap) => Pressable(
      onTap: onTap,
      semanticLabel: label,
      minTapTarget: kMinTapTarget,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: onTap == null ? p.surfaceAlt : p.primarySoft, shape: BoxShape.circle),
        child: AppIcon(icon, size: 18, color: onTap == null ? p.muted : p.primary),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(PhosphorIconsBold.minus, context.tr('g.a11y.decrease_qty'), onMinus),
        SizedBox(
          width: 34,
          child: Text('$value', textAlign: TextAlign.center, style: context.text.titleMedium),
        ),
        btn(PhosphorIconsBold.plus, context.tr('g.a11y.increase_qty'), value < max ? onPlus : null),
      ],
    );
  }
}
