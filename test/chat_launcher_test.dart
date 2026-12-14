import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/storage/token_store.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/repositories/auth_repository.dart';
import 'package:cartboat/features/auth/login_screen.dart';
import 'package:cartboat/features/chat/chat_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_flows_test.dart' show FakeAuthRepository, finish;
import 'auth_network_test.dart' show MemoryTokenStore;

/// A product page stand-in with the "Ask the seller" button.
class _ProductPage extends ConsumerWidget {
  const _ProductPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => ChatLauncher.productChat(context, ref, offerId: 'o1', productName: 'Cotton Saree'),
        child: const Text('ASK SELLER'),
      ),
    ),
  );
}

/// The product stand-in with the real sign-in screen on top of it.
Future<void> _pump(WidgetTester tester, FakeAuthRepository repo) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/product',
    routes: [
      GoRoute(path: '/product', builder: (_, _) => const _ProductPage()),
      GoRoute(path: Paths.login, builder: (_, _) => const LoginScreen()),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(repo),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      ],
      retry: (_, _) => null,
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('a guest who signs in to ask a seller goes straight on to the message', (tester) async {
    final repo = FakeAuthRepository();
    await _pump(tester, repo);

    await tester.tap(find.text('ASK SELLER'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '01712345678');
    await tester.enterText(fields.at(1), 'Passw0rd!');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();

    expect(repo.calls, ['login:01712345678']);
    // back on the product, with the message to the seller already open
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Ask the seller'), findsOneWidget);
    expect(find.text('Cotton Saree'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('closing sign-in without signing in opens nothing', (tester) async {
    final repo = FakeAuthRepository();
    await _pump(tester, repo);

    await tester.tap(find.text('ASK SELLER'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Ask the seller'), findsNothing);
    expect(find.text('ASK SELLER'), findsOneWidget);
    await finish(tester);
  });
}
