import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart' show rootNavigatorKey;
import '../../../core/router/merchant_paths.dart';
import '../../../data/models/sale.dart';
import 'checkout_screen.dart';
import 'pos_done_screen.dart';
import 'printer_settings_screen.dart';

/// Routes pushed over the merchant shell by the POS feature (they cover the bottom navigation).
List<RouteBase> merchantPosRoutes() => <RouteBase>[
  GoRoute(
    path: MPaths.posCheckout,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const CheckoutScreen(),
  ),
  GoRoute(
    path: MPaths.posDone,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) {
      final extra = state.extra;
      if (extra is PosDoneArgs) return PosDoneScreen(args: extra);
      // `extra` does not survive a process restart: nothing to show, back to the POS
      return const _BackToPos();
    },
  ),
  GoRoute(
    path: MPaths.printer,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const PrinterSettingsScreen(),
  ),
];

class _BackToPos extends StatefulWidget {
  const _BackToPos();

  @override
  State<_BackToPos> createState() => _BackToPosState();
}

class _BackToPosState extends State<_BackToPos> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(MPaths.pos);
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
