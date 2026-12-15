import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/inventory.dart';
import '../../../data/models/merchant.dart';
import '../../../shared/widgets/animated_money.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/shop_visuals.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../state/auth_controller.dart';
import '../../../state/merchant_providers.dart';
import '../../../state/order_providers.dart';
import '../../../state/shopping_mode.dart';

/// The home tab of a shop owner: their own storefront, laid out like the marketplace home
/// (brand header, banner, categories, product rails) but made of THEIR categories and THEIR
/// products, with today's numbers and the fastest actions (sell, add stock) on top.
class MerchantHomeScreen extends ConsumerStatefulWidget {
  const MerchantHomeScreen({super.key});

  @override
  ConsumerState<MerchantHomeScreen> createState() => _MerchantHomeScreenState();
}

class _MerchantHomeScreenState extends ConsumerState<MerchantHomeScreen> {
  /// Selected category id, or null for "All".
  String? _category;

  Future<void> _refresh() async {
    ref.invalidate(myShopProvider);
    refreshInventory(ref.invalidate);
    ref.invalidate(unreadNotificationsProvider);
    await ref.read(allInventoryProvider.future).catchError((_) => <InventoryProduct>[]);
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return context.tr('home.goodMorning');
    if (h < 17) return context.tr('home.goodAfternoon');
    return context.tr('home.goodEvening');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(currentUserProvider);
    final shopAsync = ref.watch(myShopProvider);
    final shop = shopAsync.value;
    final stats = ref.watch(dashboardStatsProvider);
    final inventory = ref.watch(allInventoryProvider);
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final name = shop?.shop.name ?? user?.shopName ?? user?.name ?? '';
    final logo = shop?.shop.image ?? user?.shopLogo;
    final slug = shop?.shop.slug ?? user?.shopSlug;

    Widget gap(double h) => SliverToBoxAdapter(child: SizedBox(height: h));
    Widget enter(Widget child, int i) => child
        .animate()
        .fadeIn(delay: (60 * i).ms, duration: 420.ms)
        .slideY(begin: 0.06, delay: (60 * i).ms, duration: 520.ms, curve: Motion.emphasized);

    final products = inventory.value ?? const <InventoryProduct>[];
    final groups = groupByCategory(products);
    // a category that vanished after a refresh falls back to "All"
    final selected = groups.any((g) => g.id == _category) ? _category : null;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: p.primary,
          backgroundColor: p.surface,
          edgeOffset: 8,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 0),
                  child: Row(
                    children: [
                      ShopAvatar(name: name, image: logo, size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user == null ? _greeting() : '${_greeting()}, ${user.firstName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall,
                            ),
                            const SizedBox(height: 2),
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                          ],
                        ),
                      ),
                      // the CartBoat marketplace home, as a customer sees it ("Back to my shop" returns)
                      CircleIconButton(
                        icon: PhosphorIconsRegular.house,
                        tooltip: context.tr('m.home.marketHome'),
                        onTap: () {
                          ref.read(shoppingModeProvider.notifier).set(true);
                          context.go(Paths.home);
                        },
                      ),
                      const SizedBox(width: 8),
                      if (slug != null) ...[
                        CircleIconButton(
                          icon: PhosphorIconsRegular.eye,
                          tooltip: context.tr('m.home.viewShop'),
                          onTap: () => context.push(Paths.shop(slug)),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Badge(
                        isLabelVisible: unread > 0,
                        label: Text(unread > 99 ? '99+' : '$unread'),
                        backgroundColor: p.accent,
                        textColor: p.onAccent,
                        child: CircleIconButton(
                          icon: PhosphorIconsRegular.bell,
                          tooltip: unread > 0 ? context.tr('home.bellUnread', {'n': unread}) : context.tr('home.bell'),
                          onTap: () => context.push(Paths.notifications),
                        ),
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: 380.ms),
              ),
              gap(16),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  child: enter(const _StoreSearch(), 0),
                ),
              ),
              gap(18),
              SliverToBoxAdapter(child: enter(_StoreBanner(shop: shop, fallbackName: name), 1)),
              gap(20),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  child: enter(_StatsGrid(stats: stats), 2),
                ),
              ),
              gap(16),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  child: enter(const _QuickActions(), 3),
                ),
              ),
              if ((stats.value?.lowStockAlerts ?? 0) > 0) ...[
                gap(16),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: _LowStockBanner(count: stats.value!.lowStockAlerts),
                  ),
                ),
              ],
              gap(26),
              ..._catalog(context, inventory, products, groups, selected, enter),
              SliverToBoxAdapter(child: SizedBox(height: bottomInset + 110)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _catalog(
    BuildContext context,
    AsyncValue<List<InventoryProduct>> inventory,
    List<InventoryProduct> products,
    List<CategoryGroup> groups,
    String? selected,
    Widget Function(Widget, int) enter,
  ) {
    Widget gap(double h) => SliverToBoxAdapter(child: SizedBox(height: h));

    if (inventory.isLoading && products.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Shimmer(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.page),
              child: Row(
                children: [
                  for (var i = 0; i < 2; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    const Expanded(child: Skeleton(height: 190, radius: 18)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ];
    }
    if (inventory.hasError && products.isEmpty) {
      return [
        SliverToBoxAdapter(child: InlineError(onRetry: () => ref.invalidate(allInventoryProvider))),
      ];
    }
    if (products.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page),
            child: SurfaceCard(
              child: EmptyState(
                compact: true,
                icon: PhosphorIconsDuotone.package,
                title: context.tr('m.home.emptyTitle'),
                message: context.tr('m.home.emptyBody'),
                actionLabel: context.tr('m.home.emptyAction'),
                onAction: () => context.push(MPaths.newProduct),
              ),
            ),
          ),
        ),
      ];
    }

    final shown = selected == null ? products : products.where((p) => (p.category?.id ?? '') == selected).toList();
    return [
      SliverToBoxAdapter(
        child: enter(
          SectionHeader(
            title: context.tr('m.home.categories'),
            action: context.tr('m.home.seeAll'),
            onAction: () => context.go(MPaths.stock),
          ),
          4,
        ),
      ),
      gap(14),
      SliverToBoxAdapter(
        child: _CategoryChips(groups: groups, total: products.length, selected: selected, onSelect: (id) => setState(() => _category = id)),
      ),
      gap(22),
      if (selected == null)
        for (final g in groups) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: g.name.isEmpty ? context.tr('m.home.noCategory') : g.name,
              subtitle: context.tr('m.home.productsCount', {'n': g.products.length}),
              action: context.tr('m.home.seeAll'),
              onAction: () => setState(() => _category = g.id),
            ),
          ),
          gap(12),
          SliverToBoxAdapter(child: _ProductRail(products: g.products)),
          gap(26),
        ]
      else ...[
        SliverToBoxAdapter(
          child: SectionHeader(
            title: groups.firstWhere((g) => g.id == selected).name,
            subtitle: context.tr('m.home.productsCount', {'n': shown.length}),
          ),
        ),
        gap(14),
        _ProductGrid(products: shown),
      ],
    ];
  }
}

