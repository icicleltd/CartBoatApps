import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/business_report.dart';
import '../../../data/models/inventory.dart' show StockFilter;
import '../../../data/models/merchant_reports.dart';
import '../../../data/models/report_csv.dart';
import '../../../data/models/report_pdf_docs.dart';
import '../../../data/models/sale.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/segmented_tabs.dart';
import '../../../state/merchant_more_providers.dart';
import '../../../state/merchant_providers.dart';
import '../orders/merchant_order_widgets.dart' show OrdersSearchField;
import 'more_widgets.dart';
import 'profit_breakdown.dart';
import 'report_export.dart';

/// How many rows a long list shows before "Show more".
const _pageRows = 30;

/// The shop's reports: the business at a glance, every sale of a period and the whole stock,
/// each filterable and downloadable as a spreadsheet (CSV).
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.initialTab = 0});

  /// 0 business, 1 sales, 2 stock.
  final int initialTab;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late int _tab = widget.initialTab;
  ReportRange _range = ReportRange.preset(RangePreset.today, DateTime.now());

  // sales filters
  SalesChannel _channel = SalesChannel.all;
  final _salesSearch = TextEditingController();
  int _salesShown = _pageRows;
  int _productsShown = 10;

  // stock filters
  StockFilter _status = StockFilter.all;
  String? _category;
  StockSort _sort = StockSort.name;
  final _stockSearch = TextEditingController();
  int _stockShown = _pageRows;

  @override
  void dispose() {
    _salesSearch.dispose();
    _stockSearch.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    switch (_tab) {
      case 0:
        ref.invalidate(salesDetailProvider(_range));
        ref.invalidate(rangeSummaryProvider(_range));
        ref.invalidate(stockReportProvider);
        ref.invalidate(dashboardStatsProvider);
        await ref.read(rangeSummaryProvider(_range).future).then((_) {}).catchError((_) {});
      case 1:
        ref.invalidate(salesDetailProvider(_range));
        await ref.read(salesDetailProvider(_range).future).then((_) {}).catchError((_) {});
      default:
        ref.invalidate(stockReportProvider);
        await ref.read(stockReportProvider.future).then((_) {}).catchError((_) {});
    }
  }

  void _setRange(ReportRange r) => setState(() {
    _range = r;
    _salesShown = _pageRows;
    _productsShown = 10;
  });

  Future<void> _pickPreset(RangePreset preset) async {
    if (preset != RangePreset.custom) {
      _setRange(ReportRange.preset(preset, DateTime.now()));
      return;
    }
    final today = dhakaDay(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: DateTime(today.year, today.month, today.day),
      initialDateRange: DateTimeRange(
        start: DateTime(_range.from.year, _range.from.month, _range.from.day),
        end: DateTime(_range.to.year, _range.to.month, _range.to.day),
      ),
      helpText: context.tr('rep.range.pick'),
    );
    if (picked != null) _setRange(ReportRange.custom(picked.start, picked.end));
  }

  void _openDownloads() {
    final t = context.tr;
    final value = context.trValue;
    final range = _range;
    final shopName = ref.read(myShopProvider).value?.shop.name ?? '';
    Future<SalesDetail> sales() => ref.read(salesDetailProvider(range).future);
    Future<StockReport> stock() => ref.read(stockReportProvider.future);
    Future<T?> optional<T>(Future<T> f) => f.then<T?>((v) => v).catchError((_) => null);
    Future<ProfitLoss?> profit() => optional(ref.read(profitLossProvider(range).future));
    Future<SalesDetail> shownSales() async => (await sales()).where(channel: _channel, search: _salesSearch.text);
    Future<StockReport> shownStock() async =>
        (await stock()).where(status: _status, category: _category, search: _stockSearch.text, sort: _sort);
    final today = isoDay(dhakaDay(DateTime.now()));
    showReportDownloads(context, [
      ReportFile(
        titleKey: 'rep.dl.summary',
        subtitleKey: 'rep.dl.summarySub',
        baseName: 'cartboat-summary-${range.fileTag}',
        pdf: () async => summaryPdf(
          t,
          shopName: shopName,
          range: range,
          now: DateTime.now(),
          sales: await optional(sales()),
          profit: await profit(),
          stock: await optional(stock()),
          category: value,
        ),
        rows: () async => summaryCsv(
          t,
          shopName: shopName,
          range: range,
          sales: await optional(sales()),
          profit: await profit(),
          stock: await optional(stock()),
          category: value,
        ),
      ),
      ReportFile(
        titleKey: 'rep.dl.sales',
        subtitleKey: 'rep.dl.salesSub',
        baseName: 'cartboat-sales-${range.fileTag}',
        pdf: () async => salesPdf(t, shopName: shopName, range: range, now: DateTime.now(), sales: await shownSales()),
        rows: () async => salesCsv(t, await shownSales()),
      ),
      ReportFile(
        titleKey: 'rep.dl.products',
        subtitleKey: 'rep.dl.productsSub',
        baseName: 'cartboat-products-sold-${range.fileTag}',
        pdf: () async =>
            productSalesPdf(t, shopName: shopName, range: range, now: DateTime.now(), sales: await shownSales()),
        rows: () async => productSalesCsv(t, await shownSales()),
      ),
      ReportFile(
        titleKey: 'rep.dl.stock',
        subtitleKey: 'rep.dl.stockSub',
        baseName: 'cartboat-inventory-$today',
        pdf: () async => stockPdf(t, shopName: shopName, now: DateTime.now(), stock: await shownStock()),
        rows: () async => stockCsv(t, await shownStock()),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tabs = [context.tr('rep.tab.business'), context.tr('rep.tab.sales'), context.tr('rep.tab.stock')];
    final body = switch (_tab) {
      0 => _businessTab(),
      1 => _salesTab(),
      _ => _stockTab(),
    };
    return Scaffold(
      appBar: moreAppBar(
        context,
        context.tr('m.more.rep.title'),
        actions: [
          IconButton(
            tooltip: context.tr('rep.dl.title'),
            onPressed: _openDownloads,
            icon: AppIcon(PhosphorIconsBold.downloadSimple, color: p.ink, size: 22),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: p.primary,
        onRefresh: _refresh,
        child: ListView(
          padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, moreBottomPad(context)),
          children: [
            SegmentedTabs(labels: tabs, index: _tab, onChanged: (i) => setState(() => _tab = i)),
            const SizedBox(height: 14),
            if (_tab != 2) ...[_RangeBar(range: _range, onPick: _pickPreset), const SizedBox(height: 16)],
            ...body,
          ],
        ),
      ),
    );
  }

  // ───────────────────────────────────────────── business

  List<Widget> _businessTab() {
    final p = context.palette;
    final sales = ref.watch(salesDetailProvider(_range));
    final summary = ref.watch(profitLossProvider(_range));
    final stock = ref.watch(stockReportProvider);
    final stats = ref.watch(dashboardStatsProvider);
    return [
      sales.when(
        loading: () => const MoreSkeleton(rows: 2, height: 90),
        error: (e, _) => InlineError(onRetry: () => ref.invalidate(salesDetailProvider(_range))),
        data: (s) => StatGrid(
          children: [
            StatCard(label: context.tr('rep.sales.amount'), value: money(s.amount), icon: PhosphorIconsDuotone.coins),
            StatCard(
              label: context.tr('rep.sales.count'),
              value: '${s.count}',
              hint: context.tr('m.more.rep.unitsCount', {'n': s.units}),
              icon: PhosphorIconsDuotone.receipt,
              color: p.seafoam,
            ),
          ],
        ),
      ),
      MoreSectionTitle(context.tr('m.more.rep.profit')),
      summary.when(
        loading: () => const MoreSkeleton(rows: 3, height: 90),
        error: (e, _) => InlineError(
          onRetry: () => ref
            ..invalidate(rangeSummaryProvider(_range))
            ..invalidate(salesDetailProvider(_range))
            ..invalidate(stockReportProvider),
        ),
        data: (pl) => _ProfitSection(pl: pl),
      ),
      MoreSectionTitle(
        context.tr('rep.stock.now'),
        trailing: _LinkButton(label: context.tr('rep.seeAll'), onTap: () => setState(() => _tab = 2)),
      ),
      stock.when(
        loading: () => const MoreSkeleton(rows: 1, height: 90),
        error: (e, _) => InlineError(onRetry: () => ref.invalidate(stockReportProvider)),
        data: (s) => _StockTotals(report: s),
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
    ];
  }

  // ───────────────────────────────────────────── sales

  List<Widget> _salesTab() {
    final async = ref.watch(salesDetailProvider(_range));
    return [
      Row(
        children: [
          for (final c in SalesChannel.values) ...[
            Expanded(
              child: ChoiceChipTile(
                label: context.tr(c.labelKey),
                selected: _channel == c,
                onTap: () => setState(() {
                  _channel = c;
                  _salesShown = _pageRows;
                }),
              ),
            ),
            if (c != SalesChannel.values.last) const SizedBox(width: 8),
          ],
        ],
      ),
      const SizedBox(height: 10),
      OrdersSearchField(
        controller: _salesSearch,
        hint: context.tr('rep.sales.search'),
        onChanged: (_) => setState(() => _salesShown = _pageRows),
      ),
      const SizedBox(height: 16),
      ...async.when(
        loading: () => [const MoreSkeleton(rows: 4, height: 90)],
        error: (e, _) => [InlineError(onRetry: () => ref.invalidate(salesDetailProvider(_range)))],
        data: (all) => _salesBody(all.where(channel: _channel, search: _salesSearch.text)),
      ),
    ];
  }

  List<Widget> _salesBody(SalesDetail s) {
    final p = context.palette;
    if (s.isEmpty) {
      return [
        SurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: EmptyState(
            compact: true,
            icon: PhosphorIconsDuotone.chartBar,
            title: context.tr('m.more.rep.emptyTitle'),
            message: context.tr('rep.sales.emptyBody'),
          ),
        ),
      ];
    }
    final days = s.byDay(_range);
    final products = s.products;
    return [
      if (s.truncated) ...[
        _Note(text: context.tr('rep.truncated', {'n': s.count})),
        const SizedBox(height: 12),
      ],
      StatGrid(
        children: [
          StatCard(label: context.tr('rep.sales.amount'), value: money(s.amount), icon: PhosphorIconsDuotone.coins),
          StatCard(
            label: context.tr('rep.sales.earning'),
            value: money(s.earning),
            hint: s.commission > 0 ? context.tr('rep.sales.afterCommission', {'amount': money(s.commission)}) : null,
            icon: PhosphorIconsDuotone.handCoins,
            color: p.success,
          ),
          StatCard(
            label: context.tr('rep.sales.count'),
            value: '${s.count}',
            icon: PhosphorIconsDuotone.receipt,
            color: p.seafoam,
          ),
          StatCard(
            label: context.tr('rep.sales.units'),
            value: '${s.units}',
            icon: PhosphorIconsDuotone.package,
            color: p.accentInk,
          ),
          StatCard(label: context.tr('rep.sales.avg'), value: money(s.avgSale), icon: PhosphorIconsDuotone.chartBar),
          StatCard(
            label: context.tr('rep.sales.discount'),
            value: money(s.discount),
            icon: PhosphorIconsDuotone.tag,
            color: p.warning,
          ),
        ],
      ),
      if (_channel == SalesChannel.all) ...[const SizedBox(height: 14), _ShareCard(detail: s)],
      if (days.length > 1) ...[const SizedBox(height: 14), _DailySalesCard(days: days)],
      MoreSectionTitle(
        context.tr('rep.sales.products'),
        trailing: Text(context.tr('rep.productsN', {'n': products.length}), style: context.text.bodySmall),
      ),
      _ListCard(
        children: [
          for (var i = 0; i < math.min(_productsShown, products.length); i++)
            _ProductRow(rank: i + 1, product: products[i], total: s.amount),
        ],
      ),
      if (products.length > _productsShown)
        _ShowMore(left: products.length - _productsShown, onTap: () => setState(() => _productsShown += _pageRows)),
      if (s.customers.isNotEmpty) ...[
        MoreSectionTitle(context.tr('rep.sales.customers')),
        _ListCard(
          children: [
            for (final c in s.customers.take(5))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.name.isEmpty ? c.phone : c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall,
                          ),
                          Text(
                            [
                              if (c.name.isNotEmpty) c.phone,
                              context.tr('rep.csv.salesN', {'n': c.count}),
                            ].where((x) => x.isNotEmpty).join(' · '),
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(money(c.amount), style: context.text.titleSmall),
                  ],
                ),
              ),
          ],
        ),
      ],
      MoreSectionTitle(
        context.tr('rep.sales.list'),
        trailing: Text(context.tr('rep.csv.salesN', {'n': s.count}), style: context.text.bodySmall),
      ),
      _ListCard(children: [for (final sale in s.sales.take(_salesShown)) _SaleTile(sale: sale)]),
      if (s.count > _salesShown)
        _ShowMore(left: s.count - _salesShown, onTap: () => setState(() => _salesShown += _pageRows)),
    ];
  }

  // ───────────────────────────────────────────── stock

  List<Widget> _stockTab() {
    final async = ref.watch(stockReportProvider);
    return [
      _Note(text: context.tr('rep.stock.asOf'), icon: PhosphorIconsDuotone.info),
      const SizedBox(height: 12),
      ...async.when(
        loading: () => [const MoreSkeleton(rows: 4, height: 90)],
        error: (e, _) => [InlineError(onRetry: () => ref.invalidate(stockReportProvider))],
        data: _stockBody,
      ),
    ];
  }

  List<Widget> _stockBody(StockReport all) {
    final p = context.palette;
    if (all.isEmpty) {
      return [
        SurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: EmptyState(
            compact: true,
            icon: PhosphorIconsDuotone.package,
            title: context.tr('rep.stock.emptyTitle'),
            message: context.tr('rep.stock.emptyBody'),
          ),
        ),
      ];
    }
    final category = all.categories.contains(_category) ? _category : null;
    final shown = all.where(status: _status, category: category, search: _stockSearch.text, sort: _sort);
    final statusCount = {
      StockFilter.all: all.variantCount,
      StockFilter.inStock: all.inStockCount,
      StockFilter.low: all.lowCount,
      StockFilter.out: all.outCount,
    };
    const statusKeys = {
      StockFilter.all: 'rep.ch.all',
      StockFilter.inStock: 'rep.status.in',
      StockFilter.low: 'rep.status.low',
      StockFilter.out: 'rep.status.out',
    };
    return [
      if (all.truncated) ...[_Note(text: context.tr('rep.stock.truncated')), const SizedBox(height: 12)],
      _StockTotals(report: all),
      if (all.byCategory.length > 1) ...[
        MoreSectionTitle(context.tr('rep.stock.byCategory')),
        _ListCard(
          children: [
            for (final c in all.byCategory)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.name.isEmpty ? context.tr('rep.stock.noCategory') : c.name,
                            style: context.text.titleSmall,
                          ),
                          Text(
                            '${context.tr('rep.productsN', {'n': c.products})} · ${context.tr('rep.unitsN', {'n': c.units})}',
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(money(c.value), style: context.text.titleSmall),
                        Text(
                          context.tr('rep.stock.costShort', {'amount': money(c.cost)}),
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
      MoreSectionTitle(context.tr('rep.stock.items')),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final f in StockFilter.values)
            IntrinsicWidth(
              child: ChoiceChipTile(
                label: '${context.tr(statusKeys[f]!)} (${statusCount[f]})',
                selected: _status == f,
                onTap: () => setState(() {
                  _status = f;
                  _stockShown = _pageRows;
                }),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
      OrdersSearchField(
        controller: _stockSearch,
        hint: context.tr('rep.stock.search'),
        onChanged: (_) => setState(() => _stockShown = _pageRows),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _MenuChip<String?>(
              icon: PhosphorIconsRegular.tag,
              label: category ?? context.tr('rep.stock.allCategories'),
              active: category != null,
              options: [(null, context.tr('rep.stock.allCategories')), for (final c in all.categories) (c, c)],
              onSelected: (v) => setState(() {
                _category = v;
                _stockShown = _pageRows;
              }),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _MenuChip<StockSort>(
              icon: PhosphorIconsRegular.sortAscending,
              label: context.tr(_sort.labelKey),
              active: _sort != StockSort.name,
              options: [for (final s in StockSort.values) (s, context.tr(s.labelKey))],
              onSelected: (v) => setState(() => _sort = v),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            context.tr('rep.stock.noMatch'),
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(color: p.muted),
          ),
        )
      else ...[
        if (shown.rows.length != all.rows.length) ...[
          Text(
            context.tr('rep.stock.filtered', {
              'n': shown.variantCount,
              'units': shown.units,
              'value': money(shown.value),
            }),
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 8),
        ],
        _ListCard(children: [for (final r in shown.rows.take(_stockShown)) _StockTile(row: r)]),
        if (shown.rows.length > _stockShown)
          _ShowMore(left: shown.rows.length - _stockShown, onTap: () => setState(() => _stockShown += _pageRows)),
      ],
    ];
  }
}

// ───────────────────────────────────────────── pieces

class _RangeBar extends StatelessWidget {
  const _RangeBar({required this.range, required this.onPick});
  final ReportRange range;
  final ValueChanged<RangePreset> onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    String day(DateTime d) => shortDate(DateTime(d.year, d.month, d.day));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in RangePreset.values)
              // the tile fills the width it gets; in a Wrap it should hug its label
              IntrinsicWidth(
                child: ChoiceChipTile(
                  label: context.tr(preset.labelKey),
                  icon: preset == RangePreset.custom ? PhosphorIconsRegular.calendarBlank : null,
                  selected: range.preset == preset,
                  onTap: () => onPick(preset),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          range.days == 1
              ? day(range.from)
              : context.tr('rep.range.span', {'from': day(range.from), 'to': day(range.to), 'n': range.days}),
          style: context.text.bodySmall?.copyWith(color: p.muted),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final warn = icon == null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warn ? p.warning.withValues(alpha: 0.12) : p.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(icon ?? PhosphorIconsDuotone.warningCircle, size: 18, color: warn ? p.warning : p.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: context.text.bodySmall)),
        ],
      ),
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: label,
    minTapTarget: kMinTapTarget,
    child: Text(label, style: context.text.labelLarge?.copyWith(color: context.palette.primary)),
  );
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: Radii.card,
        border: Border.all(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) Divider(height: 1, color: p.line), children[i]],
        ],
      ),
    );
  }
}

