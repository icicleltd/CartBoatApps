import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A small on-device ring buffer of the app's own uncaught errors. NOTHING is
/// sent anywhere: it exists so a crash that a tester or support person reports
/// can be read back (and so unhandled errors are never silently swallowed).
///
/// Only the error type, a short message and the first stack lines are kept, and
/// never request bodies, tokens or personal data.
class ErrorLog {
  ErrorLog._();

  static final ErrorLog instance = ErrorLog._();

  static const maxEntries = 30;
  static const prefsKey = 'cb_error_log';
  static const _maxMessage = 300;
  static const _maxStackLines = 6;

  final List<Map<String, String>> _entries = [];
  SharedPreferences? _prefs;

  List<Map<String, String>> get entries => List.unmodifiable(_entries);

  /// Loads earlier entries (from a previous run) and starts persisting new ones.
  void attach(SharedPreferences prefs) {
    _prefs = prefs;
    try {
      final raw = prefs.getString(prefsKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      _entries
        ..clear()
        ..addAll(decoded.whereType<Map>().map((e) => e.map((k, v) => MapEntry('$k', '$v'))).take(maxEntries));
    } catch (_) {
      // a corrupt log must never stop the app from starting
    }
  }

  void record(Object error, StackTrace? stack, {String source = 'app'}) {
    final message = error.toString();
    final lines = (stack?.toString() ?? '').split('\n').where((l) => l.trim().isNotEmpty).take(_maxStackLines);
    _entries.add({
      'at': DateTime.now().toUtc().toIso8601String(),
      'source': source,
      'type': error.runtimeType.toString(),
      'message': message.length > _maxMessage ? message.substring(0, _maxMessage) : message,
      'stack': lines.join('\n'),
    });
    while (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
    final prefs = _prefs;
    if (prefs != null) prefs.setString(prefsKey, jsonEncode(_entries));
    if (kDebugMode) debugPrint('[error:$source] $message');
  }

  void clear() {
    _entries.clear();
    _prefs?.remove(prefsKey);
  }
}

/// Routes framework errors and uncaught async errors into [ErrorLog]. In debug
/// builds the framework's own red-screen / console output is kept.
void installErrorHandlers([ErrorLog? log]) {
  final target = log ?? ErrorLog.instance;
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    target.record(details.exception, details.stack, source: 'flutter');
    if (kDebugMode) {
      (previous ?? FlutterError.presentError)(details);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    target.record(error, stack, source: 'platform');
    return true; // handled: do not crash the process for a stray async error
  };
}
