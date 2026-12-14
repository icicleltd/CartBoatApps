import '../../core/utils/formatters.dart';
import '../../core/utils/report_pdf.dart';
import 'business_report.dart';
import 'report_csv.dart';

/// What goes into one PDF: [buildReportPdf] turns it into the file.
class PdfReport {
  const PdfReport({required this.title, required this.subtitle, required this.blocks, this.landscape = false});
  final String title;
  final List<String> subtitle;
  final List<PdfBlock> blocks;
  final bool landscape;
}

String _cell(Object? v) => switch (v) {
  null => '',
  int() => '$v',
  num() => money(v),
  _ => '$v',
};

String _same(String raw) => raw;

String _period(Tr t, ReportRange range) =>
    range.days == 1 ? range.fromIso : '${t('rep.csv.from')} ${range.fromIso}  ${t('rep.csv.to')} ${range.toIso}';

/// Picks [columns] (by index) out of CSV rows; the first row is the header.
PdfTable _table(
  List<List<Object?>> rows,
  List<int> columns, {
  Set<int> numeric = const {},
  Map<int, double> flex = const {},
}) => PdfTable(
  [for (final i in columns) PdfColumn('${rows.first[i] ?? ''}', flex: flex[i] ?? 1, numeric: numeric.contains(i))],
  [
    for (final r in rows.skip(1)) [for (final i in columns) i < r.length ? _cell(r[i]) : ''],
  ],
);

/// Business summary: sales, profit and loss, inventory and the days.
PdfReport summaryPdf(
  Tr t, {
  required String shopName,
  required ReportRange range,
  required DateTime now,
  SalesDetail? sales,
  ProfitLoss? profit,
  StockReport? stock,
  String Function(String raw) category = _same,
}) {
  PdfKeyValue kv(String key, Object? value, {String note = '', bool strong = false}) =>
      PdfKeyValue(t(key), _cell(value), note: note, strong: strong);
  return PdfReport(
    title: t('rep.csv.summaryTitle'),
    subtitle: [shopName, _period(t, range), '${t('rep.pdf.made')} ${dateTime(now)}'],
    blocks: [
      if (sales != null) ...[
        PdfHeading(t('rep.tab.sales')),
        kv('rep.sales.amount', sales.amount, strong: true),
        kv('rep.sales.count', sales.count),
        kv('rep.sales.units', sales.units),
        kv('rep.sales.avg', sales.avgSale),
        kv('rep.sales.discount', sales.discount),
        kv('rep.sales.commission', sales.commission),
        kv('rep.sales.earning', sales.earning),
        kv('rep.ch.pos', sales.pos.amount, note: t('rep.csv.salesN', {'n': sales.pos.count})),
        kv('rep.ch.online', sales.online.amount, note: t('rep.csv.salesN', {'n': sales.online.count})),
        const PdfGap(),
      ],
      if (profit != null) ...[
        PdfHeading(t('m.more.rep.profit')),
        kv('m.more.rep.fromPos', profit.accounts.incomePos),
        kv('m.more.rep.fromOrders', profit.accounts.incomeOrders),
        kv('m.more.rep.fromOther', profit.otherIncome),
        kv('m.more.rep.income', profit.income, strong: true),
        kv('rep.pl.cogs', profit.costOfGoods),
        kv('rep.pl.gross', profit.grossProfit),
        kv('m.more.rep.expense', profit.expenses),
        for (final c in profit.accounts.expenseByCategory) PdfKeyValue('   ${category(c.category)}', money(c.total)),
        kv(
          profit.profit < 0 ? 'm.more.rep.loss' : 'm.more.rep.profitLabel',
          profit.profit,
          strong: true,
          note: profit.income > 0 ? t('rep.pl.margin', {'pct': (profit.margin * 100).toStringAsFixed(1)}) : '',
        ),
        PdfNote(t('rep.pl.costNote')),
        if (profit.unpricedUnits > 0) PdfNote(t('rep.pl.unpriced', {'n': profit.unpricedUnits})),
        if (profit.salesTruncated) PdfNote(t('rep.pl.partial')),
        const PdfGap(),
      ],
      if (stock != null) ...[
        PdfHeading(t('rep.stock.now')),
        kv('rep.stock.products', stock.productCount),
        kv('rep.stock.variants', stock.variantCount),
        kv('m.more.rep.stockUnits', stock.units),
        kv('m.more.rep.stockCost', stock.cost),
        kv('m.more.rep.stockRetail', stock.value),
        kv('rep.stock.profit', stock.profit),
        kv('rep.status.low', stock.lowCount),
        kv('rep.status.out', stock.outCount),
        const PdfGap(),
      ],
      if (sales != null && range.days > 1) ...[
        PdfHeading(t('m.more.rep.daily')),
        PdfTable(
          [
            PdfColumn(t('rep.csv.date'), flex: 1.4),
            PdfColumn(t('rep.sales.count'), numeric: true),
            PdfColumn(t('rep.sales.units'), numeric: true),
            PdfColumn(t('rep.sales.amount'), flex: 1.4, numeric: true),
          ],
          [
            for (final d in sales.byDay(range)) [isoDay(d.day), '${d.count}', '${d.units}', money(d.amount)],
          ],
        ),
      ],
    ],
  );
}

