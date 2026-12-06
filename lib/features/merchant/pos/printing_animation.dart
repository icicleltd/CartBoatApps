import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/printing/print_flow.dart';
import '../../../core/theme/app_colors.dart';

/// How far a stuttering thermal printer has fed the paper when the roll has moved [v] (0..1)
/// of the way: the paper advances in [steps] short bursts with a tiny rest between them.
double stutterFeed(double v, {int steps = 14}) {
  final s = v.clamp(0.0, 1.0) * steps;
  final i = s.floor().clamp(0, steps - 1);
  final f = s - i;
  const burst = 0.62; // share of each step the roll is actually turning
  final eased = f >= burst ? 1.0 : Curves.easeOutCubic.transform(f / burst);
  return ((i + eased) / steps).clamp(0.0, 1.0);
}

/// The receipt coming out of a thermal printer: a printer body with a paper slot and a status
/// light, the paper feeding out in short bursts with the real receipt printed onto it top to
/// bottom, a zig-zag leading edge, and a tear-off when the print is done.
///
/// It follows [phase]: it feeds while [PrintPhase.printing] (holding just short of the end until
/// the printer reports back), finishes and tears off on [PrintPhase.printed], shows a preview
/// on [PrintPhase.unavailable], stops dead on [PrintPhase.failed].
class PrintingAnimation extends StatefulWidget {
  const PrintingAnimation({
    super.key,
    required this.phase,
    required this.receipt,
    this.feedDuration = const Duration(milliseconds: 2400),
    this.maxPaperHeight,
  });

  final PrintPhase phase;

  /// The drawn receipt; null while it is still being prepared.
  final ui.Image? receipt;

  /// Time the paper needs to come out completely (the print never looks faster than this).
  final Duration feedDuration;
  final double? maxPaperHeight;

  @override
  State<PrintingAnimation> createState() => _PrintingAnimationState();
}

class _PrintingAnimationState extends State<PrintingAnimation> with TickerProviderStateMixin {
  static const _steps = 14;
  static const _holdAt = 0.92;

  late final AnimationController _feed = AnimationController(vsync: this, duration: widget.feedDuration)
    ..addListener(_onFeedTick);
  late final AnimationController _tear = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  int _lastStep = 0;

  @override
  void initState() {
    super.initState();
    _enter(widget.phase, null);
  }

  @override
  void didUpdateWidget(covariant PrintingAnimation old) {
    super.didUpdateWidget(old);
    if (old.phase != widget.phase) _enter(widget.phase, old.phase);
  }

  @override
  void dispose() {
    _feed.dispose();
    _tear.dispose();
    _blink.dispose();
    super.dispose();
  }

  void _onFeedTick() {
    final step = (stutterStep(_feed.value));
    if (step != _lastStep) {
      _lastStep = step;
      if (_feed.isAnimating) HapticFeedback.selectionClick();
    }
  }

  static int stutterStep(double v) => (v.clamp(0.0, 1.0) * _steps).floor();

  Duration _timeTo(double target) {
    final remaining = (target - _feed.value).clamp(0.0, 1.0);
    return Duration(milliseconds: math.max(240, (widget.feedDuration.inMilliseconds * remaining).round()));
  }

  void _enter(PrintPhase phase, PrintPhase? from) {
    switch (phase) {
      case PrintPhase.preparing:
        _blink.stop();
        _feed.value = 0;
        _tear.value = 0;
      case PrintPhase.ready:
        _blink.stop();
        _feed.value = 1;
        _tear.value = 0;
      case PrintPhase.printing:
        _tear.value = 0;
        if (_feed.value >= 0.99 || from == PrintPhase.failed) _feed.value = 0;
        _blink.repeat(reverse: true);
        _feed.animateTo(_holdAt, duration: _timeTo(_holdAt), curve: Curves.linear);
      case PrintPhase.printed:
        _blink.stop();
        _feed.animateTo(1, duration: _timeTo(1), curve: Curves.linear).whenComplete(() {
          if (!mounted || widget.phase != PrintPhase.printed) return;
          HapticFeedback.mediumImpact();
          _tear.forward();
        });
      case PrintPhase.unavailable:
        _blink.stop();
        _feed.animateTo(1, duration: _timeTo(1), curve: Curves.linear);
      case PrintPhase.failed:
        _blink.stop();
        _feed.stop();
    }
  }

