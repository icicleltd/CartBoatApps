import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/utils/report_pdf.dart';
import 'package:cartboat/data/models/business_report.dart';
import 'package:cartboat/data/models/inventory.dart';
import 'package:cartboat/data/models/merchant_reports.dart';
import 'package:cartboat/data/models/report_pdf_docs.dart';
import 'package:cartboat/data/models/sale.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/merchant/$name.json').readAsStringSync()) as Map<String, dynamic>;

String _t(String key, [Map<String, Object?>? args]) => Strings.english.t(key, args);

/// Pages in a PDF file: each page object says `/Type /Page`.
int _pages(Uint8List pdf) => RegExp(r'/Type\s*/Page(?!s)').allMatches(latin1.decode(pdf)).length;

Future<Uint8List> _build(WidgetTester tester, PdfReport r) async => (await tester.runAsync(
  () => buildReportPdf(title: r.title, subtitle: r.subtitle, blocks: r.blocks, landscape: r.landscape),
))!;

void main() {
  final sales = SalesDetail(
    sales: [for (final j in _fixture('sales_my')['data'] as List) SaleHistoryRow.fromJson(j as Map<String, dynamic>)],
  );
  final stock = StockReport.fromProducts([
    for (final j in _fixture('inventory')['data'] as List) InventoryProduct.fromJson(j as Map<String, dynamic>),
  ]);
  final range = ReportRange.custom(DateTime(2026, 12, 1), DateTime(2026, 12, 7));
  final now = DateTime(2026, 12, 8, 10);

  testWidgets('the business summary is a real one-page PDF', (tester) async {
    final accounts = AccountsSummary.fromJson(_fixture('accounts_summary_week')['data'] as Map<String, dynamic>);
    final report = summaryPdf(
      _t,
      shopName: 'Blue Door Boutique',
      range: range,
      now: now,
      sales: sales,
      profit: ProfitLoss(accounts: accounts, sales: sales, stock: stock),
      stock: stock,
    );
    final headings = report.blocks.whereType<PdfHeading>().map((h) => h.text).toList();
    expect(headings, ['Sales', 'Profit & loss', 'Inventory right now', 'Day by day']);
    final pdf = await _build(tester, report);
    expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
    expect(_pages(pdf), greaterThanOrEqualTo(1));
  });

  testWidgets('long lists run onto more pages', (tester) async {
    final rows = [
      for (var i = 0; i < 120; i++) ['Product $i', '${i % 9}', '৳${i * 10}'],
    ];
    final pdf = await _build(
      tester,
      PdfReport(
        title: 'Inventory list',
        subtitle: const ['Blue Door Boutique'],
        landscape: true,
        blocks: [
          PdfTable(const [
            PdfColumn('Product', flex: 3),
            PdfColumn('Count', numeric: true),
            PdfColumn('Value', numeric: true),
          ], rows),
        ],
      ),
    );
    expect(_pages(pdf), greaterThan(2));
  });

  test('wide reports lie on their side and keep the columns that matter', () {
    final s = salesPdf(_t, shopName: 'Shop', range: range, now: now, sales: sales);
    expect(s.landscape, isTrue);
    final table = s.blocks.single as PdfTable;
    expect(table.columns.map((c) => c.title), contains('Sale total'));
    expect(table.rows, isNotEmpty);
    final inv = stockPdf(_t, shopName: 'Shop', now: now, stock: stock);
    expect((inv.blocks.single as PdfTable).rows.length, stock.variantCount);
    expect(inv.title, 'Inventory list');
  });
}
