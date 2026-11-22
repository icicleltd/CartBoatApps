import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_client.dart';
import '../data/models/order.dart';
import '../data/repositories/order_repository.dart';
import 'auth_controller.dart';

class OrdersState {
  const OrdersState({
    this.items = const [],
    this.page = 0,
    this.hasNext = false,
    this.loading = true,
    this.loadingMore = false,
    this.error,
    this.loadMoreError,
  });

  final List<Order> items;
  final int page;
  final bool hasNext;
  final bool loading;
  final bool loadingMore;
  final ApiException? error;
  final ApiException? loadMoreError;

  OrdersState copyWith({
    List<Order>? items,
    int? page,
    bool? hasNext,
    bool? loading,
    bool? loadingMore,
    ApiException? error,
    ApiException? loadMoreError,
    bool clearError = false,
    bool clearLoadMoreError = false,
  }) => OrdersState(
    items: items ?? this.items,
    page: page ?? this.page,
    hasNext: hasNext ?? this.hasNext,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
    loadMoreError: clearLoadMoreError ? null : (loadMoreError ?? this.loadMoreError),
  );
}

/// Paginated orders for a status filter (`null` = all). Re-fetches when the user changes.
class OrdersController extends Notifier<OrdersState> {
  OrdersController(this.status);
  final String? status;

  @override
  OrdersState build() {
    ref.watch(currentUserProvider);
    Future.microtask(refresh);
    return const OrdersState();
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;
    state = state.copyWith(loading: state.items.isEmpty, clearError: true, clearLoadMoreError: true);
    try {
      final page = await ref.read(orderRepositoryProvider).list(status: status);
      if (!ref.mounted) return;
      state = OrdersState(items: page.items, page: 1, hasNext: page.hasNext, loading: false);
    } catch (e) {
      if (!ref.mounted) return;
      final err = ApiException.from(e);
      // A brand-new customer has no Customer record until the first order, and the
      // API answers 403 "Customer profile not found". That is "no orders yet".
      if (err.statusCode == 403 && err.message.toLowerCase().contains('profile not found')) {
        state = const OrdersState(loading: false);
        return;
      }
      state = state.copyWith(loading: false, error: err);
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasNext) return;
    state = state.copyWith(loadingMore: true, clearLoadMoreError: true);
    try {
      final next = state.page + 1;
      final page = await ref.read(orderRepositoryProvider).list(status: status, page: next);
      if (!ref.mounted) return;
      final seen = state.items.map((o) => '${o.id}|${o.subOrderId}').toSet();
      state = state.copyWith(
        items: [...state.items, ...page.items.where((o) => !seen.contains('${o.id}|${o.subOrderId}'))],
        page: next,
        hasNext: page.hasNext,
        loadingMore: false,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loadingMore: false, loadMoreError: ApiException.from(e));
    }
  }
}

final ordersProvider = NotifierProvider.autoDispose.family<OrdersController, OrdersState, String?>(
  OrdersController.new,
);

final orderDetailProvider = FutureProvider.autoDispose.family<Order, String>(
  (ref, id) => ref.watch(orderRepositoryProvider).byId(id),
);

class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.page = 0,
    this.hasNext = false,
    this.loading = true,
    this.loadingMore = false,
    this.error,
    this.loadMoreError,
  });

  final List<AppNotification> items;
  final int page;
  final bool hasNext;
  final bool loading;
  final bool loadingMore;
  final ApiException? error;
  final ApiException? loadMoreError;

  NotificationsState copyWith({
    List<AppNotification>? items,
    int? page,
    bool? hasNext,
    bool? loading,
    bool? loadingMore,
    ApiException? error,
    ApiException? loadMoreError,
    bool clearError = false,
    bool clearLoadMoreError = false,
  }) => NotificationsState(
    items: items ?? this.items,
    page: page ?? this.page,
    hasNext: hasNext ?? this.hasNext,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
    loadMoreError: clearLoadMoreError ? null : (loadMoreError ?? this.loadMoreError),
  );
}

/// Paginated notifications (`?page&limit`), loaded as the user scrolls.
class NotificationsController extends Notifier<NotificationsState> {
  static const pageSize = 20;

  @override
  NotificationsState build() {
    ref.watch(currentUserProvider);
    Future.microtask(refresh);
    return const NotificationsState();
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;
    state = state.copyWith(loading: state.items.isEmpty, clearError: true, clearLoadMoreError: true);
    try {
      final page = await ref.read(orderRepositoryProvider).notificationsPage(limit: pageSize);
      if (!ref.mounted) return;
      state = NotificationsState(items: page.items, page: 1, hasNext: page.hasNext, loading: false);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: ApiException.from(e));
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasNext) return;
    state = state.copyWith(loadingMore: true, clearLoadMoreError: true);
    try {
      final next = state.page + 1;
      final page = await ref.read(orderRepositoryProvider).notificationsPage(page: next, limit: pageSize);
      if (!ref.mounted) return;
      final seen = state.items.map((n) => n.id).toSet();
      state = state.copyWith(
        items: [...state.items, ...page.items.where((n) => !seen.contains(n.id))],
        page: next,
        hasNext: page.hasNext,
        loadingMore: false,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loadingMore: false, loadMoreError: ApiException.from(e));
    }
  }

  /// Loads every remaining page (capped) so "Mark all read" really covers all of them.
  Future<void> loadAll({int maxPages = 10}) async {
    var guard = 0;
    while (ref.mounted && state.hasNext && guard++ < maxPages) {
      await loadMore();
      if (state.loadMoreError != null) break;
    }
  }
}

final notificationsProvider = NotifierProvider.autoDispose<NotificationsController, NotificationsState>(
  NotificationsController.new,
);

/// Unread notifications for the bell / account badges. 0 for guests and on errors.
final unreadNotificationsProvider = FutureProvider.autoDispose<int>((ref) async {
  if (ref.watch(currentUserProvider) == null) return 0;
  try {
    return await ref.watch(orderRepositoryProvider).unreadNotificationCount();
  } catch (_) {
    return 0;
  }
});
