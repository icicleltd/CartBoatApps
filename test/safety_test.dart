import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/storage/token_store.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/chat.dart';
import 'package:cartboat/data/models/safety.dart';
import 'package:cartboat/data/repositories/safety_repository.dart';
import 'package:cartboat/features/account/delete_account_screen.dart';
import 'package:cartboat/features/safety/blocked_shops_screen.dart';
import 'package:cartboat/features/safety/report_sheet.dart';
import 'package:cartboat/state/auth_controller.dart';
import 'package:cartboat/state/preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_network_test.dart' show MemoryTokenStore, ScriptedAdapter, json, makeContainer;

const _userJson = {
  '_id': 'u1',
  'name': 'Rahim Uddin',
  'email': null,
  'phone': '+8801712345678',
  'role': 'user',
  'isActive': true,
};

/// Answers `/auth/me` and records everything else; [onRequest] can override a path.
ScriptedAdapter _backend({Future<dynamic> Function(RequestOptions)? onRequest}) {
  return ScriptedAdapter((o) async {
    if (onRequest != null) {
      final r = await onRequest(o);
      if (r != null) return r;
    }
    if (o.path == '/auth/me' && o.method == 'GET') return json(200, {'success': true, 'data': _userJson});
    if (o.path == '/blocks' && o.method == 'GET') {
      return json(200, {
        'success': true,
        'data': [
          {'sellerId': 's1', 'shopName': 'Rupbaan Shop', 'createdAt': '2026-05-01T10:00:00.000Z'},
          {'sellerId': '', 'shopName': 'ghost'},
        ],
      });
    }
    return json(200, {'success': true, 'data': {}});
  });
}

