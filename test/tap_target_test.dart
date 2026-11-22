import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/features/auth/otp_boxes.dart';
import 'package:cartboat/shared/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Touch-target and label guidelines for the controls that failed the audit.
void main() {
  testWidgets('OTP boxes: every tappable node is labelled (labeledTapTargetGuideline)', (tester) async {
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
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  for (final compact in [false, true]) {
    testWidgets('QuantityStepper${compact ? ' (compact)' : ''}: +/- buttons are 48x48 and labelled', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: QuantityStepper(value: 2, onChanged: (_) {}, compact: compact),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      for (final label in ['Decrease quantity', 'Increase quantity']) {
        final finder = find.bySemanticsLabel(label);
        expect(finder, findsOneWidget, reason: '$label is announced');
        final size = tester.getSize(finder);
        expect(size.width, greaterThanOrEqualTo(48), reason: '$label width');
        expect(size.height, greaterThanOrEqualTo(48), reason: '$label height');
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }
}
