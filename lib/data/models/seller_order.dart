import '../../core/utils/json.dart';
import 'product.dart';
import 'sale.dart';

/// The statuses of a package (one shop's part of an order), in the order they happen.
const kSellerOrderStatuses = ['pending', 'processing', 'shipped', 'delivered', 'cancelled', 'returned'];

/// What a shop can do to a package from a given status (mirrors the backend's
/// `ALLOWED_TRANSITIONS`: pending → processing | cancelled, processing → shipped | cancelled,
/// shipped → delivered | returned, delivered → returned; returned goods can be put back in stock).
enum OrderAction {
  accept('processing'),
  ship('shipped'),
  deliver('delivered'),
  cancel('cancelled'),
  markReturned('returned'),
  restock(null);

  const OrderAction(this.target);

  /// The status the API is asked for; null for the stock action, which is its own endpoint.
  final String? target;

  /// The main button of a status; the others are secondary.
  bool get isPrimary => this == accept || this == ship || this == deliver;
}

List<OrderAction> orderActionsFor(String status) => switch (status) {
  'pending' => [OrderAction.accept, OrderAction.cancel],
  'processing' => [OrderAction.ship, OrderAction.cancel],
  'shipped' => [OrderAction.deliver, OrderAction.markReturned],
  'delivered' => [OrderAction.markReturned],
  'returned' => [OrderAction.restock],
  _ => const [],
};

/// A payment done offline / online, as far as the shop cares.
bool isCashOnDelivery(String? method) => method == 'cash_on_delivery';

/// A line on an order card (the list API sends at most three).
class SellerOrderItem {
  const SellerOrderItem({
    required this.name,
    required this.quantity,
    this.sku = '',
    this.image,
    this.sellingPrice = 0,
    this.discountAmount = 0,
    this.totalPrice = 0,
  });

  final String name;
  final int quantity;
  final String sku;
  final String? image;
  final double sellingPrice;
  final double discountAmount;
  final double totalPrice;

  factory SellerOrderItem.fromJson(Json j) => SellerOrderItem(
    name: str(j['name']),
    quantity: intOf(j['quantity'], 1),
    sku: str(j['sku']),
    image: usableImageUrl(j['image']),
    sellingPrice: numOf(j['sellingPrice']),
    discountAmount: numOf(j['discountAmount']),
    totalPrice: numOf(j['totalPrice']),
  );
}

/// One row of `GET /sub-orders`.
class SellerOrder {
  const SellerOrder({
    required this.id,
    required this.orderId,
    required this.orderNumber,
    required this.subOrderNumber,
    required this.status,
    required this.total,
    required this.items,
    this.subtotal = 0,
    this.discountAmount = 0,
    this.shippingCharge = 0,
    this.commissionAmount = 0,
    this.sellerEarning = 0,
    this.createdAt,
    this.itemCount = 0,
    this.totalQuantity = 0,
    this.customerName,
    this.customerPhone,
    this.address,
    this.city,
    this.paymentMethod,
    this.packagePaymentStatus,
    this.courierName,
    this.trackingNumber,
    this.note,
  });

  /// The package (sub-order) id: what `PATCH /sub-orders/:id/status` wants.
  final String id;

  /// The parent order id: what `GET /sub-orders/:orderId` and the app route use.
  final String orderId;
  final String orderNumber;
  final String subOrderNumber;
  final String status;
  final double total;
  final double subtotal;
  final double discountAmount;
  final double shippingCharge;
  final double commissionAmount;
  final double sellerEarning;
  final DateTime? createdAt;
  final int itemCount;
  final int totalQuantity;
  final List<SellerOrderItem> items;
  final String? customerName;
  final String? customerPhone;
  final String? address;
  final String? city;
  final String? paymentMethod;

  /// `due` / `paid` / ... for this package.
  final String? packagePaymentStatus;
  final String? courierName;
  final String? trackingNumber;
  final String? note;

  bool get isCod => isCashOnDelivery(paymentMethod);

  /// Cash the courier / shop still has to collect from the buyer.
  bool get cashToCollect => isCod && packagePaymentStatus != 'paid' && status != 'cancelled' && status != 'returned';

  /// Open orders need attention; the bottom bar badge counts them.
  bool get isOpen => status == 'pending' || status == 'processing' || status == 'shipped';

