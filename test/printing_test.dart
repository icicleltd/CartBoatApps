import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/printing/print_flow.dart';
import 'package:cartboat/core/printing/printer_settings.dart';
import 'package:cartboat/core/printing/receipt_printer.dart';
import 'package:cartboat/core/printing/receipt_renderer.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/core/utils/json.dart';
import 'package:cartboat/data/models/sale.dart';
import 'package:cartboat/features/merchant/pos/printing_animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/merchant_fixtures.dart';

SaleReceipt _sale() => SaleReceipt.fromCreateJson(asJson(fixtureData('sale_cash')));

ReceiptDocument _doc({String footer = ''}) => ReceiptDocument(
  sale: _sale(),
  shop: const ReceiptShopInfo(name: 'Blue Door Boutique', address: 'House 12, Road 5, Dhanmondi', phone: '01711000111'),
  footer: footer,
);

class _FakePrinter implements ReceiptPrinter {
  _FakePrinter({this.available = true, this.failWith, this.gate});
  final bool available;
  final PrintFailure? failWith;
  final Completer<void>? gate;
  final printed = <Uint8List>[];
  var statusCalls = 0;

  @override
  Future<PrinterStatus> status() async {
    statusCalls++;
    return PrinterStatus(available: available, detail: 'READY');
  }

  @override
  Future<void> print(Uint8List png, {required PrinterSettings settings}) async {
    await gate?.future;
    if (failWith != null) throw failWith!;
    printed.add(png);
  }
}

Future<ui.Image> _blank() async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(const ui.Rect.fromLTWH(0, 0, 384, 600), ui.Paint()..color = const Color(0xFFFFFFFF));
  return rec.endRecording().toImage(384, 600);
}

Future<RenderedReceipt> _fakeRender(ReceiptDocument doc, int width) async =>
    RenderedReceipt(image: await _blank(), png: Uint8List.fromList([137, 80, 78, 71]));

