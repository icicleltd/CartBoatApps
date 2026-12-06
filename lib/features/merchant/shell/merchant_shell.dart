import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../state/merchant_providers.dart';
import '../../shell/main_shell.dart' show FadeThroughBranches;

class _MTab {
  const _MTab(this.labelKey, this.icon, this.activeIcon);
  final String labelKey;
  final IconData icon;
  final IconData activeIcon;
}

const _tabs = [
  _MTab('m.home.title', PhosphorIconsRegular.storefront, PhosphorIconsFill.storefront),
  _MTab('m.orders.title', PhosphorIconsRegular.receipt, PhosphorIconsFill.receipt),
  _MTab('m.pos.title', PhosphorIconsRegular.cashRegister, PhosphorIconsFill.cashRegister),
  _MTab('m.stock.title', PhosphorIconsRegular.package, PhosphorIconsFill.package),
  _MTab('m.more.title', PhosphorIconsRegular.dotsThreeOutline, PhosphorIconsFill.dotsThreeOutline),
];

/// Index of the POS tab: the big middle button.
const kPosTabIndex = 2;

/// Branch order of the merchant shell: Store, Orders, POS, Stock, More.
/// (Matches `MPaths.store / orders / pos / stock / more` in `app_router.dart`.)
class MerchantShell extends ConsumerWidget {
  const MerchantShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(dashboardStatsProvider).value?.activeOrders ?? 0;
    return AnnotatedRegion(
      value: context.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      // Android back on any tab goes to the store home first; only the store home exits the app.
      child: PopScope(
        canPop: shell.currentIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) shell.goBranch(0);
        },
        child: Scaffold(
          extendBody: true,
          body: shell,
          bottomNavigationBar: MerchantNavBar(
            index: shell.currentIndex,
            badges: {1: active},
            onSelect: (i) {
              if (i != shell.currentIndex) HapticFeedback.selectionClick();
              shell.goBranch(i, initialLocation: i == shell.currentIndex);
            },
          ),
        ),
      ),
    );
  }
}

/// Floating bottom bar: four labelled tabs and a raised POS button in the middle, because
/// ringing up a sale is what a shop does all day.
class MerchantNavBar extends StatelessWidget {
  const MerchantNavBar({super.key, required this.index, required this.onSelect, this.badges = const {}});

  final int index;
  final ValueChanged<int> onSelect;
  final Map<int, int> badges;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, bottom > 0 ? bottom : 12),
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: p.line.withValues(alpha: 0.7)),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 30, offset: const Offset(0, 12))],
        ),
        child: Row(
          children: [
            for (var i = 0; i < _tabs.length; i++)
              Expanded(
                child: i == kPosTabIndex
                    ? _PosButton(tab: _tabs[i], active: i == index, onTap: () => onSelect(i))
                    : _NavItem(tab: _tabs[i], active: i == index, badge: badges[i] ?? 0, onTap: () => onSelect(i)),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.active, required this.badge, required this.onTap});

  final _MTab tab;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = active ? p.primary : p.muted;
    return Semantics(
      selected: active,
      button: true,
      label: context.tr(tab.labelKey),
      child: Pressable(
        onTap: onTap,
        scale: 0.92,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: Motion.medium,
                    curve: Motion.emphasized,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(
                      color: active ? p.primarySoft : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: AppIcon(active ? tab.activeIcon : tab.icon, color: color, size: 22),
                  ),
                  if (badge > 0)
                    Positioned(
                      right: 2,
                      top: -2,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 17),
                        height: 17,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: p.accent,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: p.surface, width: 2),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          badge > 99 ? '99+' : '$badge',
                          style: TextStyle(
                            fontFamily: 'PlusJakartaSans',
                            color: p.onAccent,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  context.tr(tab.labelKey),
                  maxLines: 1,
                  style: context.text.labelSmall?.copyWith(
                    color: color,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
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

class _PosButton extends StatelessWidget {
  const _PosButton({required this.tab, required this.active, required this.onTap});

  final _MTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      selected: active,
      button: true,
      label: context.tr(tab.labelKey),
      child: Pressable(
        onTap: onTap,
        scale: 0.9,
        child: Center(
          child: AnimatedContainer(
            duration: Motion.medium,
            curve: Motion.emphasized,
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: p.primary,
              borderRadius: BorderRadius.circular(active ? 20 : 27),
              boxShadow: [BoxShadow(color: p.primary.withValues(alpha: 0.38), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(PhosphorIconsFill.cashRegister, color: p.onPrimary, size: 22),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      context.tr(tab.labelKey),
                      maxLines: 1,
                      style: context.text.labelSmall?.copyWith(
                        color: p.onPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                        height: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Re-exported so the router imports one file for the shell and its fade-through container.
typedef MerchantBranches = FadeThroughBranches;