  String get shortNumber => subOrderNumber.isNotEmpty ? subOrderNumber : orderNumber;

  factory SellerOrder.fromJson(Json j) {
    final customer = asJson(j['customer']);
    final address = asJson(j['shippingAddress']);
    final payment = asJson(j['payment']);
    return SellerOrder(
      id: str(j['_id']),
      orderId: str(j['orderId']),
      orderNumber: str(j['orderNumber']),
      subOrderNumber: str(j['subOrderNumber']),
      status: str(j['status'], 'pending'),
      total: numOf(j['total']),
      subtotal: numOf(j['subtotal']),
      discountAmount: numOf(j['discountAmount']),
      shippingCharge: numOf(j['shippingCharge']),
      commissionAmount: numOf(j['commissionAmount']),
      sellerEarning: numOf(j['sellerEarning']),
      createdAt: dateOf(j['createdAt']),
      itemCount: intOf(j['itemCount']),
      totalQuantity: intOf(j['totalQuantity']),
      items: asJsonList(j['items']).map(SellerOrderItem.fromJson).toList(),
      customerName: strOrNull(customer['name']),
      customerPhone: strOrNull(customer['phone']),
      address: strOrNull(address['address']),
      city: strOrNull(address['city']),
      paymentMethod: strOrNull(payment['method']),
      packagePaymentStatus: strOrNull(payment['packagePaymentStatus']),
      courierName: strOrNull(j['courierName']),
      trackingNumber: strOrNull(j['trackingNumber']),
      note: strOrNull(j['note']),
    );
  }
}

class SellerOrderPage extends Paged<SellerOrder> {
  const SellerOrderPage({
    required super.items,
    required super.page,
    required super.total,
    required super.hasNext,
    this.statusCounts = const {},
  });

  /// `all`, `pending`, ... → how many packages the shop has in each status.
  final Map<String, int> statusCounts;
}

/// One entry of a package's history.
class StatusEvent {
  const StatusEvent({required this.status, this.at, this.note});

  final String status;
  final DateTime? at;
  final String? note;

  factory StatusEvent.fromJson(Json j) =>
      StatusEvent(status: str(j['status']), at: dateOf(j['at']), note: strOrNull(j['note']));
}

/// `GET /sub-orders/:orderId`: everything on one package.
class SellerOrderDetail {
  const SellerOrderDetail({
    required this.orderId,
    required this.subOrderId,
    required this.orderNumber,
    required this.subOrderNumber,
    required this.status,
    required this.history,
    required this.items,
    this.createdAt,
    this.customerName,
    this.customerPhone,
    this.recipientName,
    this.recipientPhone,
    this.address,
    this.city,
    this.zip,
    this.note,
    this.paymentMethod,
    this.paymentStatus,
    this.packagePaymentStatus,
    this.cashToCollect = 0,
    this.subtotal = 0,
    this.discountAmount = 0,
    this.shippingCharge = 0,
    this.total = 0,
    this.commissionRate = 0,
    this.commissionAmount = 0,
    this.sellerEarning = 0,
    this.payoutStatus,
    this.payoutReleaseAt,
    this.courierName,
    this.trackingNumber,
    this.shippedAt,
    this.deliveredAt,
    this.cancelledAt,
    this.cancelReason,
  });

  final String orderId;
  final String subOrderId;
  final String orderNumber;
  final String subOrderNumber;
  final String status;
  final DateTime? createdAt;
  final List<StatusEvent> history;
  final List<SellerOrderItem> items;
  final String? customerName;
  final String? customerPhone;

  /// Who the parcel is addressed to (can differ from the account holder).
  final String? recipientName;
  final String? recipientPhone;
  final String? address;
  final String? city;
  final String? zip;
  final String? note;
  final String? paymentMethod;
  final String? paymentStatus;
  final String? packagePaymentStatus;
  final double cashToCollect;
  final double subtotal;
  final double discountAmount;
  final double shippingCharge;
  final double total;
  final double commissionRate;
  final double commissionAmount;
  final double sellerEarning;
  final String? payoutStatus;
  final DateTime? payoutReleaseAt;
  final String? courierName;
  final String? trackingNumber;
  final DateTime? shippedAt;
  final DateTime? deliveredAt;
  final DateTime? cancelledAt;
  final String? cancelReason;

