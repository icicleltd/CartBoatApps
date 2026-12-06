import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart' show rootNavigatorKey;
import '../../../core/router/merchant_paths.dart';
import 'new_product_screen.dart';
import 'product_edit_screen.dart';

/// Routes pushed over the merchant shell by the stock feature (they cover the bottom bar).
/// `new` is registered before `product/:id` so it can never be read as an id.
List<RouteBase> merchantStockRoutes() => <RouteBase>[
  GoRoute(
    path: MPaths.newProduct,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const NewProductScreen(),
  ),
  GoRoute(
    path: '/m/stock/product/:id',
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => ProductEditScreen(productId: state.pathParameters['id']!),
  ),
];
