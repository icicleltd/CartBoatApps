import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/seller_order.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../state/seller_order_providers.dart';
import '../../../shared/widgets/segmented_tabs.dart';
import 'merchant_order_widgets.dart';

enum OrdersSegment { online, pos }

/// The Orders tab: online orders from shoppers, and the sales rung up at the POS.
/// Also pushed full screen as "Sales history" (`MPaths.sales`), see [pushed].
class MerchantOrdersScreen extends StatefulWidget {
  const MerchantOrdersScreen({super.key, this.initialSegment = OrdersSegment.online, this.pushed = false});

  final OrdersSegment initialSegment;

  /// Opened over the shell (no bottom bar): show a back button and less bottom padding.
  final bool pushed;

  @override
  State<MerchantOrdersScreen> createState() => _MerchantOrdersScreenState();
}

class _MerchantOrdersScreenState extends State<MerchantOrdersScreen> {
  late OrdersSegment _segment = widget.initialSegment;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    // the floating bottom bar is ~68dp high plus its margin
    final double bottomPad = widget.pushed ? inset + 24 : 110 + (inset > 0 ? inset - 12 : 0);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 12),
              child: Row(
                children: [
                  if (widget.pushed) ...[
                    CircleIconButton(
                      tooltip: context.tr('a11y.back'),
                      icon: PhosphorIconsBold.arrowLeft,
                      size: 40,
                      iconSize: 18,
                      onTap: () => context.popOrHome(),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      context.tr(widget.pushed ? 'm.orders.salesTitle' : 'm.orders.title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.headlineSmall,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.page),
              child: SegmentedTabs(
                labels: [context.tr('m.orders.seg.online'), context.tr('m.orders.seg.pos')],
                index: _segment.index,
                onChanged: (i) => setState(() => _segment = OrdersSegment.values[i]),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.medium,
                child: _segment == OrdersSegment.online
                    ? OnlineOrdersView(key: const ValueKey('online'), bottomPad: bottomPad)
                    : PosSalesView(key: const ValueKey('pos'), bottomPad: bottomPad),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Debounced search text shared by both lists.
mixin _SearchDebounce<T extends StatefulWidget> on State<T> {
  final search = TextEditingController();
  Timer? _timer;
  String term = '';

  void onSearchChanged(String text) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () {
      if (mounted && text.trim() != term) setState(() => term = text.trim());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    search.dispose();
    super.dispose();
  }
}

// ───────────────────────────── online orders

class OnlineOrdersView extends ConsumerStatefulWidget {
  const OnlineOrdersView({super.key, required this.bottomPad});
  final double bottomPad;

  @override
  ConsumerState<OnlineOrdersView> createState() => _OnlineOrdersViewState();
}

class _OnlineOrdersViewState extends ConsumerState<OnlineOrdersView> with _SearchDebounce {
  String? _status;
  Map<String, int> _counts = const {};

  SellerOrdersQuery get _query => SellerOrdersQuery(status: _status, search: term);

  @override
  Widget build(BuildContext context) {
    final query = _query;
    ref.listen(sellerOrdersProvider(query), (_, next) {
      if (!next.loading && next.error == null && next.statusCounts.isNotEmpty) {
        setState(() => _counts = next.statusCounts);
      }
    });
    final st = ref.watch(sellerOrdersProvider(query));
    final ctrl = ref.read(sellerOrdersProvider(query).notifier);
    final p = context.palette;

    Widget body;
    if (st.loading && st.items.isEmpty) {
      body = Shimmer(
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, widget.bottomPad),
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, _) => const Skeleton(height: 150, radius: 20),
        ),
      );
    } else if (st.error != null && st.items.isEmpty) {
      body = ListView(children: [const SizedBox(height: 40), ErrorState(error: st.error!, onRetry: ctrl.refresh)]);
    } else if (st.items.isEmpty) {
      final filtered = _status != null;
      final searching = term.isNotEmpty;
      body = ListView(
        children: [
          const SizedBox(height: 40),
          EmptyState(
            icon: PhosphorIconsDuotone.package,
            title: searching
                ? context.tr('m.orders.empty.search')
                : filtered
                ? context.tr('m.orders.empty.filtered', {'status': orderStatusLabel(context, _status!).toLowerCase()})
                : context.tr('m.orders.empty.title'),
            message: context.tr('m.orders.empty.body'),
            compact: true,
          ),
        ],
      );
    } else {
      body = ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, widget.bottomPad),
        itemCount: st.items.length + (st.hasNext ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          if (i >= st.items.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))),
            );
          }
          final order = st.items[i];
          return SellerOrderCard(order: order, onTap: () => context.push(MPaths.order(order.orderId)))
              .animate()
              .fadeIn(delay: (40 * i.clamp(0, 8)).ms, duration: 320.ms)
              .slideY(begin: 0.08, delay: (40 * i.clamp(0, 8)).ms, duration: 440.ms, curve: Motion.emphasized);
        },
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.page),
          child: OrdersSearchField(controller: search, hint: context.tr('m.orders.search'), onChanged: onSearchChanged),
        ),
        SizedBox(
          height: 60,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 6),
            children: [
              OrderFilterChip(
                label: context.tr('m.orders.filter.all'),
                count: _counts['all'],
                selected: _status == null,
                onTap: () => setState(() => _status = null),
              ),
              for (final s in kSellerOrderStatuses)
                OrderFilterChip(
                  label: orderStatusLabel(context, s),
                  count: (_counts[s] ?? 0) > 0 ? _counts[s] : null,
                  selected: _status == s,
                  onTap: () => setState(() => _status = s),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: p.primary,
            onRefresh: ctrl.refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.pixels >= n.metrics.maxScrollExtent - 320) ctrl.loadMore();
                return false;
              },
              child: body,
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── POS sales

