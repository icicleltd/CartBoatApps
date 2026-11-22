import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Smallest comfortable touch target (Android's 48dp guideline; WCAG 2.5.8 asks for 24).
const double kMinTapTarget = 48;

/// Gives any widget a soft, springy press: it sinks slightly on touch and
/// settles back on release. Cheaper than ink ripples and reads as "physical".
///
/// It is also the app's button primitive, so it announces itself to screen
/// readers: pass [semanticLabel] when the child has no readable text (icon
/// buttons), and [selected] for toggles/filter chips. [minTapTarget] grows the
/// hit area (not the visuals) to at least that many dp.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.96,
    this.haptic = false,
    this.behavior = HitTestBehavior.opaque,
    this.semanticLabel,
    this.selected,
    this.minTapTarget = 0,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;
  final HitTestBehavior behavior;
  final String? semanticLabel;
  final bool? selected;
  final double minTapTarget;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
    reverseDuration: const Duration(milliseconds: 260),
  );
  late final Animation<double> _scale = Tween(
    begin: 1.0,
    end: widget.scale,
  ).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut, reverseCurve: Curves.easeOutBack));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _enabled => widget.onTap != null || widget.onLongPress != null;

  @override
  Widget build(BuildContext context) {
    Widget body = ScaleTransition(scale: _scale, child: widget.child);
    final min = widget.minTapTarget;
    if (min > 0) {
      // Grow the touch area only: the visible child keeps its own size.
      body = ConstrainedBox(
        constraints: BoxConstraints(minWidth: min, minHeight: min),
        child: Center(widthFactor: 1, heightFactor: 1, child: body),
      );
    }
    return Semantics(
      button: true,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: widget.behavior,
        onTapDown: _enabled ? (_) => _c.forward() : null,
        onTapUp: _enabled ? (_) => _c.reverse() : null,
        onTapCancel: _enabled ? () => _c.reverse() : null,
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress,
        child: body,
      ),
    );
  }
}
