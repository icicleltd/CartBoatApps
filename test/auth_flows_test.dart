import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/storage/token_store.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/data/repositories/auth_repository.dart';
import 'package:cartboat/features/auth/forgot_password_screen.dart';
import 'package:cartboat/features/auth/otp_boxes.dart';
import 'package:cartboat/features/auth/verify_signup_screen.dart';
import 'package:cartboat/features/seller/verify_otp_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_network_test.dart' show MemoryTokenStore;

/// Records calls and answers from scripts instead of the network.
class FakeAuthRepository extends AuthRepository {
  FakeAuthRepository() : super(ApiClient(Dio()));

  final calls = <String>[];
  Object? forgotError;
  Object? resetError;
  Object? verifyError;
  String sellerStatus = 'pending';

  @override
  Future<void> forgotPassword(String identifier) async {
    calls.add('forgot:$identifier');
    if (forgotError != null) throw forgotError!;
  }

  @override
  Future<void> resetPassword({required String identifier, required String code, required String newPassword}) async {
    calls.add('reset:$identifier:$code:$newPassword');
    if (resetError != null) throw resetError!;
  }

  @override
  Future<void> verifySignup({required String identifier, required String code}) async {
    calls.add('verify:$identifier:$code');
    if (verifyError != null) throw verifyError!;
  }

  @override
  Future<SignupChallenge> resendSignup(String identifier) async {
    calls.add('resend:$identifier');
    return SignupChallenge(identifier: identifier, channel: 'sms');
  }

  @override
  Future<LoginResult> login({required String identifier, required String password}) async {
    calls.add('login:$identifier');
    return LoginResult(
      const AppUser(id: 'u1', name: 'Rahim Uddin', phone: '+8801712345678'),
      'access',
      refreshToken: 'refresh',
    );
  }

  @override
  Future<AppUser> me() async => const AppUser(id: 'u1', name: 'Rahim Uddin', phone: '+8801712345678');

  @override
  Future<String> verifySellerOtp({required String email, required String otp}) async {
    calls.add('sellerOtp:$email:$otp');
    if (verifyError != null) throw verifyError!;
    return sellerStatus;
  }
}

Future<void> pumpScreen(
  WidgetTester tester,
  FakeAuthRepository repo,
  Widget screen, {
  Map<String, Widget> extraRoutes = const {},
}) async {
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
        path: Paths.login,
        builder: (_, _) => const Scaffold(body: Text('LOGIN PAGE')),
      ),
      GoRoute(
        path: Paths.home,
        builder: (_, _) => const Scaffold(body: Text('HOME PAGE')),
      ),
      for (final e in extraRoutes.entries) GoRoute(path: e.key, builder: (_, _) => e.value),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(repo),
        // the real store talks to the platform keystore, which does not exist in tests
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      ],
      retry: (_, _) => null,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
}

/// flutter_animate leaves delayed timers behind; tear the tree down and let them fire.
Future<void> finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 3));
}

Finder otpField() => find.descendant(of: find.byType(OtpCodeBoxes), matching: find.byType(TextField));

