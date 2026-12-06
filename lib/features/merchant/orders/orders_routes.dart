import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart' show rootNavigatorKey;
import '../../../core/router/merchant_paths.dart';
import '../../../data/models/sale.dart';
import 'merchant_order_detail_screen.dart';
import 'merchant_orders_screen.dart';
import 'sale_detail_screen.dart';

/// Routes pushed over the merchant shell by the orders feature (use `parentNavigatorKey:
/// rootNavigatorKey` so they cover the bottom navigation). Paths are in `MPaths`.
List<RouteBase> merchantOrdersRoutes() => <RouteBase>[
  GoRoute(
    path: '/m/orders/:id',
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => MerchantOrderDetailScreen(orderId: state.pathParameters['id']!),
  ),
  // the whole POS history, full screen (More → Sales history)
  GoRoute(
    path: MPaths.sales,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const MerchantOrdersScreen(initialSegment: OrdersSegment.pos, pushed: true),
  ),
  GoRoute(
    path: '/m/sales/:id',
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) {
      final row = state.extra;
      // opened from a link (no row to show): fall back to the list
      if (row is! SaleHistoryRow) return const MerchantOrdersScreen(initialSegment: OrdersSegment.pos, pushed: true);
      return SaleDetailScreen(row: row);
    },
  ),
];
