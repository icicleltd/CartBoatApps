import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/seller_order.dart';
import '../../../data/repositories/seller_order_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/seller_order_providers.dart';
import 'merchant_order_widgets.dart';
import 'order_action_sheets.dart';
import 'phone_actions.dart';

/// One package: progress, items, buyer, payment, money, and the buttons that move it along.
/// [orderId] is the PARENT order id (what the list rows carry as `orderId`).
class MerchantOrderDetailScreen extends ConsumerStatefulWidget {
  const MerchantOrderDetailScreen({super.key, required this.orderId});
  final String orderId;

  @override
  ConsumerState<MerchantOrderDetailScreen> createState() => _MerchantOrderDetailScreenState();
}

class _MerchantOrderDetailScreenState extends ConsumerState<MerchantOrderDetailScreen> {
  bool _busy = false;

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) AppToast.success(context, context.tr('m.orders.copied'));
  }

  Future<void> _run(OrderAction action, SellerOrderDetail d) async {
    if (_busy) return;
    final repo = ref.read(sellerOrderRepositoryProvider);
    Future<void> Function()? call;
    String doneKey = 'm.orders.updated';

    switch (action) {
      case OrderAction.accept:
        call = () => repo.updateStatus(d.subOrderId, 'processing');
      case OrderAction.ship:
        final ship = await showShipSheet(context);
        if (ship == null || !mounted) return;
        call = () => repo.updateStatus(d.subOrderId, 'shipped', ship: ship);
      case OrderAction.deliver:
        if (!await confirmDelivered(context) || !mounted) return;
        call = () => repo.updateStatus(d.subOrderId, 'delivered');
      case OrderAction.cancel:
        final reason = await showCancelSheet(context);
        if (reason == null || !mounted) return;
        call = () => repo.updateStatus(d.subOrderId, 'cancelled', note: reason);
      case OrderAction.markReturned:
        final restock = await askReturned(context);
        if (restock == null || !mounted) return;
        call = () => repo.updateStatus(d.subOrderId, 'returned', restock: restock);
      case OrderAction.restock:
        call = () async {
          final restocked = await repo.restock(d.subOrderId);
          doneKey = restocked ? 'm.orders.restocked' : 'm.orders.alreadyRestocked';
        };
    }

    setState(() => _busy = true);
    try {
      await call();
      refreshOrders(ref.invalidate);
      if (mounted) AppToast.success(context, context.tr(doneKey));
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(sellerOrderDetailProvider(widget.orderId));
    final d = detail.value;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: Center(
          child: CircleIconButton(
            tooltip: context.tr('a11y.back'),
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: Text(
          d == null ? context.tr('m.orders.title') : context.tr('m.orders.detail.title', {'number': d.subOrderNumber}),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: detail.when(
        skipLoadingOnRefresh: true,
        loading: () => Shimmer(
          child: ListView(
            padding: const EdgeInsets.all(Gap.page),
            children: const [Skeleton(height: 120, radius: 20), SizedBox(height: 12), Skeleton(height: 180, radius: 20)],
          ),
        ),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(sellerOrderDetailProvider(widget.orderId))),
        data: (d) => Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => ref.invalidate(sellerOrderDetailProvider(widget.orderId)),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, Gap.page),
                  children: [
                    _Header(detail: d),
                    OrderSection(title: context.tr('m.orders.section.progress'), child: OrderTimeline(events: d.history)),
                    OrderSection(title: context.tr('m.orders.section.items'), child: _Items(items: d.items)),
                    OrderSection(title: context.tr('m.orders.section.customer'), child: _Customer(detail: d, onCopy: _copy)),
                    if (d.address != null) OrderSection(title: context.tr('m.orders.section.address'), child: _Address(detail: d)),
                    OrderSection(title: context.tr('m.orders.section.payment'), child: _Payment(detail: d)),
                    OrderSection(title: context.tr('m.orders.section.summary'), child: _Summary(detail: d)),
                    OrderSection(title: context.tr('m.orders.section.shipping'), child: _Shipping(detail: d)),
                  ],
                ),
              ),
            ),
            if (d.actions.isNotEmpty) _ActionBar(actions: d.actions, busy: _busy, onAction: (a) => _run(a, d)),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.detail});
  final SellerOrderDetail detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SurfaceCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('#${detail.subOrderNumber}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                  if (detail.createdAt != null)
                    Text(
                      context.tr('m.orders.detail.placed', {'date': dateTime(detail.createdAt!)}),
                      style: context.text.bodySmall,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OrderStatusBadge(detail.status),
          ],
        ),
      ),
    );
  }
}

