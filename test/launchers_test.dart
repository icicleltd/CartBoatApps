import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/features/merchant/orders/phone_actions.dart';
import 'package:cartboat/shared/launchers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records what would have been opened, instead of opening it.
class FakeOpener {
  FakeOpener({this.result = true, this.throws = false});
  final bool result;
  final bool throws;
  final opened = <Uri>[];

  Future<bool> call(Uri uri) async {
    opened.add(uri);
    if (throws) throw StateError('no app');
    return result;
  }
}

void main() {
  group('normalizePhone', () {
    test('every way a Bangladeshi number is written ends up the same', () {
      for (final raw in ['01711000111', '+8801711000111', '8801711000111', '01711 000 111', '01711-000-111', '+880 1711-000111', '008801711000111', '(01711) 000111', '1711000111']) {
        expect(normalizePhone(raw), '8801711000111', reason: raw);
      }
    });

    test('numbers of other countries keep their digits', () {
      expect(normalizePhone('+44 7911 123456'), '447911123456');
      expect(normalizePhone('+1 (415) 555-0132'), '14155550132');
    });

    test('rubbish is not a phone number', () {
      for (final raw in [null, '', '   ', 'abc', '12', '0171100', '+', '0000000000000000000']) {
        expect(normalizePhone(raw), isNull, reason: '$raw');
      }
    });
  });

  group('links', () {
    test('call uses tel: with the country code', () {
      expect(PhoneLauncher.callUri('01711000111').toString(), 'tel:+8801711000111');
      expect(PhoneLauncher.callUri('nope'), isNull);
    });

    test('WhatsApp goes through wa.me with digits only, and can carry a message', () {
      expect(PhoneLauncher.whatsAppUri('+880 1711-000111').toString(), 'https://wa.me/8801711000111');
      expect(PhoneLauncher.whatsAppUri('01711000111', text: 'Your order is on its way').toString(), 'https://wa.me/8801711000111?text=Your%20order%20is%20on%20its%20way');
    });

    test('sms uses sms:', () {
      expect(PhoneLauncher.smsUri('01711000111').toString(), 'sms:+8801711000111');
      expect(PhoneLauncher.smsUri('01711000111', body: 'Hi there').toString(), 'sms:+8801711000111?body=Hi%20there');
    });
  });

  group('PhoneLauncher', () {
    test('opens the link and reports success', () async {
      final fake = FakeOpener();
      final l = PhoneLauncher(open: fake.call);
      expect(await l.call('01711000111'), isTrue);
      expect(await l.whatsApp('01711000111'), isTrue);
      expect(await l.sms('01711000111'), isTrue);
      expect(fake.opened.map((u) => u.toString()), ['tel:+8801711000111', 'https://wa.me/8801711000111', 'sms:+8801711000111']);
    });

    test('says false instead of throwing when no app can handle it', () async {
      expect(await PhoneLauncher(open: FakeOpener(result: false).call).call('01711000111'), isFalse);
      expect(await PhoneLauncher(open: FakeOpener(throws: true).call).whatsApp('01711000111'), isFalse);
    });

    test('a number that is not a number never reaches the platform', () async {
      final fake = FakeOpener();
      expect(await PhoneLauncher(open: fake.call).call('abc'), isFalse);
      expect(fake.opened, isEmpty);
    });
  });

  group('PhoneActions buttons', () {
    for (final scale in [1.0, 2.0]) {
      Future<void> pump(WidgetTester tester, FakeOpener fake, List<String> errors) async {
        final previous = FlutterError.onError;
        FlutterError.onError = (d) => errors.add(d.toString().split('\n').take(10).join('\n'));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [phoneLauncherProvider.overrideWithValue(PhoneLauncher(open: fake.call))],
            child: MaterialApp(
              theme: AppTheme.light(),
              builder: (context, child) => StringsScope(
                strings: Strings(AppLang.en),
                child: MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
              ),
              home: const Scaffold(body: Center(child: PhoneActions(phone: '01711-000111'))),
            ),
          ),
        );
        await tester.pump();
        FlutterError.onError = previous; // restored at the END of the helper
      }

      testWidgets('Call and WhatsApp open the right links (${scale}x)', (tester) async {
        final fake = FakeOpener();
        final errors = <String>[];
        await pump(tester, fake, errors);
        await tester.tap(find.byTooltip('Call'));
        await tester.pump();
        await tester.tap(find.byTooltip('WhatsApp'));
        await tester.pump();
        expect(fake.opened.map((u) => u.toString()), ['tel:+8801711000111', 'https://wa.me/8801711000111']);
        expect(find.text('Could not open the phone app.'), findsNothing);
        expect(errors, isEmpty, reason: errors.join('\n'));
      });

      testWidgets('a toast explains it when nothing can take the call (${scale}x)', (tester) async {
        final fake = FakeOpener(result: false);
        final errors = <String>[];
        await pump(tester, fake, errors);
        await tester.tap(find.byTooltip('Call'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Could not open the phone app.'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5)); // toast timer
        await tester.pump(const Duration(seconds: 1));
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }
  });
}
