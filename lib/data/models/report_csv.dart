import 'business_report.dart';

/// `context.tr` or `Strings.t`: column titles follow the app's language.
typedef Tr = String Function(String key, [Map<String, Object?>? args]);

String _dhakaDate(DateTime d) => isoDay(dhakaDay(d));

String _dhakaTime(DateTime d) {
  final t = d.toUtc().add(const Duration(hours: 6));
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

String _same(String raw) => raw;

String _channel(Tr t, bool pos) => t(pos ? 'rep.ch.pos' : 'rep.ch.online');

/// Business summary: the period, sales, profit and loss, stock and the days, one file.
List<List<Object?>> summaryCsv(
  Tr t, {
  required String shopName,
  required ReportRange range,
  SalesDetail? sales,
  ProfitLoss? profit,
  StockReport? stock,
  String Function(String raw) category = _same,
}) {
  final rows = <List<Object?>>[
    [t('rep.csv.summaryTitle'), shopName],
    [t('rep.csv.from'), range.fromIso],
    [t('rep.csv.to'), range.toIso],
  ];
  if (sales != null) {
    rows.addAll([
      [],
      [t('rep.tab.sales')],
      [t('rep.sales.amount'), sales.amount],
      [t('rep.sales.count'), sales.count],
      [t('rep.sales.units'), sales.units],
      [t('rep.sales.avg'), sales.avgSale],
      [t('rep.sales.discount'), sales.discount],
      [t('rep.sales.commission'), sales.commission],
      [t('rep.sales.earning'), sales.earning],
      [t('rep.ch.pos'), sales.pos.amount, t('rep.csv.salesN', {'n': sales.pos.count})],
      [t('rep.ch.online'), sales.online.amount, t('rep.csv.salesN', {'n': sales.online.count})],
    ]);
  }
  if (profit != null) {
    final a = profit.accounts;
    rows.addAll([
      [],
      [t('m.more.rep.profit')],
      [t('m.more.rep.income'), profit.income],
      [t('m.more.rep.fromPos'), a.incomePos],
      [t('m.more.rep.fromOrders'), a.incomeOrders],
      [t('m.more.rep.fromOther'), a.incomeManual],
      [t('rep.pl.cogs'), profit.costOfGoods],
      [t('rep.pl.gross'), profit.grossProfit],
      [t('m.more.rep.expense'), profit.expenses],
      for (final c in a.expenseByCategory) ['  ${category(c.category)}', c.total],
      [t(profit.profit < 0 ? 'm.more.rep.loss' : 'm.more.rep.profitLabel'), profit.profit],
      [t('rep.pl.costNote')],
      if (profit.unpricedUnits > 0) [t('rep.pl.unpriced', {'n': profit.unpricedUnits})],
    ]);
  }
  if (stock != null) {
    rows.addAll([
      [],
      [t('rep.tab.stock')],
      [t('rep.stock.products'), stock.productCount],
      [t('rep.stock.variants'), stock.variantCount],
      [t('m.more.rep.stockUnits'), stock.units],
      [t('m.more.rep.stockCost'), stock.cost],
      [t('m.more.rep.stockRetail'), stock.value],
      [t('rep.stock.profit'), stock.profit],
      [t('rep.status.low'), stock.lowCount],
      [t('rep.status.out'), stock.outCount],
    ]);
  }
  if (sales != null && range.days > 1) {
    rows.addAll([
      [],
      [t('m.more.rep.daily')],
      [t('rep.csv.date'), t('rep.sales.count'), t('rep.sales.units'), t('rep.sales.amount')],
      for (final d in sales.byDay(range)) [isoDay(d.day), d.count, d.units, d.amount],
    ]);
  }
  return rows;
}

/// Every product line of every sale. Sale totals sit on the sale's first line only, so a sum
/// of the column is still the real total.
List<List<Object?>> salesCsv(Tr t, SalesDetail sales) => [
  [
    t('rep.csv.date'),
    t('rep.csv.time'),
    t('rep.csv.code'),
    t('rep.csv.channel'),
    t('rep.csv.customer'),
    t('rep.csv.phone'),
    t('rep.csv.product'),
    t('rep.csv.sku'),
    t('rep.csv.qty'),
    t('rep.csv.price'),
    t('rep.sales.discount'),
    t('rep.csv.lineTotal'),
    t('rep.csv.saleTotal'),
    t('rep.sales.commission'),
    t('rep.sales.earning'),
  ],
  for (final s in sales.sales)
    for (var i = 0; i < (s.lines.isEmpty ? 1 : s.lines.length); i++)
      [
        _dhakaDate(s.date),
        _dhakaTime(s.date),
        s.code,
        _channel(t, s.isPos),
        s.customerName ?? '',
        s.customerPhone ?? '',
        if (s.lines.isEmpty) ...['', '', '', '', '', ''] else ...[
          s.lines[i].name,
          s.lines[i].sku,
          s.lines[i].quantity,
          s.lines[i].unitPrice,
          s.lines[i].discountAmount,
          s.lines[i].lineTotal,
        ],
        if (i == 0) ...[s.amount, s.commission, s.isPos ? s.amount : s.earning] else ...['', '', ''],
      ],
];

/// One row per product, best selling first.
List<List<Object?>> productSalesCsv(Tr t, SalesDetail sales) => [
  [
    t('rep.csv.product'),
    t('rep.csv.sku'),
    t('rep.sales.units'),
    t('rep.ch.pos'),
    t('rep.ch.online'),
    t('rep.csv.inSales'),
    t('rep.csv.avgPrice'),
    t('rep.sales.discount'),
    t('rep.sales.amount'),
  ],
  for (final p in sales.products)
    [p.name, p.sku, p.units, p.posUnits, p.onlineUnits, p.salesCount, p.avgPrice, p.discount, p.amount],
];

/// One row per colour / size the shop stocks.
List<List<Object?>> stockCsv(Tr t, StockReport stock) => [
  [
    t('rep.csv.product'),
    t('rep.csv.variant'),
    t('rep.csv.sku'),
    t('rep.csv.category'),
    t('rep.csv.condition'),
    t('rep.csv.stock'),
    t('rep.csv.lowAlert'),
    t('rep.csv.status'),
    t('rep.csv.buying'),
    t('rep.csv.selling'),
    t('m.more.rep.stockCost'),
    t('m.more.rep.stockRetail'),
    t('rep.stock.profit'),
    t('rep.csv.online'),
  ],
  for (final r in stock.rows)
    [
      r.name,
      r.label,
      r.sku,
      r.category,
      t(r.variant.condition == 'PRE_OWNED' ? 'm.stock.condition.used' : 'm.stock.condition.new'),
      r.stock,
      r.variant.lowStockAlert,
      t(
        r.stopped
            ? 'rep.status.stopped'
            : r.isOut
            ? 'rep.status.out'
            : r.isLow
            ? 'rep.status.low'
            : 'rep.status.in',
      ),
      r.variant.buyingPrice,
      r.variant.unitPrice,
      r.cost,
      r.value,
      r.profit,
      t(r.variant.isListedOnline ? 'rep.csv.yes' : 'rep.csv.no'),
    ],
];