/// Products of one category, in the order the API returned them.
class CategoryGroup {
  const CategoryGroup({required this.id, required this.name, required this.products});
  final String id;
  final String name;
  final List<InventoryProduct> products;
}

/// Only the categories this shop has products in, biggest first. Products without a category
/// are collected under an empty-name group (shown as "Other").
List<CategoryGroup> groupByCategory(List<InventoryProduct> products) {
  final byId = <String, List<InventoryProduct>>{};
  final names = <String, String>{};
  for (final p in products) {
    final id = p.category?.id ?? '';
    (byId[id] ??= []).add(p);
    names[id] = p.category?.name ?? '';
  }
  final groups = [for (final e in byId.entries) CategoryGroup(id: e.key, name: names[e.key] ?? '', products: e.value)];
  groups.sort((a, b) {
    final c = b.products.length.compareTo(a.products.length);
    return c != 0 ? c : a.name.compareTo(b.name);
  });
  return groups;
}

class _StoreSearch extends StatelessWidget {
  const _StoreSearch();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      scale: 0.98,
      onTap: () => context.go(MPaths.stock),
      semanticLabel: context.tr('m.home.searchHint'),
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.line),
        ),
        child: Row(
          children: [
            AppIcon(PhosphorIconsRegular.magnifyingGlass, color: p.muted, size: 21),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.tr('m.home.searchHint'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium?.copyWith(color: p.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The shop's banner pictures (swipeable), with the shop name and rating on top. A shop with no
/// banner gets the same soft tinted cover shoppers see.
class _StoreBanner extends StatefulWidget {
  const _StoreBanner({required this.shop, required this.fallbackName});

  final MerchantShop? shop;
  final String fallbackName;

  @override
  State<_StoreBanner> createState() => _StoreBannerState();
}

class _StoreBannerState extends State<_StoreBanner> {
  final _controller = PageController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shop = widget.shop;
    final name = shop?.shop.name ?? widget.fallbackName;
    final banners = shop?.banners ?? const <String>[];
    final pages = banners.isEmpty ? <String?>[null] : banners;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 168,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _controller,
                itemCount: pages.length,
                itemBuilder: (_, i) => ShopCover(name: name, banner: pages[i], decodeWidth: 900),
              ),
              // darkens the bottom so the name stays readable on any picture
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black.withValues(alpha: 0.62)],
                      stops: const [0.35, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleLarge?.copyWith(color: Colors.white),
                          ),
                          if ((shop?.shop.description ?? '').isNotEmpty)
                            Text(
                              shop!.shop.description!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.86)),
                            ),
                        ],
                      ),
                    ),
                    if (shop != null && shop.shop.hasRating) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.36),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.star_rounded, size: 14, color: p.warning),
                            const SizedBox(width: 2),
                            Text(
                              shop.shop.ratingAvg.toStringAsFixed(1),
                              style: context.text.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (pages.length > 1)
                Positioned(
                  top: 12,
                  right: 14,
                  child: SmoothPageIndicator(
                    controller: _controller,
                    count: pages.length,
                    effect: const ExpandingDotsEffect(
                      dotHeight: 6,
                      dotWidth: 6,
                      expansionFactor: 3,
                      spacing: 5,
                      activeDotColor: Colors.white,
                      dotColor: Colors.white54,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Today's sales, active orders, low stock, total sales: tap one to jump to where it is handled.
class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final AsyncValue<DashboardStats> stats;

  @override
  Widget build(BuildContext context) {
    final s = stats.value;
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 12) / 2;
        Widget cell(Widget child) => SizedBox(width: w, child: child);
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            cell(
              _StatCard(
                icon: PhosphorIconsDuotone.cashRegister,
                label: context.tr('m.home.todaySales'),
                value: s?.todayTotal,
                footnote: s == null
                    ? null
                    : context.tr('m.home.todaySplit', {'pos': money(s.todayOffline), 'online': money(s.todayOnline)}),
                onTap: () => context.push(MPaths.reports),
              ),
            ),
            cell(
              _StatCard(
                icon: PhosphorIconsDuotone.receipt,
                label: context.tr('m.home.activeOrders'),
                count: s?.activeOrders,
                tone: (s?.activeOrders ?? 0) > 0 ? _Tone.accent : _Tone.normal,
                onTap: () => context.go(MPaths.orders),
              ),
            ),
            cell(
              _StatCard(
                icon: PhosphorIconsDuotone.warningCircle,
                label: context.tr('m.home.lowStock'),
                count: s?.lowStockAlerts,
                tone: (s?.lowStockAlerts ?? 0) > 0 ? _Tone.warning : _Tone.normal,
                onTap: () => context.go(MPaths.stock),
              ),
            ),
            cell(
              _StatCard(
                icon: PhosphorIconsDuotone.chartBar,
                label: context.tr('m.home.totalSales'),
                value: s?.totalSales,
                onTap: () => context.push(MPaths.reports),
              ),
            ),
          ],
        );
      },
    );
  }
}

