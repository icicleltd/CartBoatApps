import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/features/checkout/confirming_payment_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The "we don't know yet" state of a gateway payment must never claim
/// "not charged" and must always make the person choose.
void main() {
  Future<ConfirmChoice?> open(WidgetTester tester, {AppLang lang = AppLang.en}) async {
    ConfirmChoice? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        // like the real app: the language scope sits ABOVE the navigator, so dialogs see it too
        builder: (context, child) => StringsScope(strings: Strings(lang), child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => result = await showConfirmingPaymentDialog(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('says "confirming", offers retry or My orders, and never "not charged"', (tester) async {
    await open(tester);
    expect(find.text('Confirming your payment'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);
    expect(find.text('Go to my orders'), findsOneWidget);
    expect(find.textContaining('not charged'), findsNothing);
    expect(find.textContaining('do not place the order again'), findsOneWidget);
  });

  testWidgets('Check again -> retry', (tester) async {
    ConfirmChoice? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showConfirmingPaymentDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();
    expect(result, ConfirmChoice.retry);
  });

  testWidgets('Go to my orders -> orders', (tester) async {
    ConfirmChoice? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showConfirmingPaymentDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go to my orders'));
    await tester.pumpAndSettle();
    expect(result, ConfirmChoice.orders);
  });

  testWidgets('tapping outside or pressing back does not dismiss it', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(5, 5)); // the barrier
    await tester.pumpAndSettle();
    expect(find.text('Confirming your payment'), findsOneWidget);

    await tester.binding.handlePopRoute(); // Android back
    await tester.pumpAndSettle();
    expect(find.text('Confirming your payment'), findsOneWidget);
  });

  testWidgets('is translated', (tester) async {
    await open(tester, lang: AppLang.bn);
    expect(find.text('আপনার পেমেন্ট নিশ্চিত করা হচ্ছে'), findsOneWidget);
  });
}
