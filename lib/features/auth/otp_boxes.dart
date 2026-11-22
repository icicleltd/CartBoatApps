import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';

/// Six boxes backed by one real, focusable text field. Supports paste and SMS /
/// email one-time-code autofill.
///
/// Accessibility: the visible boxes are decoration only (excluded from the
/// semantics tree). The text field that sits over them is what a screen reader
/// finds: it is NOT wrapped in `Opacity(0)` (that removes it from semantics),
/// its text and cursor are just painted transparent. Its label and value
/// ("1 2 3") are announced, and double-tap focuses it.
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
    final boxes = ExcludeSemantics(
      child: Row(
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
                        : (i < text.length ? p.primary.withValues(alpha: 0.4) : p.fieldLine),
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
      ),
    );
    // No outer GestureDetector: the transparent TextField fills the whole stack,
    // so tapping anywhere already focuses it, and a GestureDetector here would
    // only add an unlabeled tappable node to the semantics tree.
    return Stack(
      children: [
        boxes.animate(key: ValueKey(shake), target: shake > 0 ? 1 : 0).shakeX(hz: 5, amount: 6, duration: 420.ms),
        Positioned.fill(
          child: Semantics(
            label: context.tr('otp.semantic', {'n': length}),
            hint: context.tr('otp.semantic.hint'),
            child: TextField(
              controller: controller,
              focusNode: focus,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              maxLength: length,
              showCursor: false,
              enableInteractiveSelection: false,
              style: const TextStyle(color: Colors.transparent),
              cursorColor: Colors.transparent,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: onChanged,
              decoration: const InputDecoration(
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
