import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/product.dart';
import '../../data/models/shop.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/product_grid.dart';
import '../../shared/widgets/shop_visuals.dart';
import '../../shared/widgets/skeleton.dart';
import '../../state/shop_providers.dart';
import '../catalog/filter_sheets.dart';

/// A shop's own page: cover, logo, name and rating, then everything it sells.
class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key, required this.slug});
  final String slug;

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  ProductSort _sort = ProductSort.newest;
  String? _categoryPath;
  bool _aboutOpen = false;

  ShopProductsQuery get _query => ShopProductsQuery(widget.slug, categoryPath: _categoryPath, sort: _sort);

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 800) {
      ref.read(shopProductsProvider(_query).notifier).loadMore();
    }
    return false;
  }

  Future<void> _refresh() async {
    ref.invalidate(shopProvider(widget.slug));
    ref.invalidate(shopCategoriesProvider(widget.slug));
    await ref.read(shopProductsProvider(_query).notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shop = ref.watch(shopProvider(widget.slug));
    final products = ref.watch(shopProductsProvider(_query));
    final categories = ref.watch(shopCategoriesProvider(widget.slug)).value ?? const <ShopCategory>[];
    final bottom = MediaQuery.paddingOf(context).bottom;
    final top = MediaQuery.paddingOf(context).top;

    // A missing / hidden shop: nothing else on this page can load either.
    if (shop.hasError && !shop.hasValue) {
      return Scaffold(
        appBar: AppBar(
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
        ),
        body: ErrorState(error: shop.error!, onRetry: () => ref.invalidate(shopProvider(widget.slug))),
      );
    }

    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: p.primary,
          edgeOffset: top + 60,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: shop.when(
                  skipLoadingOnRefresh: true,
                  data: (s) => _Header(
                    shop: s,
                    productCount: products.total,
                    aboutOpen: _aboutOpen,
                    onToggleAbout: () => setState(() => _aboutOpen = !_aboutOpen),
                  ),
                  loading: () => const _HeaderSkeleton(),
                  error: (_, _) => const _HeaderSkeleton(),
                ),
              ),
              if (categories.length > 1)
                SliverToBoxAdapter(
                  child: _CategoryChips(
                    categories: categories,
                    selectedPath: _categoryPath,
                    onSelect: (path) => setState(() => _categoryPath = path),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.page, 6, Gap.page, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          products.loading && products.items.isEmpty
                              ? context.tr('f.loading')
                              : context.tr('list.productCount', {
                                  'n': products.total,
                                  'noun': products.total == 1 ? 'product' : 'products',
                                }),
                          style: context.text.bodySmall,
                        ),
                      ),
                      _SortButton(
                        label: _sort == ProductSort.newest ? context.tr('f.sort') : _sort.label,
                        active: _sort != ProductSort.newest,
                        onTap: () async {
                          final s = await showSortSheet(context, _sort);
                          if (s != null && s != _sort) setState(() => _sort = s);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              if (products.loading && products.items.isEmpty)
                const ProductGridSkeleton()
              else if (products.error != null && products.items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorState(
                    error: products.error!,
                    onRetry: () => ref.read(shopProductsProvider(_query).notifier).refresh(),
                  ),
                )
              else if (products.items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: PhosphorIconsDuotone.storefront,
                    title: context.tr('shop.emptyTitle'),
                    message: context.tr('shop.emptyBody'),
                    actionLabel: _categoryPath != null ? context.tr('f.clear_filters') : null,
                    onAction: _categoryPath != null ? () => setState(() => _categoryPath = null) : null,
                  ),
                )
              else
                ProductSliverGrid(key: ValueKey(_query), products: products.items, heroScope: 'shop'),
              SliverToBoxAdapter(
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  child: products.loadingMore
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4)),
                          ),
                        )
                      : const SizedBox(height: 16),
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(height: bottom + 16)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.shop, required this.productCount, required this.aboutOpen, required this.onToggleAbout});

  final Shop shop;
  final int productCount;
  final bool aboutOpen;
  final VoidCallback onToggleAbout;

  static const _coverHeight = 168.0;
  static const _avatar = 76.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final top = MediaQuery.paddingOf(context).top;
    final about = shop.description;
    final since = shop.memberSince;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            SizedBox(
              height: _coverHeight + top,
              width: double.infinity,
              child: ShopCover(name: shop.name, banner: shop.banner, decodeWidth: 800),
            ),
            // keeps the back button readable on any cover picture
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: top + 72,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x59000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              top: top + 8,
              child: CircleIconButton(
                tooltip: context.tr('f.back'),
                icon: PhosphorIconsBold.arrowLeft,
                size: 40,
                iconSize: 18,
                onTap: () => context.popOrHome(),
              ),
            ),
            Positioned(
              right: 12,
              top: top + 8,
              child: CircleIconButton(
                tooltip: context.tr('f.search'),
                icon: PhosphorIconsRegular.magnifyingGlass,
                size: 40,
                iconSize: 18,
                onTap: () => context.push(Paths.search),
              ),
            ),
            Positioned(
              left: Gap.page,
              bottom: -_avatar / 2,
              child: DecoratedBox(
                decoration: BoxDecoration(color: p.background, borderRadius: BorderRadius.circular(_avatar * 0.3 + 4)),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: ShopAvatar(name: shop.name, image: shop.image, size: _avatar),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: _avatar / 2 + 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(shop.name, style: context.text.headlineSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ShopRating(shop: shop),
                  if (productCount > 0)
                    Text(
                      context.tr('list.productCount', {
                        'n': productCount,
                        'noun': productCount == 1 ? 'product' : 'products',
                      }),
                      style: context.text.bodySmall,
                    ),
                  if (since != null) Text(context.tr('shop.since', {'date': shortDate(since)}), style: context.text.bodySmall),
                ],
              ),
              if (about != null && about.isNotEmpty) ...[
                const SizedBox(height: 12),
                Pressable(
                  onTap: onToggleAbout,
                  semanticLabel: aboutOpen ? context.tr('shop.less') : context.tr('shop.more'),
                  child: AnimatedSize(
                    duration: Motion.medium,
                    curve: Motion.emphasized,
                    alignment: Alignment.topLeft,
                    child: Text(
                      about,
                      maxLines: aboutOpen ? null : 3,
                      overflow: aboutOpen ? TextOverflow.visible : TextOverflow.ellipsis,
                      style: context.text.bodyMedium?.copyWith(color: p.inkSoft, height: 1.45),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderSkeleton extends StatelessWidget {
  const _HeaderSkeleton();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Shimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(height: _Header._coverHeight + top, radius: 0),
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Gap.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(width: 200, height: 26),
                SizedBox(height: 10),
                Skeleton(width: 140, height: 14),
                SizedBox(height: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.categories, required this.selectedPath, required this.onSelect});

  final List<ShopCategory> categories;
  final String? selectedPath;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 8),
        itemCount: categories.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          if (i == 0) {
            return _Chip(label: context.tr('shop.all'), selected: selectedPath == null, onTap: () => onSelect(null));
          }
          final c = categories[i - 1];
          return _Chip(label: c.name, selected: selectedPath == c.path, onTap: () => onSelect(c.path));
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
    final fg = selected ? p.onPrimary : p.ink;
    return Pressable(
      scale: 0.94,
      semanticLabel: label,
      selected: selected,
      minTapTarget: kMinTapTarget,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.emphasized,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? p.primary : p.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? p.primary : p.line),
        ),
        child: Text(
          label,
          maxLines: 1,
          style: context.text.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = active ? p.primary : p.ink;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      minTapTarget: kMinTapTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(PhosphorIconsBold.arrowsDownUp, size: 14, color: fg),
            const SizedBox(width: 6),
            Text(label, style: context.text.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
