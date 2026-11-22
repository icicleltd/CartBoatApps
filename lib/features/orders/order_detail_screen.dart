import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/order.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/net_image.dart';
import '../../shared/widgets/skeleton.dart';
import '../../state/order_providers.dart';
import '../chat/chat_launcher.dart';
import 'order_widgets.dart';
import '../../core/l10n/strings.dart';

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(orderDetailProvider(orderId));
    final p = context.palette;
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
        title: Text(
          async.value?.displayNumber == null
              ? context.tr('f.order_2')
              : context.tr('f.order_3', {'displayNumber': async.value!.displayNumber}),
        ),
      ),
      body: async.when(
        // Pull down to re-check status, payment and courier updates.
        data: (order) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(orderDetailProvider(orderId));
            try {
              await ref.read(orderDetailProvider(orderId).future);
            } catch (_) {}
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, MediaQuery.paddingOf(context).bottom + 24),
            children: [
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(context.tr('f.status'), style: context.text.bodySmall),
                              const SizedBox(height: 4),
                              StatusPill(order.status),
                            ],
                          ),
                        ),
                        if (order.createdAt != null)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(context.tr('f.placed'), style: context.text.bodySmall),
                              Text(shortDate(order.createdAt!), style: context.text.titleSmall),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _Timeline(order: order),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('f.items'), style: context.text.titleMedium),
                    const SizedBox(height: 10),
                    for (final line in order.lines)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: SizedBox(width: 58, height: 58, child: NetImage(line.image, decodeWidth: 90)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    line.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.titleSmall,
                                  ),
                                  Text(
                                    [
                                      if (line.variant != null && line.variant!.isNotEmpty) line.variant!,
                                      context.tr('g.qty', {'n': line.quantity}),
                                    ].join(' · '),
                                    style: context.text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (line.price > 0) Text(money(line.price * line.quantity), style: context.text.titleSmall),
                          ],
                        ),
                      ),
                    if (order.lines.isEmpty)
                      Text(context.tr('f.item_details_are_not_available'), style: context.text.bodySmall),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (order.awaitingPayment) ...[_AwaitingPaymentCard(order: order), const SizedBox(height: 14)],
              _HelpCard(order: order),
              const SizedBox(height: 14),
              if (order.address != null)
                SurfaceCard(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppIcon(PhosphorIconsDuotone.mapPin, color: p.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.tr('f.delivering_to'), style: context.text.bodySmall),
                            if (order.customerName != null) Text(order.customerName!, style: context.text.titleSmall),
                            Text(order.address!, style: context.text.bodyMedium),
                            if (order.customerPhone != null) Text(order.customerPhone!, style: context.text.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              SurfaceCard(
                child: Column(
                  children: [
                    SummaryRow(
                      context.tr('f.payment'),
                      context.trText(PaymentMethodOption.labelOf(order.paymentMethod)),
                    ),
                    if (order.paymentStatus != null)
                      SummaryRow(context.tr('f.payment_status'), context.trValue(order.paymentStatus!)),
                    Divider(color: p.line, height: 20),
                    SummaryRow(context.tr('f.subtotal'), money(order.subtotal)),
                    SummaryRow(context.tr('f.delivery_3'), money(order.shipping)),
                    if (order.discount > 0)
                      SummaryRow(
                        context.tr('f.discount'),
                        '−${money(order.discount)}',
                        valueColor: context.palette.success,
                      ),
                    if (order.couponDiscount > 0)
                      SummaryRow(
                        context.tr('f.coupon_2'),
                        '−${money(order.couponDiscount)}',
                        valueColor: context.palette.success,
                      ),
                    if (order.pointsDiscount > 0)
                      SummaryRow(
                        context.tr('f.points_used'),
                        '−${money(order.pointsDiscount)}',
                        valueColor: context.palette.success,
                      ),
                    const SizedBox(height: 4),
                    SummaryRow(context.tr('f.total'), money(order.total), emphasize: true),
                  ],
                ),
              ),
              if (order.note != null) ...[
                const SizedBox(height: 14),
                SurfaceCard(child: Text(context.tr('f.note', {'note': order.note}), style: context.text.bodyMedium)),
              ],
            ].animate(interval: 50.ms).fadeIn(duration: 320.ms).slideY(begin: 0.06, curve: Motion.emphasized),
          ),
        ),
        loading: () => const Shimmer(
          child: Padding(
            padding: EdgeInsets.all(Gap.page),
            child: Column(
              children: [Skeleton(height: 200, radius: 20), SizedBox(height: 14), Skeleton(height: 160, radius: 20)],
            ),
          ),
        ),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(orderDetailProvider(orderId))),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final stage = order.stage;
    if (stage == OrderStage.cancelled || stage == OrderStage.returned) {
      final returned = stage == OrderStage.returned;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: returned ? p.warningSoft : p.dangerSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            AppIcon(
              returned ? PhosphorIconsFill.warningCircle : PhosphorIconsFill.xCircle,
              color: returned ? p.warning : p.danger,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                returned ? context.tr('f.this_order_was_returned') : context.tr('f.this_order_was_cancelled'),
                style: context.text.titleSmall?.copyWith(color: returned ? p.warning : p.danger),
              ),
            ),
          ],
        ),
      );
    }
    final current = stage?.timelineIndex ?? 0;
    return Row(
      children: [
        for (var i = 0; i < OrderStage.timeline.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 3,
                        color: i == 0 ? Colors.transparent : (i <= current ? p.primary : p.line),
                      ),
                    ),
                    AnimatedContainer(
                      duration: Motion.slow,
                      width: i == current ? 26 : 18,
                      height: i == current ? 26 : 18,
                      decoration: BoxDecoration(
                        color: i <= current ? p.primary : p.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: i <= current ? p.primary : p.line, width: 2),
                      ),
                      child: i <= current
                          ? AppIcon(PhosphorIconsBold.check, size: i == current ? 14 : 10, color: p.onPrimary)
                          : null,
                    ),
                    Expanded(
                      child: Container(
                        height: 3,
                        color: i == OrderStage.timeline.length - 1
                            ? Colors.transparent
                            : (i < current ? p.primary : p.line),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  context.trText(OrderStage.timeline[i].label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 10,
                    color: i <= current ? p.ink : p.muted,
                    fontWeight: i == current ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Online order whose payment has not been confirmed. There is no "pay again"
/// endpoint yet, so explain the state instead of offering a dead button.
class _AwaitingPaymentCard extends StatelessWidget {
  const _AwaitingPaymentCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.warningSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(PhosphorIconsFill.hourglassMedium, color: p.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('f.awaiting_payment'), style: context.text.titleSmall?.copyWith(color: p.warning)),
                const SizedBox(height: 2),
                Text(context.tr('f.we_have_not_received_your_online'), style: context.text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shortcuts tied to this order: message a shop, rate delivered items, get help.
class _HelpCard extends ConsumerWidget {
  const _HelpCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final chatable = order.packages.where((pkg) => pkg.id.isNotEmpty).toList();
    final delivered = order.stage == OrderStage.delivered || order.packages.any((pkg) => pkg.status == 'delivered');
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('f.need_something'), style: context.text.titleMedium),
          const SizedBox(height: 10),
          for (final pkg in chatable)
            _Action(
              icon: PhosphorIconsDuotone.envelopeOpen,
              label: context.tr('f.message_2', {'sellerName': pkg.sellerName}),
              onTap: () => ChatLauncher.orderChat(
                context,
                ref,
                subOrderId: pkg.id,
                shopName: pkg.sellerName,
                orderNumber: pkg.number.isEmpty ? order.displayNumber : pkg.number,
              ),
            ),
          if (delivered)
            _Action(
              icon: PhosphorIconsDuotone.sparkle,
              label: context.tr('f.rate_this_order'),
              onTap: () => context.push(Paths.reviewPurchases),
            ),
          _Action(
            icon: PhosphorIconsDuotone.headphones,
            label: context.tr('f.get_help_with_this_order'),
            onTap: () =>
                context.push(Paths.supportNew, extra: {'orderNumber': order.displayNumber, 'orderId': order.id}),
            last: true,
          ),
          if (chatable.isEmpty && order.packages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.tr('f.shop_chat_becomes_available_once_the'),
                style: context.text.bodySmall?.copyWith(color: p.muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap, this.last = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        // a real 48dp touch target (was ~44 from 11dp padding)
        constraints: const BoxConstraints(minHeight: kMinTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              AppIcon(icon, color: p.primary, size: 22),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: context.text.titleSmall)),
              AppIcon(PhosphorIconsBold.caretRight, size: 14, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}