enum _Tone { normal, accent, warning }

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    this.value,
    this.count,
    this.footnote,
    this.tone = _Tone.normal,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final double? value;
  final int? count;
  final String? footnote;
  final _Tone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg) = switch (tone) {
      _Tone.accent => (p.accentSoft, p.accentInk),
      _Tone.warning => (p.warningSoft, p.warning),
      _Tone.normal => (p.primarySoft, p.primary),
    };
    final valueStyle = context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800);
    final loading = value == null && count == null;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(11)),
                  child: AppIcon(icon, size: 19, color: fg),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.labelMedium),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (loading)
              const Shimmer(child: Skeleton(width: 90, height: 24, radius: 8))
            else if (value != null)
              AnimatedMoney(value!, style: valueStyle)
            else
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('$count', style: valueStyle),
              ),
            if (footnote != null) ...[
              const SizedBox(height: 4),
              Text(footnote!, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final items = [
      (PhosphorIconsFill.cashRegister, 'm.home.qa.newSale', () => context.go(MPaths.pos)),
      (PhosphorIconsFill.plusCircle, 'm.home.qa.addProduct', () => context.push(MPaths.newProduct)),
      (PhosphorIconsFill.receipt, 'm.home.qa.orders', () => context.go(MPaths.orders)),
      (PhosphorIconsFill.chartBar, 'm.home.qa.reports', () => context.push(MPaths.reports)),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (icon, key, onTap) in items)
          Expanded(child: _QuickAction(icon: icon, label: context.tr(key), onTap: onTap)),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(20)),
            child: AppIcon(icon, size: 26, color: p.primary),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
          ),
        ],
      ),
    );
  }
}

