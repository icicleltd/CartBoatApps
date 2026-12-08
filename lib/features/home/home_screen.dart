import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/product.dart';
import '../../shared/widgets/cartboat_logo.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/product_grid.dart';
import '../../state/auth_controller.dart';
import '../../state/catalog_providers.dart';
import '../../state/order_providers.dart';
import '../../state/shop_providers.dart';
import 'widgets/home_sections.dart';
import 'widgets/shop_hero.dart';

const _forYou = ProductQuery();
const _flash = ProductQuery(tag: 'FLASH_SALE');
const _deals = ProductQuery(onlyDiscounted: true, tag: 'TOP_DEALS');
const _newArrivals = ProductQuery(tag: 'NEW_ARRIVAL', sort: ProductSort.newest);
const _preOwned = ProductQuery(condition: ProductCondition.preOwned);
const _trending = ProductQuery(tag: 'TRENDING');

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Future<void> _refresh() async {
    ref.invalidate(categoryMenuProvider);
    ref.invalidate(shopsRailProvider);
    for (final q in [_flash, _deals, _newArrivals, if (kPublicConditionFilter) _preOwned, _trending]) {
      ref.invalidate(productRailProvider(q));
    }
    await ref.read(productListProvider(_forYou).notifier).refresh();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 900) {
      ref.read(productListProvider(_forYou).notifier).loadMore();
    }
    return false;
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
    final unreadNotifications = ref.watch(unreadNotificationsProvider).value ?? 0;
    final forYou = ref.watch(productListProvider(_forYou));
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    Widget gap(double h) => SliverToBoxAdapter(child: SizedBox(height: h));
    Widget enter(Widget child, int i) => child
        .animate()
        .fadeIn(delay: (60 * i).ms, duration: 420.ms)
        .slideY(begin: 0.06, delay: (60 * i).ms, duration: 520.ms, curve: Motion.emphasized);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user == null ? '${_greeting()} 👋' : '${_greeting()}, ${user.firstName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall,
                              ),
                              const SizedBox(height: 2),
                              const CartBoatWordmark(fontSize: 17),
                            ],
                          ),
                        ),
                        CircleIconButton(
                          icon: PhosphorIconsRegular.heart,
                          tooltip: context.tr('f.saved'),
                          onTap: () => context.push(Paths.wishlist),
                        ),
                        const SizedBox(width: 8),
                        Badge(
                          isLabelVisible: unreadNotifications > 0,
                          label: Text(unreadNotifications > 99 ? '99+' : '$unreadNotifications'),
                          backgroundColor: p.accent,
                          textColor: p.onAccent,
                          child: CircleIconButton(
                            icon: PhosphorIconsRegular.bell,
                            tooltip: unreadNotifications > 0
                                ? context.tr('home.bellUnread', {'n': unreadNotifications})
                                : context.tr('home.bell'),
                            onTap: () => context.push(Paths.notifications),
                          ),
                        ),
                      ],
                    ),
                  ).animate().fadeIn(duration: 380.ms),
                ),
                gap(18),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: enter(const SearchPill(), 0),
                  ),
                ),
                gap(20),
                SliverToBoxAdapter(child: enter(const ShopHeroSection(), 1)),
                gap(26),
                SliverToBoxAdapter(
                  child: enter(
                    SectionHeader(
                      title: context.tr('f.shop_by_category'),
                      action: context.tr('f.all'),
                      onAction: () => context.go(Paths.explore),
                    ),
                    2,
                  ),
                ),
                gap(14),
                SliverToBoxAdapter(child: enter(const CategoryStrip(), 3)),
                gap(26),
                SliverToBoxAdapter(
                  child: enter(
                    ProductRailSection(
                      title: context.tr('f.flash_sale'),
                      subtitle: context.tr('f.ends_at_midnight'),
                      leading: FlashBadge(),
                      trailing: FlashCountdown(),
                      query: _flash,
                      heroScope: 'flash',
                    ),
                    5,
                  ),
                ),
                gap(28),
                SliverToBoxAdapter(
                  child: ProductRailSection(
                    title: context.tr('f.top_deals'),
                    subtitle: context.tr('f.biggest_markdowns_right_now'),
                    query: _deals,
                    heroScope: 'deals',
                  ),
                ),
                if (kPublicConditionFilter) ...[
                  gap(28),
                  const SliverToBoxAdapter(child: PreOwnedBanner()),
                  gap(18),
                  SliverToBoxAdapter(
                    child: ProductRailSection(
                      title: context.tr('f.second_life_finds'),
                      query: _preOwned,
                      heroScope: 'preowned',
                    ),
                  ),
                ],
                gap(28),
                SliverToBoxAdapter(
                  child: ProductRailSection(
                    title: context.tr('f.new_arrivals'),
                    subtitle: context.tr('f.fresh_from_our_sellers'),
                    query: _newArrivals,
                    heroScope: 'new',
                  ),
                ),
                gap(28),
                SliverToBoxAdapter(
                  child: ProductRailSection(
                    title: context.tr('f.trending_now'),
                    query: _trending,
                    heroScope: 'trending',
                  ),
                ),
                gap(30),
                SliverToBoxAdapter(
                  child: SectionHeader(
                    title: context.tr('f.just_for_you'),
                    subtitle: forYou.total > 0
                        ? context.tr('f.products_from_every_shop', {'total': forYou.total})
                        : null,
                  ),
                ),
                gap(16),
                if (forYou.loading && forYou.items.isEmpty)
                  const ProductGridSkeleton(count: 4)
                else if (forYou.error != null && forYou.items.isEmpty)
                  SliverToBoxAdapter(
                    child: InlineError(onRetry: () => ref.read(productListProvider(_forYou).notifier).refresh()),
                  )
                else
                  ProductSliverGrid(products: forYou.items, heroScope: 'foryou'),
                SliverToBoxAdapter(
                  child: AnimatedSwitcher(
                    duration: Motion.medium,
                    child: forYou.loadingMore
                        ? const Padding(
                            key: ValueKey('more'),
                            padding: EdgeInsets.all(24),
                            child: Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(strokeWidth: 2.4),
                              ),
                            ),
                          )
                        : (!forYou.hasNext && forYou.items.isNotEmpty)
                        ? Padding(
                            key: const ValueKey('end'),
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              children: [
                                CartBoatMark(size: 36, colors: MarkColors.muted(p)),
                                const SizedBox(height: 8),
                                Text(context.tr('f.you_ve_reached_the_shore'), style: context.text.bodySmall),
                              ],
                            ),
                          )
                        : const SizedBox(height: 24, key: ValueKey('idle')),
                  ),
                ),
                SliverToBoxAdapter(child: SizedBox(height: bottomInset + 24)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
