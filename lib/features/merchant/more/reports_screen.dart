import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/merchant_reports.dart';
import '../../../shared/widgets/common.dart';
import '../../../state/merchant_more_providers.dart';
import '../../../state/merchant_providers.dart';
import 'more_widgets.dart';

/// Sales, profit and stock for a period: what sold, where it sold, what it earned.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.today;

  Future<void> _refresh() async {
    ref.invalidate(salesReportProvider(_period));
    ref.invalidate(accountsSummaryProvider(_period));
    ref.invalidate(dashboardStatsProvider);
    await Future.wait([
      ref.read(salesReportProvider(_period).future).then((_) {}).catchError((_) {}),
      ref.read(accountsSummaryProvider(_period).future).then((_) {}).catchError((_) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sales = ref.watch(salesReportProvider(_period));
    final accounts = ref.watch(accountsSummaryProvider(_period));
    final stats = ref.watch(dashboardStatsProvider);

    return Scaffold(
      appBar: moreAppBar(context, context.tr('m.more.rep.title')),
      body: RefreshIndicator(
        color: p.primary,
        onRefresh: _refresh,
        child: ListView(
          padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, moreBottomPad(context)),
          children: [
            PeriodChips(selected: _period, onChanged: (v) => setState(() => _period = v)),
            const SizedBox(height: 18),
            sales.when(
              loading: () => const MoreSkeleton(rows: 3, height: 90),
              error: (e, _) => InlineError(onRetry: () => ref.invalidate(salesReportProvider(_period))),
              data: (r) => _SalesSection(report: r),
            ),
            MoreSectionTitle(context.tr('m.more.rep.profit')),
            accounts.when(
              loading: () => const MoreSkeleton(rows: 3, height: 90),
              error: (e, _) => InlineError(onRetry: () => ref.invalidate(accountsSummaryProvider(_period))),
              data: (a) => _ProfitSection(summary: a),
            ),
            MoreSectionTitle(context.tr('m.more.rep.allTime')),
            stats.when(
              loading: () => const MoreSkeleton(rows: 1, height: 90),
              error: (e, _) => InlineError(onRetry: () => ref.invalidate(dashboardStatsProvider)),
              data: (s) => StatGrid(
                children: [
                  StatCard(
                    label: context.tr('m.more.rep.allTimeSales'),
                    value: money(s.totalSales),
                    icon: PhosphorIconsDuotone.trendUp,
                  ),
                  StatCard(
                    label: context.tr('m.more.rep.activeOrders'),
                    value: '${s.activeOrders}',
                    icon: PhosphorIconsDuotone.receipt,
                    color: p.warning,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SalesSection extends StatelessWidget {
  const _SalesSection({required this.report});
  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (report.isEmpty) {
      return SurfaceCard(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: EmptyState(
          compact: true,
          icon: PhosphorIconsDuotone.chartBar,
          title: context.tr('m.more.rep.emptyTitle'),
          message: context.tr('m.more.rep.emptyBody'),
        ),
      );
    }
    final lines = [...report.lines]..sort((a, b) => b.total.compareTo(a.total));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StatGrid(
          children: [
            StatCard(
              label: context.tr('m.more.rep.total'),
              value: money(report.grandAmount),
              icon: PhosphorIconsDuotone.coins,
            ),
            StatCard(
              label: context.tr('m.more.rep.units'),
              value: '${report.grandQuantity}',
              icon: PhosphorIconsDuotone.package,
              color: p.seafoam,
            ),
            StatCard(
              label: context.tr('m.more.rep.pos'),
              value: money(report.pos.amount),
              hint: context.tr('m.more.rep.unitsCount', {'n': report.pos.quantity}),
              icon: PhosphorIconsDuotone.cashRegister,
            ),
            StatCard(
              label: context.tr('m.more.rep.online'),
              value: money(report.online.amount),
              hint: context.tr('m.more.rep.unitsCount', {'n': report.online.quantity}),
              icon: PhosphorIconsDuotone.truck,
              color: p.accentInk,
            ),
          ],
        ),
        const SizedBox(height: 14),
        _ShareCard(report: report),
        MoreSectionTitle(
          context.tr('m.more.rep.top'),
          trailing: Text(
            context.tr('m.more.rep.productsCount', {'n': report.productCount}),
            style: context.text.bodySmall,
          ),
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
              for (var i = 0; i < lines.length; i++) ...[
                if (i > 0) Divider(height: 1, color: p.line),
                _LineRow(rank: i + 1, line: lines[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.rank, required this.line});
  final int rank;
  final SalesReportLine line;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.primarySoft, shape: BoxShape.circle),
            child: Text('$rank', style: context.text.labelMedium?.copyWith(color: p.primary)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Pill(
                      context.tr(line.isPos ? 'm.more.rep.channelPos' : 'm.more.rep.channelOnline'),
                      color: line.isPos ? p.primary : p.accentInk,
                      dense: true,
                    ),
                    Text(context.tr('m.more.rep.sold', {'n': line.quantity}), style: context.text.bodySmall),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(money(line.total), style: context.text.titleSmall),
        ],
      ),
    );
  }
}

/// POS vs online as one split bar.
class _ShareCard extends StatelessWidget {
  const _ShareCard({required this.report});
  final SalesReport report;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final posPct = (report.posShare * 100).round();
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('m.more.rep.channels'), style: context.text.titleSmall),
          const SizedBox(height: 12),
          Semantics(
            label: context.tr('m.more.rep.shareSemantic', {'pos': posPct, 'online': 100 - posPct}),
            child: SizedBox(
              height: 16,
              width: double.infinity,
              child: CustomPaint(
                painter: ShareBarPainter(share: report.posShare, posColor: p.primary, onlineColor: p.accent, track: p.line),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _Legend(color: p.primary, label: context.tr('m.more.rep.pos'), value: '$posPct%'),
              _Legend(color: p.accent, label: context.tr('m.more.rep.online'), value: '${100 - posPct}%'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, required this.value});
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Flexible(child: Text('$label  $value', style: context.text.bodySmall)),
      ],
    );
  }
}

/// Two rounded segments: the POS share on the left, the rest to the right.
class ShareBarPainter extends CustomPainter {
  ShareBarPainter({required this.share, required this.posColor, required this.onlineColor, required this.track});

  final double share;
  final Color posColor;
  final Color onlineColor;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(Offset.zero & size, Paint()..color = track);
    final split = size.width * share.clamp(0, 1);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = onlineColor);
    canvas.drawRect(Rect.fromLTWH(0, 0, split, size.height), Paint()..color = posColor);
    // a thin gap where the two meet
    if (split > 2 && split < size.width - 2) {
      canvas.drawRect(Rect.fromLTWH(split - 1.5, 0, 3, size.height), Paint()..color = track);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ShareBarPainter old) =>
      old.share != share || old.posColor != posColor || old.onlineColor != onlineColor || old.track != track;
}

class _ProfitSection extends StatelessWidget {
  const _ProfitSection({required this.summary});
  final AccountsSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = summary;
    final loss = s.profit < 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StatGrid(
          children: [
            StatCard(
              label: context.tr('m.more.rep.income'),
              value: money(s.incomeTotal),
              icon: PhosphorIconsDuotone.trendUp,
              color: p.success,
            ),
            StatCard(
              label: context.tr('m.more.rep.expense'),
              value: money(s.expenseTotal),
              icon: PhosphorIconsDuotone.trendDown,
              color: p.danger,
            ),
            StatCard(
              label: context.tr(loss ? 'm.more.rep.loss' : 'm.more.rep.profitLabel'),
              value: money(s.profit),
              icon: PhosphorIconsDuotone.coins,
              color: loss ? p.danger : p.success,
            ),
            StatCard(
              label: context.tr('m.more.rep.lowStock'),
              value: '${s.lowStockCount}',
              icon: PhosphorIconsDuotone.warning,
              color: p.warning,
            ),
          ],
        ),
        if (s.incomeTotal > 0) ...[
          const SizedBox(height: 14),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('m.more.rep.incomeFrom'), style: context.text.titleSmall),
                const SizedBox(height: 8),
                SummaryRow(context.tr('m.more.rep.fromPos'), money(s.incomePos)),
                SummaryRow(context.tr('m.more.rep.fromOrders'), money(s.incomeOrders)),
                SummaryRow(context.tr('m.more.rep.fromOther'), money(s.incomeManual)),
              ],
            ),
          ),
        ],
        if (s.daily.length > 1) ...[
          const SizedBox(height: 14),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('m.more.rep.daily'), style: context.text.titleSmall),
                const SizedBox(height: 12),
                SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: DailyBarsPainter(
                      points: s.daily,
                      incomeColor: p.success,
                      expenseColor: p.danger,
                      baseline: p.line,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_shortDay(s.daily.first.date), style: context.text.bodySmall),
                    Text(_shortDay(s.daily.last.date), style: context.text.bodySmall),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 18,
                  runSpacing: 6,
                  children: [
                    _Legend(color: p.success, label: context.tr('m.more.rep.income'), value: ''),
                    _Legend(color: p.danger, label: context.tr('m.more.rep.expense'), value: ''),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (s.expenseByCategory.isNotEmpty) ...[
          const SizedBox(height: 14),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('m.more.acc.expenseBy'), style: context.text.titleSmall),
                const SizedBox(height: 8),
                for (final c in s.expenseByCategory) SummaryRow(context.trValue(c.category), money(c.total)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('m.more.rep.stock'), style: context.text.titleSmall),
              const SizedBox(height: 8),
              SummaryRow(context.tr('m.more.rep.stockUnits'), '${s.stockUnits}'),
              SummaryRow(context.tr('m.more.rep.stockCost'), money(s.stockCost)),
              SummaryRow(context.tr('m.more.rep.stockRetail'), money(s.stockRetail), emphasize: true),
            ],
          ),
        ),
      ],
    );
  }

  /// "2026-12-04" -> "4 Dec".
  static String _shortDay(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : shortDate(d).split(' ').take(2).join(' ');
  }
}