class _LowStockBanner extends StatelessWidget {
  const _LowStockBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: () => context.go(MPaths.stock),
      semanticLabel: context.tr('m.home.lowBanner', {'n': count}),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: p.warningSoft, borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            AppIcon(PhosphorIconsFill.warningCircle, color: p.warning, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('m.home.lowBanner', {'n': count}), style: context.text.titleSmall),
                  Text(context.tr('m.home.lowBannerHint'), style: context.text.bodySmall),
                ],
              ),
            ),
            AppIcon(PhosphorIconsBold.caretRight, size: 14, color: p.warning),
          ],
        ),
      ),
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.groups, required this.total, required this.selected, required this.onSelect});

  final List<CategoryGroup> groups;
  final int total;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.2);
    return SizedBox(
      height: 44 * scale.clamp(1.0, 1.6),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.page),
        children: [
          _Chip(label: context.tr('m.home.all'), count: total, active: selected == null, onTap: () => onSelect(null)),
          for (final g in groups) ...[
            const SizedBox(width: 8),
            _Chip(
              label: g.name.isEmpty ? context.tr('m.home.noCategory') : g.name,
              count: g.products.length,
              active: selected == g.id,
              onTap: () => onSelect(g.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.count, required this.active, required this.onTap});

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      semanticLabel: '$label, $count',
      child: AnimatedContainer(
        duration: Motion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? p.primary : p.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? p.primary : p.line),
        ),
        child: Row(
          children: [
            Text(
              label,
              maxLines: 1,
              style: context.text.labelLarge?.copyWith(color: active ? p.onPrimary : p.ink),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: context.text.labelMedium?.copyWith(
                color: active ? p.onPrimary.withValues(alpha: 0.8) : p.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Height of a product card for the current text scale (the name and price lines grow with it).
double storeCardHeight(double textScale, double image) => image + 74 * textScale;

class _ProductRail extends StatelessWidget {
  const _ProductRail({required this.products});

  final List<InventoryProduct> products;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.2);
    const image = 148.0;
    return SizedBox(
      height: storeCardHeight(scale, image) + 4,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.page),
        itemCount: products.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => SizedBox(width: image, child: StoreProductCard(product: products[i], image: image)),
      ),
    );
  }
}

class _ProductGrid extends StatelessWidget {
  const _ProductGrid({required this.products});

  final List<InventoryProduct> products;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.2);
    final width = MediaQuery.sizeOf(context).width;
    final cell = (width - Gap.page * 2 - 12) / 2;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 12,
          mainAxisExtent: storeCardHeight(scale, cell) + 4,
        ),
        itemCount: products.length,
        itemBuilder: (context, i) => StoreProductCard(product: products[i], image: cell),
      ),
    );
  }
}

/// A product as its owner sees it: picture, name, price and how many are left.
class StoreProductCard extends StatelessWidget {
  const StoreProductCard({super.key, required this.product, required this.image});

  final InventoryProduct product;
  final double image;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final stock = product.totalStock;
    final (label, bg, fg) = product.isOut
        ? (context.tr('m.home.out'), p.dangerSoft, p.danger)
        : product.hasLow
        ? (context.tr('m.home.lowN', {'n': stock}), p.warningSoft, p.warning)
        : (context.tr('m.home.inStock', {'n': stock}), p.successSoft, p.success);
    return Pressable(
      onTap: () => context.push(MPaths.product(product.id)),
      semanticLabel: product.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox.square(
                  dimension: image,
                  child: Opacity(
                    opacity: product.isActive ? 1 : 0.55,
                    child: NetImage(product.image, decodeWidth: 320),
                  ),
                ),
              ),
              Positioned(
                left: 8,
                bottom: 8,
                right: 8,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
              if (!product.isActive)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: p.ink.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      context.tr('m.home.hidden'),
                      style: context.text.labelSmall?.copyWith(color: p.surface, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.25),
          ),
          const SizedBox(height: 2),
          Text(
            product.hasVariants && product.priceMax > product.fromPrice
                ? context.tr('m.home.fromPrice', {'price': money(product.fromPrice)})
                : money(product.fromPrice),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.titleSmall?.copyWith(color: p.primary),
          ),
        ],
      ),
    );
  }
}
