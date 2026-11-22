import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/order.dart';
import '../../data/models/tracking.dart';
import '../../data/repositories/tracking_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/net_image.dart';
import '../orders/order_widgets.dart';
import '../../core/l10n/strings.dart';

/// Shows a tracked order. Pass [token] (from `/track/:token`) to load it, or
/// [order] when it was already fetched by the lookup form.
class TrackingResultScreen extends ConsumerWidget {
  const TrackingResultScreen({super.key, this.token, this.order}) : assert(token != null || order != null);

  final String? token;
  final TrackedOrder? order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Widget body;
    if (order != null) {
      body = _TrackingBody(order: order!);
    } else {
      final async = ref.watch(trackedOrderByTokenProvider(token!));
      body = async.when(
        data: (o) => _TrackingBody(order: o),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(trackedOrderByTokenProvider(token!))),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.popOrHome()),
        title: Text(context.tr('f.order_tracking')),
      ),
      body: body,
    );
  }
}

String _overallLabel(String status) => switch (status) {
  'partially_shipped' => 'Partly shipped',
  'partially_delivered' => 'Partly delivered',
  'returned' => 'Returned',
  _ => OrderStage.fromApi(status)?.label ?? titleCase(status),
};

String _statusKey(String status) => switch (status) {
  'partially_shipped' => 'shipped',
  'partially_delivered' => 'delivered',
  _ => status,
};

class _TrackingBody extends StatelessWidget {
  const _TrackingBody({required this.order});
  final TrackedOrder order;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = statusStyle(context, _statusKey(order.status));
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 32),
      children: [
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('f.order_4', {'orderNumber': order.orderNumber}),
                      style: context.text.titleLarge,
                    ),
                  ),
                  Pill(_overallLabel(order.status), color: s.fg, background: s.bg, icon: s.icon),
                ],
              ),
              if (order.placedAt != null) ...[
                const SizedBox(height: 4),
                Text(context.tr('f.placed_2', {'placedAt': dateTime(order.placedAt!)}), style: context.text.bodySmall),
              ],
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppIcon(PhosphorIconsDuotone.mapPin, color: p.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [order.shipName, order.shipCity, order.shipPhone].where((e) => e.isNotEmpty).join(' · '),
                      style: context.text.bodyMedium,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < order.packages.length; i++) ...[
          _PackageCard(pkg: order.packages[i], index: i, total: order.packages.length),
          const SizedBox(height: 12),
        ],
        SurfaceCard(
          child: Column(
            children: [
              SummaryRow(context.tr('f.payment'), context.trValue(order.paymentMethod ?? '—')),
              SummaryRow(context.tr('f.payment_status'), context.trValue(order.paymentStatus)),
              if (order.dueAmount > 0)
                SummaryRow(context.tr('f.due_on_delivery'), money(order.dueAmount), valueColor: p.warning),
              const Divider(height: 18),
              SummaryRow(context.tr('f.total'), money(order.grandTotal), emphasize: true),
            ],
          ),
        ),
      ],
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.pkg, required this.index, required this.total});
  final TrackPackage pkg;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasCourier = pkg.courierName != null || pkg.trackingNumber != null;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      total > 1
                          ? context.tr('f.package_of', {'index': index + 1, 'total': total})
                          : context.tr('f.package'),
                      style: context.text.labelSmall,
                    ),
                    Text(pkg.seller, style: context.text.titleSmall),
                  ],
                ),
              ),
              StatusPill(pkg.status),
            ],
          ),
          if (hasCourier) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  AppIcon(PhosphorIconsDuotone.truck, color: p.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (pkg.courierName != null) Text(pkg.courierName!, style: context.text.titleSmall),
                        if (pkg.trackingNumber != null)
                          SelectableText(
                            context.tr('f.tracking_no', {'trackingNumber': pkg.trackingNumber}),
                            style: context.text.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (pkg.timeline.isNotEmpty) ...[const SizedBox(height: 14), _VerticalTimeline(events: pkg.timeline)],
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          for (final item in pkg.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(width: 42, height: 42, child: NetImage(item.image, decodeWidth: 70)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis)),
                  Text('×${item.quantity}', style: context.text.labelLarge),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: Text(context.tr('f.package_total', {'total': money(pkg.total)}), style: context.text.titleSmall),
          ),
        ],
      ),
    );
  }
}

/// Newest event first, with a connecting line between dots.
class _VerticalTimeline extends StatelessWidget {
  const _VerticalTimeline({required this.events});
  final List<TrackEvent> events;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final list = events.reversed.toList();
    return Column(
      children: [
        for (var i = 0; i < list.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      Container(
                        width: i == 0 ? 14 : 10,
                        height: i == 0 ? 14 : 10,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(color: i == 0 ? p.primary : p.line, shape: BoxShape.circle),
                      ),
                      if (i != list.length - 1) Expanded(child: Container(width: 2, color: p.line)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.trText(OrderStage.fromApi(list[i].status)?.label ?? titleCase(list[i].status)),
                          style: context.text.titleSmall?.copyWith(color: i == 0 ? p.ink : p.inkSoft),
                        ),
                        if (list[i].note != null) Text(list[i].note!, style: context.text.bodySmall),
                        if (list[i].at != null)
                          Text(dateTime(list[i].at!), style: context.text.labelSmall?.copyWith(color: p.muted)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