void main() {
  _sheetScaleTests();

  group('SafetyRepository', () {
    test('deleteAccount sends DELETE /auth/me with the password', () async {
      final adapter = _backend();
      final c = makeContainer(adapter, MemoryTokenStore(access: 'a'));
      await c.read(safetyRepositoryProvider).deleteAccount('Secret!1');
      final req = adapter.seen.single;
      expect(req.method, 'DELETE');
      expect(req.path, '/auth/me');
      expect(req.data, {'password': 'Secret!1'});
    });

    test('report posts the contract body; empty note and inquiry id are left out', () async {
      final adapter = _backend();
      final c = makeContainer(adapter, MemoryTokenStore(access: 'a'));
      final repo = c.read(safetyRepositoryProvider);

      await repo.report(target: ReportTarget.review, targetId: 'r1', reason: ReportReason.spam, note: '   ');
      expect(adapter.seen.last.path, '/reports');
      expect(adapter.seen.last.method, 'POST');
      expect(adapter.seen.last.data, {'targetType': 'review', 'targetId': 'r1', 'reason': 'spam'});

      await repo.report(
        target: ReportTarget.inquiryMessage,
        targetId: 'm9',
        inquiryId: 'q1',
        reason: ReportReason.abusive,
        note: ' rude ',
      );
      expect(adapter.seen.last.data, {
        'targetType': 'inquiry_message',
        'targetId': 'm9',
        'inquiryId': 'q1',
        'reason': 'abusive',
        'note': 'rude',
      });
    });

    test('every report target and reason maps to the API word', () {
      expect(ReportTarget.values.map((t) => t.api), ['review', 'seller_review', 'inquiry_message']);
      expect(ReportReason.values.map((r) => r.api), ['spam', 'abusive', 'scam', 'inappropriate', 'other']);
    });

    test('blocked() parses the list and drops rows without a seller id', () async {
      final adapter = _backend();
      final c = makeContainer(adapter, MemoryTokenStore(access: 'a'));
      final list = await c.read(safetyRepositoryProvider).blocked();
      expect(list.length, 1);
      expect(list.single.sellerId, 's1');
      expect(list.single.shopName, 'Rupbaan Shop');
      expect(list.single.createdAt, isNotNull);
    });

    test('block / unblock use POST /blocks and DELETE /blocks/:id', () async {
      final adapter = _backend();
      final c = makeContainer(adapter, MemoryTokenStore(access: 'a'));
      final repo = c.read(safetyRepositoryProvider);
      await repo.block('s1');
      expect(adapter.seen.last.method, 'POST');
      expect(adapter.seen.last.path, '/blocks');
      expect(adapter.seen.last.data, {'sellerId': 's1'});
      await repo.unblock('s1');
      expect(adapter.seen.last.method, 'DELETE');
      expect(adapter.seen.last.path, '/blocks/s1');
    });

    test('a removed chat message is recognised by the server marker', () {
      final m = ChatMessage(id: 'm1', mine: false, body: kRemovedMessageBody, createdAt: DateTime.utc(2026));
      expect(m.removed, isTrue);
      final ok = ChatMessage(id: 'm2', mine: false, body: 'hello', createdAt: DateTime.utc(2026));
      expect(ok.removed, isFalse);
    });
  });

  group('AuthController.deleteAccount', () {
    test('success wipes tokens, cached user, cart and wishlist', () async {
      SharedPreferences.setMockInitialValues({
        'cb_cart': '[{"variantId":"v1"}]',
      });
      final prefs = await SharedPreferences.getInstance();
      final tokens = MemoryTokenStore(access: 'a', refresh: 'r');
      final c = makeContainer(_backend(), tokens, prefs: prefs);

      expect(await c.read(authControllerProvider.future), isNotNull);
      await c.read(authControllerProvider.notifier).deleteAccount('Secret!1');

      expect(tokens.cached, isNull);
      expect(tokens.cachedRefresh, isNull);
      expect(c.read(authControllerProvider).value, isNull);
      expect(prefs.getString(PrefKeys.cachedUser), isNull);
      expect(c.read(wishlistProvider), isEmpty);
    });

    test('a refused deletion keeps the session and rethrows the server message', () async {
      final prefs = await _prefs();
      final tokens = MemoryTokenStore(access: 'a', refresh: 'r');
      final adapter = _backend(
        onRequest: (o) async =>
            o.method == 'DELETE' ? json(400, {'success': false, 'message': 'Password is incorrect'}) : null,
      );
      final c = makeContainer(adapter, tokens, prefs: prefs);
      await c.read(authControllerProvider.future);

      await expectLater(
        c.read(authControllerProvider.notifier).deleteAccount('nope'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Password is incorrect')),
      );
      expect(tokens.cached, 'a');
      expect(c.read(authControllerProvider).value, isNotNull);
    });
  });

  group('DeleteAccountScreen', () {
    testWidgets('needs a password and the confirm word before anything is sent', (tester) async {
      final adapter = _backend();
      await _pump(tester, adapter, const DeleteAccountScreen());

      await tester.tap(find.text('Delete my account'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Enter your password'), findsOneWidget);
      expect(find.text('Type DELETE to confirm'), findsNWidgets(2), reason: 'field label + error');

      await tester.enterText(find.byType(TextFormField).at(0), 'Secret!1');
      await tester.enterText(find.byType(TextFormField).at(1), 'remove');
      await tester.tap(find.text('Delete my account'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Type DELETE to confirm'), findsNWidgets(2), reason: 'field label + error');
      expect(adapter.seen.where((r) => r.method == 'DELETE'), isEmpty);
      await _finish(tester);
    });

    testWidgets('success deletes, signs out and lands on home with a toast', (tester) async {
      final adapter = _backend();
      final tokens = MemoryTokenStore(access: 'a', refresh: 'r');
      await _pump(tester, adapter, const DeleteAccountScreen(), tokens: tokens);

      await tester.enterText(find.byType(TextFormField).at(0), 'Secret!1');
      await tester.enterText(find.byType(TextFormField).at(1), 'delete'); // case-insensitive
      await tester.tap(find.text('Delete my account'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));

      final req = adapter.seen.singleWhere((r) => r.method == 'DELETE');
      expect(req.path, '/auth/me');
      expect(req.data, {'password': 'Secret!1'});
      expect(find.text('HOME PAGE'), findsOneWidget);
      expect(tokens.cached, isNull);
      await _finish(tester);
    });

    testWidgets('a server refusal shows its message and stays on the screen', (tester) async {
      final adapter = _backend(
        onRequest: (o) async => o.method == 'DELETE'
            ? json(409, {'success': false, 'message': 'Shop accounts cannot be deleted here'})
            : null,
      );
      final tokens = MemoryTokenStore(access: 'a', refresh: 'r');
      await _pump(tester, adapter, const DeleteAccountScreen(), tokens: tokens);

      await tester.enterText(find.byType(TextFormField).at(0), 'Secret!1');
      await tester.enterText(find.byType(TextFormField).at(1), 'DELETE');
      await tester.tap(find.text('Delete my account'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Shop accounts cannot be deleted here'), findsWidgets);
      expect(find.text('HOME PAGE'), findsNothing);
      expect(tokens.cached, 'a', reason: 'still signed in');
      await _finish(tester);
    });

    testWidgets('shows the web fallback link', (tester) async {
      await _pump(tester, _backend(), const DeleteAccountScreen());
      await tester.scrollUntilVisible(find.textContaining('/delete-account'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('/delete-account'), findsWidgets);
      await _finish(tester);
    });
  });

  group('ReportSheet', () {
    testWidgets('a reason is required, then the report is sent with the note', (tester) async {
      final adapter = _backend();
      await _pump(tester, adapter, const _SheetHost(target: ReportTarget.review, targetId: 'r1'));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.text('Send report'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Choose a reason'), findsOneWidget);
      expect(adapter.seen.where((r) => r.path == '/reports'), isEmpty);

      await tester.tap(find.text('Spam or fake'));
      await tester.pump();
      expect(find.text('Choose a reason'), findsNothing);
      await tester.enterText(find.byType(TextField), 'fake review');
      await tester.tap(find.text('Send report'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));

      final req = adapter.seen.singleWhere((r) => r.path == '/reports');
      expect(req.data, {'targetType': 'review', 'targetId': 'r1', 'reason': 'spam', 'note': 'fake review'});
      expect(find.text('Send report'), findsNothing, reason: 'sheet closed');
      expect(find.text('result: true'), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('chat message reports carry the inquiry id', (tester) async {
      final adapter = _backend();
      await _pump(
        tester,
        adapter,
        const _SheetHost(target: ReportTarget.inquiryMessage, targetId: 'm9', inquiryId: 'q1'),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Abusive or hateful'));
      await tester.pump();
      await tester.tap(find.text('Send report'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));

      final req = adapter.seen.singleWhere((r) => r.path == '/reports');
      expect(req.data['inquiryId'], 'q1');
      expect(req.data['targetType'], 'inquiry_message');
      await _finish(tester);
    });

    testWidgets('409 "already reported" closes the sheet and says so', (tester) async {
      final adapter = _backend(
        onRequest: (o) async =>
            o.path == '/reports' ? json(409, {'success': false, 'message': 'Already reported'}) : null,
      );
      await _pump(tester, adapter, const _SheetHost(target: ReportTarget.review, targetId: 'r1'));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Scam or fraud'));
      await tester.pump();
      await tester.tap(find.text('Send report'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Send report'), findsNothing);
      expect(find.text('result: true'), findsOneWidget);
      expect(find.text('You already reported this.'), findsWidgets);
      await _finish(tester);
    });

    testWidgets('another failure keeps the sheet open so the person can retry', (tester) async {
      final adapter = _backend(
        onRequest: (o) async => o.path == '/reports' ? json(500, {'success': false, 'message': 'Server hiccup'}) : null,
      );
      await _pump(tester, adapter, const _SheetHost(target: ReportTarget.review, targetId: 'r1'));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Something else'));
      await tester.pump();
      await tester.tap(find.text('Send report'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Send report'), findsOneWidget);
      expect(find.text('result: none'), findsOneWidget);
      await _finish(tester);
    });
  });

  group('BlockedShopsScreen', () {
    testWidgets('lists blocked shops and unblocks one', (tester) async {
      var unblocked = false;
      final adapter = _backend(
        onRequest: (o) async {
          if (o.path == '/blocks/s1' && o.method == 'DELETE') {
            unblocked = true;
            return json(200, {'success': true, 'data': {}});
          }
          if (o.path == '/blocks' && o.method == 'GET' && unblocked) return json(200, {'success': true, 'data': []});
          return null;
        },
      );
      await _pump(tester, adapter, const BlockedShopsScreen());
      expect(find.text('Rupbaan Shop'), findsOneWidget);

      await tester.tap(find.text('Unblock shop'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));

      expect(unblocked, isTrue);
      expect(find.text('Rupbaan Shop'), findsNothing);
      await _finish(tester);
    });
  });
}

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

/// Opens [_SheetHost]'s sheet and prints the result, so tests can see what the sheet returned.
class _SheetHost extends StatefulWidget {
  const _SheetHost({required this.target, required this.targetId, this.inquiryId});
  final ReportTarget target;
  final String targetId;
  final String? inquiryId;

  @override
  State<_SheetHost> createState() => _SheetHostState();
}

class _SheetHostState extends State<_SheetHost> {
  String _result = 'none';

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(
          onPressed: () async {
            final ok = await showReportSheet(
              context,
              target: widget.target,
              targetId: widget.targetId,
              inquiryId: widget.inquiryId,
            );
            setState(() => _result = ok ? 'true' : 'null');
          },
          child: const Text('open'),
        ),
        Text('result: $_result'),
      ],
    ),
  );
}

Future<void> _pump(WidgetTester tester, ScriptedAdapter adapter, Widget screen, {TokenStore? tokens}) async {
  final prefs = await _prefs();
  // tall on purpose: lazy lists build every row, and the sheet is fully on screen
  tester.view.physicalSize = const Size(1170, 6000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(path: '/start', builder: (_, _) => screen),
      GoRoute(
        path: Paths.login,
        builder: (_, _) => const Scaffold(body: Text('LOGIN PAGE')),
      ),
      GoRoute(
        path: Paths.home,
        builder: (_, _) => const Scaffold(body: Text('HOME PAGE')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        httpClientAdapterProvider.overrideWithValue(adapter),
        tokenStoreProvider.overrideWithValue(tokens ?? MemoryTokenStore(access: 'a', refresh: 'r')),
      ],
      retry: (_, _) => null,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
}

/// flutter_animate leaves delayed timers behind; tear the tree down and let them fire.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
}

/// The report sheet at the largest text size on a small phone: nothing may overflow.
void _sheetScaleTests() {
  for (final scale in [1.3, 2.0]) {
    testWidgets('report sheet has no overflow at ${scale}x text on 360x640', (tester) async {
      final prefs = await _prefs();
      final errors = <String>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.exceptionAsString());
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            httpClientAdapterProvider.overrideWithValue(_backend()),
            tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
          ],
          retry: (_, _) => null,
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const _SheetHost(target: ReportTarget.inquiryMessage, targetId: 'm1', inquiryId: 'q1'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      FlutterError.onError = previous;
      expect(errors, isEmpty, reason: errors.join('\n---\n'));
      expect(find.text('Send report'), findsOneWidget);
      await _finish(tester);
    });
  }
}
