import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/strings.dart';
import 'printer_settings.dart';
import 'receipt_printer.dart';
import 'receipt_renderer.dart';

/// Where a receipt is on its way to the paper.
enum PrintPhase {
  /// Drawing the receipt picture.
  preparing,

  /// Drawn and waiting for the cashier (auto-print off, or a reprint).
  ready,

  /// The printer is working on it.
  printing,

  /// Paper is out.
  printed,

  /// The printer was found but could not print ([PrintFlowController.error] says why).
  failed,

  /// No thermal printer on this device: the receipt is only a preview.
  unavailable,
}

typedef ReceiptRenderFn = Future<RenderedReceipt> Function(ReceiptDocument doc, int width);

/// Draws receipts. Tests override it to avoid the real engine.
final receiptRenderProvider = Provider<ReceiptRenderFn>((ref) => (doc, width) => ReceiptRenderer.render(doc, width: width));

/// Runs one receipt through render → printer and tells the screen (and the print animation)
/// which phase it is in. One controller per receipt on screen.
class PrintFlowController extends ChangeNotifier {
  PrintFlowController({required this.printer, required this.render, required this.settings});

  final ReceiptPrinter printer;
  final ReceiptRenderFn render;
  final PrinterSettings Function() settings;

  PrintPhase phase = PrintPhase.preparing;
  String? error;
  RenderedReceipt? rendered;
  PrinterStatus? printerStatus;
  bool _disposed = false;

  void _set(PrintPhase p, {String? err}) {
    if (_disposed) return;
    phase = p;
    error = err;
    notifyListeners();
  }

  /// Draws [doc], then prints it when [autoPrint] (otherwise waits in [PrintPhase.ready]).
  Future<void> start(ReceiptDocument doc, {required bool autoPrint}) async {
    try {
      final image = await render(doc, settings().dots);
      if (_disposed) {
        image.dispose();
        return;
      }
      rendered?.dispose();
      rendered = image;
    } catch (_) {
      _set(PrintPhase.failed, err: Strings.active.t('m.pos.print.err.render'));
      return;
    }
    if (autoPrint) {
      await print();
    } else {
      _set(PrintPhase.ready);
    }
  }

  /// Prints the drawn receipt (again). Safe to call while a print is running: it is ignored.
  Future<void> print() async {
    final image = rendered;
    if (image == null || phase == PrintPhase.printing) return;
    _set(PrintPhase.printing);
    final status = await printer.status();
    printerStatus = status;
    if (_disposed) return;
    if (!status.available) {
      _set(PrintPhase.unavailable);
      return;
    }
    try {
      await printer.print(image.png, settings: settings());
      _set(PrintPhase.printed);
    } on PrintFailure catch (e) {
      _set(PrintPhase.failed, err: e.message);
    } catch (_) {
      _set(PrintPhase.failed, err: Strings.active.t('m.pos.print.err.printer'));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    rendered?.dispose();
    super.dispose();
  }
}
