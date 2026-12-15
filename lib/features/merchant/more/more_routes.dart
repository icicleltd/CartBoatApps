import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart' show rootNavigatorKey;
import '../../../core/router/merchant_paths.dart';
import 'accounts_screen.dart';
import 'categories_screen.dart';
import 'coupons_screen.dart';
import 'customers_screen.dart';
import 'dropship_screen.dart';
import 'qr_screen.dart';
import 'reports_screen.dart';
import 'shop_profile_screen.dart';

/// Screens opened from the More tab. They sit on the root navigator so they cover the bottom bar.
List<RouteBase> merchantMoreRoutes() => <RouteBase>[
  GoRoute(
    path: MPaths.reports,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const ReportsScreen(),
  ),
  GoRoute(
    path: MPaths.customers,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const CustomersScreen(),
  ),
  GoRoute(
    path: MPaths.coupons,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const CouponsScreen(),
  ),
  GoRoute(
    path: MPaths.accounts,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const AccountsScreen(),
  ),
  GoRoute(
    path: MPaths.categories,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const CategoriesScreen(),
  ),
  GoRoute(path: MPaths.qr, parentNavigatorKey: rootNavigatorKey, builder: (context, state) => const QrScreen()),
  GoRoute(
    path: MPaths.dropship,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const DropshipScreen(),
  ),
  GoRoute(
    path: MPaths.shop,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, state) => const ShopProfileScreen(),
  ),
];
