import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';

/// Six boxes backed by one invisible field: supports paste and SMS/email
/// one-time-code autofill.
class OtpCodeBoxes extends StatelessWidget {
  const OtpCodeBoxes({
    super.key,
    required this.controller,
    required this.focus,
    required this.onChanged,
    this.length = 6,
    this.shake = 0,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final int length;

  /// Bump to replay the shake animation after a wrong code.
  final int shake;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = controller.text;
    final boxes = Row(
      children: [
        for (var i = 0; i < length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: AnimatedContainer(
              duration: Motion.fast,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: i == text.length && focus.hasFocus
                      ? p.primary
                      : (i < text.length ? p.primary.withValues(alpha: 0.4) : p.line),
                  width: i == text.length && focus.hasFocus ? 2 : 1.4,
                ),
              ),
              child: AnimatedSwitcher(
                duration: Motion.fast,
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: Text(
                  i < text.length ? text[i] : '',
                  key: ValueKey('$i-${i < text.length ? text[i] : ''}'),
                  style: context.text.headlineSmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ),
          ),
        ],
      ],
    );
    return GestureDetector(
      onTap: () => focus.requestFocus(),
      child: Stack(
        children: [
          boxes.animate(key: ValueKey(shake), target: shake > 0 ? 1 : 0).shakeX(hz: 5, amount: 6, duration: 420.ms),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: controller,
                focusNode: focus,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: length,
                showCursor: false,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: onChanged,
                decoration: const InputDecoration(counterText: '', border: InputBorder.none, filled: false),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
