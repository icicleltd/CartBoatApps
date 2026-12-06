import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/inventory.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../state/auth_controller.dart';
import '../../../state/merchant_providers.dart';
import '../../../state/pos_cart.dart';
import 'pos_widgets.dart';

/// Height of the floating merchant navigation bar (see `merchant_shell.dart`) plus its margin.
double posNavClearance(BuildContext context) {
  final bottom = MediaQuery.paddingOf(context).bottom;
  return 68 + (bottom > 0 ? bottom : 12) + 8;
}

/// The POS tab: find a product (search, category, or scan its barcode), tap to add it, open checkout.
class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  String _query = '';
  String? _categoryId;

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// A barcode scanner types the code and presses Enter: an exact SKU goes straight to the cart.
  void _submit(String raw, List<InventoryProduct> products) {
    final code = raw.trim().toLowerCase();
    if (code.isEmpty) return;
    for (final p in products) {
      for (final v in p.variants) {
        if (v.isActive && v.sku.trim().toLowerCase() == code) {
          addToPosCart(context, ref, p, v);
          _search.clear();
          setState(() => _query = '');
          _focus.requestFocus();
          return;
        }
      }
    }
  }

  void _open(InventoryProduct product) {
    final active = product.variants.where((v) => v.isActive).toList();
    if (active.length == 1) {
      addToPosCart(context, ref, product, active.first);
    } else if (active.isNotEmpty) {
      showVariantSheet(context, product);
    }
  }

  List<InventoryProduct> _filter(List<InventoryProduct> all) {
    final q = _query.trim().toLowerCase();
    return all.where((p) {
      if (!p.isActive || p.variants.every((v) => !v.isActive)) return false;
      if (_categoryId != null && p.category?.id != _categoryId) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.variants.any((v) => v.sku.toLowerCase().contains(q) || v.label.toLowerCase().contains(q)) ||
          (p.category?.name.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inventory = ref.watch(allInventoryProvider);
    final user = ref.watch(currentUserProvider);
    final shopName = ref.watch(myShopProvider).value?.shop.name ?? user?.shopName ?? '';
    final cart = ref.watch(posCartProvider);
    final count = ref.watch(posCartCountProvider);
    final total = ref.watch(posCartTotalProvider);
    final clearance = posNavClearance(context);
    final products = inventory.value ?? const <InventoryProduct>[];

    final categories = <String, String>{};
    for (final pr in products) {
      final c = pr.category;
      if (c != null && c.id.isNotEmpty) categories[c.id] = c.name;
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.tr('m.pos.title'), style: context.text.headlineSmall),
                            Text(context.tr('m.pos.subtitle'), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                            if (shopName.isNotEmpty)
                              Text(shopName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                          ],
                        ),
                      ),
                      CircleIconButton(
                        icon: PhosphorIconsRegular.printer,
                        tooltip: context.tr('m.pos.printerSettings'),
                        onTap: () => context.push(MPaths.printer),
                      ),
                      const SizedBox(width: 8),
                      CircleIconButton(
                        icon: PhosphorIconsRegular.arrowsClockwise,
                        tooltip: context.tr('m.pos.refresh'),
                        onTap: () => ref.invalidate(allInventoryProvider),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  child: TextField(
                    key: const Key('pos.search'),
                    controller: _search,
                    focusNode: _focus,
                    textInputAction: TextInputAction.search,
                    onChanged: (v) => setState(() => _query = v),
                    onSubmitted: (v) => _submit(v, products),
                    style: context.text.bodyLarge?.copyWith(color: p.ink),
                    decoration: InputDecoration(
                      hintText: context.tr('m.pos.searchHint'),
                      contentPadding: const EdgeInsets.symmetric(vertical: 15),
                      prefixIcon: AppIcon(PhosphorIconsRegular.barcode, color: p.muted, size: 22),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.tr('a11y.clearSearch'),
                              icon: AppIcon(PhosphorIconsFill.xCircle, color: p.muted, size: 20),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                  ),
                ),
                if (categories.length > 1) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                      children: [
                        _Chip(label: context.tr('m.pos.allCategories'), selected: _categoryId == null, onTap: () => setState(() => _categoryId = null)),
                        for (final e in categories.entries)
                          _Chip(
                            label: e.value,
                            selected: _categoryId == e.key,
                            onTap: () => setState(() => _categoryId = _categoryId == e.key ? null : e.key),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(child: _body(context, inventory, products, clearance + (count > 0 ? 76 : 8), cart)),
              ],
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: clearance,
              child: AnimatedSwitcher(
                duration: Motion.medium,
                switchInCurve: Motion.emphasized,
                transitionBuilder: (c, a) => SlideTransition(
                  position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(a),
                  child: FadeTransition(opacity: a, child: c),
                ),
                child: count == 0
                    ? const SizedBox.shrink(key: ValueKey('empty'))
                    : _CartBar(key: const ValueKey('bar'), count: count, total: total, onTap: () => context.push(MPaths.posCheckout)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AsyncValue<List<InventoryProduct>> inventory,
    List<InventoryProduct> all,
    double bottomPad,
    List<PosCartLine> cart,
  ) {
    if (inventory.isLoading && all.isEmpty) return _GridSkeleton(bottomPad: bottomPad);
    if (inventory.hasError && all.isEmpty) {
      return ErrorState(error: inventory.error!, onRetry: () => ref.invalidate(allInventoryProvider));
    }
    final items = _filter(all);
    if (all.isEmpty) {
      return EmptyState(
        icon: PhosphorIconsDuotone.package,
        title: context.tr('m.pos.noProductsTitle'),
        message: context.tr('m.pos.noProductsBody'),
        actionLabel: context.tr('m.pos.addProduct'),
        onAction: () => context.push(MPaths.newProduct),
      );
    }
    if (items.isEmpty) {
      return EmptyState(
        icon: PhosphorIconsDuotone.magnifyingGlass,
        title: context.tr('m.pos.noMatchTitle'),
        message: context.tr('m.pos.noMatchBody'),
        compact: true,
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    const gap = 12.0;
    final columns = math.max(2, (width / 190).floor());
    final tileW = (width - Gap.page * 2 - gap * (columns - 1)) / columns;
    final extent = tileW / 1.25 + 30 + 80 * scale;
    int inCart(InventoryProduct p) => cart.where((l) => l.product.id == p.id).fold(0, (a, l) => a + l.quantity);
    return RefreshIndicator(
      onRefresh: () async => ref.refresh(allInventoryProvider.future),
      child: GridView.builder(
        padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, bottomPad),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
          mainAxisExtent: extent,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final item = items[i];
          return PosProductTile(product: item, inCart: inCart(item), onTap: () => _open(item));
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: onTap,
        selected: selected,
        minTapTarget: kMinTapTarget,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: selected ? p.primary : p.surface,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: selected ? p.primary : p.line),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            style: context.text.labelLarge?.copyWith(color: selected ? p.onPrimary : p.ink),
          ),
        ),
      ),
    );
  }
}

class _CartBar extends StatelessWidget {
  const _CartBar({super.key, required this.count, required this.total, required this.onTap});
  final int count;
  final double total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      scale: 0.98,
      semanticLabel: context.tr('m.pos.cartBar', {'n': count, 'total': money(total)}),
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: p.primary,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Row(
          children: [
            Container(
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(color: p.onPrimary.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(17)),
              alignment: Alignment.center,
              child: Text('$count', style: context.text.titleSmall?.copyWith(color: p.onPrimary)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.tr('m.pos.charge'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelLarge?.copyWith(color: p.onPrimary),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(money(total), style: context.text.titleLarge?.copyWith(color: p.onPrimary)),
            ),
            const SizedBox(width: 8),
            AppIcon(PhosphorIconsBold.caretRight, color: p.onPrimary, size: 18),
          ],
        ),
      ),
    );
  }
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton({required this.bottomPad});
  final double bottomPad;

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, bottomPad),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.72,
        ),
        itemCount: 6,
        itemBuilder: (_, _) => const Skeleton(radius: 18),
      ),
    );
  }
}
