import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a [Uri] in another app (dialer, WhatsApp, messages). Returns false when nothing could
/// handle it. Injected so tests never touch the platform.
typedef UriOpener = Future<bool> Function(Uri uri);

Future<bool> _platformOpen(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Digits of a phone number as international numbers are written for WhatsApp / `tel:` links
/// (no `+`), or null when the text cannot be a phone number.
///
/// Bangladeshi numbers are written many ways: `01711000111`, `+8801711000111`, `8801711000111`,
/// `01711-000 111`, `00880 1711 000111`, or without the leading zero (`1711000111`). They all
/// become `8801711000111`. Other countries' numbers keep their own digits.
String? normalizePhone(String? raw) {
  if (raw == null) return null;
  var d = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) d = d.substring(2); // 00880... dialed from abroad
  if (d.startsWith('880') && d.length == 13) return d;
  if (d.startsWith('0') && d.length == 11) return '880${d.substring(1)}';
  if (d.length == 10 && d.startsWith('1')) return '880$d';
  // some other country's number: trust it when it has a plausible length
  if (d.length >= 8 && d.length <= 15 && !d.startsWith('0')) return d;
  return null;
}

/// `key=value` with the value percent-encoded (a space is `%20`, which every messaging app reads;
/// the form-style `+` would show up as a plus sign).
String? _query(String key, String? value) =>
    value == null || value.isEmpty ? null : '$key=${Uri.encodeComponent(value)}';

/// Calls, WhatsApps and texts a customer. Every method says whether an app took over, so the
/// screen can show a friendly message when it did not (no dialer on a tablet, no WhatsApp...).
class PhoneLauncher {
  const PhoneLauncher({UriOpener? open}) : _open = open ?? _platformOpen;
  final UriOpener _open;

  static Uri? callUri(String? phone) {
    final n = normalizePhone(phone);
    return n == null ? null : Uri(scheme: 'tel', path: '+$n');
  }

  static Uri? smsUri(String? phone, {String? body}) {
    final n = normalizePhone(phone);
    if (n == null) return null;
    return Uri(scheme: 'sms', path: '+$n', query: _query('body', body));
  }

  static Uri? whatsAppUri(String? phone, {String? text}) {
    final n = normalizePhone(phone);
    if (n == null) return null;
    return Uri(scheme: 'https', host: 'wa.me', path: '/$n', query: _query('text', text));
  }

  Future<bool> call(String? phone) => _go(callUri(phone));
  Future<bool> whatsApp(String? phone, {String? text}) => _go(whatsAppUri(phone, text: text));
  Future<bool> sms(String? phone, {String? body}) => _go(smsUri(phone, body: body));

  Future<bool> _go(Uri? uri) async {
    if (uri == null) return false;
    try {
      return await _open(uri);
    } catch (_) {
      return false;
    }
  }
}

final phoneLauncherProvider = Provider<PhoneLauncher>((ref) => const PhoneLauncher());
