import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../theme/app_theme.dart' show kFontFamily, kFontFallback;

/// One piece of a PDF report, laid out top to bottom.
sealed class PdfBlock {
  const PdfBlock();
}

/// A section title.
class PdfHeading extends PdfBlock {
  const PdfHeading(this.text);
  final String text;
}

/// "Label ........ value", with an optional muted note after the value.
class PdfKeyValue extends PdfBlock {
  const PdfKeyValue(this.label, this.value, {this.note = '', this.strong = false});
  final String label;
  final String value;
  final String note;
  final bool strong;
}

/// A line of small print.
class PdfNote extends PdfBlock {
  const PdfNote(this.text);
  final String text;
}

/// Empty space.
class PdfGap extends PdfBlock {
  const PdfGap([this.height = 8]);
  final double height;
}

class PdfColumn {
  const PdfColumn(this.title, {this.flex = 1, this.numeric = false});
  final String title;
  final double flex;

  /// Right-aligned (amounts, counts).
  final bool numeric;
}

/// A table; its header repeats at the top of every page it runs onto.
class PdfTable extends PdfBlock {
  const PdfTable(this.columns, this.rows);
  final List<PdfColumn> columns;
  final List<List<String>> rows;
}

/// Lays [blocks] out on A4 pages and returns the PDF file.
///
/// The pages are drawn with Flutter's own text engine and placed in the PDF as pictures. The
/// PDF library cannot join Bangla letters (conjuncts and vowel signs come out broken); Flutter
/// can, with the phone's own Bangla font, so names and labels look the same as in the app.
Future<Uint8List> buildReportPdf({
  required String title,
  List<String> subtitle = const [],
  required List<PdfBlock> blocks,
  bool landscape = false,
  String footer = 'CartBoat',
  String Function(int page, int pages)? pageLabel,
}) async => pagesToPdf(
  await renderReportPages(
    title: title,
    subtitle: subtitle,
    blocks: blocks,
    landscape: landscape,
    footer: footer,
    pageLabel: pageLabel,
  ),
);

/// A report drawn as A4 pages: what the preview shows and the PDF is made of.
class ReportPages {
  const ReportPages({required this.title, required this.images, required this.width, required this.height});
  final String title;

  /// One PNG per page, [pixelRatio] pixels per PDF point.
  final List<Uint8List> images;

  /// Page size in PDF points (A4, portrait or landscape).
  final double width;
  final double height;

  static const double pixelRatio = _scale;
  bool get landscape => width > height;
}

Future<ReportPages> renderReportPages({
  required String title,
  List<String> subtitle = const [],
  required List<PdfBlock> blocks,
  bool landscape = false,
  String footer = 'CartBoat',
  String Function(int page, int pages)? pageLabel,
}) async {
  final format = landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
  final pages = _Layout(width: format.width, height: format.height, title: title, subtitle: subtitle).run(blocks);
  final images = <Uint8List>[];
  for (var i = 0; i < pages.length; i++) {
    final label = pageLabel?.call(i + 1, pages.length) ?? '${i + 1} / ${pages.length}';
    images.add(await _paint(pages[i], format.width, format.height, '$footer · $label'));
  }
  return ReportPages(title: title, images: images, width: format.width, height: format.height);
}

/// The PDF of already drawn [pages] (one full-page picture each).
Future<Uint8List> pagesToPdf(ReportPages pages) {
  final format = PdfPageFormat(pages.width, pages.height);
  final doc = pw.Document(title: pages.title, creator: 'CartBoat');
  for (final png in pages.images) {
    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill),
      ),
    );
  }
  return doc.save();
}

// ───────────────────────────────────────────── drawing

/// Pixels per PDF point: sharp when printed, still a small file.
const double _scale = 2;
const double _margin = 36;
const double _footerSpace = 22;

const _ink = Color(0xFF0F1B24);
const _muted = Color(0xFF5B6770);
const _rule = Color(0xFFD5DCE1);
const _band = Color(0xFFF2F5F7);
const _accent = Color(0xFF0B5CAD);

TextStyle _style(double size, {FontWeight weight = FontWeight.w400, Color color = _ink}) => TextStyle(
  fontFamily: kFontFamily,
  fontFamilyFallback: kFontFallback,
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: 1.3,
);

TextPainter _text(String text, TextStyle style, double maxWidth, {TextAlign align = TextAlign.left, int? maxLines}) =>
    TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: maxLines == null ? null : '…',
    )..layout(maxWidth: maxWidth);

/// Something to draw at a spot on a page (in points).
typedef _Op = void Function(Canvas canvas);

class _Layout {
  _Layout({required this.width, required this.height, required this.title, required this.subtitle});

  final double width;
  final double height;
  final String title;
  final List<String> subtitle;

  final pages = <List<_Op>>[];
  late List<_Op> _page;
  double _y = 0;

  double get _inner => width - _margin * 2;
  double get _bottom => height - _margin - _footerSpace;

