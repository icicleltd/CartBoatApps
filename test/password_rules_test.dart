import 'dart:typed_data';

import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/storage/token_store.dart';
import 'package:cartboat/core/theme/app_colors.dart';
import 'package:cartboat/core/theme/app_icons.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/repositories/auth_repository.dart';
import 'package:cartboat/features/auth/auth_widgets.dart';
import 'package:cartboat/features/auth/forgot_password_screen.dart';
import 'package:cartboat/features/auth/otp_boxes.dart';
import 'package:cartboat/features/auth/register_screen.dart';
import 'package:cartboat/features/seller/become_seller_screen.dart';
import 'package:cartboat/shared/widgets/common.dart' show PrimaryButton;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_flows_test.dart' show FakeAuthRepository;
import 'auth_network_test.dart' show MemoryTokenStore;

const _good = 'Str0ng!pass';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) =>
      Future.error(DioException.connectionError(requestOptions: options, reason: 'offline'));

  @override
  void close({bool force = false}) {}
}

class _Repo extends FakeAuthRepository {
  String? sentPassword;

  @override
  Future<SignupChallenge> signup({
    required String name,
    required String identifier,
    required String password,
    String? referralCode,
  }) async {
    calls.add('signup:$identifier');
    sentPassword = password;
    return SignupChallenge(identifier: identifier, channel: 'sms');
  }

  @override
  Future<String> becomeSeller({
    required String name,
    required String email,
    required String phone,
    required String shopName,
    required String password,
  }) async {
    calls.add('seller:$email');
    sentPassword = password;
    return 'ok';
  }
}

Future<void> _pump(WidgetTester tester, _Repo repo, Widget screen) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      GoRoute(path: '/start', builder: (_, _) => screen),
      GoRoute(
        path: Paths.verifySignup,
        builder: (_, _) => const Scaffold(body: Text('SIGNUP OTP PAGE')),
      ),
      GoRoute(
        path: Paths.verifyOtp,
        builder: (_, _) => const Scaffold(body: Text('SELLER OTP PAGE')),
      ),
      GoRoute(
        path: Paths.login,
        builder: (_, _) => const Scaffold(body: Text('LOGIN PAGE')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(repo),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        httpClientAdapterProvider.overrideWithValue(_OfflineAdapter()),
      ],
      retry: (_, _) => null,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
}

