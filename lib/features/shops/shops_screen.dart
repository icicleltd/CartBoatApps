import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/shop.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/product_grid.dart' show gridColumnsFor;
import '../../shared/widgets/shop_visuals.dart';
import '../../shared/widgets/skeleton.dart';
import '../../state/shop_providers.dart';

/// Every shop on CartBoat, with a quick name filter.
class ShopsScreen extends ConsumerStatefulWidget {
  const ShopsScreen({super.key});

  @override
  ConsumerState<ShopsScreen> createState() => _ShopsScreenState();
}

class _ShopsScreenState extends ConsumerState<ShopsScreen> {
  final _search = TextEditingController();
  String _term = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Shop> _filtered(List<Shop> all) {
    final t = _term.trim().toLowerCase();
    return t.isEmpty ? all : all.where((s) => s.name.toLowerCase().contains(t)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shops = ref.watch(allShopsProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.2);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(allShopsProvider);
          await ref.read(allShopsProvider.future).catchError((_) => <Shop>[]);
        },
        color: p.primary,
        edgeOffset: 110,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              backgroundColor: p.background,
              leading: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Center(
                  child: CircleIconButton(
                    tooltip: context.tr('f.back'),
                    icon: PhosphorIconsBold.arrowLeft,
                    size: 40,
                    iconSize: 18,
                    onTap: () => context.popOrHome(),
                  ),
                ),
              ),
              leadingWidth: 60,
              title: Text(context.tr('shop.listTitle'), style: context.text.titleMedium),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 16),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => _term = v),
                  decoration: InputDecoration(
                    hintText: context.tr('shop.searchHint'),
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(12),
                      child: AppIcon(PhosphorIconsRegular.magnifyingGlass, size: 20, color: p.muted),
                    ),
                    suffixIcon: _term.isEmpty
                        ? null
                        : IconButton(
                            tooltip: context.tr('f.clear'),
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _search.clear();
                              setState(() => _term = '');
                            },
                          ),
                  ),
                ),
              ),
            ),
            shops.when(
              skipLoadingOnRefresh: true,
              loading: () => SliverToBoxAdapter(
                child: Shimmer(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: List.generate(
                        6,
                        (_) => LayoutBuilder(
                          builder: (context, _) => Skeleton(
                            width: (MediaQuery.sizeOf(context).width - Gap.page * 2 - 12) / 2,
                            height: ShopCard.heightFor(scale),
                            radius: 18,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              error: (e, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: ErrorState(error: e, onRetry: () => ref.invalidate(allShopsProvider)),
              ),
              data: (all) {
                final items = _filtered(all);
                if (items.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: PhosphorIconsDuotone.storefront,
                      title: all.isEmpty ? context.tr('shop.noShopsTitle') : context.tr('shop.noMatchTitle'),
                      message: all.isEmpty ? context.tr('shop.noShopsBody') : context.tr('shop.noMatchBody'),
                    ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) => SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: gridColumnsFor(constraints.crossAxisExtent + Gap.page * 2),
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: ShopCard.heightFor(scale),
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => ShopCard(shop: items[i]),
                        childCount: items.length,
                      ),
                    ),
                  ),
                );
              },
            ),
            SliverToBoxAdapter(child: SizedBox(height: bottom + 24)),
          ],
        ),
      ),
    );
  }
}
