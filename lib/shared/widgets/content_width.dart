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

/// Widest the WHOLE app column gets. Phones are narrower, so nothing changes
/// there; on a tablet, a foldable or a landscape phone every screen (lists,
/// carts, orders, rewards, support, tracking...) stays a readable column instead
/// of stretching edge to edge. Forms and chat are capped further, to
/// [kMaxContentWidth], by [ContentWidth].
const double kMaxAppWidth = 720;

/// Centres the app in a [kMaxAppWidth] column on wide screens. [MediaQuery] is
/// narrowed too, so layouts that size themselves from the screen width (grids,
/// carousels, hero cards) fit the column rather than the physical screen.
class AppFrame extends StatelessWidget {
  const AppFrame({super.key, required this.child, this.background});

  final Widget child;

  /// Colour shown on either side of the column.
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width <= kMaxAppWidth) return child;
    return ColoredBox(
      color: background ?? const Color(0x00000000),
      child: Center(
        child: SizedBox(
          width: kMaxAppWidth,
          child: MediaQuery(
            data: mq.copyWith(size: Size(kMaxAppWidth, mq.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}
