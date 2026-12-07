import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/shop.dart';
import '../../../shared/widgets/category_visuals.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/shop_visuals.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../state/shop_providers.dart';
import 'promo_carousel.dart';

/// The hero of the home screen: the shops on CartBoat as large, auto-advancing cards, each
/// opening its shop page. When there are no shops to show (or they fail to load) the promo
/// banners take the slot, so the hero is never empty.
class ShopHeroSection extends ConsumerWidget {
  const ShopHeroSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shops = ref.watch(shopsRailProvider);
    // Same rule as the promo banners: the copy is already large, so stop growing at 1.4x.
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.4);
    final height = 200.0 * scale;
    return shops.when(
      skipLoadingOnRefresh: true,
      data: (items) => items.isEmpty ? const PromoCarousel() : _ShopSlides(shops: items, height: height),
      loading: () => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.page),
        child: Shimmer(child: Skeleton(width: double.infinity, height: height, radius: 28)),
      ),
      error: (_, _) => const PromoCarousel(),
    );
  }
}

class _ShopSlides extends StatefulWidget {
  const _ShopSlides({required this.shops, required this.height});
  final List<Shop> shops;
  final double height;

  @override
  State<_ShopSlides> createState() => _ShopSlidesState();
}

class _ShopSlidesState extends State<_ShopSlides> {
  final _controller = PageController(viewportFraction: 0.9);
  final _page = ValueNotifier<double>(0);
  Timer? _timer;
  bool _userDragging = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => _page.value = _controller.page ?? 0);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _userDragging || !_controller.hasClients || widget.shops.length < 2) return;
      final next = (_controller.page?.round() ?? 0) + 1;
      _controller.animateToPage(
        next % widget.shops.length,
        duration: const Duration(milliseconds: 700),
        curve: Motion.emphasized,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SectionHeader(
          title: context.tr('shop.railTitle'),
          action: context.tr('f.see_all'),
          onAction: () => context.push(Paths.shops),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: widget.height,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification && n.dragDetails != null) _userDragging = true;
              if (n is ScrollEndNotification && _userDragging) {
                _userDragging = false;
                _schedule();
              }
              return false;
            },
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.shops.length,
              itemBuilder: (context, i) => MediaQuery.withClampedTextScaling(
                minScaleFactor: 1,
                maxScaleFactor: 1.4,
                child: _ShopSlide(shop: widget.shops[i]),
              ),
            ),
          ),
        ),
        if (widget.shops.length > 1) ...[
          const SizedBox(height: 12),
          ValueListenableBuilder<double>(
            valueListenable: _page,
            builder: (context, page, _) => PillIndicator(count: widget.shops.length, page: page),
          ),
        ],
      ],
    );
  }
}

/// One shop: its banner (or a tinted backdrop), logo, name, rating and a "Visit shop" pill.
class _ShopSlide extends StatelessWidget {
  const _ShopSlide({required this.shop});
  final Shop shop;

  @override
  Widget build(BuildContext context) {
    final tint = categoryTint(shop.name);
    final deep = Color.lerp(tint, Colors.black, 0.55)!;
    final backdrop = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(tint, Colors.black, 0.2)!, deep],
        ),
      ),
      child: Align(
        alignment: const Alignment(0.75, -0.5),
        child: AppIcon(PhosphorIconsDuotone.storefront, size: 86, color: Colors.white.withValues(alpha: 0.35)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Pressable(
        scale: 0.98,
        semanticLabel: shop.name,
        onTap: () => context.push(Paths.shop(shop.slug)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            fit: StackFit.expand,
            children: [
              NetImage(shop.banner, decodeWidth: 720, fallback: backdrop),
              // Keeps the white text readable on any banner photo.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black.withValues(alpha: 0.05), Colors.black.withValues(alpha: 0.78)],
                    stops: const [0.25, 1],
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.palette.surface,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: ShopAvatar(name: shop.name, image: shop.image, size: 52),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shop.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            shop.hasRating
                                ? '★ ${shop.ratingAvg.toStringAsFixed(1)} (${shop.ratingCount})'
                                : context.tr('shop.new'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Text(
                              context.tr('shop.visitCta'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.labelMedium?.copyWith(
                                color: BrandColors.tide900,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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
