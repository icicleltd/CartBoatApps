import 'package:flutter/widgets.dart';

/// Widest a form / checkout / chat column should get. On a phone this changes
/// nothing; on a tablet, a foldable or a landscape screen (Android ignores the
/// portrait lock there) it stops forms stretching edge to edge.
const double kMaxContentWidth = 600;

/// Centres [child] and caps its width at [maxWidth]. Wrap a scroll view with it:
///
/// ```dart
/// ContentWidth(child: ListView(...))
/// ```
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = kMaxContentWidth});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
