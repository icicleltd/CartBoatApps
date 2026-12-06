import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/sale.dart';
import '../../../data/models/seller_order.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/pressable.dart';
import '../../orders/order_widgets.dart' show statusStyle;

/// "Pending", "Shipped"... in the user's language; unknown API values stay readable English.
String orderStatusLabel(BuildContext context, String status) => switch (status) {
  'pending' => context.tr('m.orders.status.pending'),
  'processing' => context.tr('m.orders.status.processing'),
  'shipped' => context.tr('m.orders.status.shipped'),
  'delivered' => context.tr('m.orders.status.delivered'),
  'cancelled' => context.tr('m.orders.status.cancelled'),
  'returned' => context.tr('m.orders.status.returned'),
  _ => context.trValue(status),
};

/// "1 item" / "3 items".
String itemsLabel(BuildContext context, int n) =>
    n == 1 ? context.tr('m.orders.items.one') : context.tr('m.orders.items.other', {'n': n});

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final s = statusStyle(context, status);
    return Pill(orderStatusLabel(context, status), color: s.fg, background: s.bg, icon: s.icon);
  }
}

/// A rounded filter chip (status, period) with an optional count.
class OrderFilterChip extends StatelessWidget {
  const OrderFilterChip({super.key, required this.label, required this.selected, required this.onTap, this.count});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = count == null ? label : '$label  $count';
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Pressable(
        scale: 0.94,
        semanticLabel: text,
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
            text,
            maxLines: 1,
            style: context.text.labelMedium?.copyWith(color: selected ? p.background : p.ink, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

/// Two-option switch at the top of the Orders tab.
class OrdersSegmented extends StatelessWidget {
  const OrdersSegmented({super.key, required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Pressable(
                scale: 0.97,
                selected: i == index,
                semanticLabel: labels[i],
                minTapTarget: kMinTapTarget,
                onTap: () {
                  if (i != index) HapticFeedback.selectionClick();
                  onChanged(i);
                },
                child: AnimatedContainer(
                  duration: Motion.medium,
                  curve: Motion.emphasized,
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? p.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: i == index ? [BoxShadow(color: p.shadow, blurRadius: 10, offset: const Offset(0, 3))] : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: context.text.labelLarge?.copyWith(
                        color: i == index ? p.ink : p.muted,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Search box with a clear button; the owner debounces the text.
class OrdersSearchField extends StatelessWidget {
  const OrdersSearchField({super.key, required this.controller, required this.hint, required this.onChanged});

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: AppIcon(PhosphorIconsRegular.magnifyingGlass, color: p.muted, size: 20),
        suffixIcon: ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, _) => value.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: context.tr('a11y.clearSearch'),
                  icon: AppIcon(PhosphorIconsRegular.x, color: p.muted, size: 18),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
        isDense: true,
      ),
    );
  }
}

/// One online order in the list.
class SellerOrderCard extends StatelessWidget {
  const SellerOrderCard({super.key, required this.order, required this.onTap});

  final SellerOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final thumbs = order.items.take(3).toList();
    final more = order.itemCount - thumbs.length;
    final who = [order.customerName, order.city].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return Pressable(
      scale: 0.98,
      onTap: onTap,
      semanticLabel: order.shortNumber,
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('#${order.shortNumber}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                      if (order.createdAt != null)
                        Text(context.ago(order.createdAt!), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OrderStatusBadge(order.status),
              ],
            ),
            if (who.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  AppIcon(PhosphorIconsRegular.user, size: 15, color: p.muted),
                  const SizedBox(width: 6),
                  Expanded(child: Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodyMedium)),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                for (final i in thumbs)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox.square(dimension: 44, child: NetImage(i.image, decodeWidth: 44)),
                    ),
                  ),
                if (more > 0)
                  Text(context.tr('m.orders.moreItems', {'n': more}), maxLines: 1, style: context.text.bodySmall),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(money(order.total), style: context.text.titleMedium),
                    Text(itemsLabel(context, order.totalQuantity), style: context.text.bodySmall),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            _PaymentHint(order: order),
          ],
        ),
      ),
    );
  }
}

class _PaymentHint extends StatelessWidget {
  const _PaymentHint({required this.order});
  final SellerOrder order;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (order.cashToCollect) {
      return Pill(
        context.tr('m.orders.collect', {'amount': money(order.total)}),
        color: p.warning,
        background: p.warningSoft,
        icon: PhosphorIconsFill.money,
      );
    }
    if (order.isCod) {
      return Pill(context.tr('m.orders.cod'), color: p.muted, background: p.surfaceAlt, icon: PhosphorIconsFill.money);
    }
    if (order.paymentMethod != null) {
      return Pill(context.tr('m.orders.paidOnline'), color: p.success, background: p.successSoft, icon: PhosphorIconsFill.checkCircle);
    }
    return const SizedBox.shrink();
  }
}

/// One POS sale in the history list.
class SaleRowCard extends StatelessWidget {
  const SaleRowCard({super.key, required this.row, required this.onTap});

  final SaleHistoryRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final preview = row.lines.map((l) => l.name).where((n) => n.isNotEmpty).join(', ');
    return Pressable(
      scale: 0.98,
      onTap: onTap,
      semanticLabel: row.code,
      child: SurfaceCard(
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(14)),
              alignment: Alignment.center,
              child: AppIcon(PhosphorIconsDuotone.receipt, color: p.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(row.code, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                  Text(
                    row.customerName ?? context.tr('m.orders.sales.walkIn'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium,
                  ),
                  if (preview.isNotEmpty)
                    Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(money(row.amount), style: context.text.titleMedium),
                Text(context.ago(row.date), maxLines: 1, style: context.text.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Small titled card used by the detail screens.
class OrderSection extends StatelessWidget {
  const OrderSection({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.text.titleSmall),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

/// "Label ........ value" that wraps instead of overflowing at large text sizes.
class OrderInfoRow extends StatelessWidget {
  const OrderInfoRow(this.label, this.value, {super.key, this.bold = false, this.color});

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: Text(label, style: bold ? t.titleSmall : t.bodyMedium?.copyWith(color: context.palette.muted))),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: (bold ? t.titleMedium : t.titleSmall)?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// The lines of a POS sale.
class SaleLinesList extends StatelessWidget {
  const SaleLinesList({super.key, required this.lines});
  final List<SaleLine> lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(dimension: 44, child: NetImage(l.image, decodeWidth: 44)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                      Text(
                        '${l.quantity} × ${money(l.unitPrice)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(money(l.lineTotal), style: context.text.titleSmall),
              ],
            ),
          ),
      ],
    );
  }
}
