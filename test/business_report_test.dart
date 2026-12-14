import 'dart:convert';
import 'dart:io';

import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/utils/csv.dart';
import 'package:cartboat/data/models/business_report.dart';
import 'package:cartboat/data/models/inventory.dart';
import 'package:cartboat/data/models/merchant_reports.dart';
import 'package:cartboat/data/models/report_csv.dart';
import 'package:cartboat/data/models/sale.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Map<String, dynamic>;

List<SaleHistoryRow> _sales() => [
  SaleHistoryRow(
    id: 'o1',
    code: 'SUB-0001',
    date: DateTime.utc(2026, 12, 3, 20), // 4 Dec 02:00 in Dhaka
    amount: 900,
    channel: 'online',
    commission: 90,
    earning: 810,
    customerName: 'Nadia Islam',
    customerPhone: '+8801711111111',
    lines: const [SaleLine(name: 'Leather Wallet', sku: 'WALLET-V0', quantity: 1, unitPrice: 900, lineTotal: 900)],
  ),
  for (final j in _fixture('sales_my')['data'] as List) SaleHistoryRow.fromJson(j as Map<String, dynamic>),
];

StockReport _stock() => StockReport.fromProducts([
  for (final j in _fixture('inventory')['data'] as List) InventoryProduct.fromJson(j as Map<String, dynamic>),
]);

String _t(String key, [Map<String, Object?>? args]) => Strings.english.t(key, args);

AccountsSummary _accounts() =>
    AccountsSummary.fromJson(_fixture('accounts_summary_week')['data'] as Map<String, dynamic>);