/// Status history, oldest first, with a rail down the side.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.events});
  final List<StatusEvent> events;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        for (var i = 0; i < events.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: i == events.length - 1 ? p.primary : p.line,
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (i != events.length - 1) Expanded(child: Container(width: 2, color: p.line)),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i == events.length - 1 ? 0 : 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(orderStatusLabel(context, events[i].status), style: context.text.titleSmall),
                        if (events[i].at != null) Text(dateTime(events[i].at!), style: context.text.bodySmall),
                        if (events[i].note != null)
                          Text(events[i].note!, style: context.text.bodySmall?.copyWith(color: p.inkSoft)),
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

class _Items extends StatelessWidget {
  const _Items({required this.items});
  final List<SellerOrderItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final i in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(dimension: 54, child: NetImage(i.image, decodeWidth: 54)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(i.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                      if (i.sku.isNotEmpty) Text(i.sku, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                      Text(
                        '${context.tr('m.orders.qty', {'n': i.quantity})} × ${money(i.sellingPrice)}',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(money(i.totalPrice), style: context.text.titleSmall),
              ],
            ),
          ),
      ],
    );
  }
}

class _Customer extends StatelessWidget {
  const _Customer({required this.detail, required this.onCopy});
  final SellerOrderDetail detail;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final phone = detail.buyerPhone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(detail.buyerName ?? context.tr('m.orders.guest'), style: context.text.titleSmall),
        if (phone != null)
          Row(
            children: [
              Expanded(child: Text(phone, style: context.text.bodyMedium)),
              PhoneActions(phone: phone),
              IconButton(
                tooltip: context.tr('m.orders.copyPhone'),
                onPressed: () => onCopy(phone),
                icon: AppIcon(PhosphorIconsRegular.copy, color: p.primary, size: 20),
              ),
            ],
          ),
        if (detail.note != null) ...[
          const SizedBox(height: 8),
          Text(context.tr('m.orders.note'), style: context.text.bodySmall),
          Text(detail.note!, style: context.text.bodyMedium),
        ],
      ],
    );
  }
}

class _Address extends StatelessWidget {
  const _Address({required this.detail});
  final SellerOrderDetail detail;

  @override
  Widget build(BuildContext context) {
    final lines = [
      if (detail.recipientName != null && detail.recipientName != detail.customerName) detail.recipientName!,
      detail.address!,
      [detail.city, detail.zip].whereType<String>().join(' '),
    ].where((s) => s.trim().isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final l in lines) Text(l, style: context.text.bodyMedium)],
    );
  }
}

String _paymentStatusLabel(BuildContext context, String? s) => switch (s) {
  'paid' => context.tr('m.orders.payment.paid'),
  'due' => context.tr('m.orders.payment.due'),
  null => '-',
  _ => context.trValue(s),
};

class _Payment extends StatelessWidget {
  const _Payment({required this.detail});
  final SellerOrderDetail detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final method = detail.paymentMethod;
    final status = detail.packagePaymentStatus ?? detail.paymentStatus;
    return Column(
      children: [
        OrderInfoRow(
          context.tr('m.orders.payment.method'),
          method == null ? '-' : (detail.isCod ? context.tr('m.orders.cod') : context.trValue(method)),
        ),
        OrderInfoRow(
          context.tr('m.orders.payment.status'),
          _paymentStatusLabel(context, status),
          color: status == 'paid' ? p.success : p.warning,
        ),
        if (detail.isCod && detail.cashToCollect > 0 && status != 'paid')
          OrderInfoRow(context.tr('m.orders.payment.collect'), money(detail.cashToCollect), bold: true, color: p.warning),
      ],
    );
  }
}

