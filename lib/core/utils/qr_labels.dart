import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:barcode/barcode.dart';
import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart' show kFontFamily, kFontFallback;
import 'report_pdf.dart';

/// The links a QR code opens. Built here, the same way the web builds them.
String shopLink(String webBase, String slug) => '${_trim(webBase)}/$slug';
String productLink(String webBase, String productSlug, String variantId) =>
    '${_trim(webBase)}/product/$productSlug?v=$variantId';
String _trim(String s) => s.endsWith('/') ? s.substring(0, s.length - 1) : s;

final _qr = Barcode.qrCode(errorCorrectLevel: BarcodeQRCorrectionLevel.medium);

/// Draws the QR code of [data] as black squares in a [size]×[size] box at [at].
void paintQr(Canvas canvas, String data, Offset at, double size) {
  final black = Paint()..color = const Color(0xFF000000);
  for (final e in _qr.make(data, width: size, height: size, drawText: false)) {
    if (e is BarcodeBar && e.black) {
      // a hair wider so neighbouring squares do not show seams
      canvas.drawRect(Rect.fromLTWH(at.dx + e.left, at.dy + e.top, e.width + 0.1, e.height + 0.1), black);
    }
  }
}

/// A QR code as a widget (white quiet zone included).
class QrBox extends StatelessWidget {
  const QrBox({super.key, required this.data, this.size = 220, this.semanticLabel});
  final String data;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    image: true,
    child: Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.06),
      color: const Color(0xFFFFFFFF),
      child: CustomPaint(painter: _QrPainter(data)),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data);
  final String data;

  @override
  void paint(Canvas canvas, Size size) => paintQr(canvas, data, Offset.zero, size.shortestSide);

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}

/// One printed label: a product (variant) with its QR code.
class QrLabel {
  const QrLabel({required this.link, required this.name, this.detail = '', this.sku = '', this.price = ''});
  final String link;
  final String name;

  /// "Red / XL"
  final String detail;
  final String sku;

  /// Already formatted, e.g. "৳1,250".
  final String price;
}

// A4 in PDF points
const double _w = 595.28;
const double _h = 841.89;
const double _margin = 28;
const _ink = Color(0xFF0F1B24);
const _muted = Color(0xFF5B6770);
const _cut = Color(0xFFC9D1D7);

TextStyle _style(double size, {FontWeight weight = FontWeight.w400, Color color = _ink}) => TextStyle(
  fontFamily: kFontFamily,
  fontFamilyFallback: kFontFallback,
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: 1.25,
);

TextPainter _text(String s, TextStyle style, double width, {int? maxLines, TextAlign align = TextAlign.center}) =>
    TextPainter(
      text: TextSpan(text: s, style: style),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: maxLines == null ? null : '…',
    )..layout(maxWidth: width);

Future<Uint8List> _page(void Function(Canvas) draw) async {
  const scale = ReportPages.pixelRatio;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(scale)
    ..drawRect(const Rect.fromLTWH(0, 0, _w, _h), Paint()..color = const Color(0xFFFFFFFF));
  draw(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage((_w * scale).round(), (_h * scale).round());
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Labels four to a row on A4, with light cut lines between them.
Future<ReportPages> renderLabelPages(String title, List<QrLabel> labels) async {
  const cols = 4;
  const cellW = (_w - _margin * 2) / cols;
  const cellH = 188.0;
  final rows = ((_h - _margin * 2) / cellH).floor();
  final perPage = cols * rows;
  final pages = <Uint8List>[];
  for (var start = 0; start < labels.length || (start == 0 && labels.isEmpty); start += perPage) {
    final chunk = labels.skip(start).take(perPage).toList();
    pages.add(
      await _page((canvas) {
        final cut = Paint()
          ..color = _cut
          ..strokeWidth = 0.5
          ..style = PaintingStyle.stroke;
        for (var i = 0; i < chunk.length; i++) {
          final l = chunk[i];
          final x = _margin + (i % cols) * cellW;
          final y = _margin + (i ~/ cols) * cellH;
          canvas.drawRect(Rect.fromLTWH(x, y, cellW, cellH), cut);
          const qr = 96.0;
          paintQr(canvas, l.link, Offset(x + (cellW - qr) / 2, y + 10), qr);
          var ty = y + 10 + qr + 6;
          final inner = cellW - 14;
          for (final t in [
            _text(l.name, _style(8.5, weight: FontWeight.w700), inner, maxLines: 2),
            if (l.detail.isNotEmpty) _text(l.detail, _style(7.5, color: _muted), inner, maxLines: 1),
            if (l.sku.isNotEmpty)
              _text(Strings.active.t('f.sku', {'sku': l.sku}), _style(7, color: _muted), inner, maxLines: 1),
            if (l.price.isNotEmpty) _text(l.price, _style(10, weight: FontWeight.w800), inner, maxLines: 1),
          ]) {
            if (ty + t.height > y + cellH - 4) break;
            t.paint(canvas, Offset(x + 7 + (inner - t.width) / 2, ty));
            ty += t.height + 1;
          }
        }
      }),
    );
    if (labels.isEmpty) break;
  }
  return ReportPages(title: title, images: pages, width: _w, height: _h);
}

/// One A4 sheet for the counter or the door: shop name, a big QR code and the link.
Future<ReportPages> renderShopPoster({required String shopName, required String link, required String scanLine}) async {
  final page = await _page((canvas) {
    const inner = _w - _margin * 2;
    var y = 110.0;
    final name = _text(shopName, _style(30, weight: FontWeight.w800), inner, maxLines: 2);
    name.paint(canvas, Offset(_margin + (inner - name.width) / 2, y));
    y += name.height + 16;
    final scan = _text(scanLine, _style(15, color: _muted), inner, maxLines: 2);
    scan.paint(canvas, Offset(_margin + (inner - scan.width) / 2, y));
    y += scan.height + 34;
    const qr = 330.0;
    paintQr(canvas, link, Offset((_w - qr) / 2, y), qr);
    y += qr + 30;
    final url = _text(link, _style(13, weight: FontWeight.w600), inner, maxLines: 2);
    url.paint(canvas, Offset(_margin + (inner - url.width) / 2, y));
    final brand = _text('CartBoat', _style(10, color: _muted), inner);
    brand.paint(canvas, Offset(_margin + (inner - brand.width) / 2, _h - _margin - brand.height));
  });
  return ReportPages(title: shopName, images: [page], width: _w, height: _h);
}
