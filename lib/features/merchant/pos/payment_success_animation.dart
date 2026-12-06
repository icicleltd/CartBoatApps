import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';

/// The "payment accepted" moment of a card terminal: rings pulse out from a disc that pops in,
/// then a check mark draws itself. About 1.2 s; [onCompleted] fires once at the end.
class PaymentSuccessAnimation extends StatefulWidget {
  const PaymentSuccessAnimation({super.key, this.size = 160, this.onCompleted});

  final double size;
  final VoidCallback? onCompleted;

  @override
  State<PaymentSuccessAnimation> createState() => _PaymentSuccessAnimationState();
}

class _PaymentSuccessAnimationState extends State<PaymentSuccessAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  bool _ticked = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_ticked && _c.value >= 0.55) {
        _ticked = true;
        HapticFeedback.mediumImpact(); // the "beep" of the check landing
      }
    });
    _c.forward().whenComplete(() {
      if (mounted) widget.onCompleted?.call();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          key: const Key('pos.paymentSuccess'),
          painter: _SuccessPainter(t: _c.value, color: p.success, soft: p.successSoft, onColor: p.onPrimary),
        ),
      ),
    );
  }
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter({required this.t, required this.color, required this.soft, required this.onColor});

  final double t;
  final Color color;
  final Color soft;
  final Color onColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;

    // three rings pulsing out, one after the other
    for (var i = 0; i < 3; i++) {
      final local = ((t - i * 0.14) / 0.62).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final radius = r * (0.42 + 0.58 * Curves.easeOut.transform(local));
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = color.withValues(alpha: (1 - local) * 0.55),
      );
    }

    // the disc pops in
    final pop = Curves.easeOutBack.transform((t / 0.35).clamp(0.0, 1.0));
    canvas.drawCircle(c, r * 0.5 * 1.18 * pop, Paint()..color = soft);
    canvas.drawCircle(c, r * 0.5 * pop, Paint()..color = color);

    // the check draws itself
    final draw = Curves.easeInOut.transform(((t - 0.38) / 0.42).clamp(0.0, 1.0));
    if (draw > 0) {
      final s = r * 0.5;
      final path = Path()
        ..moveTo(c.dx - s * 0.42, c.dy + s * 0.02)
        ..lineTo(c.dx - s * 0.1, c.dy + s * 0.34)
        ..lineTo(c.dx + s * 0.46, c.dy - s * 0.3);
      for (final m in path.computeMetrics()) {
        canvas.drawPath(
          m.extractPath(0, m.length * draw),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = math.max(4, s * 0.17)
            ..color = onColor,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SuccessPainter old) => old.t != t || old.color != color;
}
