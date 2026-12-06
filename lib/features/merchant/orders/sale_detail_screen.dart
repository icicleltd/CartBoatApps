import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/sale.dart';
import '../../../shared/widgets/common.dart';
import 'merchant_order_widgets.dart';
import 'phone_actions.dart';

/// One POS sale from the history: what was sold, the totals, and a way to print it again.
class SaleDetailScreen extends StatelessWidget {
  const SaleDetailScreen({super.key, required this.row});
  final SaleHistoryRow row;

  @override
  Widget build(BuildContext context) {
    final receipt = row.toReceipt();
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
        title: Text(context.tr('m.orders.sale.title', {'code': row.code}), maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, Gap.page),
              children: [
                OrderSection(
                  title: row.code,
                  child: Column(
                    children: [
                      OrderInfoRow(context.tr('m.orders.sale.date'), dateTime(row.date)),
                      OrderInfoRow(context.tr('m.orders.sale.customer'), row.customerName ?? context.tr('m.orders.sales.walkIn')),
                      if (row.customerPhone != null) ...[
                        OrderInfoRow(context.tr('m.orders.sale.phone'), row.customerPhone!),
                        Align(alignment: AlignmentDirectional.centerEnd, child: PhoneActions(phone: row.customerPhone!)),
                      ],
                    ],
                  ),
                ),
                OrderSection(
                  title: '${context.tr('m.orders.section.items')} · ${itemsLabel(context, row.itemCount)}',
                  child: SaleLinesList(lines: row.lines),
                ),
                OrderSection(
                  title: context.tr('m.orders.section.summary'),
                  child: Column(
                    children: [
                      OrderInfoRow(context.tr('m.orders.sale.gross'), money(receipt.grossAmount)),
                      if (receipt.discountTotal > 0)
                        OrderInfoRow(context.tr('m.orders.sale.discount'), '-${money(receipt.discountTotal)}'),
                      OrderInfoRow(context.tr('m.orders.sale.total'), money(receipt.netAmount), bold: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, MediaQuery.paddingOf(context).bottom + 12),
            decoration: BoxDecoration(
              color: context.palette.surface,
              border: Border(top: BorderSide(color: context.palette.line)),
            ),
            child: PrimaryButton(
              label: context.tr('m.orders.sale.reprint'),
              icon: PhosphorIconsBold.printer,
              onPressed: () => context.push(MPaths.posDone, extra: PosDoneArgs(receipt: receipt, reprint: true)),
            ),
          ),
        ],
      ),
    );
  }
}