Future<void> _type(WidgetTester tester, String label, String text) async {
  final f = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

/// The screens are lazy lists: bring the confirm field (right under the checklist) into view
/// so every checklist row is built and on screen.
Future<void> _seeChecklist(WidgetTester tester) async {
  await tester.ensureVisible(find.widgetWithText(TextFormField, 'Confirm password'));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  const en = Strings(AppLang.en);

  group('passwordChecks / strongPasswordValidator', () {
    test('a password meeting every requirement passes', () {
      expect(strongPasswordValidator(_good), isNull);
      expect(passwordChecks(_good).allMet, isTrue);
      expect(passwordChecks(_good).all, [true, true, true, true, true]);
    });

    test('empty / null password is "required" and meets nothing', () {
      expect(strongPasswordValidator(null), 'Password is required');
      expect(strongPasswordValidator(''), 'Password is required');
      expect(passwordChecks('').metCount, 0);
      expect(passwordChecks(null).metCount, 0);
    });

    test('each requirement is checked on its own', () {
      expect(passwordChecks('abc').all, [false, true, false, false, false]);
      expect(passwordChecks('ABC').all, [false, false, true, false, false]);
      expect(passwordChecks('123').all, [false, false, false, true, false]);
      expect(passwordChecks('!!!').all, [false, false, false, false, true]);
    });

    test(
      'missing lowercase',
      () => expect(strongPasswordValidator('STR0NG!PASS'), 'Add at least one lowercase letter'),
    );
    test(
      'missing uppercase',
      () => expect(strongPasswordValidator('str0ng!pass'), 'Add at least one uppercase letter'),
    );
    test('missing digit', () => expect(strongPasswordValidator('Strong!pass'), 'Add at least one number'));
    test('missing special', () => expect(strongPasswordValidator('Str0ngpass1'), 'Add at least one special character'));

    test('length boundary: 7 fails, 8 passes', () {
      expect(strongPasswordValidator('Aa1!aaa'), 'Use at least 8 characters'); // 7
      expect(passwordChecks('Aa1!aaa').length, isFalse);
      expect(strongPasswordValidator('Aa1!aaaa'), isNull); // 8
      expect(passwordChecks('Aa1!aaaa').length, isTrue);
    });

    test('length boundary: 72 passes, 73 fails', () {
      final p72 = 'Aa1!${'a' * 68}';
      final p73 = '${p72}a';
      expect(p72.length, 72);
      expect(strongPasswordValidator(p72), isNull);
      expect(passwordChecks(p72).tooLong, isFalse);
      expect(p73.length, 73);
      expect(strongPasswordValidator(p73), 'Use at most 72 characters');
      expect(passwordChecks(p73).tooLong, isTrue);
      expect(passwordChecks(p73).allMet, isFalse);
    });

    test('a space is a special character', () {
      expect(passwordChecks('Abcdefg1 ').special, isTrue);
      expect(strongPasswordValidator('Abcdefg1 x'), isNull);
    });

    test('an underscore is a special character', () => expect(strongPasswordValidator('Abcdefg1_'), isNull));

    test('unicode letters are letters, not special characters', () {
      // é and Bangla letters are letters: they must not satisfy the special-character rule
      expect(passwordChecks('Abcdef1é').special, isFalse);
      expect(strongPasswordValidator('Abcdef1é'), 'Add at least one special character');
      expect(passwordChecks('Abcdef1ক').special, isFalse);
      expect(passwordChecks('Abcdef1٣').special, isFalse, reason: 'a non-ASCII digit is still a digit');
      // ...and they do not count as ASCII lowercase / uppercase letters either
      expect(passwordChecks('ÉÉÉÉÉÉÉ1!').lower, isFalse);
      expect(passwordChecks('éééééééé1!').upper, isFalse);
      expect(strongPasswordValidator('éééééééé1!'), 'Add at least one lowercase letter');
      // a password with unicode letters still passes when the ASCII rules are met
      expect(strongPasswordValidator('Aa1!éককx'), isNull);
      expect(strongPasswordValidator('Aa1éককx!'), isNull);
    });

    test('an emoji is a special character', () => expect(passwordChecks('Abcdefg1😀').special, isTrue));

    test('messages exist in both languages', () {
      const bn = Strings(AppLang.bn);
      for (final pw in ['', 'Aa1!aaa', 'a' * 80, 'STR0NG!PASS', 'str0ng!pass', 'Strong!pass', 'Str0ngpass1']) {
        final msg = strongPasswordValidator(pw)!;
        expect(bn.text(msg), isNot(msg), reason: '"$msg" has no Bangla text');
      }
    });

    test('score: 0 until 8 characters, then one point per character class', () {
      expect(passwordScore(''), 0);
      expect(passwordScore('Aa1!aaa'), 0);
      expect(passwordScore('aaaaaaaa'), 1);
      expect(passwordScore('Aaaaaaaa'), 2);
      expect(passwordScore('Aaaaaaa1'), 3);
      expect(passwordScore(_good), 4);
    });
  });

  group('confirmPasswordValidator', () {
    test('requires the same text as the password', () {
      var password = _good;
      final v = confirmPasswordValidator(() => password);
      expect(v(_good), isNull);
      expect(v('Str0ng!pasS'), 'Passwords do not match');
      expect(v(''), 'Confirm your password');
      expect(v(null), 'Confirm your password');
      password = 'changed';
      expect(v(_good), 'Passwords do not match', reason: 'reads the password field live');
    });
  });

  group('PasswordStrength checklist', () {
    Future<void> pumpChecklist(WidgetTester tester, ValueNotifier<String> pw, {double scale = 1}) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: StringsScope(strings: en, child: child!),
          ),
          home: Scaffold(
            body: ValueListenableBuilder<String>(
              valueListenable: pw,
              builder: (_, v, _) => SingleChildScrollView(child: PasswordStrength(password: v)),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('shows all five requirements, none met, before anything is typed', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpChecklist(tester, ValueNotifier(''));
      for (final r in [
        'At least 8 characters',
        'A lowercase letter (a-z)',
        'An uppercase letter (A-Z)',
        'A number (0-9)',
        'A special character, like ! @ # or a space',
      ]) {
        expect(find.text(r), findsOneWidget);
        expect(find.bySemanticsLabel('$r, not met'), findsOneWidget);
      }
      handle.dispose();
    });

    testWidgets('rows turn to "met" live as the password is typed', (tester) async {
      final handle = tester.ensureSemantics();
      final pw = ValueNotifier('');
      await pumpChecklist(tester, pw);

      Future<void> type(String v) async {
        pw.value = v;
        await tester.pumpAndSettle();
      }

      expect(find.bySemanticsLabel('A lowercase letter (a-z), met'), findsNothing);

      await type('a');
      expect(find.bySemanticsLabel('A lowercase letter (a-z), met'), findsOneWidget);
      expect(find.bySemanticsLabel('An uppercase letter (A-Z), not met'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsFill.checkCircle), findsOneWidget, reason: 'one green check');

      await type('aB');
      expect(find.bySemanticsLabel('An uppercase letter (A-Z), met'), findsOneWidget);

      await type('aB3');
      expect(find.bySemanticsLabel('A number (0-9), met'), findsOneWidget);

      await type('aB3!');
      expect(find.bySemanticsLabel('A special character, like ! @ # or a space, met'), findsOneWidget);
      expect(find.bySemanticsLabel('At least 8 characters, not met'), findsOneWidget);

      await type('aB3!aaaa');
      expect(find.bySemanticsLabel('At least 8 characters, met'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsFill.checkCircle), findsNWidgets(5));
      expect(find.text('Strong'), findsOneWidget);

      await type('aB3!aaa'); // back to 7
      expect(find.bySemanticsLabel('At least 8 characters, not met'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsFill.checkCircle), findsNWidgets(4));
      expect(find.text('Too short'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('met rows use the palette success colour', (tester) async {
      await pumpChecklist(tester, ValueNotifier('Aa1!aaaa'));
      final palette = AppTheme.light().extension<AppPalette>()!;
      final icon = tester.widget<Icon>(find.byIcon(PhosphorIconsFill.checkCircle).first);
      expect(icon.color, palette.success);
    });

    testWidgets('does not overflow at 2x text on a small screen, in either language', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final errors = <String>[];
      final previous = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.exceptionAsString());
      for (final lang in AppLang.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
              child: StringsScope(strings: Strings(lang), child: child!),
            ),
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: PasswordStrength(password: 'Aa1!aaaa'),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
      }
      FlutterError.onError = previous;
      expect(errors, isEmpty, reason: errors.join('\n'));
    });
  });

  group('register screen', () {
    Future<void> fillForm(WidgetTester tester, {required String password, required String confirm}) async {
      await _type(tester, 'Full name', 'Rahim Uddin');
      await _type(tester, 'Phone number or email', '01712345678');
      await _type(tester, 'Password', password);
      await _type(tester, 'Confirm password', confirm);
      await tester.tap(find.text(en.t('legal.agree')));
      await tester.pump();
    }

    testWidgets('checklist updates while typing; a mismatched confirmation blocks submit', (tester) async {
      final handle = tester.ensureSemantics();
      final repo = _Repo();
      await _pump(tester, repo, const RegisterScreen());

      await _seeChecklist(tester);
      expect(find.bySemanticsLabel('At least 8 characters, not met'), findsOneWidget);
      await _type(tester, 'Password', 'Aa1!aaaa');
      await _seeChecklist(tester);
      expect(find.bySemanticsLabel('At least 8 characters, met'), findsOneWidget);
      expect(find.bySemanticsLabel('A special character, like ! @ # or a space, met'), findsOneWidget);

      await fillForm(tester, password: _good, confirm: 'Str0ng!pasS');
      await _tapText(tester, en.t('register.button'));
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(repo.calls, isEmpty, reason: 'nothing is sent while the confirmation differs');
      expect(find.text('SIGNUP OTP PAGE'), findsNothing);

      await _type(tester, 'Confirm password', _good);
      await _tapText(tester, en.t('register.button'));
      await tester.pump(const Duration(seconds: 1));
      expect(repo.calls, ['signup:01712345678']);
      expect(repo.sentPassword, _good, reason: 'only the password is sent, never the confirmation');
      expect(find.text('SIGNUP OTP PAGE'), findsOneWidget);
      handle.dispose();
      await _finish(tester);
    });

    testWidgets('a weak password is rejected even when both fields match', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo, const RegisterScreen());
      await fillForm(tester, password: 'alllowercase1!', confirm: 'alllowercase1!');
      await _tapText(tester, en.t('register.button'));
      expect(find.text('Add at least one uppercase letter'), findsOneWidget);
      expect(repo.calls, isEmpty);
      await _finish(tester);
    });

    testWidgets('an empty confirmation asks for it', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo, const RegisterScreen());
      await fillForm(tester, password: _good, confirm: '');
      await _tapText(tester, en.t('register.button'));
      expect(find.text('Confirm your password'), findsOneWidget);
      expect(repo.calls, isEmpty);
      await _finish(tester);
    });

    testWidgets('both password fields are marked as new-password for autofill', (tester) async {
      await _pump(tester, _Repo(), const RegisterScreen());
      final hints = tester
          .widgetList<TextField>(find.byType(TextField))
          .where((t) => t.obscureText)
          .map((t) => t.autofillHints)
          .toList();
      expect(hints, hasLength(2));
      for (final h in hints) {
        expect(h, contains(AutofillHints.newPassword));
      }
      await _finish(tester);
    });
  });

  group('become seller screen', () {
    Future<void> fill(WidgetTester tester, {required String password, required String confirm}) async {
      await _type(tester, 'Your name', 'Rahim Uddin');
      await _type(tester, 'Business email', 'shop@example.com');
      await _type(tester, 'Phone number', '01712345678');
      await _type(tester, 'Shop name', 'Rupbaan Shop');
      await _type(tester, 'Password', password);
      await _type(tester, 'Confirm password', confirm);
    }

    testWidgets('the old 8-character-only password is rejected, and a mismatch blocks submit', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo, const BecomeSellerScreen());

      await fill(tester, password: 'password', confirm: 'password');
      await _tapText(tester, en.t('f.send_verification_code'));
      expect(find.text('Add at least one uppercase letter'), findsOneWidget);
      expect(repo.calls, isEmpty);

      await _type(tester, 'Password', _good);
      await _type(tester, 'Confirm password', 'Str0ng!pasS');
      await _tapText(tester, en.t('f.send_verification_code'));
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(repo.calls, isEmpty);

      await _type(tester, 'Confirm password', _good);
      await _tapText(tester, en.t('f.send_verification_code'));
      await tester.pump(const Duration(seconds: 1));
      expect(repo.calls, ['seller:shop@example.com']);
      expect(repo.sentPassword, _good);
      await _finish(tester);
    });

    testWidgets('shows the live checklist', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _Repo(), const BecomeSellerScreen());
      await _type(tester, 'Password', 'abc');
      await _seeChecklist(tester);
      expect(find.bySemanticsLabel('A lowercase letter (a-z), met'), findsOneWidget);
      expect(find.bySemanticsLabel('An uppercase letter (A-Z), not met'), findsOneWidget);
      handle.dispose();
      await _finish(tester);
    });
  });

  group('reset password screen', () {
    testWidgets('a weak new password is rejected before anything is sent', (tester) async {
      final repo = _Repo();
      await _pump(tester, repo, const ForgotPasswordScreen(initialIdentifier: '01712345678'));
      await tester.tap(find.text('Send code'));
      await tester.pump(const Duration(seconds: 6)); // let the "code sent" toast go
      await tester.pumpAndSettle(const Duration(milliseconds: 500));

      await tester.enterText(
        find.descendant(of: find.byType(OtpCodeBoxes), matching: find.byType(TextField)),
        '123456',
      );
      await _type(tester, 'New password', 'Weakpass1');
      await _type(tester, 'Confirm new password', 'Weakpass1');
      // (the "code sent" toast sits over the button at this scroll position, so press it directly)
      tester.widget<PrimaryButton>(find.widgetWithText(PrimaryButton, 'Reset password')).onPressed!();
      await tester.pump(const Duration(milliseconds: 400));
      expect(repo.calls.where((c) => c.startsWith('reset')), isEmpty);
      await tester.ensureVisible(find.widgetWithText(TextFormField, 'New password'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Add at least one special character'), findsOneWidget);
      await _finish(tester);
    });
  });
}
