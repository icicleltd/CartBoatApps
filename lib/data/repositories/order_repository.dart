import '../../core/l10n/strings.dart';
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
    this.shippingTotal = 0,
  });
  final String id;
  final String number;
  final double total;
  final String message;

  /// Set for online payments: the SSLCommerz page to open in a WebView.
  final String? paymentUrl;
  final String? tranId;

  /// Delivery charge the SERVER applied (the app's own constant is only a preview).
  final double shippingTotal;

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
      message: str(res['message'], Strings.active.t('g.fallback.order_placed')),
      paymentUrl: action['type'] == 'redirect' ? str(action['url'], '') : null,
      tranId: action['type'] == 'redirect' ? str(action['tranId'], '') : null,
      shippingTotal: numOf(data['shippingTotal']),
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

  /// The signed-in customer's orders: one row per shop package
  /// (`GET /orders/my`). Each [Order.id] is the PARENT order id.
  Future<Paged<Order>> list({int page = 1, String? status, int limit = 15}) async {
    final res = await _api.get('/orders/my', query: {'page': page, 'limit': limit, 'status': status});
    final raw = res['data'];
    final list = raw is List ? asJsonList(raw) : asJsonList(pick(asJson(raw), ['orders', 'items', 'docs', 'data']));
    final pagination = asJson(res['pagination']);
    final total = intOf(pagination['total'], list.length);
    return Paged(
      items: list.map(Order.fromJson).toList(),
      page: intOf(pagination['page'], page),
      total: total,
      hasNext: pagination.containsKey('hasNext') ? boolOf(pagination['hasNext']) : page * limit < total,
    );
  }

  /// [orderId] is the PARENT order id (not a sub-order id).
  Future<Order> byId(String orderId) async {
    final res = await _api.get('/orders/$orderId');
    final data = asJson(res['data']);
    return Order.fromJson(data['order'] is Map ? asJson(data['order']) : data);
  }

  /// One page of notifications (`GET /notifications?page&limit`, server max 50 per page).
  Future<Paged<AppNotification>> notificationsPage({int page = 1, int limit = 20}) async {
    final res = await _api.get('/notifications/', query: {'page': page, 'limit': limit});
    final raw = res['data'];
    final list = raw is List ? asJsonList(raw) : asJsonList(pick(asJson(raw), ['notifications', 'items', 'docs']));
    final pagination = asJson(res['pagination']);
    final total = intOf(pagination['total'], list.length);
    return Paged(
      items: list.map(AppNotification.fromJson).toList(),
      page: intOf(pagination['page'], page),
      total: total,
      hasNext: pagination.containsKey('hasNext') ? boolOf(pagination['hasNext']) : page * limit < total,
    );
  }

  /// First page only (kept for callers that just need the latest items).
  Future<List<AppNotification>> notifications() async => (await notificationsPage()).items;

  /// How many notifications are unread (drives the bell badge).
  Future<int> unreadNotificationCount() async {
    final res = await _api.get('/notifications/unread-count');
    final data = res['data'];
    if (data is Map) return intOf(pick(asJson(data), ['unreadCount', 'count', 'total']), 0);
    return intOf(data, 0);
  }

  Future<void> markNotificationRead(String id) async {
    await _api.patch('/notifications/${Uri.encodeComponent(id)}/read');
  }

  /// The server accepts at most 100 ids per call.
  Future<void> markNotificationsRead(List<String> ids) async {
    for (var i = 0; i < ids.length; i += 100) {
      await _api.patch('/notifications/read-multiple', body: {'notificationIds': ids.skip(i).take(100).toList()});
    }
  }
}

final orderRepositoryProvider = Provider((ref) => OrderRepository(ref.watch(apiClientProvider)));
