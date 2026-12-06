import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/sale.dart';
import '../models/seller_order.dart';

/// A shop's online orders (`/sub-orders`) and its POS / online sales history (`/sales/my`).
class SellerOrderRepository {
  SellerOrderRepository(this._api);
  final ApiClient _api;

  /// [status] is one of [kSellerOrderStatuses]; null lists every package.
  Future<SellerOrderPage> orders({int page = 1, int limit = 20, String? status, String? search}) async {
    final res = await _api.get(
      '/sub-orders',
      query: {'page': page, 'limit': limit, 'status': status, 'search': search?.trim()},
    );
    final pagination = asJson(res['pagination']);
    final counts = asJson(asJson(res['meta'])['statusCounts']);
    return SellerOrderPage(
      items: asJsonList(res['data']).map(SellerOrder.fromJson).where((o) => o.id.isNotEmpty).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total']),
      hasNext: boolOf(pagination['hasNext']),
      statusCounts: {for (final e in counts.entries) e.key: intOf(e.value)},
    );
  }

  /// [orderId] is the PARENT order id (the `orderId` of a list row).
  Future<SellerOrderDetail> order(String orderId) async {
    final res = await _api.get('/sub-orders/${Uri.encodeComponent(orderId)}');
    return SellerOrderDetail.fromJson(asJson(res['data']));
  }

  /// Moves a package along. [subOrderId] is the package id (`_id` of a list row).
  Future<void> updateStatus(
    String subOrderId,
    String status, {
    String? note,
    ShipDetails? ship,
    bool restock = false,
  }) async {
    final courier = ship?.courierName.trim() ?? '';
    final tracking = ship?.trackingNumber.trim() ?? '';
    final reason = note?.trim() ?? '';
    await _api.patch(
      '/sub-orders/${Uri.encodeComponent(subOrderId)}/status',
      body: {
        'status': status,
        if (reason.isNotEmpty) 'note': reason,
        if (courier.isNotEmpty) 'courierName': courier,
        if (tracking.isNotEmpty) 'trackingNumber': tracking,
        if (status == 'returned') 'restock': restock,
      },
    );
  }

  /// Puts the goods of a returned package back on the shelf. False when it was done already.
  Future<bool> restock(String subOrderId) async {
    final res = await _api.post('/sub-orders/${Uri.encodeComponent(subOrderId)}/restock');
    return boolOf(asJson(res['data'])['restocked']);
  }

  /// POS sales (and optionally online ones) of a period, newest first.
  Future<SalesHistoryPage> sales({
    SalesPeriod period = SalesPeriod.today,
    String channel = 'pos',
    String? search,
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _api.get(
      '/sales/my',
      query: {'channel': channel, 'period': period.api, 'search': search?.trim(), 'page': page, 'limit': limit},
    );
    final pagination = asJson(res['pagination']);
    return SalesHistoryPage(
      items: asJsonList(res['data']).map(SaleHistoryRow.fromJson).where((r) => r.id.isNotEmpty).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total']),
      hasNext: boolOf(pagination['hasNext']),
      summary: SalesSummary.fromJson(asJson(asJson(res['meta'])['summary'])),
    );
  }
}

final sellerOrderRepositoryProvider = Provider((ref) => SellerOrderRepository(ref.watch(apiClientProvider)));
