import 'package:cartboat/core/diagnostics/error_log.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('keeps at most 30 entries and persists them (no network involved)', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final log = ErrorLog.instance..clear();
    log.attach(prefs);

    for (var i = 0; i < 45; i++) {
      log.record(StateError('boom $i'), StackTrace.current);
    }
    expect(log.entries.length, ErrorLog.maxEntries);
    expect(log.entries.first['message'], contains('boom 15'), reason: 'oldest entries are dropped');
    expect(log.entries.last['message'], contains('boom 44'));
    expect(log.entries.last['type'], 'StateError');

    // a new run (new attach) reads the earlier entries back
    log.attach(prefs);
    expect(log.entries.length, ErrorLog.maxEntries);
    log.clear();
    expect(prefs.getString(ErrorLog.prefsKey), isNull);
  });

  test('long messages are truncated and the stack is short', () {
    final log = ErrorLog.instance..clear();
    log.record(Exception('x' * 5000), StackTrace.current);
    expect(log.entries.single['message']!.length, lessThanOrEqualTo(300));
    expect('\n'.allMatches(log.entries.single['stack']!).length, lessThan(6));
    log.clear();
  });

  test('installErrorHandlers captures framework and platform errors', () {
    final log = ErrorLog.instance..clear();
    final prevFlutter = FlutterError.onError;
    final prevPlatform = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = prevFlutter;
      PlatformDispatcher.instance.onError = prevPlatform;
      log.clear();
    });

    installErrorHandlers(log);
    FlutterError.onError!(FlutterErrorDetails(exception: ArgumentError('bad arg'), stack: StackTrace.current));
    final handled = PlatformDispatcher.instance.onError!(StateError('async boom'), StackTrace.current);

    expect(handled, isTrue, reason: 'a stray async error must not crash the process');
    expect(log.entries.map((e) => e['source']), ['flutter', 'platform']);
    expect(log.entries.map((e) => e['type']), ['ArgumentError', 'StateError']);
  });
}
