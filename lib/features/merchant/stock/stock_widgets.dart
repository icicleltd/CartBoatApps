import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/inventory.dart';
import '../../../data/repositories/merchant_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/merchant_providers.dart';
import 'stock_table.dart';

/// The colour family of a stock level: out (red), low (amber), fine (green).
enum StockLevel { out, low, ok }

StockLevel levelOf(InventoryProduct p) => p.isOut ? StockLevel.out : (p.hasLow ? StockLevel.low : StockLevel.ok);

Color levelColor(AppPalette p, StockLevel l) => switch (l) {
  StockLevel.out => p.danger,
  StockLevel.low => p.warning,
  StockLevel.ok => p.success,
};

/// "12 in stock" / "Low: 3 left" / "Out of stock", tinted by the level.
class StockPill extends StatelessWidget {
  const StockPill({super.key, required this.product});
  final InventoryProduct product;

  @override
  Widget build(BuildContext context) {
    final level = levelOf(product);
    final label = switch (level) {
      StockLevel.out => context.tr('m.stock.pill.out'),
      StockLevel.low => context.tr('m.stock.pill.low', {'n': product.totalStock}),
      StockLevel.ok => context.tr('m.stock.pill.in', {'n': product.totalStock}),
    };
    return Pill(label, color: levelColor(context.palette, level), dense: true);
  }
}

/// Totals at the top of the Inventory tab: the counts, then the money written out as a sum.
class StockSummary extends ConsumerWidget {
  const StockSummary({super.key, this.onLowTap, this.onOutTap, this.outCount});
  final VoidCallback? onLowTap;
  final VoidCallback? onOutTap;

  /// Products with nothing left (from the loaded list); hidden until known.
  final int? outCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final totals = ref.watch(inventoryTotalsProvider).value;
    final low = ref.watch(dashboardStatsProvider).value?.lowStockAlerts ?? 0;
    if (totals == null) return const SizedBox.shrink();
    Widget cell(String label, String value, {Color? color, VoidCallback? onTap}) => Expanded(
      child: Pressable(
        onTap: onTap,
        scale: 0.97,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: context.text.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(color: p.muted),
            ),
          ],
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: Gap.page),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.line),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cell(context.tr('m.stock.sum.products'), '${totals.totalProducts}'),
              const SizedBox(width: 10),
              cell(context.tr('m.stock.sum.units'), '${totals.totalStock}'),
              const SizedBox(width: 10),
              cell(
                context.tr('m.stock.sum.low'),
                '$low',
                color: low > 0 ? p.warning : null,
                onTap: low > 0 ? onLowTap : null,
              ),
              if (outCount != null) ...[
                const SizedBox(width: 10),
                cell(
                  context.tr('m.stock.filter.out'),
                  '$outCount',
                  color: outCount! > 0 ? p.danger : null,
                  onTap: outCount! > 0 ? onOutTap : null,
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: p.line),
          const SizedBox(height: 8),
          InventoryMoney(cost: totals.stockCost, value: totals.stockValue, profit: totals.expectedProfit),
        ],
      ),
    );
  }
}

/// One product in the list. A product with a single variant gets − / + to change its stock
/// in place; the change is saved a moment after the last tap and can be undone.
class StockTile extends ConsumerStatefulWidget {
  const StockTile({super.key, required this.product});
  final InventoryProduct product;

  @override
  ConsumerState<StockTile> createState() => _StockTileState();
}

class _StockTileState extends ConsumerState<StockTile> {
  Timer? _timer;

  /// What the stepper shows while a change is waiting to be saved or the list is reloading.
  int? _shown;

  InventoryVariant? get _variant => widget.product.variants.length == 1 ? widget.product.variants.first : null;

