import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sunmi_printer_plus/sunmi_printer_plus.dart';

import '../l10n/strings.dart';
import 'printer_settings.dart';

/// What the app knows about the printer right now.
class PrinterStatus {
  const PrinterStatus({required this.available, this.detail, this.warning = false});

  /// A printer answered. Without one the receipt is only shown on screen (and can be emailed).
  final bool available;

  /// The printer's own words ("READY"...), when it gave any.
  final String? detail;

  /// The printer is there but reports a problem (no paper, cover open, overheated).
  final bool warning;

  static const none = PrinterStatus(available: false);
}

/// Printing failed; [message] is already worded for the cashier.
class PrintFailure implements Exception {
  const PrintFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Sends a rendered receipt to a thermal printer.
abstract class ReceiptPrinter {
  /// Asks the printer for its state. Never throws.
  Future<PrinterStatus> status();

  /// Prints [png] ([PrinterSettings.copies] times). Throws [PrintFailure].
  Future<void> print(Uint8List png, {required PrinterSettings settings});
}

/// Sunmi Android POS terminals (V1/V2/V2 Pro/P2/T2/T2s/V3...) through Sunmi's PrinterX service.
/// The receipt is printed as one picture, so Bangla, the layout and what the animation showed
/// are exactly what comes out of the machine.
class SunmiReceiptPrinter implements ReceiptPrinter {
  static final _problem = RegExp('ERR|OFFLINE|OUT_OF|NO_PAPER|COVER|OVERHEAT|OPEN|BUSY|FAULT', caseSensitive: false);
  bool _rebound = false;

  @override
  Future<PrinterStatus> status() async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final raw = (await SunmiConfig.getStatus())?.trim();
        if (raw == null || raw.isEmpty || raw == 'null') return PrinterStatus.none;
        return PrinterStatus(available: true, detail: raw, warning: _problem.hasMatch(raw));
      } catch (_) {
        // The printer service binds a moment after launch (or was killed): bind again once.
        if (_rebound) return PrinterStatus.none;
        _rebound = true;
        try {
          await SunmiPrinterPlus().rebindPrinter();
          await Future<void>.delayed(const Duration(milliseconds: 400));
        } catch (_) {
          return PrinterStatus.none;
        }
      }
    }
    return PrinterStatus.none;
  }

  @override
  Future<void> print(Uint8List png, {required PrinterSettings settings}) async {
    try {
      for (var i = 0; i < settings.copies; i++) {
        final result = await SunmiPrinter.printImage(png, align: SunmiPrintAlign.CENTER);
        if (result != null && result != 'ok') throw PrintFailure(Strings.active.t('m.pos.print.err.printer'));
        await SunmiPrinter.lineWrap(settings.paperMm >= 80 ? 4 : 3);
      }
    } on PrintFailure {
      rethrow;
    } catch (_) {
      throw PrintFailure(Strings.active.t('m.pos.print.err.printer'));
    }
  }
}

/// Phones and tablets without a thermal printer: nothing to print to.
class NoopReceiptPrinter implements ReceiptPrinter {
  const NoopReceiptPrinter();

  @override
  Future<PrinterStatus> status() async => PrinterStatus.none;

  @override
  Future<void> print(Uint8List png, {required PrinterSettings settings}) async {
    throw PrintFailure(Strings.active.t('m.pos.print.err.none'));
  }
}

/// The printer of this device. Tests override it with a fake.
final receiptPrinterProvider = Provider<ReceiptPrinter>((ref) {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) return SunmiReceiptPrinter();
  return const NoopReceiptPrinter();
});
