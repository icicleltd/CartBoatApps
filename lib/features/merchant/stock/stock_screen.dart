import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/inventory.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../state/merchant_providers.dart';
import '../../../state/stock_providers.dart';
import 'stock_widgets.dart';

/// The Stock tab: what the shop has, what is running low, and a quick way to fix a count.
class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key});

  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => ref.read(stockQueryProvider.notifier).setSearch(v));
    setState(() {});
  }

  Future<void> _refresh() async {
    refreshInventory(ref.invalidate);
    try {
      await ref.read(allInventoryProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final query = ref.watch(stockQueryProvider);
    final view = ref.watch(stockListProvider);
    final categories = ref.watch(stockCategoriesProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final filtered = query.search.trim().isNotEmpty || query.filter != StockFilter.all || query.categoryId != null;

    Widget gap(double h) => SliverToBoxAdapter(child: SizedBox(height: h));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: p.primary,
          backgroundColor: p.surface,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('m.stock.title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.headlineSmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        flex: 2,
                        child: Pressable(
                          onTap: () => context.push(MPaths.newProduct),
                          semanticLabel: context.tr('m.stock.add'),
                          minTapTarget: kMinTapTarget,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: p.primary,
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppIcon(PhosphorIconsBold.plus, size: 16, color: p.onPrimary),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    context.tr('m.stock.add'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.labelMedium?.copyWith(
                                      color: p.onPrimary,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              gap(14),
              SliverToBoxAdapter(
                child: StockSummary(
                  onLowTap: () => ref.read(stockQueryProvider.notifier).setFilter(StockFilter.low),
                  onOutTap: () => ref.read(stockQueryProvider.notifier).setFilter(StockFilter.out),
                  outCount: view.hasData ? view.count(StockFilter.out) : null,
                ),
              ),
              gap(14),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  child: TextField(
                    controller: _search,
                    onChanged: _onSearch,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: context.tr('m.stock.searchHint'),
                      prefixIcon: const AppIcon(PhosphorIconsRegular.magnifyingGlass, size: 20),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.tr('a11y.clearSearch'),
                              icon: const AppIcon(PhosphorIconsBold.x, size: 16),
                              onPressed: () {
                                _search.clear();
                                ref.read(stockQueryProvider.notifier).setSearch('');
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                ),
              ),
              gap(12),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    children: [
                      for (final f in StockFilter.values) ...[
                        StockChip(
                          label: context.tr(_filterKey(f)),
                          count: view.hasData ? view.count(f) : null,
                          selected: query.filter == f,
                          onTap: () => ref.read(stockQueryProvider.notifier).setFilter(f),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
              if (categories.length > 1)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                      children: [
                        StockChip(
                          label: context.tr('m.stock.allCategories'),
                          selected: query.categoryId == null,
                          onTap: () => ref.read(stockQueryProvider.notifier).setCategory(null),
                        ),
                        const SizedBox(width: 8),
                        for (final c in categories) ...[
                          StockChip(
                            label: c.name,
                            selected: query.categoryId == c.id,
                            onTap: () => ref.read(stockQueryProvider.notifier).setCategory(c.id),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ),
              gap(6),
              if (view.error != null)
                SliverToBoxAdapter(
                  child: ErrorState(error: view.error!, onRetry: _refresh, compact: true),
                )
              else if (view.loading && !view.hasData)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  sliver: SliverList.separated(
                    itemCount: 5,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, _) => const Skeleton(height: 118, radius: 18),
                  ),
                )
              else if (view.items.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: filtered
                        ? EmptyState(
                            icon: PhosphorIconsDuotone.magnifyingGlass,
                            title: context.tr('m.stock.noMatch.title'),
                            message: context.tr('m.stock.noMatch.body'),
                            actionLabel: context.tr('m.stock.clearFilters'),
                            onAction: () {
                              _search.clear();
                              final c = ref.read(stockQueryProvider.notifier);
                              c.setSearch('');
                              c.setFilter(StockFilter.all);
                              c.setCategory(null);
                              setState(() {});
                            },
                            compact: true,
                          )
                        : EmptyState(
                            icon: PhosphorIconsDuotone.package,
                            title: context.tr('m.stock.empty.title'),
                            message: context.tr('m.stock.empty.body'),
                            actionLabel: context.tr('m.stock.add'),
                            onAction: () => context.push(MPaths.newProduct),
                            compact: true,
                          ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  sliver: SliverList.separated(
                    itemCount: view.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => StockTile(key: ValueKey(view.items[i].id), product: view.items[i]),
                  ),
                ),
              SliverToBoxAdapter(child: SizedBox(height: bottom + 110)),
            ],
          ),
        ),
      ),
    );
  }
}

String _filterKey(StockFilter f) => switch (f) {
  StockFilter.all => 'm.stock.filter.all',
  StockFilter.low => 'm.stock.filter.low',
  StockFilter.out => 'm.stock.filter.out',
  StockFilter.inStock => 'm.stock.filter.in',
};
