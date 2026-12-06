import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../core/network/api_client.dart';
import '../data/models/sale.dart';
import '../data/models/seller_order.dart';
import '../data/repositories/seller_order_repository.dart';
import 'merchant_providers.dart';

/// What the online orders list shows: one status (null = all) and a search text.
class SellerOrdersQuery {
  const SellerOrdersQuery({this.status, this.search = ''});

  final String? status;
  final String search;

  @override
  bool operator ==(Object other) => other is SellerOrdersQuery && other.status == status && other.search == search;

  @override
  int get hashCode => Object.hash(status, search);
}

class SellerOrdersState {
  const SellerOrdersState({
    this.items = const [],
    this.page = 0,
    this.total = 0,
    this.hasNext = true,
    this.loading = true,
    this.loadingMore = false,
    this.error,
    this.statusCounts = const {},
  });

  final List<SellerOrder> items;
  final int page;
  final int total;
  final bool hasNext;
  final bool loading;
  final bool loadingMore;
  final ApiException? error;
  final Map<String, int> statusCounts;

  SellerOrdersState copyWith({
    List<SellerOrder>? items,
    int? page,
    int? total,
    bool? hasNext,
    bool? loading,
    bool? loadingMore,
    ApiException? error,
    bool clearError = false,
    Map<String, int>? statusCounts,
  }) => SellerOrdersState(
    items: items ?? this.items,
    page: page ?? this.page,
    total: total ?? this.total,
    hasNext: hasNext ?? this.hasNext,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
    statusCounts: statusCounts ?? this.statusCounts,
  );
}

/// Infinite, paginated list of the shop's online orders.
class SellerOrdersController extends Notifier<SellerOrdersState> {
  SellerOrdersController(this.query);
  final SellerOrdersQuery query;

  static const pageSize = 20;

  @override
  SellerOrdersState build() {
    Future.microtask(refresh);
    return const SellerOrdersState();
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final page = await ref
          .read(sellerOrderRepositoryProvider)
          .orders(page: 1, limit: pageSize, status: query.status, search: query.search);
      if (!ref.mounted) return;
      state = SellerOrdersState(
        items: page.items,
        page: 1,
        total: page.total,
        hasNext: page.hasNext,
        loading: false,
        statusCounts: page.statusCounts,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: ApiException.from(e));
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasNext || state.error != null) return;
    state = state.copyWith(loadingMore: true);
    try {
      final next = state.page + 1;
      final page = await ref
          .read(sellerOrderRepositoryProvider)
          .orders(page: next, limit: pageSize, status: query.status, search: query.search);
      if (!ref.mounted) return;
      final seen = state.items.map((o) => o.id).toSet();
      state = state.copyWith(
        items: [...state.items, ...page.items.where((o) => !seen.contains(o.id))],
        page: next,
        hasNext: page.hasNext,
        loadingMore: false,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(loadingMore: false, hasNext: false);
    }
  }
}

final sellerOrdersProvider = NotifierProvider.autoDispose.family<SellerOrdersController, SellerOrdersState, SellerOrdersQuery>(
  SellerOrdersController.new,
);

/// One package with its history. Keyed by the PARENT order id.
final sellerOrderDetailProvider = FutureProvider.autoDispose.family<SellerOrderDetail, String>(
  (ref, orderId) => ref.watch(sellerOrderRepositoryProvider).order(orderId),
);

/// What the POS sales history shows.
class SalesHistoryQuery {
  const SalesHistoryQuery({this.period = SalesPeriod.today, this.search = ''});

  final SalesPeriod period;
  final String search;

  @override
  bool operator ==(Object other) => other is SalesHistoryQuery && other.period == period && other.search == search;

  @override
  int get hashCode => Object.hash(period, search);
}

class SalesHistoryState {
  const SalesHistoryState({
    this.items = const [],
    this.page = 0,
    this.total = 0,
    this.hasNext = true,
    this.loading = true,
    this.loadingMore = false,
    this.error,
    this.summary = const SalesSummary(),
  });

  final List<SaleHistoryRow> items;
  final int page;
  final int total;
  final bool hasNext;
  final bool loading;
  final bool loadingMore;
  final ApiException? error;
  final SalesSummary summary;

  SalesHistoryState copyWith({
    List<SaleHistoryRow>? items,
    int? page,
    bool? hasNext,
    bool? loading,
    bool? loadingMore,
    ApiException? error,
    bool clearError = false,
  }) => SalesHistoryState(
    items: items ?? this.items,
    page: page ?? this.page,
    total: total,
    hasNext: hasNext ?? this.hasNext,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
    summary: summary,
  );
}

class SalesHistoryController extends Notifier<SalesHistoryState> {
  SalesHistoryController(this.query);
  final SalesHistoryQuery query;

  static const pageSize = 20;

  @override
  SalesHistoryState build() {
    Future.microtask(refresh);
    return const SalesHistoryState();
  }

  Future<void> refresh() async {
    if (!ref.mounted) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final page = await ref
          .read(sellerOrderRepositoryProvider)
          .sales(period: query.period, search: query.search, page: 1, limit: pageSize);
      if (!ref.mounted) return;
      state = SalesHistoryState(
        items: page.items,
        page: 1,
        total: page.total,
        hasNext: page.hasNext,
        loading: false,
        summary: page.summary,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(loading: false, error: ApiException.from(e));
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasNext || state.error != null) return;
    state = state.copyWith(loadingMore: true);
    try {
      final next = state.page + 1;
      final page = await ref
          .read(sellerOrderRepositoryProvider)
          .sales(period: query.period, search: query.search, page: next, limit: pageSize);
      if (!ref.mounted) return;
      final seen = state.items.map((r) => r.id).toSet();
      state = state.copyWith(
        items: [...state.items, ...page.items.where((r) => !seen.contains(r.id))],
        page: next,
        hasNext: page.hasNext,
        loadingMore: false,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(loadingMore: false, hasNext: false);
    }
  }
}

final salesHistoryProvider = NotifierProvider.autoDispose.family<SalesHistoryController, SalesHistoryState, SalesHistoryQuery>(
  SalesHistoryController.new,
);

/// Drops every cached order list / detail (and the dashboard counters) so they refetch.
/// Call it as `refreshOrders(ref.invalidate)` after a status change or a new sale.
void refreshOrders(void Function(ProviderOrFamily provider) invalidate) {
  invalidate(sellerOrdersProvider);
  invalidate(sellerOrderDetailProvider);
  invalidate(salesHistoryProvider);
  invalidate(dashboardStatsProvider);
}
