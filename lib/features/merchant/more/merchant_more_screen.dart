import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/merchant.dart';
import '../../../data/models/user.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/shop_visuals.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/auth_controller.dart';
import '../../../state/merchant_providers.dart';
import '../../../state/order_providers.dart';
import '../../../state/preferences.dart';
import '../../../state/shopping_mode.dart';
import 'more_widgets.dart';

/// The More tab: the shop card, everything that is not a daily tab (reports, customers,
/// accounts, coupons, printer), messages, preferences, help and sign out.
class MerchantMoreScreen extends ConsumerWidget {
  const MerchantMoreScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await confirmMoreAction(
      context,
      title: context.tr('f.sign_out'),
      body: context.tr('m.more.signOutBody'),
      confirmLabel: context.tr('f.sign_out_2'),
    );
    if (!ok) return;
    await ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final user = ref.watch(currentUserProvider);
    final shop = ref.watch(myShopProvider).value;
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final slug = shop?.shop.slug ?? user?.shopSlug;
    // shop staff may not change categories or dropshipping
    final owner = user?.role?.toLowerCase() == 'seller';

    Future<void> refresh() async {
      ref.invalidate(myShopProvider);
      ref.invalidate(unreadNotificationsProvider);
      await ref.read(authControllerProvider.notifier).refresh();
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: p.primary,
          onRefresh: refresh,
          child: ListView(
            padding: EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, moreBottomPad(context)),
            children: [
              Text(context.tr('m.more.title'), style: context.text.headlineMedium),
              const SizedBox(height: 16),
              _ShopCard(user: user, shop: shop),
              const SizedBox(height: 18),
              MoreGroup(
                title: context.tr('m.more.group.business'),
                children: [
                  MoreTile(
                    icon: PhosphorIconsDuotone.chartBar,
                    title: context.tr('m.more.reports'),
                    subtitle: context.tr('m.more.reports.sub'),
                    onTap: () => context.push(MPaths.reports),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.users,
                    title: context.tr('m.more.customers'),
                    subtitle: context.tr('m.more.customers.sub'),
                    onTap: () => context.push(MPaths.customers),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.wallet,
                    title: context.tr('m.more.accounts'),
                    subtitle: context.tr('m.more.accounts.sub'),
                    onTap: () => context.push(MPaths.accounts),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.ticket,
                    title: context.tr('m.more.coupons'),
                    subtitle: context.tr('m.more.coupons.sub'),
                    onTap: () => context.push(MPaths.coupons),
                  ),
                  if (owner)
                    MoreTile(
                      icon: PhosphorIconsDuotone.truck,
                      title: context.tr('m.ds.title'),
                      subtitle: context.tr('m.ds.sub'),
                      onTap: () => context.push(MPaths.dropship),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              MoreGroup(
                title: context.tr('m.more.group.shop'),
                children: [
                  MoreTile(
                    icon: PhosphorIconsDuotone.storefront,
                    title: context.tr('m.more.shopProfile'),
                    subtitle: context.tr('m.more.shopProfile.sub'),
                    onTap: () => context.push(MPaths.shop),
                  ),
                  if (owner)
                    MoreTile(
                      icon: PhosphorIconsDuotone.squaresFour,
                      title: context.tr('m.cat.title'),
                      subtitle: context.tr('m.cat.sub'),
                      onTap: () => context.push(MPaths.categories),
                    ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.qrCode,
                    title: context.tr('m.qr.title'),
                    subtitle: context.tr('m.qr.sub'),
                    onTap: () => context.push(MPaths.qr),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.printer,
                    title: context.tr('m.more.printer'),
                    subtitle: context.tr('m.more.printer.sub'),
                    onTap: () => context.push(MPaths.printer),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.shoppingBagOpen,
                    title: context.tr('m.shop.browse'),
                    subtitle: context.tr('m.shop.browse.sub'),
                    onTap: () {
                      ref.read(shoppingModeProvider.notifier).set(true);
                      context.go(Paths.home);
                    },
                  ),
                  if (slug != null && slug.isNotEmpty)
                    MoreTile(
                      icon: PhosphorIconsDuotone.eye,
                      title: context.tr('m.more.viewAsCustomer'),
                      subtitle: context.tr('m.more.viewAsCustomer.sub'),
                      onTap: () => context.push(Paths.shop(slug)),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              MoreGroup(
                title: context.tr('m.more.group.inbox'),
                children: [
                  MoreTile(
                    icon: PhosphorIconsDuotone.bell,
                    title: context.tr('acct.notifications'),
                    badge: unread,
                    onTap: () => context.push(Paths.notifications),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.chatCircle,
                    title: context.tr('acct.messages'),
                    onTap: () => context.push(Paths.messages),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              MoreGroup(
                title: context.tr('acct.preferences'),
                children: const [MoreAppearanceTile(), MoreLanguageTile()],
              ),
              const SizedBox(height: 18),
              MoreGroup(
                title: context.tr('m.more.group.help'),
                children: [
                  MoreTile(
                    icon: PhosphorIconsDuotone.lifebuoy,
                    title: context.tr('acct.support'),
                    onTap: () => context.push(Paths.support),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.info,
                    title: context.tr('f.about_cartboat'),
                    onTap: () => context.push(Paths.about),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.notebook,
                    title: context.tr('legal.terms'),
                    onTap: () => context.push(Paths.legalPage('terms')),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.notebook,
                    title: context.tr('legal.privacy'),
                    onTap: () => context.push(Paths.legalPage('privacy')),
                  ),
                  MoreTile(
                    icon: PhosphorIconsDuotone.signOut,
                    title: context.tr('acct.signout'),
                    danger: true,
                    onTap: () => _signOut(context, ref),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cover picture, round logo, name, rating and the owner: tap to open the shop profile.
class _ShopCard extends StatelessWidget {
  const _ShopCard({required this.user, required this.shop});

  final AppUser? user;
  final MerchantShop? shop;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final name = shop?.shop.name ?? user?.shopName ?? user?.name ?? '';
    final logo = shop?.shop.image ?? user?.shopLogo;
    final cover = shop?.banners.isNotEmpty == true ? shop!.banners.first : shop?.shop.banner;
    final phone = shop?.contactPhone ?? user?.phone;
    return Pressable(
      onTap: () => context.push(MPaths.shop),
      scale: 0.98,
      semanticLabel: context.tr('m.more.shopProfile'),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: Radii.card,
          border: Border.all(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  height: 92,
                  width: double.infinity,
                  child: ShopCover(name: name, banner: cover, decodeWidth: 720),
                ),
                Positioned(
                  left: 16,
                  bottom: -34,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(26)),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: ShopAvatar(name: name, image: logo, size: 68),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 42),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleLarge),
                      ),
                      const SizedBox(width: 8),
                      Pill(context.tr('m.more.open'), color: p.success, background: p.successSoft, dense: true),
                    ],
                  ),
                  if (shop != null) ...[const SizedBox(height: 4), ShopRating(shop: shop!.shop)],
                  const SizedBox(height: 6),
                  if (user != null)
                    Text(
                      [user!.name, if (phone != null && phone.isNotEmpty) phone].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Auto / Light / Dark (the same switch as the shopper account screen).
class MoreAppearanceTile extends ConsumerWidget {
  const MoreAppearanceTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final mode = ref.watch(themeModeProvider);
    final options = [
      (ThemeMode.system, 'm.more.theme.auto', PhosphorIconsBold.circleHalf),
      (ThemeMode.light, 'm.more.theme.light', PhosphorIconsBold.sun),
      (ThemeMode.dark, 'm.more.theme.dark', PhosphorIconsBold.moon),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
                child: AppIcon(PhosphorIconsDuotone.palette, color: p.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(context.tr('f.appearance'), style: context.text.titleSmall)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final o in options) ...[
                Expanded(
                  child: ChoiceChipTile(
                    label: context.tr(o.$2),
                    icon: o.$3,
                    selected: mode == o.$1,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(themeModeProvider.notifier).set(o.$1);
                    },
                  ),
                ),
                if (o != options.last) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// English / বাংলা: takes effect at once and is remembered.
class MoreLanguageTile extends ConsumerWidget {
  const MoreLanguageTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final lang = ref.watch(languageProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
                child: AppIcon(PhosphorIconsDuotone.globe, color: p.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(context.tr('acct.language'), style: context.text.titleSmall)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final l in AppLang.values) ...[
                Expanded(
                  child: ChoiceChipTile(
                    label: l.label,
                    selected: l == lang,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(languageProvider.notifier).set(l);
                      AppToast.success(context, Strings(l).t('m.more.languageSet'));
                    },
                  ),
                ),
                if (l != AppLang.values.last) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
