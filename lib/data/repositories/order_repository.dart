import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/order.dart';
import '../models/product.dart';

class PlacedOrder {
  const PlacedOrder({
    required this.id,
    required this.number,
    required this.total,
    required this.message,
    this.paymentUrl,
    this.tranId,
    this.trackingToken,
    this.trackingUrl,
    this.couponDiscount = 0,
    this.pointsDiscount = 0,
  });
  final String id;
  final String number;
  final double total;
  final String message;

  /// Set for online payments: the SSLCommerz page to open in a WebView.
  final String? paymentUrl;
  final String? tranId;

  /// Public tracking link token (SMS/email/QR use the same one).
  final String? trackingToken;
  final String? trackingUrl;

  /// What the server actually took off (already inside [total]).
  final double couponDiscount;
  final double pointsDiscount;

  bool get needsOnlinePayment => paymentUrl != null && paymentUrl!.isNotEmpty;
}

class OrderRepository {
  OrderRepository(this._api);
  final ApiClient _api;

  /// One request creates the whole order (the backend splits it per seller).
  Future<PlacedOrder> create(Map<String, dynamic> body) async {
    final res = await _api.post('/orders', body: body);
    final data = asJson(res['data']);
    final action = asJson(data['paymentAction']);
    return PlacedOrder(
      id: str(data['orderId'], ''),
      number: str(data['orderNumber'], ''),
      total: numOf(data['grandTotal']),
      message: str(res['message'], 'Order placed'),
      paymentUrl: action['type'] == 'redirect' ? str(action['url'], '') : null,
      tranId: action['type'] == 'redirect' ? str(action['tranId'], '') : null,
      trackingToken: strOrNull(data['trackingToken']),
      trackingUrl: strOrNull(data['trackingUrl']),
      couponDiscount: numOf(data['couponDiscount']),
      pointsDiscount: numOf(data['pointsDiscount']),
    );
  }

  /// Server-verified payment state: pending | paid | failed.
  Future<String> paymentStatus(String tranId) async {
    final res = await _api.get('/payments/status/$tranId');
    return str(asJson(res['data'])['status'], 'pending');
  }

  Future<Paged<Order>> list({int page = 1, String? status}) async {
    final res = await _api.get(
      '/orders',
      query: {'page': page, 'limit': 15, 'orderStatus': status, 'sortBy': 'createdAt', 'sortOrder': 'desc'},
    );
    final raw = res['data'];
    final list = raw is List ? asJsonList(raw) : asJsonList(pick(asJson(raw), ['orders', 'items', 'docs', 'data']));
    final pagination = asJson(res['pagination'] ?? asJson(raw)['pagination']);
    return Paged(
      items: list.map(Order.fromJson).toList(),
      page: intOf(pagination['page'], page),
      total: intOf(pagination['total'], list.length),
      hasNext: boolOf(pagination['hasNext']),
    );
  }

  Future<Order> byId(String id) async {
    final res = await _api.get('/orders/$id');
    final data = asJson(res['data']);
    return Order.fromJson(data['order'] is Map ? asJson(data['order']) : data);
  }

  Future<List<AppNotification>> notifications() async {
    final res = await _api.get('/notifications/');
    final raw = res['data'];
    final list = raw is List ? asJsonList(raw) : asJsonList(pick(asJson(raw), ['notifications', 'items', 'docs']));
    return list.map(AppNotification.fromJson).toList();
  }
}

final orderRepositoryProvider = Provider((ref) => OrderRepository(ref.watch(apiClientProvider)));
