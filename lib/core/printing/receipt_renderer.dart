import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart' show kFontFallback;
import '../utils/formatters.dart';
import '../../data/models/sale.dart';

/// Everything printed on a receipt that is not part of the sale itself.
class ReceiptShopInfo {
  const ReceiptShopInfo({required this.name, this.address, this.phone});

  final String name;
  final String? address;
  final String? phone;
}

/// A sale plus the shop header and printer options: the input of [ReceiptRenderer].
class ReceiptDocument {
  const ReceiptDocument({required this.sale, required this.shop, this.footer = '', this.showShopContact = true});

  final SaleReceipt sale;
  final ReceiptShopInfo shop;
  final String footer;
  final bool showShopContact;
}

/// A receipt drawn as a picture: [png] goes to the printer, [image] is what the print
/// animation shows. Call [dispose] when the picture is no longer needed.
class RenderedReceipt {
  RenderedReceipt({required this.image, required this.png});

  final ui.Image image;
  final Uint8List png;

  int get width => image.width;
  int get height => image.height;

  void dispose() => image.dispose();
}

/// Draws a receipt with `dart:ui` only (no widget tree), at the printable width of the roll:
/// 384 dots for 58 mm, 576 for 80 mm. Black on white with no greys, so the thermal dithering
/// stays crisp. Every word comes from the l10n tables (there is no BuildContext here) and
/// Bangla falls back to the system Bengali font.
abstract final class ReceiptRenderer {
  static const _ink = Color(0xFF000000);
  static const _paper = Color(0xFFFFFFFF);
  static const _pad = 10.0;

  static TextStyle _style(double size, {bool bold = false}) => TextStyle(
    color: _ink,
    fontFamily: 'PlusJakartaSans',
    fontFamilyFallback: kFontFallback,
    fontSize: size,
    fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
    height: 1.3,
  );

  static String _t(String key, [Map<String, Object?>? args]) => Strings.active.t('m.pos.rc.$key', args);

  static String _method(String? m) => switch (m) {
    'credit' => _t('credit'),
    'cash_on_delivery' => _t('cod'),
    _ => _t('cash'),
  };