  bool get isCod => isCashOnDelivery(paymentMethod);
  List<OrderAction> get actions => orderActionsFor(status);
  int get totalQuantity => items.fold(0, (a, i) => a + i.quantity);

  /// The name to show for the buyer.
  String? get buyerName => customerName ?? recipientName;
  String? get buyerPhone => customerPhone ?? recipientPhone;

  factory SellerOrderDetail.fromJson(Json j) {
    final customer = asJson(j['customer']);
    final ship = asJson(j['shippingAddress']);
    final pay = asJson(j['payment']);
    final totals = asJson(j['totals']);
    final earn = asJson(j['earnings']);
    final shipping = asJson(j['shipping']);
    return SellerOrderDetail(
      orderId: str(j['orderId']),
      subOrderId: str(j['subOrderId']),
      orderNumber: str(j['orderNumber']),
      subOrderNumber: str(j['subOrderNumber']),
      status: str(j['status'], 'pending'),
      createdAt: dateOf(j['createdAt']),
      history: asJsonList(j['statusHistory']).map(StatusEvent.fromJson).toList(),
      items: asJsonList(j['items']).map(SellerOrderItem.fromJson).toList(),
      customerName: strOrNull(customer['name']),
      customerPhone: strOrNull(customer['phone']),
      recipientName: strOrNull(ship['name']),
      recipientPhone: strOrNull(ship['phone']),
      address: strOrNull(ship['address']),
      city: strOrNull(ship['city']),
      zip: strOrNull(ship['zip']),
      note: strOrNull(j['note']),
      paymentMethod: strOrNull(pay['method']),
      paymentStatus: strOrNull(pay['status']),
      packagePaymentStatus: strOrNull(pay['packagePaymentStatus']),
      cashToCollect: numOf(pay['cashToCollect']),
      subtotal: numOf(totals['subtotal']),
      discountAmount: numOf(totals['discountAmount']),
      shippingCharge: numOf(totals['shippingCharge']),
      total: numOf(totals['total']),
      commissionRate: numOf(earn['commissionRate']),
      commissionAmount: numOf(earn['commissionAmount']),
      sellerEarning: numOf(earn['sellerEarning']),
      payoutStatus: strOrNull(earn['payoutStatus']),
      payoutReleaseAt: dateOf(earn['payoutReleaseAt']),
      courierName: strOrNull(shipping['courierName']),
      trackingNumber: strOrNull(shipping['trackingNumber']),
      shippedAt: dateOf(shipping['shippedAt']),
      deliveredAt: dateOf(shipping['deliveredAt']),
      cancelledAt: dateOf(shipping['cancelledAt']),
      cancelReason: strOrNull(shipping['cancelReason']),
    );
  }
}

/// `meta.summary` of `GET /sales/my`.
class SalesSummary {
  const SalesSummary({this.revenue = 0, this.commission = 0, this.earning = 0});

  final double revenue;
  final double commission;
  final double earning;

  factory SalesSummary.fromJson(Json j) =>
      SalesSummary(revenue: numOf(j['revenue']), commission: numOf(j['commission']), earning: numOf(j['earning']));
}

class SalesHistoryPage extends Paged<SaleHistoryRow> {
  const SalesHistoryPage({
    required super.items,
    required super.page,
    required super.total,
    required super.hasNext,
    this.summary = const SalesSummary(),
  });

  final SalesSummary summary;
}

/// How far back the sales history looks (the API's `period`).
enum SalesPeriod {
  today('today'),
  week('this_week'),
  month('this_month');

  const SalesPeriod(this.api);
  final String api;
}

/// Details the shop gives when it hands a package over.
class ShipDetails {
  const ShipDetails({this.courierName = '', this.trackingNumber = ''});

  final String courierName;
  final String trackingNumber;

  /// The API caps both at 80 characters. Both are optional (a hand delivery has no tracking).
  static const maxLength = 80;

  /// An error key (`m.orders.ship.tooLong`) or null when the details can be sent.
  String? get error =>
      courierName.trim().length > maxLength || trackingNumber.trim().length > maxLength ? 'm.orders.ship.tooLong' : null;
}
