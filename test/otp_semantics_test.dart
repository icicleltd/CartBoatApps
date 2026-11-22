import 'package:cartboat/core/l10n/strings.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/features/auth/otp_boxes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// A screen-reader user must be able to find, focus and fill the OTP field.
/// (It used to sit under Opacity(0), which removes it from the semantics tree.)
void main() {
  testWidgets('the code field is a labelled text field in the semantics tree', (tester) async {
    final handle = tester.ensureSemantics();
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(() {
      controller.dispose();
      focus.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: OtpCodeBoxes(controller: controller, focus: focus, onChanged: (_) {}),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    final node = tester.getSemantics(find.byType(TextField));
    final data = node.getSemanticsData();
    expect(data.flagsCollection.isTextField, isTrue, reason: 'exposed as a text field');
    expect(node.label, contains('Verification code'), reason: 'has a spoken label');
    expect(node.label, contains('6'), reason: 'says how many digits');
    expect(data.hint, isNotEmpty);
    expect(data.hasAction(SemanticsAction.tap), isTrue, reason: 'double tap can focus it');

    // The decorative boxes add no unlabeled nodes of their own.
    expect(find.bySemanticsLabel(RegExp(r'^\d$')), findsNothing);
    handle.dispose();
  });

  testWidgets('typing fills the field and its spoken value follows', (tester) async {
    final handle = tester.ensureSemantics();
    final controller = TextEditingController();
    final focus = FocusNode();
    String? last;
    addTearDown(() {
      controller.dispose();
      focus.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: OtpCodeBoxes(controller: controller, focus: focus, onChanged: (v) => last = v),
        ),
      ),
    );
    await tester.tap(find.byType(OtpCodeBoxes));
    await tester.pump();
    expect(focus.hasFocus, isTrue, reason: 'tapping the boxes focuses the real field');

    await tester.enterText(find.byType(TextField), '12a345');
    await tester.pump(const Duration(seconds: 1));

    expect(controller.text, '12345', reason: 'digits only');
    expect(last, '12345');
    final node = tester.getSemantics(find.byType(TextField));
    expect(node.value, '12345');
    handle.dispose();
  });

  testWidgets('the label is translated', (tester) async {
    final handle = tester.ensureSemantics();
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(() {
      controller.dispose();
      focus.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: StringsScope(
          strings: const Strings(AppLang.bn),
          child: Scaffold(
            body: OtpCodeBoxes(controller: controller, focus: focus, onChanged: (_) {}),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getSemantics(find.byType(TextField)).label, contains('ভেরিফিকেশন কোড'));
    handle.dispose();
  });
}