class _ShowMore extends StatelessWidget {
  const _ShowMore({required this.left, required this.onTap});
  final int left;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Center(
      child: TextButton(onPressed: onTap, child: Text(context.tr('rep.showMore', {'n': left}))),
    ),
  );
}

/// A chip that opens a menu of options.
class _MenuChip<T> extends StatelessWidget {
  const _MenuChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.options,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final bool active;
  final List<(T, String)> options;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopupMenuButton<int>(
      tooltip: label,
      onSelected: (i) => onSelected(options[i].$1),
      itemBuilder: (_) => [
        for (var i = 0; i < options.length; i++) PopupMenuItem(value: i, child: Text(options[i].$2)),
      ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? p.primarySoft : p.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: active ? p.primary : p.fieldLine),
        ),
        child: Row(
          children: [
            AppIcon(icon, size: 16, color: active ? p.primary : p.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: p.ink),
              ),
            ),
            AppIcon(PhosphorIconsBold.caretDown, size: 14, color: p.muted),
          ],
        ),
      ),
    );
  }
}

class _StockTotals extends StatelessWidget {
  const _StockTotals({required this.report});
  final StockReport report;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = report;
    return StatGrid(
      children: [
        StatCard(
          label: context.tr('rep.stock.products'),
          value: '${s.productCount}',
          hint: context.tr('rep.stock.variantsN', {'n': s.variantCount}),
          icon: PhosphorIconsDuotone.package,
        ),
        StatCard(
          label: context.tr('m.more.rep.stockUnits'),
          value: '${s.units}',
          icon: PhosphorIconsDuotone.stack,
          color: p.seafoam,
        ),
        StatCard(
          label: context.tr('m.more.rep.stockCost'),
          value: money(s.cost),
          icon: PhosphorIconsDuotone.wallet,
          color: p.accentInk,
        ),
        StatCard(label: context.tr('m.more.rep.stockRetail'), value: money(s.value), icon: PhosphorIconsDuotone.coins),
        StatCard(
          label: context.tr('rep.stock.profit'),
          value: money(s.profit),
          icon: PhosphorIconsDuotone.trendUp,
          color: s.profit < 0 ? p.danger : p.success,
        ),
        StatCard(
          label: context.tr('rep.stock.attention'),
          value: '${s.lowCount + s.outCount}',
          hint: context.tr('rep.stock.lowOut', {'low': s.lowCount, 'out': s.outCount}),
          icon: PhosphorIconsDuotone.warning,
          color: p.warning,
        ),
      ],
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.rank, required this.product, required this.total});
  final int rank;
  final ProductSales product;
  final double total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pct = total <= 0 ? 0 : (product.amount / total * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.primarySoft, shape: BoxShape.circle),
            child: FittedBox(
              child: Text('$rank', style: context.text.labelMedium?.copyWith(color: p.primary)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                const SizedBox(height: 2),
                Text(
                  [
                    context.tr('m.more.rep.sold', {'n': product.units}),
                    if (product.posUnits > 0 && product.onlineUnits > 0)
                      context.tr('rep.sales.split', {'pos': product.posUnits, 'online': product.onlineUnits}),
                    if (product.sku.isNotEmpty) product.sku,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(money(product.amount), style: context.text.titleSmall),
              Text('$pct%', style: context.text.bodySmall),
            ],
          ),
        ],
      ),
    );
  }
}