void main() {
  group('ReportRange', () {
    // 8 Dec 2026, 20:00 UTC = 9 Dec 02:00 in Dhaka
    final now = DateTime.utc(2026, 12, 8, 20);

    test('presets follow Dhaka days', () {
      final today = ReportRange.preset(RangePreset.today, now);
      expect(today.fromIso, '2026-12-09');
      expect(today.days, 1);
      expect(ReportRange.preset(RangePreset.yesterday, now).fromIso, '2026-12-08');
      final week = ReportRange.preset(RangePreset.last7, now);
      expect((week.fromIso, week.toIso, week.days), ('2026-12-03', '2026-12-09', 7));
      expect(ReportRange.preset(RangePreset.thisMonth, now).fromIso, '2026-12-01');
      final last = ReportRange.preset(RangePreset.lastMonth, now);
      expect((last.fromIso, last.toIso), ('2026-11-01', '2026-11-30'));
    });

    test('last month in January is December of the year before', () {
      final r = ReportRange.preset(RangePreset.lastMonth, DateTime.utc(2027, 1, 15));
      expect((r.fromIso, r.toIso), ('2026-12-01', '2026-12-31'));
    });

    test('custom ranges sort their ends and compare by days', () {
      final r = ReportRange.custom(DateTime(2026, 12, 8, 23), DateTime(2026, 12, 1));
      expect((r.fromIso, r.toIso, r.days), ('2026-12-01', '2026-12-08', 8));
      expect(r, ReportRange.custom(DateTime(2026, 12, 1), DateTime(2026, 12, 8)));
      expect(r.fileTag, '2026-12-01_to_2026-12-08');
      // whole Dhaka days as instants
      expect(r.startInstant, DateTime.utc(2026, 11, 30, 18));
      expect(r.endInstant, DateTime.utc(2026, 12, 8, 17, 59, 59, 999));
    });
  });

  group('SalesDetail', () {
    test('totals, channels, products and customers', () {
      final d = SalesDetail(sales: _sales());
      expect(d.count, 4);
      expect(d.amount, 8397);
      expect(d.units, 6);
      expect(d.discount, 360);
      expect(d.commission, 90);
      expect(d.earning, 8307);
      expect((d.pos.count, d.pos.amount), (3, 7497));
      expect((d.online.count, d.online.amount), (1, 900));
      expect(d.products.first.name, 'Cotton Saree');
      expect((d.products.first.units, d.products.first.amount, d.products.first.salesCount), (3, 3240, 2));
      expect(d.customers.first.name, 'Karim Ahmed');
      expect((d.customers.first.count, d.customers.first.amount), (2, 5697));
      expect(d.customers.length, 2); // the walk-in sale is not a customer
    });

    test('days are cut in Dhaka time and empty days stay in', () {
      final d = SalesDetail(sales: _sales());
      final days = d.byDay(ReportRange.custom(DateTime(2026, 12, 3), DateTime(2026, 12, 5)));
      expect(days.map((x) => x.amount).toList(), [0, 8397, 0]);
    });

    test('channel and search narrow the sales', () {
      final d = SalesDetail(sales: _sales());
      expect(d.where(channel: SalesChannel.online).count, 1);
      expect(d.where(channel: SalesChannel.pos).count, 3);
      expect(d.where(search: 'silk').count, 1);
      expect(d.where(search: 'karim').count, 2);
      expect(d.where(search: '00005').count, 1);
      expect(d.where(channel: SalesChannel.online, search: 'karim').isEmpty, isTrue);
    });
  });

  group('StockReport', () {
    test('totals and categories', () {
      final s = _stock();
      expect((s.productCount, s.variantCount, s.units), (3, 4, 57));
      expect(s.cost, 17100);
      expect(s.value, 84900); // Cotton Saree counts at its 10% off price
      expect(s.profit, 67800);
      expect((s.lowCount, s.outCount), (2, 0));
      expect(s.categories, ['Electronics', 'Sarees']);
      expect(s.byCategory.first.name, 'Sarees');
      expect(s.byCategory.first.products, 2);
    });

    test('filters and sorting', () {
      final s = _stock();
      expect(s.where(status: StockFilter.low).rows.map((r) => r.label), ['Black', 'Blue']);
      expect(s.where(category: 'Electronics').variantCount, 1);
      expect(s.where(search: 'red').variantCount, 2); // the product name has it
      expect(s.where(search: 'black').variantCount, 1);
      expect(s.where(sort: StockSort.stockLow).rows.first.stock, 2);
      expect(s.where(sort: StockSort.valueHigh).rows.first.name, 'Cotton Saree');
      expect(s.where(status: StockFilter.out).isEmpty, isTrue);
    });
  });

  group('ProfitLoss', () {
    test('profit takes the cost of the goods off, not only the expenses', () {
      final pl = ProfitLoss(
        accounts: _accounts(),
        sales: SalesDetail(sales: _sales()),
        stock: _stock(),
      );
      // 5 units of products that cost 300 each (matched by name: the old SKUs differ);
      // the Leather Wallet is not in the inventory
      expect(pl.costOfGoods, 1500);
      expect((pl.unitsSold, pl.unpricedUnits), (6, 1));
      // income 7117 (POS 6417 + other 700), expenses 5000
      expect(pl.income, 7117);
      expect(pl.grossProfit, 6417 - 1500);
      expect(pl.profit, 7117 - 1500 - 5000);
      expect(pl.accounts.profit, 2117); // the server's figure leaves the goods out
    });

    test('a sale of a product with no buying price is counted, not guessed', () {
      final pl = ProfitLoss(
        accounts: _accounts(),
        sales: SalesDetail(
          sales: [
            SaleHistoryRow(
              id: 'x',
              code: 'X',
              date: DateTime.utc(2026, 12, 4),
              amount: 500,
              channel: 'pos',
              lines: const [SaleLine(name: 'Gone', sku: 'NOPE', quantity: 2, unitPrice: 250, lineTotal: 500)],
            ),
          ],
        ),
        stock: _stock(),
      );
      expect((pl.costOfGoods, pl.unpricedUnits), (0, 2));
    });

    test('accounts periods map to whole Dhaka days', () {
      // Wednesday 9 Dec 2026, 02:00 in Dhaka
      final now = DateTime.utc(2026, 12, 8, 20);
      expect(ReportRange.forPeriod(ReportPeriod.today, now).fromIso, '2026-12-09');
      final week = ReportRange.forPeriod(ReportPeriod.week, now);
      expect((week.fromIso, week.toIso), ('2026-12-05', '2026-12-09')); // from Saturday
      expect(ReportRange.forPeriod(ReportPeriod.month, now).fromIso, '2026-12-01');
    });
  });

  group('CSV', () {
    test('cells are quoted and guarded', () {
      expect(csvCell('plain'), 'plain');
      expect(csvCell('a,b'), '"a,b"');
      expect(csvCell('say "hi"'), '"say ""hi"""');
      expect(csvCell('=SUM(A1)'), "'=SUM(A1)");
      expect(csvCell(-5), '-5');
      expect(csvCell(12.5), '12.50');
      expect(csvCell(1080.0), '1080');
      expect(csvCell(null), '');
    });

    test('bytes start with a BOM so Excel reads Bangla', () {
      final b = csvBytes([
        ['পণ্য', 1],
      ]);
      expect(b.take(3).toList(), [0xEF, 0xBB, 0xBF]);
      expect(utf8.decode(b.skip(3).toList()), 'পণ্য,1\r\n');
    });

    test('every sale: one row per product, sale totals once', () {
      final rows = salesCsv(_t, SalesDetail(sales: _sales()));
      expect(rows.first.first, 'Date');
      expect(rows.length, 1 + 5); // header + 5 product lines
      final big = rows.where((r) => r[2] == 'SL-20261204-00004').toList();
      expect(big.length, 2);
      expect(big[0][12], 4617);
      expect(big[1][12], '');
      // the column sums to the real total
      final total = rows.skip(1).map((r) => r[12]).whereType<num>().fold<num>(0, (a, b) => a + b);
      expect(total, 8397);
      // Dhaka date and time
      expect(rows[1].sublist(0, 2), ['2026-12-04', '02:00']);
    });

    test('summary, products and stock files', () {
      final range = ReportRange.custom(DateTime(2026, 12, 3), DateTime(2026, 12, 5));
      final summary = summaryCsv(
        _t,
        shopName: 'Blue Door Boutique',
        range: range,
        sales: SalesDetail(sales: _sales()),
        profit: ProfitLoss(
          accounts: _accounts(),
          sales: SalesDetail(sales: _sales()),
          stock: _stock(),
        ),
        stock: _stock(),
      );
      expect(summary.any((r) => r.isNotEmpty && r[0] == 'Cost of goods sold'), isTrue);
      expect(summary.first, ['CartBoat business summary', 'Blue Door Boutique']);
      expect(summary.any((r) => r.isNotEmpty && r[0] == 'Sales amount' && r[1] == 8397), isTrue);
      expect(summary.last, ['2026-12-05', 0, 0, 0]);

      final products = productSalesCsv(_t, SalesDetail(sales: _sales()));
      expect(products[1].sublist(0, 3), ['Cotton Saree', 'COTTONSAREE-V0', 3]);

      final stock = stockCsv(_t, _stock());
      expect(stock.length, 5);
      final speaker = stock.firstWhere((r) => r[0] == 'Bluetooth Speaker');
      expect(speaker.sublist(5, 8), [2, 5, 'Low']);
    });
  });
}
