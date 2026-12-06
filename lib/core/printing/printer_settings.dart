import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/prefs.dart';

/// How receipts are printed on this device. Kept per device, not per account.
class PrinterSettings {
  const PrinterSettings({
    this.paperMm = 58,
    this.autoPrint = true,
    this.copies = 1,
    this.footer = '',
    this.showShopContact = true,
  });

  /// Roll width: 58 (most Sunmi handhelds, V2 / V2 Pro / P2) or 80 (desktop T2 / T2s / V3 Mix).
  final int paperMm;

  /// Print as soon as a sale is rung up.
  final bool autoPrint;
  final int copies;

  /// Line printed under "thank you"; empty = nothing extra.
  final String footer;

  /// Print the shop address and phone under the shop name.
  final bool showShopContact;

  /// Printable width in dots (203 dpi): 384 for a 58 mm roll, 576 for 80 mm.
  int get dots => paperMm >= 80 ? 576 : 384;

  PrinterSettings copyWith({int? paperMm, bool? autoPrint, int? copies, String? footer, bool? showShopContact}) =>
      PrinterSettings(
        paperMm: paperMm ?? this.paperMm,
        autoPrint: autoPrint ?? this.autoPrint,
        copies: copies ?? this.copies,
        footer: footer ?? this.footer,
        showShopContact: showShopContact ?? this.showShopContact,
      );
}

abstract final class PrinterPrefKeys {
  static const paper = 'cb_printer_paper_mm';
  static const autoPrint = 'cb_printer_auto';
  static const copies = 'cb_printer_copies';
  static const footer = 'cb_printer_footer';
  static const contact = 'cb_printer_contact';
}

class PrinterSettingsNotifier extends Notifier<PrinterSettings> {
  @override
  PrinterSettings build() {
    final prefs = ref.read(prefsProvider);
    final paper = prefs.getInt(PrinterPrefKeys.paper);
    return PrinterSettings(
      paperMm: paper == 80 ? 80 : 58,
      autoPrint: prefs.getBool(PrinterPrefKeys.autoPrint) ?? true,
      copies: (prefs.getInt(PrinterPrefKeys.copies) ?? 1).clamp(1, 3),
      footer: prefs.getString(PrinterPrefKeys.footer) ?? '',
      showShopContact: prefs.getBool(PrinterPrefKeys.contact) ?? true,
    );
  }

  Future<void> setPaper(int mm) async {
    state = state.copyWith(paperMm: mm >= 80 ? 80 : 58);
    await ref.read(prefsProvider).setInt(PrinterPrefKeys.paper, state.paperMm);
  }

  Future<void> setAutoPrint(bool value) async {
    state = state.copyWith(autoPrint: value);
    await ref.read(prefsProvider).setBool(PrinterPrefKeys.autoPrint, value);
  }

  Future<void> setCopies(int value) async {
    state = state.copyWith(copies: value.clamp(1, 3));
    await ref.read(prefsProvider).setInt(PrinterPrefKeys.copies, state.copies);
  }

  Future<void> setFooter(String value) async {
    state = state.copyWith(footer: value);
    await ref.read(prefsProvider).setString(PrinterPrefKeys.footer, state.footer);
  }

  Future<void> setShowShopContact(bool value) async {
    state = state.copyWith(showShopContact: value);
    await ref.read(prefsProvider).setBool(PrinterPrefKeys.contact, value);
  }
}

final printerSettingsProvider = NotifierProvider<PrinterSettingsNotifier, PrinterSettings>(
  PrinterSettingsNotifier.new,
);