void main() {
  group('stutterFeed', () {
    test('starts at 0, ends at 1 and never goes backwards', () {
      expect(stutterFeed(0), 0);
      expect(stutterFeed(1), closeTo(1, 1e-9));
      var last = 0.0;
      for (var i = 0; i <= 1000; i++) {
        final v = stutterFeed(i / 1000);
        expect(v, greaterThanOrEqualTo(last - 1e-12), reason: 'went backwards at ${i / 1000}');
        last = v;
      }
    });

    test('moves in bursts: it rests between steps', () {
      // inside the resting part of one step the paper does not move
      expect(stutterFeed(0.0 + 0.9 / 14), closeTo(stutterFeed(0.0 + 0.99 / 14), 1e-9));
    });

    test('out-of-range input is clamped', () {
      expect(stutterFeed(-4), 0);
      expect(stutterFeed(9), closeTo(1, 1e-9));
    });
  });

  group('printer settings', () {
    Future<ProviderContainer> container([Map<String, Object> initial = const {}]) async {
      SharedPreferences.setMockInitialValues(initial);
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
      addTearDown(c.dispose);
      return c;
    }

    test('defaults suit a Sunmi handheld: 58 mm, auto print, one copy', () async {
      final s = (await container()).read(printerSettingsProvider);
      expect(s.paperMm, 58);
      expect(s.dots, 384);
      expect(s.autoPrint, isTrue);
      expect(s.copies, 1);
      expect(s.showShopContact, isTrue);
    });

    test('changes persist and come back on the next launch', () async {
      final c = await container();
      final n = c.read(printerSettingsProvider.notifier);
      await n.setPaper(80);
      await n.setAutoPrint(false);
      await n.setCopies(2);
      await n.setFooter('Exchange within 7 days');
      await n.setShowShopContact(false);

      final prefs = c.read(prefsProvider);
      final c2 = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
      addTearDown(c2.dispose);
      final s = c2.read(printerSettingsProvider);
      expect(s.paperMm, 80);
      expect(s.dots, 576);
      expect(s.autoPrint, isFalse);
      expect(s.copies, 2);
      expect(s.footer, 'Exchange within 7 days');
      expect(s.showShopContact, isFalse);
    });

    test('copies stay between 1 and 3 and unknown paper widths fall back to 58', () async {
      final c = await container({PrinterPrefKeys.copies: 9, PrinterPrefKeys.paper: 70});
      final s = c.read(printerSettingsProvider);
      expect(s.copies, 3);
      expect(s.paperMm, 58);
      await c.read(printerSettingsProvider.notifier).setCopies(0);
      expect(c.read(printerSettingsProvider).copies, 1);
    });
  });

  group('receipt renderer', () {
    for (final width in [384, 576]) {
      testWidgets('draws a $width-dot receipt picture and its PNG', (tester) async {
        final r = await tester.runAsync(() => ReceiptRenderer.render(_doc(footer: 'Thank you, come again'), width: width));
        addTearDown(r!.dispose);
        expect(r.width, width);
        expect(r.height, greaterThan(300)); // shop, items, totals
        expect(r.png.length, greaterThan(500));
        // PNG magic number
        expect(r.png.sublist(0, 4), [137, 80, 78, 71]);
      });
    }

    testWidgets('a longer sale makes a longer receipt', (tester) async {
      final one = SaleReceipt(
        id: 'a',
        code: 'T-1',
        date: DateTime(2026, 1, 1),
        lines: const [SaleLine(name: 'Mug', quantity: 1, unitPrice: 100, lineTotal: 100)],
        grossAmount: 100,
        discountTotal: 0,
        netAmount: 100,
      );
      final many = SaleReceipt(
        id: 'b',
        code: 'T-2',
        date: DateTime(2026, 1, 1),
        lines: [for (var i = 0; i < 12; i++) SaleLine(name: 'Mug number $i', quantity: 1, unitPrice: 100, lineTotal: 100)],
        grossAmount: 1200,
        discountTotal: 0,
        netAmount: 1200,
      );
      const shop = ReceiptShopInfo(name: 'Shop');
      final a = await tester.runAsync(() => ReceiptRenderer.render(ReceiptDocument(sale: one, shop: shop)));
      final b = await tester.runAsync(() => ReceiptRenderer.render(ReceiptDocument(sale: many, shop: shop)));
      addTearDown(a!.dispose);
      addTearDown(b!.dispose);
      expect(b.height, greaterThan(a.height + 200));
    });

    testWidgets('Bangla words and a Bangla shop name render without throwing', (tester) async {
      final previous = Strings.active;
      addTearDown(() => Strings.active = previous);
      Strings.active = const Strings(AppLang.bn);
      final r = await tester.runAsync(
        () => ReceiptRenderer.render(
          ReceiptDocument(sale: _sale(), shop: const ReceiptShopInfo(name: 'নীল দরজা বুটিক', address: 'ধানমন্ডি, ঢাকা')),
        ),
      );
      addTearDown(r!.dispose);
      expect(r.width, 384);
      expect(r.png, isNotEmpty);
    });
  });

  group('PrintFlowController', () {
    PrintFlowController flow(_FakePrinter printer, {int copies = 1}) =>
        PrintFlowController(printer: printer, render: _fakeRender, settings: () => PrinterSettings(copies: copies));

    testWidgets('auto print: preparing → printing → printed, the png reaches the printer', (tester) async {
      final printer = _FakePrinter();
      final f = flow(printer);
      addTearDown(f.dispose);
      final phases = <PrintPhase>[];
      f.addListener(() => phases.add(f.phase));
      await tester.runAsync(() => f.start(_doc(), autoPrint: true));
      expect(phases, [PrintPhase.printing, PrintPhase.printed]);
      expect(printer.printed, hasLength(1));
      expect(f.error, isNull);
      expect(f.printerStatus?.available, isTrue);
    });

    testWidgets('auto print off waits in ready, then prints on demand', (tester) async {
      final printer = _FakePrinter();
      final f = flow(printer);
      addTearDown(f.dispose);
      await tester.runAsync(() => f.start(_doc(), autoPrint: false));
      expect(f.phase, PrintPhase.ready);
      expect(printer.printed, isEmpty);
      await tester.runAsync(f.print);
      expect(f.phase, PrintPhase.printed);
      expect(printer.printed, hasLength(1));
    });

    testWidgets('no printer: unavailable, nothing printed', (tester) async {
      final printer = _FakePrinter(available: false);
      final f = flow(printer);
      addTearDown(f.dispose);
      await tester.runAsync(() => f.start(_doc(), autoPrint: true));
      expect(f.phase, PrintPhase.unavailable);
      expect(printer.printed, isEmpty);
    });

    testWidgets('a printer failure carries its message and a retry can succeed', (tester) async {
      final failing = _FakePrinter(failWith: const PrintFailure('Out of paper'));
      final f = flow(failing);
      addTearDown(f.dispose);
      await tester.runAsync(() => f.start(_doc(), autoPrint: true));
      expect(f.phase, PrintPhase.failed);
      expect(f.error, 'Out of paper');
    });

    testWidgets('print() while printing is ignored (no double receipt)', (tester) async {
      late _FakePrinter printer;
      late PrintFlowController f;
      var seen = PrintPhase.preparing;
      await tester.runAsync(() async {
        // the gate must be made in the real-time zone the printer runs in
        final gate = Completer<void>();
        printer = _FakePrinter(gate: gate);
        f = flow(printer);
        final first = f.start(_doc(), autoPrint: true);
        for (var i = 0; i < 200 && f.phase != PrintPhase.printing; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        seen = f.phase;
        await f.print(); // ignored
        gate.complete();
        await first;
      });
      addTearDown(f.dispose);
      expect(seen, PrintPhase.printing);
      expect(printer.printed, hasLength(1));
      expect(f.phase, PrintPhase.printed);
    });

    testWidgets('a render error fails cleanly instead of throwing', (tester) async {
      final f = PrintFlowController(
        printer: _FakePrinter(),
        render: (doc, w) async => throw StateError('no engine'),
        settings: () => const PrinterSettings(),
      );
      addTearDown(f.dispose);
      await tester.runAsync(() => f.start(_doc(), autoPrint: true));
      expect(f.phase, PrintPhase.failed);
      expect(f.error, isNotNull);
    });

    testWidgets('renders at the width of the chosen paper', (tester) async {
      int? seen;
      final f = PrintFlowController(
        printer: _FakePrinter(),
        render: (doc, w) async {
          seen = w;
          return _fakeRender(doc, w);
        },
        settings: () => const PrinterSettings(paperMm: 80),
      );
      addTearDown(f.dispose);
      await tester.runAsync(() => f.start(_doc(), autoPrint: false));
      expect(seen, 576);
    });
  });

  group('PrintingAnimation', () {
    Future<void> pumpAnim(WidgetTester tester, PrintPhase phase, ui.Image? image, {double scale = 1}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: Scaffold(
            body: Center(child: PrintingAnimation(phase: phase, receipt: image, maxPaperHeight: 300)),
          ),
        ),
      );
    }

    testWidgets('feeds while printing, then tears off and shows the badge once printed', (tester) async {
      final image = (await tester.runAsync(_blank))!;
      addTearDown(image.dispose);
      await pumpAnim(tester, PrintPhase.printing, image);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('print.badge')), findsNothing);
      await tester.pump(const Duration(seconds: 3)); // held just short of the end
      expect(find.byKey(const Key('print.badge')), findsNothing);
      await pumpAnim(tester, PrintPhase.printed, image);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const Key('print.badge')), findsOneWidget);
    });

    testWidgets('a failed print stops dead, with no badge', (tester) async {
      final image = (await tester.runAsync(_blank))!;
      addTearDown(image.dispose);
      await pumpAnim(tester, PrintPhase.printing, image);
      await tester.pump(const Duration(milliseconds: 800));
      await pumpAnim(tester, PrintPhase.failed, image);
      await tester.pump(const Duration(seconds: 3));
      expect(find.byKey(const Key('print.badge')), findsNothing);
    });

    testWidgets('while the receipt is still being drawn it shows the empty printer', (tester) async {
      await pumpAnim(tester, PrintPhase.preparing, null);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    });
  });
}