  /// Renders [doc] [width] dots wide. Needs the real Flutter engine (use `tester.runAsync` in tests).
  static Future<RenderedReceipt> render(ReceiptDocument doc, {int width = 384}) async {
    final w = width.toDouble();
    final inner = w - _pad * 2;
    final rows = <_Row>[];
    final sale = doc.sale;
    final shop = doc.shop;

    rows.add(_TextRow(_tp(shop.name, _style(30, bold: true), inner, TextAlign.center, maxLines: 3)));
    if (doc.showShopContact) {
      for (final line in [shop.address, shop.phone]) {
        if (line != null && line.trim().isNotEmpty) {
          rows.add(_TextRow(_tp(line.trim(), _style(20), inner, TextAlign.center, maxLines: 3)));
        }
      }
    }
    rows.add(const _Gap(8));
    rows.add(const _Rule(dashed: true));
    rows.add(_Pair(_t('invoice'), sale.code, inner, _style(20), _style(20, bold: true)));
    rows.add(_Pair(_t('date'), dateTime(sale.date), inner, _style(20), _style(20)));
    final who = [sale.customerName, sale.customerPhone].where((e) => e != null && e.isNotEmpty).join('  ');
    if (who.isNotEmpty) rows.add(_Pair(_t('customer'), who, inner, _style(20), _style(20)));
    rows.add(const _Rule(dashed: true));
    rows.add(_Pair(_t('item'), _t('amount'), inner, _style(19, bold: true), _style(19, bold: true)));
    rows.add(const _Gap(4));

    for (final l in sale.lines) {
      rows.add(_TextRow(_tp(l.name, _style(22, bold: true), inner, TextAlign.left, maxLines: 3)));
      if (l.variantLabel.isNotEmpty) {
        rows.add(_TextRow(_tp(l.variantLabel, _style(19), inner, TextAlign.left, maxLines: 2)));
      }
      rows.add(_Pair('${l.quantity} × ${money(l.unitPrice)}', money(l.unitPrice * l.quantity), inner, _style(21), _style(21)));
      if (l.discountAmount > 0) {
        rows.add(_Pair(_t('lineDiscount'), '-${money(l.discountAmount)}', inner, _style(19), _style(19)));
      }
      rows.add(const _Gap(6));
    }

    rows.add(const _Rule(dashed: true));
    rows.add(_Pair(_t('subtotal'), money(sale.grossAmount), inner, _style(21), _style(21)));
    final itemDiscount = (sale.discountTotal - sale.posDiscountAmount).clamp(0, double.infinity);
    if (itemDiscount > 0) {
      rows.add(_Pair(_t('itemDiscount'), '-${money(itemDiscount)}', inner, _style(21), _style(21)));
    }
    if (sale.posDiscountAmount > 0) {
      final label = sale.posDiscountType == 'percentage'
          ? _t('discountPct', {'p': _pct(sale.posDiscountValue)})
          : _t('discount');
      rows.add(_Pair(label, '-${money(sale.posDiscountAmount)}', inner, _style(21), _style(21)));
    }
    rows.add(const _Gap(4));
    rows.add(_Pair(_t('total'), money(sale.netAmount), inner, _style(28, bold: true), _style(28, bold: true)));
    rows.add(const _Gap(4));
    if (sale.hasPaymentDetails) {
      rows.add(_Pair(_t('method'), _method(sale.paymentMethod), inner, _style(20), _style(20)));
      rows.add(_Pair(_t('paid'), money(sale.paidAmount ?? 0), inner, _style(21), _style(21)));
      if ((sale.changeAmount ?? 0) > 0) {
        rows.add(_Pair(_t('change'), money(sale.changeAmount!), inner, _style(21, bold: true), _style(21, bold: true)));
      }
      if ((sale.dueAmount ?? 0) > 0) {
        rows.add(_Pair(_t('due'), money(sale.dueAmount!), inner, _style(24, bold: true), _style(24, bold: true)));
      }
    }
    if (sale.note != null && sale.note!.trim().isNotEmpty) {
      rows.add(const _Gap(6));
      rows.add(_TextRow(_tp('${_t('note')}: ${sale.note!.trim()}', _style(19), inner, TextAlign.left, maxLines: 4)));
    }
    rows.add(const _Gap(6));
    rows.add(const _Rule(dashed: true));
    rows.add(const _Gap(6));
    rows.add(_TextRow(_tp(_t('thanks'), _style(22, bold: true), inner, TextAlign.center, maxLines: 3)));
    if (doc.footer.trim().isNotEmpty) {
      rows.add(_TextRow(_tp(doc.footer.trim(), _style(19), inner, TextAlign.center, maxLines: 4)));
    }
    rows.add(const _Gap(6));
    rows.add(_TextRow(_tp(_t('powered'), _style(16), inner, TextAlign.center, maxLines: 1)));
    rows.add(const _Gap(18));

    final height = rows.fold<double>(_pad, (a, r) => a + r.height) + _pad;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, height));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, height), Paint()..color = _paper);
    var y = _pad;
    for (final r in rows) {
      r.paint(canvas, _pad, y, inner);
      y += r.height;
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height.ceil());
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return RenderedReceipt(image: image, png: data!.buffer.asUint8List());
  }

  static String _pct(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);

  static TextPainter _tp(String text, TextStyle style, double maxWidth, TextAlign align, {int? maxLines}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: maxLines == null ? null : '…',
    )..layout(minWidth: align == TextAlign.center ? maxWidth : 0, maxWidth: maxWidth);
    return painter;
  }
}

abstract class _Row {
  const _Row();
  double get height;
  void paint(Canvas canvas, double x, double y, double width);
}

class _Gap extends _Row {
  const _Gap(this.h);
  final double h;
  @override
  double get height => h;
  @override
  void paint(Canvas canvas, double x, double y, double width) {}
}

class _TextRow extends _Row {
  const _TextRow(this.painter);
  final TextPainter painter;
  @override
  double get height => painter.height + 2;
  @override
  void paint(Canvas canvas, double x, double y, double width) => painter.paint(canvas, Offset(x, y));
}

class _Rule extends _Row {
  const _Rule({this.dashed = false});
  final bool dashed;
  @override
  double get height => 14;
  @override
  void paint(Canvas canvas, double x, double y, double width) {
    final paint = Paint()
      ..color = ReceiptRenderer._ink
      ..strokeWidth = 2;
    final cy = y + 7;
    if (!dashed) {
      canvas.drawLine(Offset(x, cy), Offset(x + width, cy), paint);
      return;
    }
    for (var dx = 0.0; dx < width; dx += 12) {
      canvas.drawLine(Offset(x + dx, cy), Offset(x + (dx + 7).clamp(0, width), cy), paint);
    }
  }
}

/// "label ........ value": the value keeps its width, the label wraps in what is left.
class _Pair extends _Row {
  _Pair(String left, String right, double width, TextStyle leftStyle, TextStyle rightStyle) {
    r = ReceiptRenderer._tp(right, rightStyle, width * 0.62, TextAlign.right, maxLines: 2);
    final room = (width - r.width - 8).clamp(40.0, width);
    l = ReceiptRenderer._tp(left, leftStyle, room, TextAlign.left, maxLines: 3);
  }

  late final TextPainter l;
  late final TextPainter r;

  @override
  double get height => (l.height > r.height ? l.height : r.height) + 2;

  @override
  void paint(Canvas canvas, double x, double y, double width) {
    l.paint(canvas, Offset(x, y));
    r.paint(canvas, Offset(x + width - r.width, y));
  }
}
