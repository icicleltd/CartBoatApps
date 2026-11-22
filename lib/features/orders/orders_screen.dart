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
import '../../data/models/order.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/skeleton.dart';
import '../../state/auth_controller.dart';
import '../../state/order_providers.dart';
import 'order_widgets.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  String? _status;

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(isSignedInProvider);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: Center(
          child: CircleIconButton(
            tooltip: context.tr('f.back'),
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: Text(context.tr('orders.title')),
      ),
      body: !signedIn
          ? SignInPrompt(
              icon: PhosphorIconsDuotone.package,
              title: context.tr('orders.signin.title'),
              message: context.tr('f.orders_you_place_while_signed_in'),
            )
          : Column(
              children: [
                SizedBox(
                  height: 60, // 48dp chips + 2 x 6dp padding
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 6),
                    children: [
                      _FilterChip(
                        label: context.tr('orders.all'),
                        selected: _status == null,
                        onTap: () => setState(() => _status = null),
                      ),
                      for (final s in OrderStage.filters)
                        _FilterChip(
                          label: s.label,
                          selected: _status == s.api,
                          onTap: () => setState(() => _status = s.api),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Motion.medium,
                    child: _OrdersList(key: ValueKey(_status), status: _status),
                  ),
                ),
              ],
            ),
    );
  }
}

class _OrdersList extends ConsumerWidget {
  const _OrdersList({super.key, required this.status});
  final String? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(ordersProvider(status));
    final ctrl = ref.read(ordersProvider(status).notifier);
    final p = context.palette;

    Widget body;
    if (st.loading && st.items.isEmpty) {
      body = Shimmer(
        child: ListView.separated(
          padding: const EdgeInsets.all(Gap.page),
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, _) => const Skeleton(height: 128, radius: 20),
        ),
      );
    } else if (st.error != null && st.items.isEmpty) {
      body = ListView(
        children: [
          const SizedBox(height: 60),
          ErrorState(error: st.error!, onRetry: ctrl.refresh),
        ],
      );
    } else if (st.items.isEmpty) {
      body = ListView(
        children: [
          const SizedBox(height: 60),
          EmptyState(
            icon: PhosphorIconsDuotone.package,
            title: status == null
                ? context.tr('f.no_orders_yet')
                : context.tr('f.no_orders', {'status': OrderStage.fromApi(status)?.label.toLowerCase() ?? ''}),
            message: context.tr('f.when_you_place_an_order_it'),
            actionLabel: status == null ? context.tr('f.start_shopping') : null,
            onAction: () => context.go(Paths.home),
          ),
        ],
      );
    } else {
      final footer = st.hasNext || st.loadMoreError != null;
      body = ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, MediaQuery.paddingOf(context).bottom + 24),
        itemCount: st.items.length + (footer ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          if (i >= st.items.length) {
            if (st.loadMoreError != null) {
              return Center(
                child: TextButton.icon(
                  onPressed: ctrl.loadMore,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(context.tr('f.could_not_load_more_tap_to')),
                ),
              );
            }
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))),
            );
          }
          return OrderCard(order: st.items[i])
              .animate()
              .fadeIn(delay: (40 * i.clamp(0, 8)).ms, duration: 320.ms)
              .slideY(begin: 0.08, delay: (40 * i.clamp(0, 8)).ms, duration: 440.ms, curve: Motion.emphasized);
        },
      );
    }

    return RefreshIndicator(
      color: p.primary,
      onRefresh: ctrl.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels >= n.metrics.maxScrollExtent - 320) ctrl.loadMore();
          return false;
        },
        child: body,
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        scale: 0.94,
        semanticLabel: context.trText(label),
        selected: selected,
        minTapTarget: kMinTapTarget,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: Motion.medium,
          curve: Motion.emphasized,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.ink : p.surface,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: selected ? p.ink : p.line),
          ),
          child: Text(
            context.trText(label),
            style: context.text.labelMedium?.copyWith(
              color: selected ? p.background : p.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
