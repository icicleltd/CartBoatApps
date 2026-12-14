import 'package:flutter/material.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/business_report.dart';
import '../../../shared/widgets/common.dart';

/// Income, minus what the goods cost, minus expenses, line by line, ending in the profit (or
/// loss). Shared by Reports and Accounts so both say the same thing.
class ProfitBreakdown extends StatelessWidget {
  const ProfitBreakdown({super.key, required this.pl});
  final ProfitLoss pl;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = pl.accounts;
    final loss = pl.profit < 0;
    String minus(double v) => v == 0 ? money(0) : '− ${money(v)}';
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('rep.pl.how'), style: context.text.titleSmall),
          const SizedBox(height: 8),
          SummaryRow(context.tr('m.more.rep.fromPos'), money(a.incomePos)),
          SummaryRow(context.tr('m.more.rep.fromOrders'), money(a.incomeOrders)),
          SummaryRow(context.tr('rep.pl.cogs'), minus(pl.costOfGoods), valueColor: p.danger),
          const Divider(),
          SummaryRow(
            context.tr('rep.pl.gross'),
            money(pl.grossProfit),
            valueColor: pl.grossProfit < 0 ? p.danger : null,
          ),
          SummaryRow(context.tr('m.more.rep.fromOther'), '+ ${money(pl.otherIncome)}'),
          SummaryRow(context.tr('m.more.rep.expense'), minus(pl.expenses), valueColor: p.danger),
          const Divider(),
          SummaryRow(
            context.tr(loss ? 'm.more.rep.loss' : 'm.more.rep.profitLabel'),
            money(pl.profit),
            emphasize: true,
            valueColor: loss ? p.danger : p.success,
          ),
          if (pl.income > 0)
            Text(
              context.tr('rep.pl.margin', {'pct': (pl.margin * 100).toStringAsFixed(1)}),
              style: context.text.bodySmall,
            ),
          const SizedBox(height: 10),
          _Note(context.tr('rep.pl.costNote')),
          if (pl.unpricedUnits > 0) _Note(context.tr('rep.pl.unpriced', {'n': pl.unpricedUnits}), warn: true),
          if (pl.salesTruncated) _Note(context.tr('rep.pl.partial'), warn: true),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.warn = false});
  final String text;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AppIcon(
              warn ? PhosphorIconsDuotone.warning : PhosphorIconsDuotone.info,
              size: 16,
              color: warn ? p.warning : p.muted,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: context.text.bodySmall)),
        ],
      ),
    );
  }
}