  @override
  void didUpdateWidget(covariant StockTile old) {
    super.didUpdateWidget(old);
    // the reloaded list caught up with what was shown
    if (_shown != null && _timer == null && _variant?.stock == _shown) _shown = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _set(int value) {
    final v = _variant;
    if (v == null) return;
    HapticFeedback.selectionClick();
    setState(() => _shown = value.clamp(0, 1000000));
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1300), _commit);
  }

  Future<void> _commit() async {
    final v = _variant;
    final target = _shown;
    _timer = null;
    if (v == null || target == null || target == v.stock) {
      if (mounted) setState(() => _shown = null);
      return;
    }
    final repo = ref.read(merchantRepositoryProvider);
    final productId = widget.product.id;
    try {
      await repo.updateStockAndPrice(productId, [
        StockPriceEdit(variant: v, stock: target, buyingPrice: v.buyingPrice, sellingPrice: v.sellingPrice),
      ]);
      if (!mounted) return;
      refreshInventory(ref.invalidate);
      AppToast.success(
        context,
        context.tr('m.stock.updated', {'n': target}),
        actionLabel: context.tr('m.stock.undo'),
        onAction: () => _undo(repo, productId, v, target),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _shown = null);
      AppToast.error(context, ApiException.from(e));
    }
  }

  Future<void> _undo(MerchantRepository repo, String productId, InventoryVariant before, int current) async {
    try {
      await repo.updateStockAndPrice(productId, [
        StockPriceEdit(
          variant: before.copyWith(stock: current),
          stock: before.stock,
          buyingPrice: before.buyingPrice,
          sellingPrice: before.sellingPrice,
        ),
      ]);
      if (!mounted) return;
      setState(() => _shown = before.stock);
      refreshInventory(ref.invalidate);
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  Future<void> _typeStock(int current) async {
    // all selected: typing replaces the old count instead of adding to it
    final ctl = TextEditingController(text: '$current')
      ..selection = TextSelection(baseOffset: 0, extentOffset: '$current'.length);
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('m.stock.setStock')),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: ctx.tr('m.stock.field.stock')),
          onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('m.stock.cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctl.text)),
            child: Text(ctx.tr('m.stock.save')),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (result != null) _set(result);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final product = widget.product;
    final v = _variant;
    final shown = _shown ?? v?.stock;
    final from = product.fromPrice;
    final varies = product.variants.length > 1 && product.priceMax > from;
    final meta = [
      if (product.category != null) product.category!.name,
      if (product.variants.length > 1) context.tr('m.stock.variants', {'n': product.variants.length}),
    ].join(' · ');
    return Pressable(
      onTap: () => context.push(MPaths.product(product.id)),
      scale: 0.985,
      semanticLabel: product.name,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 60,
                    height: 60,
                    child: Opacity(
                      opacity: product.isActive ? 1 : 0.45,
                      child: NetImage(product.image, decodeWidth: 60),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(color: p.muted),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        varies ? context.tr('m.stock.from', {'price': money(from)}) : money(from),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelLarge?.copyWith(color: p.primary, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            VariantStockTable(product: product),
            const SizedBox(height: 8),
            ProductStockMoney(product: product),
            const SizedBox(height: 10),
            Row(
              children: [
                Flexible(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      StockPill(product: product),
                      if (!product.isActive) Pill(context.tr('m.stock.hidden'), color: p.muted, dense: true),
                    ],
                  ),
                ),
                if (v != null && shown != null) ...[
                  const SizedBox(width: 8),
                  _Stepper(value: shown, onChanged: _set, onTapValue: () => _typeStock(shown)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.onChanged, required this.onTapValue});

  final int value;
  final ValueChanged<int> onChanged;
  final VoidCallback onTapValue;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget btn(IconData icon, String label, VoidCallback? onTap) => Pressable(
      onTap: onTap,
      semanticLabel: label,
      minTapTarget: kMinTapTarget,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: p.primarySoft, shape: BoxShape.circle),
        child: AppIcon(icon, size: 18, color: onTap == null ? p.muted : p.primary),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(PhosphorIconsBold.minus, context.tr('m.stock.less'), value > 0 ? () => onChanged(value - 1) : null),
        Pressable(
          onTap: onTapValue,
          semanticLabel: context.tr('m.stock.setStock'),
          minTapTarget: kMinTapTarget,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: Center(
              child: Text(
                '$value',
                maxLines: 1,
                style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        btn(PhosphorIconsBold.plus, context.tr('m.stock.more'), () => onChanged(value + 1)),
      ],
    );
  }
}

/// A selectable chip used for the state filters and categories.
class StockChip extends StatelessWidget {
  const StockChip({super.key, required this.label, required this.selected, required this.onTap, this.count});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: label,
      minTapTarget: kMinTapTarget,
      child: AnimatedContainer(
        duration: Motion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? p.primary : p.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? p.primary : p.line),
        ),
        child: Text(
          count == null ? label : '$label · $count',
          maxLines: 1,
          style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary : p.ink, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
