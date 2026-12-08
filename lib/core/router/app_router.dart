import '../l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/product.dart';
import '../../data/repositories/order_repository.dart';
import '../../features/account/about_screen.dart';
import '../../features/account/account_screen.dart';
import '../../features/account/delete_account_screen.dart';
import '../../features/safety/blocked_shops_screen.dart';
import '../../features/shops/shop_screen.dart';
import '../../features/shops/shops_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/cart/cart_screen.dart';
import '../../features/catalog/product_list_screen.dart';
import '../../features/categories/explore_screen.dart';
import '../../features/checkout/checkout_screen.dart';
import '../../features/checkout/order_success_screen.dart';
import '../../features/checkout/payment_webview_screen.dart';
import '../../features/legal/legal_page_screen.dart';
import '../../features/auth/verify_signup_screen.dart';
import '../../features/chat/chat_thread_screen.dart';
import '../../features/chat/messages_screen.dart';
import '../../features/rewards/rewards_screen.dart';
import '../../features/reviews/review_purchases_screen.dart';
import '../../features/support/support_screens.dart';
import '../../features/tracking/track_order_screen.dart';
import '../../features/tracking/tracking_result_screen.dart';
import '../../data/models/tracking.dart';
import '../../data/repositories/auth_repository.dart';
import '../../features/home/home_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/orders/order_detail_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/product/product_detail_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/seller/become_seller_screen.dart';
import '../../features/seller/verify_otp_screen.dart';
import '../../features/shell/main_shell.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/wishlist/wishlist_screen.dart';
import '../../features/merchant/home/merchant_home_screen.dart';
import '../../features/merchant/more/merchant_more_screen.dart';
import '../../features/merchant/more/more_routes.dart';
import '../../features/merchant/orders/merchant_orders_screen.dart';
import '../../features/merchant/orders/orders_routes.dart';
import '../../features/merchant/pos/pos_routes.dart';
import '../../features/merchant/pos/pos_screen.dart';
import '../../features/merchant/shell/merchant_pending_screen.dart';
import '../../features/merchant/shell/merchant_shell.dart';
import '../../features/merchant/stock/stock_routes.dart';
import '../../features/merchant/stock/stock_screen.dart';
import '../../state/auth_controller.dart';
import '../../state/shopping_mode.dart';
import '../theme/transitions.dart';
import 'merchant_paths.dart';
import 'merchant_redirect.dart';
import 'routes.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.onDispose(refresh.dispose);

  String? redirect(BuildContext context, GoRouterState state) =>
      merchantRedirect(ref.read(currentUserProvider), state.matchedLocation, shopping: ref.read(shoppingModeProvider));

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Paths.splash,
    debugLogDiagnostics: false,
    refreshListenable: refresh,
    redirect: redirect,
    routes: [
      GoRoute(
        path: Paths.splash,
        pageBuilder: (context, state) => NoTransitionPage(key: state.pageKey, child: const SplashScreen()),
      ),
      GoRoute(
        path: Paths.onboarding,
        pageBuilder: (context, state) => riseUpPage(key: state.pageKey, child: const OnboardingScreen()),
      ),
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            FadeThroughBranches(currentIndex: shell.currentIndex, children: children),
        pageBuilder: (context, state, shell) => riseUpPage(
          key: state.pageKey,
          child: MainShell(shell: shell),
        ),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Paths.home, builder: (context, state) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Paths.explore, builder: (context, state) => const ExploreScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Paths.cart, builder: (context, state) => const CartScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Paths.account, builder: (context, state) => const AccountScreen())],
          ),
        ],
      ),
      GoRoute(
        path: MPaths.pending,
        pageBuilder: (context, state) => NoTransitionPage(key: state.pageKey, child: const MerchantPendingScreen()),
      ),
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            FadeThroughBranches(currentIndex: shell.currentIndex, children: children),
        pageBuilder: (context, state, shell) => riseUpPage(
          key: state.pageKey,
          child: MerchantShell(shell: shell),
        ),
        // order = bottom bar order: Store, Orders, POS, Stock, More
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: MPaths.store, builder: (context, state) => const MerchantHomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: MPaths.orders, builder: (context, state) => const MerchantOrdersScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: MPaths.pos, builder: (context, state) => const PosScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: MPaths.stock, builder: (context, state) => const StockScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: MPaths.more, builder: (context, state) => const MerchantMoreScreen())],
          ),
        ],
      ),
      // pushed over the merchant shell (each feature owns its file)
      ...merchantPosRoutes(),
      ...merchantOrdersRoutes(),
      ...merchantStockRoutes(),
      ...merchantMoreRoutes(),
      GoRoute(
        path: '/product/:slug',
        builder: (context, state) {
          final args = state.extra is ProductRouteArgs ? state.extra as ProductRouteArgs : const ProductRouteArgs();
          return ProductDetailScreen(slug: state.pathParameters['slug']!, initial: args.summary, heroTag: args.heroTag);
        },
      ),
      GoRoute(
        path: Paths.products,
        builder: (context, state) {
          final extra = state.extra;
          if (extra is ProductListArgs) return ProductListScreen(args: extra);
          final q = state.uri.queryParameters;
          return ProductListScreen(
            args: ProductListArgs(
              title: q['title'] ?? (q['q'] != null ? '"${q['q']}"' : Strings.active.t('g.fallback.all_products')),
              query: ProductQuery(
                search: q['q'],
                categorySlug: q['category'],
                tag: q['tag'],
                onlyDiscounted: q['sale'] == 'true',
                condition: q['type'] == null ? null : ProductCondition.fromApi(q['type']),
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: Paths.search,
        pageBuilder: (context, state) => riseUpPage(key: state.pageKey, child: const SearchScreen()),
      ),
      GoRoute(path: Paths.checkout, builder: (context, state) => const CheckoutScreen()),
      GoRoute(
        path: Paths.payment,
        builder: (context, state) => PaymentWebViewScreen(url: state.extra is String ? state.extra as String : ''),
      ),
      GoRoute(
        path: Paths.orderSuccess,
        pageBuilder: (context, state) => riseUpPage(
          key: state.pageKey,
          child: OrderSuccessScreen(
            orders: state.extra is List<PlacedOrder> ? state.extra as List<PlacedOrder> : const [],
            // `extra` does not survive a process restart; the query string does.
            orderId: state.uri.queryParameters['orderId'],
            token: state.uri.queryParameters['t'],
          ),
        ),
      ),
      GoRoute(
        path: Paths.login,
        pageBuilder: (context, state) => slideUpPage(key: state.pageKey, child: const LoginScreen()),
      ),
      GoRoute(
        path: Paths.register,
        builder: (context, state) => RegisterScreen(merchant: state.uri.queryParameters['as'] == 'merchant'),
      ),
      GoRoute(path: Paths.becomeSeller, builder: (context, state) => const BecomeSellerScreen()),
      GoRoute(
        path: Paths.forgotPassword,
        builder: (context, state) =>
            ForgotPasswordScreen(initialIdentifier: state.extra is String ? state.extra as String : null),
      ),
      GoRoute(
        path: Paths.verifySignup,
        builder: (context, state) => state.extra is SignupChallenge
            ? VerifySignupScreen(challenge: state.extra as SignupChallenge)
            : const LoginScreen(),
      ),
      GoRoute(path: Paths.track, builder: (context, state) => const TrackOrderScreen()),
      // /track/result must come before /track/:token
      GoRoute(
        path: Paths.trackResult,
        builder: (context, state) => state.extra is TrackedOrder
            ? TrackingResultScreen(order: state.extra as TrackedOrder)
            : const TrackOrderScreen(),
      ),
      GoRoute(
        path: '${Paths.track}/:token',
        builder: (context, state) => TrackingResultScreen(token: state.pathParameters['token']!),
      ),
      GoRoute(
        path: Paths.verifyOtp,
        builder: (context, state) => VerifyOtpScreen(email: state.extra is String ? state.extra as String : ''),
      ),
      GoRoute(
        path: Paths.orders,
        builder: (context, state) => const OrdersScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => OrderDetailScreen(orderId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(path: Paths.notifications, builder: (context, state) => const NotificationsScreen()),
      GoRoute(path: Paths.wishlist, builder: (context, state) => const WishlistScreen()),
      GoRoute(path: Paths.about, builder: (context, state) => const AboutScreen()),
      GoRoute(path: Paths.deleteAccount, builder: (context, state) => const DeleteAccountScreen()),
      GoRoute(path: Paths.blockedShops, builder: (context, state) => const BlockedShopsScreen()),
      GoRoute(path: Paths.shops, builder: (context, state) => const ShopsScreen()),
      GoRoute(path: '/shop/:slug', builder: (context, state) => ShopScreen(slug: state.pathParameters['slug']!)),
      GoRoute(
        path: '${Paths.legal}/:kind',
        builder: (context, state) =>
            LegalPageScreen(kind: LegalKind.fromName(state.pathParameters['kind']) ?? LegalKind.terms),
      ),
      GoRoute(path: Paths.rewards, builder: (context, state) => const RewardsScreen()),
      GoRoute(path: Paths.reviewPurchases, builder: (context, state) => const ReviewPurchasesScreen()),
      GoRoute(
        path: Paths.messages,
        builder: (context, state) => const MessagesScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => ChatThreadScreen(kind: ChatKind.inquiry, id: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: Paths.support,
        builder: (context, state) => const SupportScreen(),
        routes: [
          // must stay above ':id'
          GoRoute(
            path: 'new',
            builder: (context, state) {
              final args = state.extra is Map ? state.extra as Map : const {};
              return NewTicketScreen(orderId: args['orderId'] as String?, orderNumber: args['orderNumber'] as String?);
            },
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) => ChatThreadScreen(kind: ChatKind.support, id: state.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );

  // Signing in / out (or approval) flips between the shopper and the merchant experience.
  ref.listen(currentUserProvider, (prev, next) {
    final wasMerchant = prev?.isMerchant ?? false;
    final isMerchant = next?.isMerchant ?? false;
    if (!isMerchant) ref.read(shoppingModeProvider.notifier).set(false);
    if (isMerchant && !wasMerchant) {
      router.go(next!.shopApproved ? MPaths.store : MPaths.pending);
    } else if (!isMerchant && wasMerchant) {
      router.go(Paths.home);
    } else if (isMerchant && prev?.shopApproved != next?.shopApproved) {
      router.go(next!.shopApproved ? MPaths.store : MPaths.pending);
    }
    refresh.value++;
  });
  return router;
});