  List<List<_Op>> run(List<PdfBlock> blocks) {
    _newPage();
    // title and subtitle on the first page only
    final t = _text(title, _style(18, weight: FontWeight.w700), _inner);
    _place(t, _margin, _y);
    _y += t.height + 4;
    for (final line in subtitle) {
      final s = _text(line, _style(9.5, color: _muted), _inner);
      _place(s, _margin, _y);
      _y += s.height;
    }
    _y += 6;
    final top = _y;
    _page.add(
      (c) => c.drawLine(
        Offset(_margin, top),
        Offset(width - _margin, top),
        Paint()
          ..color = _accent
          ..strokeWidth = 1.2,
      ),
    );
    _y += 12;

    for (final b in blocks) {
      switch (b) {
        case PdfGap(:final height):
          _y += height;
        case PdfHeading(:final text):
          final h = _text(text, _style(12.5, weight: FontWeight.w700, color: _accent), _inner);
          // keep a heading with at least a couple of lines under it
          _ensure(h.height + 40);
          _y += 4;
          _place(h, _margin, _y);
          _y += h.height + 4;
        case PdfNote(:final text):
          final n = _text(text, _style(8.5, color: _muted), _inner);
          _ensure(n.height);
          _place(n, _margin, _y);
          _y += n.height + 2;
        case PdfKeyValue():
          _keyValue(b);
        case PdfTable():
          _table(b);
      }
    }
    return pages;
  }

  void _newPage() {
    _page = [];
    pages.add(_page);
    _y = _margin;
  }

  /// Starts a new page unless [h] more points still fit.
  void _ensure(double h) {
    if (_y + h > _bottom && _y > _margin + 1) _newPage();
  }

  void _place(TextPainter p, double x, double y) => _page.add((c) => p.paint(c, Offset(x, y)));

  void _keyValue(PdfKeyValue kv) {
    final weight = kv.strong ? FontWeight.w700 : FontWeight.w400;
    final valueW = _inner * 0.32;
    final noteW = kv.note.isEmpty ? 0.0 : _inner * 0.22;
    final labelW = _inner - valueW - noteW - 12;
    final l = _text(kv.label, _style(10, weight: weight), labelW);
    final v = _text(
      kv.value,
      _style(10, weight: kv.strong ? FontWeight.w700 : FontWeight.w600),
      valueW,
      align: TextAlign.right,
    );
    final n = kv.note.isEmpty ? null : _text(kv.note, _style(9, color: _muted), noteW - 8);
    final h = [l.height, v.height, n?.height ?? 0].reduce((a, b) => a > b ? a : b) + 5;
    _ensure(h);
    final y = _y;
    _place(l, _margin, y);
    final vx = _margin + labelW + 12;
    _page.add((c) => v.paint(c, Offset(vx + valueW - v.width, y)));
    if (n != null) _place(n, vx + valueW + 8, y + 1);
    final line = y + h - 2;
    _page.add(
      (c) => c.drawLine(
        Offset(_margin, line),
        Offset(width - _margin, line),
        Paint()
          ..color = _band
          ..strokeWidth = 0.8,
      ),
    );
    _y += h;
  }

  void _table(PdfTable t) {
    const pad = 4.0;
    final total = t.columns.fold<double>(0, (a, c) => a + c.flex);
    final widths = [for (final c in t.columns) _inner * c.flex / total];
    final lefts = <double>[];
    var x = _margin;
    for (final w in widths) {
      lefts.add(x);
      x += w;
    }

    List<TextPainter> cells(List<String> values, TextStyle style, {int? maxLines}) => [
      for (var i = 0; i < t.columns.length; i++)
        _text(
          i < values.length ? values[i] : '',
          style,
          widths[i] - pad * 2,
          align: t.columns[i].numeric ? TextAlign.right : TextAlign.left,
          maxLines: maxLines,
        ),
    ];
    double rowHeight(List<TextPainter> ps) => ps.fold<double>(0, (a, p) => p.height > a ? p.height : a) + pad * 2;

    void drawRow(List<TextPainter> ps, double h, {Color? fill, bool header = false}) {
      final y = _y;
      if (fill != null) {
        _page.add((c) => c.drawRect(Rect.fromLTWH(_margin, y, _inner, h), Paint()..color = fill));
      }
      for (var i = 0; i < ps.length; i++) {
        final p = ps[i];
        final cx = t.columns[i].numeric ? lefts[i] + widths[i] - pad - p.width : lefts[i] + pad;
        _page.add((c) => p.paint(c, Offset(cx, y + pad)));
      }
      final ly = y + h;
      _page.add(
        (c) => c.drawLine(
          Offset(_margin, ly),
          Offset(width - _margin, ly),
          Paint()
            ..color = header ? _ink : _rule
            ..strokeWidth = header ? 0.9 : 0.5,
        ),
      );
      _y += h;
    }

    final headerStyle = _style(8.5, weight: FontWeight.w700);
    final head = cells([for (final c in t.columns) c.title], headerStyle);
    final headH = rowHeight(head);
    void header() =>
        drawRow(cells([for (final c in t.columns) c.title], headerStyle), headH, fill: _band, header: true);

    // the header and the first row stay together
    final first = t.rows.isEmpty ? null : cells(t.rows.first, _style(8.5), maxLines: 3);
    _ensure(headH + (first == null ? 0 : rowHeight(first)));
    header();
    for (var r = 0; r < t.rows.length; r++) {
      final ps = r == 0 ? first! : cells(t.rows[r], _style(8.5), maxLines: 3);
      final h = rowHeight(ps);
      if (_y + h > _bottom) {
        _newPage();
        header();
      }
      drawRow(ps, h);
    }
    _y += 6;
  }
}

Future<Uint8List> _paint(List<_Op> ops, double width, double height, String footer) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(_scale)
    ..drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = const Color(0xFFFFFFFF));
  for (final op in ops) {
    op(canvas);
  }
  final f = _text(footer, _style(8, color: _muted), width - _margin * 2, align: TextAlign.center);
  f.paint(canvas, Offset(_margin + (width - _margin * 2 - f.width) / 2, height - _margin + 6));
  final picture = recorder.endRecording();
  final image = await picture.toImage((width * _scale).round(), (height * _scale).round());
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