/// Every sale, a line per product (wide, so the page lies on its side).
PdfReport salesPdf(
  Tr t, {
  required String shopName,
  required ReportRange range,
  required DateTime now,
  required SalesDetail sales,
}) {
  final rows = salesCsv(t, sales);
  return PdfReport(
    title: t('rep.dl.sales'),
    subtitle: [
      shopName,
      _period(t, range),
      '${t('rep.csv.salesN', {'n': sales.count})} · ${t('rep.sales.amount')} ${money(sales.amount)}',
      '${t('rep.pdf.made')} ${dateTime(now)}',
    ],
    landscape: true,
    blocks: [
      // date, time, number, where, customer, product, qty, unit price, discount, line, sale total, you receive
      _table(
        rows,
        [0, 1, 2, 3, 4, 6, 8, 9, 10, 11, 12, 14],
        numeric: {8, 9, 10, 11, 12, 14},
        flex: {0: 1.2, 1: 0.7, 2: 2.3, 3: 1.2, 4: 1.5, 6: 2.3, 8: 1.0},
      ),
    ],
  );
}

/// One line per product sold, best selling first.
PdfReport productSalesPdf(
  Tr t, {
  required String shopName,
  required ReportRange range,
  required DateTime now,
  required SalesDetail sales,
}) => PdfReport(
  title: t('rep.dl.products'),
  subtitle: [shopName, _period(t, range), '${t('rep.pdf.made')} ${dateTime(now)}'],
  landscape: true,
  blocks: [
    _table(
      productSalesCsv(t, sales),
      [0, 1, 2, 3, 4, 5, 6, 7, 8],
      numeric: {2, 3, 4, 5, 6, 7, 8},
      flex: {0: 2.6, 1: 1.8},
    ),
  ],
);

/// Every colour / size in the inventory with its count, prices and value.
PdfReport stockPdf(Tr t, {required String shopName, required DateTime now, required StockReport stock}) => PdfReport(
  title: t('rep.dl.stock'),
  subtitle: [
    shopName,
    '${t('rep.pdf.asOf')} ${dateTime(now)}',
    '${t('m.more.rep.stockUnits')} ${stock.units} · ${t('m.more.rep.stockCost')} ${money(stock.cost)} · '
        '${t('m.more.rep.stockRetail')} ${money(stock.value)}',
  ],
  landscape: true,
  blocks: [
    // product, colour/size, sku, category, count, status, buying, selling, cost value, selling value, profit
    _table(
      stockCsv(t, stock),
      [0, 1, 2, 3, 5, 7, 8, 9, 10, 11, 12],
      numeric: {5, 8, 9, 10, 11, 12},
      flex: {0: 2.2, 1: 1.3, 2: 1.8, 3: 1.2, 5: 1.2},
    ),
  ],
);