  Color _led(BuildContext context) {
    final p = context.palette;
    return switch (widget.phase) {
      PrintPhase.preparing => p.warning,
      PrintPhase.ready => p.success,
      PrintPhase.printing => Color.lerp(p.warning, const Color(0xFFFFE08A), _blink.value)!,
      PrintPhase.printed => p.success,
      PrintPhase.failed => p.danger,
      PrintPhase.unavailable => p.muted,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final bodyW = math.min(box.maxWidth.isFinite ? box.maxWidth : 320.0, 320.0);
          const bodyH = 84.0;
          final image = widget.receipt;
          final maxH = widget.maxPaperHeight ?? (box.maxHeight.isFinite ? box.maxHeight - bodyH + 8 : 380.0);
          var paperW = bodyW * 0.78;
          var paperH = image == null ? 0.0 : paperW * image.height / image.width;
          if (paperH > maxH) {
            paperW = math.max(120.0, paperW * maxH / paperH);
            paperH = math.min(maxH, image == null ? 0.0 : paperW * image.height / image.width);
          }
          final fullH = image == null ? 0.0 : paperW * image.height / image.width;
          return SizedBox(
            width: bodyW,
            height: bodyH + paperH,
            child: AnimatedBuilder(
              animation: Listenable.merge([_feed, _tear, _blink]),
              builder: (context, _) {
                final fed = stutterFeed(_feed.value, steps: _steps);
                final stepFrac = (_feed.value * _steps) - (_feed.value * _steps).floor();
                final turning = _feed.isAnimating && stepFrac < 0.62;
                final t = _tear.value;
                // tear-off: a quick sideways tug, then the paper drops a little and settles slanted
                final tug = t < 0.3 ? math.sin(t / 0.3 * math.pi * 3) * 3.5 * (1 - t / 0.3) : 0.0;
                final drop = Curves.easeOutBack.transform(((t - 0.25) / 0.75).clamp(0.0, 1.0)) * 18;
                final slant = Curves.easeOut.transform(((t - 0.25) / 0.75).clamp(0.0, 1.0)) * -0.035;
                return Stack(
                  alignment: Alignment.topCenter,
                  clipBehavior: Clip.none,
                  children: [
                    if (image != null && paperH > 0)
                      Positioned(
                        top: bodyH - 12 + drop,
                        child: Transform.translate(
                          offset: Offset(tug, 0),
                          child: Transform.rotate(
                            angle: slant,
                            alignment: Alignment.topCenter,
                            child: _Paper(
                              key: const Key('print.paper'),
                              image: image,
                              width: paperW,
                              height: fullH > paperH ? paperH : fullH,
                              visible: fed,
                              torn: t > 0.25,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      top: turning ? (_feed.value * _steps).floor().isEven ? 0.8 : -0.8 : 0,
                      child: _PrinterBody(width: bodyW, height: bodyH, led: _led(context)),
                    ),
                    if (t > 0.5 && image != null)
                      Positioned(
                        top: bodyH + paperH * 0.5 - 22 + drop,
                        child: _PrintedBadge(
                          key: const Key('print.badge'),
                          progress: Curves.elasticOut.transform(((t - 0.5) / 0.5).clamp(0.0, 1.0)),
                        ),
                      ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _PrinterBody extends StatelessWidget {
  const _PrinterBody({required this.width, required this.height, required this.led});

  final double width;
  final double height;
  final Color led;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3A4458), Color(0xFF232A38)],
          ),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 18, offset: const Offset(0, 10))],
        ),
        child: Stack(
          children: [
            // the paper slot
            Positioned(
              left: 22,
              right: 22,
              bottom: 12,
              height: 9,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0E14),
                  borderRadius: BorderRadius.circular(5),
                  boxShadow: const [BoxShadow(color: Color(0x33FFFFFF), offset: Offset(0, 1))],
                ),
              ),
            ),
            // status light and a few "buttons"
            Positioned(
              left: 22,
              top: 20,
              child: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: led,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: led.withValues(alpha: 0.7), blurRadius: 9)],
                ),
              ),
            ),
            for (var i = 0; i < 3; i++)
              Positioned(
                right: 22 + i * 20.0,
                top: 21,
                child: Container(
                  width: 12,
                  height: 8,
                  decoration: BoxDecoration(color: const Color(0xFF4B566B), borderRadius: BorderRadius.circular(3)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Paper extends StatelessWidget {
  const _Paper({
    super.key,
    required this.image,
    required this.width,
    required this.height,
    required this.visible,
    required this.torn,
  });

  final ui.Image image;
  final double width;
  final double height;

  /// 0..1 of the paper that is out of the slot.
  final double visible;
  final bool torn;

  @override
  Widget build(BuildContext context) {
    final shown = (height * visible).clamp(0.0, height);
    return SizedBox(
      width: width,
      height: shown < 1 ? 1 : shown + 7,
      child: PhysicalShape(
        clipper: _PaperClipper(shown: shown, torn: torn),
        color: Colors.white,
        elevation: 5,
        shadowColor: Colors.black,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            height: height,
            child: ClipRect(
              child: FittedBox(
                fit: BoxFit.fitWidth,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: image.width.toDouble(),
                  height: image.height.toDouble(),
                  child: RawImage(image: image, filterQuality: FilterQuality.medium),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paper strip of height [shown] with a zig-zag bottom edge (the end of the paper that has
/// just come out) and, once torn off, a zig-zag top edge too.
class _PaperClipper extends CustomClipper<Path> {
  _PaperClipper({required this.shown, required this.torn});

  final double shown;
  final bool torn;

  static const _tooth = 7.0;

  @override
  Path getClip(Size size) {
    final w = size.width;
    final path = Path();
    if (torn) {
      path.moveTo(0, _tooth);
      for (var x = 0.0; x < w; x += _tooth * 2) {
        path.lineTo(math.min(x + _tooth, w), 0);
        path.lineTo(math.min(x + _tooth * 2, w), _tooth);
      }
    } else {
      path.moveTo(0, 0);
      path.lineTo(w, 0);
    }
    path.lineTo(w, shown);
    var x = w;
    var up = false;
    while (x > 0) {
      x = math.max(0, x - _tooth);
      path.lineTo(x, up ? shown : shown + _tooth);
      up = !up;
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(_PaperClipper old) => old.shown != shown || old.torn != torn;
}

class _PrintedBadge extends StatelessWidget {
  const _PrintedBadge({super.key, required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Transform.scale(
      scale: progress.clamp(0.0, 1.3),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: p.success,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [BoxShadow(color: p.success.withValues(alpha: 0.45), blurRadius: 14, offset: const Offset(0, 5))],
        ),
        child: AppIcon(PhosphorIconsBold.check, color: p.onPrimary, size: 22),
      ),
    );
  }
}

/// Convenience for screens that only want to know whether the paper is fully out.
bool printAnimationSettled(PrintPhase phase) =>
    phase == PrintPhase.printed || phase == PrintPhase.unavailable || phase == PrintPhase.ready;