void main() {
  group('forgot password', () {
    testWidgets('an invalid phone/email is rejected before anything is sent', (tester) async {
      final repo = FakeAuthRepository();
      await pumpScreen(tester, repo, const ForgotPasswordScreen());

      await tester.enterText(find.byType(TextFormField).first, 'not a phone');
      await tester.tap(find.text('Send code'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Enter a valid phone number or email'), findsOneWidget);
      expect(repo.calls, isEmpty);
      await finish(tester);
    });

    testWidgets('request code -> enter code + new password -> back to sign-in', (tester) async {
      final repo = FakeAuthRepository();
      await pumpScreen(tester, repo, const ForgotPasswordScreen());
      expect(find.text('Reset your password'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, '01712345678');
      await tester.tap(find.text('Send code'));
      await tester.pump(const Duration(seconds: 1));

      expect(repo.calls, ['forgot:01712345678']);
      expect(find.text('Enter the code'), findsOneWidget, reason: 'second step');
      await tester.drag(find.byType(ListView).first, const Offset(0, -600)); // the resend line is below the fold
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Resend code in'), findsOneWidget, reason: 'resend is on a cooldown');
      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pump(const Duration(milliseconds: 400));

      await tester.enterText(otpField(), '123456');
      await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'Str0ng!pass');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirm new password'), 'Str0ng!pass');
      await tester.pump();
      await tester.tap(find.text('Reset password'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(repo.calls.last, 'reset:01712345678:123456:Str0ng!pass');
      expect(find.text('LOGIN PAGE'), findsOneWidget, reason: 'success returns to sign-in');
      await finish(tester);
    });

    testWidgets('mismatched passwords never reach the server', (tester) async {
      final repo = FakeAuthRepository();
      await pumpScreen(tester, repo, const ForgotPasswordScreen(initialIdentifier: '01712345678'));
      await tester.tap(find.text('Send code'));
      await tester.pump(const Duration(seconds: 1));

      await tester.enterText(otpField(), '123456');
      await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'Str0ng!pass');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirm new password'), 'Different!1');
      await tester.tap(find.text('Reset password'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('reset')), isEmpty);
      await finish(tester);
    });

    testWidgets('a wrong code shows the server message and clears the boxes', (tester) async {
      final repo = FakeAuthRepository()..resetError = ApiException('Incorrect code', statusCode: 400);
      await pumpScreen(tester, repo, const ForgotPasswordScreen(initialIdentifier: '01712345678'));
      await tester.tap(find.text('Send code'));
      await tester.pump(const Duration(seconds: 1));

      await tester.enterText(otpField(), '000000');
      await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'Str0ng!pass');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirm new password'), 'Str0ng!pass');
      await tester.tap(find.text('Reset password'));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Incorrect code'), findsWidgets, reason: 'toast with the server message');
      expect(tester.widget<TextField>(otpField()).controller!.text, isEmpty);
      expect(find.text('LOGIN PAGE'), findsNothing);
      await finish(tester);
    });
  });

  group('signup OTP screen', () {
    const challenge = SignupChallenge(identifier: '+8801712345678', channel: 'sms', password: 'Passw0rd!');

    testWidgets('correct code verifies, then signs in automatically with the in-memory password', (tester) async {
      final repo = FakeAuthRepository();
      await pumpScreen(tester, repo, const VerifySignupScreen(challenge: challenge));

      await tester.enterText(otpField(), '654321');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(repo.calls, containsAllInOrder(['verify:+8801712345678:654321', 'login:+8801712345678']));
      expect(find.text('HOME PAGE'), findsOneWidget, reason: 'no second login form');
      await finish(tester);
    });

    testWidgets('a wrong code keeps the person here, clears the boxes and says why', (tester) async {
      final repo = FakeAuthRepository()..verifyError = ApiException('Incorrect code', statusCode: 400);
      await pumpScreen(tester, repo, const VerifySignupScreen(challenge: challenge));

      await tester.enterText(otpField(), '111111');
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Incorrect code'), findsWidgets);
      expect(tester.widget<TextField>(otpField()).controller!.text, isEmpty);
      expect(find.text('HOME PAGE'), findsNothing);
      expect(repo.calls.any((c) => c.startsWith('login')), isFalse, reason: 'never signs in after a wrong code');
      await finish(tester);
    });

    testWidgets('resend is on a cooldown and the button is disabled until a full code is typed', (tester) async {
      final repo = FakeAuthRepository();
      await pumpScreen(tester, repo, const VerifySignupScreen(challenge: challenge));

      expect(find.textContaining('Resend code in'), findsOneWidget);
      await tester.tap(find.text('Verify account'));
      await tester.pump();
      expect(repo.calls, isEmpty, reason: 'an empty code is never submitted');
      await finish(tester);
    });
  });

  group('seller OTP screen', () {
    testWidgets('pending shop: explains that an admin must approve it, no "shop is ready" promise', (tester) async {
      final repo = FakeAuthRepository()..sellerStatus = 'pending';
      await pumpScreen(tester, repo, const VerifyOtpScreen(email: 'shop@example.com'));

      await tester.enterText(otpField(), '123456');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining('Awaiting approval'), findsOneWidget);
      expect(find.text('Your shop is ready!'), findsNothing);
      expect(find.text('Back to shopping'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('approved shop: can sign in right away', (tester) async {
      final repo = FakeAuthRepository()..sellerStatus = 'approved';
      await pumpScreen(tester, repo, const VerifyOtpScreen(email: 'shop@example.com'));

      await tester.enterText(otpField(), '123456');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Your shop is ready!'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      await finish(tester);
    });
  });
}
