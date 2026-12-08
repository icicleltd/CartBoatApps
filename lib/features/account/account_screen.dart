import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/chat.dart';
import '../../data/models/user.dart';
import '../../shared/widgets/cartboat_logo.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/net_image.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/cart_controller.dart';
import '../../state/engagement_providers.dart';
import '../../state/order_providers.dart';
import '../../state/preferences.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('f.sign_out')),
        content: Text(context.tr('f.your_cart_and_saved_items_stay')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('f.cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.palette.danger),
            child: Text(context.tr('f.sign_out_2')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(authControllerProvider.notifier).logout();
      if (context.mounted) {
        AppToast.show(context, message: context.tr('f.signed_out_see_you_soon'), icon: PhosphorIconsFill.handWaving);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final auth = ref.watch(authControllerProvider);
    final user = auth.value;
    final saved = ref.watch(wishlistProvider).length;
    final inCart = ref.watch(cartCountProvider);
    final unread = ref.watch(unreadCountsProvider).value ?? const UnreadCounts();
    final unreadNotifications = ref.watch(unreadNotificationsProvider).value ?? 0;

    final tiles = <Widget>[
      AnimatedSwitcher(
        duration: Motion.slow,
        switchInCurve: Motion.emphasized,
        child: user == null
            ? const _GuestCard(key: ValueKey('guest'))
            : _ProfileCard(key: ValueKey(user.id), user: user),
      ),
      const SizedBox(height: 16),
      if (user == null || !user.isSeller)
        Pressable(
          scale: 0.98,
          onTap: () => context.push(Paths.becomeSeller),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: Radii.card,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: kCoralBannerColors,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const AppIcon(PhosphorIconsFill.storefront, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('f.become_a_seller'),
                        style: context.text.titleMedium?.copyWith(color: Colors.white),
                      ),
                      Text(
                        context.tr('f.open_your_shop_and_reach_every'),
                        style: context.text.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: kBannerSecondaryAlpha),
                        ),
                      ),
                    ],
                  ),
                ),
                const AppIcon(PhosphorIconsBold.arrowRight, color: Colors.white, size: 18),
              ],
            ),
          ),
        ),
      if (user == null || !user.isSeller) const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: _StatTile(
              icon: PhosphorIconsDuotone.heart,
              label: context.tr('f.saved'),
              value: '$saved',
              onTap: () => context.push(Paths.wishlist),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatTile(
              icon: PhosphorIconsDuotone.shoppingBagOpen,
              label: context.tr('f.in_cart'),
              value: '$inCart',
              onTap: () => context.go(Paths.cart),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatTile(
              icon: PhosphorIconsDuotone.package,
              label: context.tr('f.orders'),
              value: context.tr('g.acct.track'),
              onTap: () => context.push(Paths.orders),
            ),
          ),
        ],
      ),
      const SizedBox(height: 22),
      _Group(
        title: context.tr('acct.shopping'),
        children: [
          _MenuTile(
            icon: PhosphorIconsDuotone.package,
            title: context.tr('acct.orders'),
            subtitle: context.tr('f.track_and_review_purchases'),
            onTap: () => context.push(Paths.orders),
          ),
          _MenuTile(
            icon: PhosphorIconsDuotone.truck,
            title: context.tr('f.track_an_order'),
            subtitle: context.tr('f.with_your_order_number_and_phone'),
            onTap: () => context.push(Paths.track),
          ),
          _MenuTile(
            icon: PhosphorIconsDuotone.heart,
            title: context.tr('acct.saved'),
            subtitle: context.tr('f.saved_2', {'saved': saved}),
            onTap: () => context.push(Paths.wishlist),
          ),
          _MenuTile(
            icon: PhosphorIconsDuotone.bell,
            title: context.tr('acct.notifications'),
            subtitle: context.tr('f.order_and_shop_updates'),
            badge: unreadNotifications,
            onTap: () => context.push(Paths.notifications),
          ),
        ],
      ),
      const SizedBox(height: 16),
      _Group(
        title: context.tr('acct.rewardsHelp'),
        children: [
          _MenuTile(
            icon: PhosphorIconsDuotone.handCoins,
            title: context.tr('f.rewards_referrals'),
            subtitle: context.tr('f.points_referral_code_facebook_bonus'),
            onTap: () => context.push(Paths.rewards),
          ),
          _MenuTile(
            icon: PhosphorIconsDuotone.sparkle,
            title: context.tr('f.rate_your_purchases'),
            subtitle: context.tr('f.review_delivered_items_and_shops'),
            onTap: () => context.push(Paths.reviewPurchases),
          ),
          _MenuTile(
            icon: PhosphorIconsDuotone.envelopeOpen,
            title: context.tr('acct.messages'),
            subtitle: context.tr('f.chats_with_shops'),
            badge: unread.chats,
            onTap: () => context.push(Paths.messages),
          ),
          _MenuTile(
            icon: PhosphorIconsDuotone.headphones,
            title: context.tr('acct.support'),
            subtitle: context.tr('f.talk_to_cartboat_support'),
            badge: unread.tickets,
            onTap: () => context.push(Paths.support),
          ),
        ],
      ),
      const SizedBox(height: 16),
      _Group(title: context.tr('acct.preferences'), children: [const _AppearanceTile(), const _LanguageTile()]),
      const SizedBox(height: 16),
      if (user != null) ...[
        _Group(
          title: context.tr('s.acct.privacy'),
          children: [
            _MenuTile(
              icon: PhosphorIconsDuotone.storefront,
              title: context.tr('s.acct.blocked'),
              subtitle: context.tr('s.acct.blocked_sub'),
              onTap: () => context.push(Paths.blockedShops),
            ),
            // shop and staff accounts are managed from the seller dashboard, not deleted here
            if (!user.isSeller)
              _MenuTile(
                icon: Icons.delete_outline_rounded,
                title: context.tr('s.del.title'),
                subtitle: context.tr('s.acct.del_sub'),
                danger: true,
                onTap: () => context.push(Paths.deleteAccount),
              ),
          ],
        ),
        const SizedBox(height: 16),
      ],
      _Group(
        title: context.tr('f.about'),
        children: [
          _MenuTile(
            icon: PhosphorIconsDuotone.info,
            title: context.tr('f.about_cartboat'),
            subtitle: context.tr('f.brand_version_credits'),
            onTap: () => context.push(Paths.about),
          ),
          _MenuTile(
            icon: PhosphorIconsDuotone.notebook,
            title: context.tr('legal.terms'),
            onTap: () => context.push(Paths.legalPage('terms')),
          ),
          _MenuTile(
            icon: PhosphorIconsDuotone.notebook,
            title: context.tr('legal.privacy'),
            onTap: () => context.push(Paths.legalPage('privacy')),
          ),
          if (user != null)
            _MenuTile(
              icon: PhosphorIconsDuotone.signOut,
              title: context.tr('acct.signout'),
              danger: true,
              onTap: () => _logout(context, ref),
            ),
        ],
      ),
      const SizedBox(height: 24),
      Center(child: CartBoatMark(size: 30, colors: MarkColors.muted(p))),
      const SizedBox(height: 6),
      Center(child: Text(context.tr('f.cartboat_every_shop_one_cart'), style: context.text.bodySmall)),
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: p.primary,
          onRefresh: () => ref.read(authControllerProvider.notifier).refresh(),
          child: ListView(
            padding: EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, MediaQuery.paddingOf(context).bottom + 24),
            children: [
              Text(context.tr('f.account'), style: context.text.headlineMedium),
              const SizedBox(height: 16),
              ...tiles.animate(interval: 35.ms).fadeIn(duration: 320.ms).slideY(begin: 0.06, curve: Motion.emphasized),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuestCard extends StatelessWidget {
  const _GuestCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: kTealBannerColors),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CartBoatMark(size: 44, colors: MarkColors.onTide),
              Spacer(),
              Pill(context.tr('f.guest'), color: Colors.white, background: Color(0x33FFFFFF), dense: true),
            ],
          ),
          const SizedBox(height: 16),
          Text(context.tr('f.welcome_aboard'), style: context.text.headlineSmall?.copyWith(color: Colors.white)),
          const SizedBox(height: 4),
          Text(
            context.tr('f.sign_in_to_follow_your_orders'),
            style: context.text.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: kBannerSecondaryAlpha)),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: PrimaryButton(
                  label: context.tr('f.sign_in'),
                  height: 48,
                  color: Colors.white,
                  foreground: BrandColors.tide800,
                  onPressed: () => context.push(Paths.login),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Pressable(
                  onTap: () => context.push(Paths.register),
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: Radii.button,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.4),
                    ),
                    child: Text(
                      context.tr('f.create_account'),
                      style: context.text.labelLarge?.copyWith(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({super.key, required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [BrandColors.tide500, BrandColors.tide800]),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: user.avatar != null
                ? NetImage(user.avatar)
                : Text(initials(user.name), style: context.text.titleLarge?.copyWith(color: Colors.white)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleLarge),
                Text(user.contact, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                if (user.role != null) ...[
                  const SizedBox(height: 6),
                  Pill(titleCase(user.role!), color: p.primary, dense: true, icon: PhosphorIconsFill.sealCheck),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.icon, required this.label, required this.value, required this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: SurfaceCard(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        child: Column(
          children: [
            AppIcon(icon, color: p.primary, size: 24),
            const SizedBox(height: 6),
            AnimatedSwitcher(
              duration: Motion.medium,
              child: Text(value, key: ValueKey(value), style: context.text.titleLarge),
            ),
            Text(label, style: context.text.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title.toUpperCase(), style: context.text.labelSmall?.copyWith(color: p.muted, letterSpacing: 1)),
        ),
        Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: Radii.card,
            border: Border.all(color: p.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 1, indent: 64, color: p.line),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.danger = false,
    this.badge = 0,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool danger;

  /// Unread count shown as a small pill (hidden when 0).
  final int badge;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = danger ? p.danger : p.primary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: danger ? p.dangerSoft : p.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AppIcon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleSmall?.copyWith(color: danger ? p.danger : p.ink)),
                    if (subtitle != null) Text(subtitle!, style: context.text.bodySmall),
                  ],
                ),
              ),
              if (badge > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(Radii.pill)),
                  child: Text(
                    badge > 99 ? '99+' : '$badge',
                    style: context.text.labelSmall?.copyWith(color: p.onPrimary),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              AppIcon(PhosphorIconsBold.caretRight, size: 14, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppearanceTile extends ConsumerWidget {
  const _AppearanceTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final mode = ref.watch(themeModeProvider);
    final options = [
      (ThemeMode.system, 'Auto', PhosphorIconsBold.circleHalf),
      (ThemeMode.light, 'Light', PhosphorIconsBold.sun),
      (ThemeMode.dark, 'Dark', PhosphorIconsBold.moon),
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
              Text(context.tr('f.appearance'), style: context.text.titleSmall),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              // Inner width excludes the 1px border on each side.
              final w = (c.maxWidth - 2) / options.length;
              final idx = options.indexWhere((o) => o.$1 == mode);
              // The thumb must read as "raised" above the track in both themes.
              final track = context.isDark ? p.background : p.surfaceAlt;
              final thumb = context.isDark ? p.line : p.surface;
              return Container(
                height: kMinTapTarget,
                decoration: BoxDecoration(
                  color: track,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.line.withValues(alpha: context.isDark ? 1 : 0)),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedPositioned(
                      duration: Motion.medium,
                      curve: Motion.emphasized,
                      left: w * idx + 3,
                      top: 3,
                      bottom: 3,
                      width: w - 6,
                      child: Container(
                        decoration: BoxDecoration(
                          color: thumb,
                          borderRadius: BorderRadius.circular(11),
                          boxShadow: context.isDark
                              ? null
                              : [BoxShadow(color: p.shadow, blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final o in options)
                          Expanded(
                            child: Pressable(
                              semanticLabel: context.trText(o.$2),
                              selected: mode == o.$1,
                              minTapTarget: kMinTapTarget,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref.read(themeModeProvider.notifier).set(o.$1);
                              },
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  AppIcon(o.$3, size: 15, color: mode == o.$1 ? p.primary : p.muted),
                                  const SizedBox(width: 6),
                                  Text(
                                    context.trText(o.$2),
                                    style: context.text.labelMedium?.copyWith(
                                      color: mode == o.$1 ? p.ink : p.muted,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// English / বাংলা. Takes effect immediately and is remembered.
class _LanguageTile extends ConsumerWidget {
  const _LanguageTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final lang = ref.watch(languageProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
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
              Text(context.tr('acct.language'), style: context.text.titleSmall),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final l in AppLang.values)
                Pressable(
                  semanticLabel: l.label,
                  selected: l == lang,
                  minTapTarget: kMinTapTarget,
                  onTap: () => ref.read(languageProvider.notifier).set(l),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: l == lang ? p.primary : p.surface,
                      borderRadius: BorderRadius.circular(Radii.pill),
                      border: Border.all(color: l == lang ? p.primary : p.fieldLine),
                    ),
                    child: Text(
                      l.label,
                      style: context.text.labelMedium?.copyWith(color: l == lang ? p.onPrimary : p.ink),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