/// One sale; tap to see what was in it.
class _SaleTile extends StatefulWidget {
  const _SaleTile({required this.sale});
  final SaleHistoryRow sale;

  @override
  State<_SaleTile> createState() => _SaleTileState();
}

class _SaleTileState extends State<_SaleTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = widget.sale;
    final who = [s.customerName, s.customerPhone].whereType<String>().where((x) => x.isNotEmpty).join(' · ');
    return Pressable(
      scale: 0.99,
      semanticLabel: s.code,
      onTap: () => setState(() => _open = !_open),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(s.code, style: context.text.titleSmall),
                          Pill(
                            context.tr(s.isPos ? 'm.more.rep.channelPos' : 'm.more.rep.channelOnline'),
                            color: s.isPos ? p.primary : p.accentInk,
                            dense: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [dateTime(s.date), if (who.isNotEmpty) who else context.tr('rep.sales.walkIn')].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(money(s.amount), style: context.text.titleSmall),
                    Text(context.tr('m.more.rep.unitsCount', {'n': s.itemCount}), style: context.text.bodySmall),
                  ],
                ),
                const SizedBox(width: 6),
                AppIcon(_open ? PhosphorIconsBold.caretDown : PhosphorIconsBold.caretRight, size: 14, color: p.muted),
              ],
            ),
            if (_open) ...[
              const SizedBox(height: 10),
              for (final l in s.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '${l.quantity} × ${l.name}${l.discountAmount > 0 ? '  (−${money(l.discountAmount)})' : ''}',
                          style: context.text.bodySmall?.copyWith(color: p.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(money(l.lineTotal), style: context.text.bodySmall?.copyWith(color: p.ink)),
                    ],
                  ),
                ),
              if (!s.isPos && s.commission > 0)
                Text(
                  context.tr('rep.sales.afterCommission', {'amount': money(s.commission)}),
                  style: context.text.bodySmall,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StockTile extends StatelessWidget {
  const _StockTile({required this.row});
  final StockRow row;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = row;
    final (statusKey, color) = r.stopped
        ? ('rep.status.stopped', p.muted)
        : r.isOut
        ? ('rep.status.out', p.danger)
        : r.isLow
        ? ('rep.status.low', p.warning)
        : ('rep.status.in', p.success);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.label.isEmpty ? r.name : '${r.name} · ${r.label}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  [if (r.sku.isNotEmpty) r.sku, if (r.category.isNotEmpty) r.category].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr('rep.stock.prices', {
                    'buy': money(r.variant.buyingPrice),
                    'sell': money(r.variant.unitPrice),
                  }),
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: 6),
                Pill(context.tr(statusKey), color: color, dense: true),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // short figures only, so big text sizes do not squeeze the name
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  context.tr('rep.stock.qty', {'n': r.stock}),
                  textAlign: TextAlign.end,
                  style: context.text.titleSmall?.copyWith(color: color),
                ),
                const SizedBox(height: 2),
                Text(money(r.value), textAlign: TextAlign.end, style: context.text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DailySalesCard extends StatelessWidget {
  const _DailySalesCard({required this.days});
  final List<DaySales> days;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final best = days.reduce((a, b) => b.amount > a.amount ? b : a);
    String day(DateTime d) => shortDate(DateTime(d.year, d.month, d.day)).split(' ').take(2).join(' ');
    return SurfaceCard(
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
                points: [for (final d in days) DailyPoint(date: isoDay(d.day), income: d.amount)],
                incomeColor: p.primary,
                expenseColor: p.danger,
                baseline: p.line,
                single: true,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(day(days.first.day), style: context.text.bodySmall),
              Text(day(days.last.day), style: context.text.bodySmall),
            ],
          ),
          if (best.amount > 0) ...[
            const SizedBox(height: 8),
            Text(
              context.tr('rep.sales.bestDay', {'day': day(best.day), 'amount': money(best.amount)}),
              style: context.text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// POS vs online as one split bar.
class _ShareCard extends StatelessWidget {
  const _ShareCard({required this.detail});
  final SalesDetail detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final posPct = (detail.posShare * 100).round();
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
                painter: ShareBarPainter(
                  share: detail.posShare,
                  posColor: p.primary,
                  onlineColor: p.accent,
                  track: p.line,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SummaryRow('${context.tr('m.more.rep.pos')} · $posPct%', '${money(detail.pos.amount)} (${detail.pos.count})'),
          SummaryRow(
            '${context.tr('m.more.rep.online')} · ${100 - posPct}%',
            '${money(detail.online.amount)} (${detail.online.count})',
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
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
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
  const _ProfitSection({required this.pl});
  final ProfitLoss pl;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = pl.accounts;
    final loss = pl.profit < 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StatGrid(
          children: [
            StatCard(
              label: context.tr('m.more.rep.income'),
              value: money(pl.income),
              icon: PhosphorIconsDuotone.trendUp,
              color: p.success,
            ),
            StatCard(
              label: context.tr('rep.pl.cogsShort'),
              value: money(pl.costOfGoods),
              icon: PhosphorIconsDuotone.package,
              color: p.warning,
            ),
            StatCard(
              label: context.tr('m.more.rep.expense'),
              value: money(pl.expenses),
              icon: PhosphorIconsDuotone.trendDown,
              color: p.danger,
            ),
            StatCard(
              label: context.tr(loss ? 'm.more.rep.loss' : 'm.more.rep.profitLabel'),
              value: money(pl.profit),
              icon: PhosphorIconsDuotone.coins,
              color: loss ? p.danger : p.success,
            ),
          ],
        ),
        const SizedBox(height: 14),
        ProfitBreakdown(pl: pl),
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
      ],
    );
  }

  /// "2026-12-04" -> "4 Dec".
  static String _shortDay(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : shortDate(d).split(' ').take(2).join(' ');
  }
}

/// One pair of bars (income, expense) per day, scaled to the biggest value; with [single],
/// one centred bar of the income value.
class DailyBarsPainter extends CustomPainter {
  DailyBarsPainter({
    required this.points,
    required this.incomeColor,
    required this.expenseColor,
    required this.baseline,
    this.single = false,
  });

  final List<DailyPoint> points;
  final Color incomeColor;
  final Color expenseColor;
  final Color baseline;
  final bool single;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final top = points.fold<double>(0, (m, d) => math.max(m, math.max(d.income, single ? 0 : d.expense)));
    final chartHeight = size.height - 2;
    canvas.drawRect(Rect.fromLTWH(0, chartHeight, size.width, 1.5), Paint()..color = baseline);
    if (top <= 0) return;
    final slot = size.width / points.length;
    final bar = math.max(2.0, math.min(single ? 22.0 : 14.0, slot * (single ? 0.6 : 0.32)));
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

      if (single) {
        draw(points[i].income, -bar / 2, incomeColor);
      } else {
        draw(points[i].income, -bar - 0.5, incomeColor);
        draw(points[i].expense, 0.5, expenseColor);
      }
    }
  }

  @override
  bool shouldRepaint(DailyBarsPainter old) =>
      old.points != points || old.incomeColor != incomeColor || old.single != single;
}