class PosSalesView extends ConsumerStatefulWidget {
  const PosSalesView({super.key, required this.bottomPad});
  final double bottomPad;

  @override
  ConsumerState<PosSalesView> createState() => _PosSalesViewState();
}

class _PosSalesViewState extends ConsumerState<PosSalesView> with _SearchDebounce {
  SalesPeriod _period = SalesPeriod.today;

  String _periodLabel(BuildContext context, SalesPeriod p) => switch (p) {
    SalesPeriod.today => context.tr('m.orders.period.today'),
    SalesPeriod.week => context.tr('m.orders.period.week'),
    SalesPeriod.month => context.tr('m.orders.period.month'),
  };

  @override
  Widget build(BuildContext context) {
    final query = SalesHistoryQuery(period: _period, search: term);
    final st = ref.watch(salesHistoryProvider(query));
    final ctrl = ref.read(salesHistoryProvider(query).notifier);
    final p = context.palette;

    Widget body;
    if (st.loading && st.items.isEmpty) {
      body = Shimmer(
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, widget.bottomPad),
          itemCount: 5,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, _) => const Skeleton(height: 76, radius: 20),
        ),
      );
    } else if (st.error != null && st.items.isEmpty) {
      body = ListView(children: [const SizedBox(height: 40), ErrorState(error: st.error!, onRetry: ctrl.refresh)]);
    } else if (st.items.isEmpty) {
      body = ListView(
        children: [
          const SizedBox(height: 40),
          EmptyState(
            icon: PhosphorIconsDuotone.receipt,
            title: term.isNotEmpty ? context.tr('m.orders.sales.empty.search') : context.tr('m.orders.sales.empty.title'),
            message: context.tr('m.orders.sales.empty.body'),
            compact: true,
          ),
        ],
      );
    } else {
      body = ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, widget.bottomPad),
        itemCount: st.items.length + (st.hasNext ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          if (i >= st.items.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))),
            );
          }
          final row = st.items[i];
          return SaleRowCard(row: row, onTap: () => context.push(MPaths.sale(row.id), extra: row))
              .animate()
              .fadeIn(delay: (40 * i.clamp(0, 8)).ms, duration: 320.ms);
        },
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.page),
          child: OrdersSearchField(controller: search, hint: context.tr('m.orders.searchSales'), onChanged: onSearchChanged),
        ),
        SizedBox(
          height: 60,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: 6),
            children: [
              for (final period in SalesPeriod.values)
                OrderFilterChip(
                  label: _periodLabel(context, period),
                  selected: _period == period,
                  onTap: () => setState(() => _period = period),
                ),
            ],
          ),
        ),
        if (!st.loading || st.items.isNotEmpty) _SalesSummaryStrip(summary: st.summary.revenue, count: st.total),
        Expanded(
          child: RefreshIndicator(
            color: p.primary,
            onRefresh: ctrl.refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.pixels >= n.metrics.maxScrollExtent - 320) ctrl.loadMore();
                return false;
              },
              child: body,
            ),
          ),
        ),
      ],
    );
  }
}

class _SalesSummaryStrip extends StatelessWidget {
  const _SalesSummaryStrip({required this.summary, required this.count});
  final double summary;
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget cell(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, maxLines: 1, style: context.text.titleLarge?.copyWith(color: p.primary)),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.page, 2, Gap.page, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [cell(context.tr('m.orders.sales.revenue'), money(summary)), cell(context.tr('m.orders.sales.count'), '$count')]),
      ),
    );
  }
}
