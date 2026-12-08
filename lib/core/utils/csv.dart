import 'dart:convert';
import 'dart:typed_data';

/// One CSV cell. Numbers are written plainly; text is quoted when it has to be, and text that
/// a spreadsheet would run as a formula (`=`, `+`, `-`, `@` first) gets a leading `'`.
String csvCell(Object? value) {
  if (value == null) return '';
  if (value is int) return '$value';
  if (value is num) {
    final rounded = (value * 100).round() / 100;
    return rounded == rounded.roundToDouble() ? rounded.toInt().toString() : rounded.toStringAsFixed(2);
  }
  var s = value.toString();
  if (s.isNotEmpty && '=+-@\t\r'.contains(s[0])) s = "'$s";
  if (s.contains(RegExp(r'[",\r\n]'))) s = '"${s.replaceAll('"', '""')}"';
  return s;
}

/// Rows to CSV text (CRLF line ends, as Excel writes them).
String toCsv(List<List<Object?>> rows) => '${rows.map((r) => r.map(csvCell).join(',')).join('\r\n')}\r\n';

/// UTF-8 with a byte-order mark, so Excel shows Bangla correctly.
Uint8List csvBytes(List<List<Object?>> rows) => Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(toCsv(rows))]);