String _payoutLabel(BuildContext context, String s) => switch (s) {
  'held' => context.tr('m.orders.payout.held'),
  'review' => context.tr('m.orders.payout.review'),
  'released' => context.tr('m.orders.payout.released'),
  'paid' => context.tr('m.orders.payout.paid'),
  'reversed' => context.tr('m.orders.payout.reversed'),
  _ => context.trValue(s),
};

class _Summary extends StatelessWidget {
  const _Summary({required this.detail});
  final SellerOrderDetail detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = detail;
    return Column(
      children: [
        OrderInfoRow(context.tr('m.orders.sum.subtotal'), money(d.subtotal)),
        if (d.discountAmount > 0) OrderInfoRow(context.tr('m.orders.sum.discount'), '-${money(d.discountAmount)}'),
        OrderInfoRow(context.tr('m.orders.sum.shipping'), money(d.shippingCharge)),
        OrderInfoRow(context.tr('m.orders.sum.total'), money(d.total), bold: true),
        const Divider(height: 20),
        OrderInfoRow(
          context.tr('m.orders.sum.commission', {'rate': d.commissionRate % 1 == 0 ? d.commissionRate.toInt() : d.commissionRate}),
          '-${money(d.commissionAmount)}',
        ),
        OrderInfoRow(context.tr('m.orders.sum.earning'), money(d.sellerEarning), bold: true, color: p.success),
        if (d.payoutStatus != null)
          OrderInfoRow(
            context.tr('m.orders.sum.payout'),
            _payoutLabel(context, d.payoutStatus!),
          ),
      ],
    );
  }
}

class _Shipping extends StatelessWidget {
  const _Shipping({required this.detail});
  final SellerOrderDetail detail;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final rows = <Widget>[
      if (d.courierName != null) OrderInfoRow(context.tr('m.orders.ship.courier'), d.courierName!),
      if (d.trackingNumber != null) OrderInfoRow(context.tr('m.orders.ship.tracking'), d.trackingNumber!),
      if (d.shippedAt != null) OrderInfoRow(context.tr('m.orders.ship.shippedOn'), dateTime(d.shippedAt!)),
      if (d.deliveredAt != null) OrderInfoRow(context.tr('m.orders.ship.deliveredOn'), dateTime(d.deliveredAt!)),
      if (d.cancelledAt != null) OrderInfoRow(context.tr('m.orders.ship.cancelledOn'), dateTime(d.cancelledAt!)),
      if (d.cancelReason != null) OrderInfoRow(context.tr('m.orders.ship.reason'), d.cancelReason!),
    ];
    if (rows.isEmpty) return Text(context.tr('m.orders.ship.none'), style: context.text.bodyMedium);
    return Column(children: rows);
  }
}

/// Bottom bar: the one obvious next step, with the rarer actions under it.
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.actions, required this.busy, required this.onAction});

  final List<OrderAction> actions;
  final bool busy;
  final ValueChanged<OrderAction> onAction;

  String _label(BuildContext context, OrderAction a) => context.tr(switch (a) {
    OrderAction.accept => 'm.orders.action.accept',
    OrderAction.ship => 'm.orders.action.ship',
    OrderAction.deliver => 'm.orders.action.deliver',
    OrderAction.cancel => 'm.orders.action.cancel',
    OrderAction.markReturned => 'm.orders.action.returned',
    OrderAction.restock => 'm.orders.action.restock',
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final primary = actions.firstWhere((a) => a.isPrimary, orElse: () => actions.first);
    final others = actions.where((a) => a != primary).toList();
    return Container(
      padding: EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, MediaQuery.paddingOf(context).bottom + 12),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // when the only action is the destructive one (shipped: deliver / return) it still reads as primary
          PrimaryButton(
            label: _label(context, primary),
            loading: busy,
            color: primary == OrderAction.cancel ? p.danger : null,
            onPressed: busy ? null : () => onAction(primary),
          ),
          for (final a in others) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: busy ? null : () => onAction(a),
                style: TextButton.styleFrom(
                  foregroundColor: a == OrderAction.cancel ? p.danger : p.ink,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(_label(context, a), textAlign: TextAlign.center),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