/// One pair of bars (income, expense) per day, scaled to the biggest value.
class DailyBarsPainter extends CustomPainter {
  DailyBarsPainter({
    required this.points,
    required this.incomeColor,
    required this.expenseColor,
    required this.baseline,
  });

  final List<DailyPoint> points;
  final Color incomeColor;
  final Color expenseColor;
  final Color baseline;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final top = points.fold<double>(0, (m, d) => math.max(m, math.max(d.income, d.expense)));
    final chartHeight = size.height - 2;
    canvas.drawRect(Rect.fromLTWH(0, chartHeight, size.width, 1.5), Paint()..color = baseline);
    if (top <= 0) return;
    final slot = size.width / points.length;
    final bar = math.max(2.0, math.min(14.0, slot * 0.32));
    for (var i = 0; i < points.length; i++) {
      final cx = slot * i + slot / 2;
      void draw(double v, double dx, Color c) {
        final h = (v / top * chartHeight).clamp(v > 0 ? 3.0 : 0.0, chartHeight);
        if (h <= 0) return;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(cx + dx, chartHeight - h, bar, h),
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
          ),
          Paint()..color = c,
        );
      }

      draw(points[i].income, -bar - 0.5, incomeColor);
      draw(points[i].expense, 0.5, expenseColor);
    }
  }

  @override
  bool shouldRepaint(DailyBarsPainter old) => old.points != points || old.incomeColor != incomeColor;
}
