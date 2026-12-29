import '../../core/l10n/strings.dart';
import '../../core/utils/json.dart';

/// Order lifecycle used for timelines and filters. Unknown statuses from the
/// API are still displayed using their raw (title-cased) value.
enum OrderStage {
  pending('pending', 'Pending'),
  processing('processing', 'Processing'),
  shipped('shipped', 'Shipped'),
  delivered('delivered', 'Delivered'),
  cancelled('cancelled', 'Cancelled'),
  returned('returned', 'Returned'),
  partiallyShipped('partially_shipped', 'Partially shipped'),
  partiallyDelivered('partially_delivered', 'Partially delivered');

  const OrderStage(this.api, this.label);
  final String api;
  final String label;

  static OrderStage? fromApi(String? s) {
    final v = (s ?? '').toLowerCase();
    for (final st in values) {
      if (st.api == v) return st;
    }
    if (v == 'canceled' || v == 'rejected' || v == 'failed') return cancelled;
    if (v == 'confirmed') return processing; // legacy label
    if (v == 'completed') return delivered;
    if (v == 'on_the_way' || v == 'in_transit' || v == 'out_for_delivery') return shipped;
    return null;
  }

  /// The four steps shown on the order progress bar.
  static const timeline = [pending, processing, shipped, delivered];

  /// Filter chips on My orders (what `/orders/my?status=` accepts).
  static const filters = [pending, processing, shipped, delivered, cancelled, returned];

  /// Where this stage sits on [timeline]; null for cancelled / returned.
  int? get timelineIndex => switch (this) {
    pending => 0,
    processing => 1,
    partiallyShipped => 1,
    shipped => 2,
    partiallyDelivered => 2,
    delivered => 3,
    cancelled || returned => null,
  };
}

class PaymentMethodOption {
  const PaymentMethodOption(this.value, this.label, this.hint);
  final String value;
  final String label;
  final String hint;

  static const all = [
    PaymentMethodOption('cash_on_delivery', 'Cash on Delivery', 'Pay when your order arrives'),
    PaymentMethodOption('mobile_banking', 'Mobile Banking', 'bKash, Nagad, Rocket'),
    PaymentMethodOption('card', 'Card', 'Visa, Mastercard'),
    PaymentMethodOption('online', 'Online Payment', 'Pay securely online'),
  ];

  static String labelOf(String? value) {
    for (final m in all) {
      if (m.value == value) return m.label;
    }
    return value == null ? '—' : value.replaceAll('_', ' ');
  }
}

class OrderLine {
  const OrderLine({required this.name, required this.quantity, required this.price, this.image, this.variant});

  final String name;
  final int quantity;
  final double price;
  final String? image;
  final String? variant;

  factory OrderLine.fromJson(Json j) {
    final product = asJson(pick(j, ['productId', 'product']));
    final variant = asJson(pick(j, ['variantId', 'variant', 'variant_id']));
    final attrs = asJsonList(pick(j, ['attributes']) ?? variant['attributes']);
    return OrderLine(
      name: str(
        pick(j, ['productName', 'name', 'title']) ?? pick(product, ['name']),
        Strings.active.t('g.fallback.item'),
      ),
      quantity: intOf(j['quantity'], 1),
      price: numOf(pick(j, ['unitPrice', 'sellingPrice', 'price']) ?? pick(variant, ['sellingPrice'])),
      image: usableImageUrl(
        pick(j, ['image', 'productImage']) ??
            pick(variant, ['image']) ??
            (strList(product['images']).isNotEmpty ? strList(product['images']).first : null),
      ),
      variant: attrs.isEmpty ? strOrNull(j['variantName']) : attrs.map((a) => str(a['value'])).join(' · '),
    );
  }
}

/// One seller's package inside an order (`subOrders[]`). [id] is empty when
/// the API doesn't expose it; chat needs it.
class OrderPackage {
  const OrderPackage({required this.id, required this.number, required this.sellerName, required this.status});

  final String id;
  final String number;
  final String sellerName;
  final String status;

  factory OrderPackage.fromJson(Json j) {
    final seller = asJson(j['seller']);
    return OrderPackage(
      id: str(pick(j, ['_id', 'subOrderId', 'id'])),
      number: str(j['subOrderNumber']),
      sellerName: str(
        pick(seller, ['name']) ?? pick(j, ['sellerName', 'shopName']),
        Strings.active.t('g.fallback.the_shop'),
      ),
      status: str(j['status'], 'pending'),
    );
  }
}

class Order {
  const Order({
    required this.id,
    required this.number,
    required this.status,
    required this.lines,
    required this.total,
    required this.subtotal,
    required this.shipping,
    required this.discount,
    this.paymentMethod,
    this.paymentStatus,
    this.createdAt,
    this.address,
    this.customerName,
    this.customerPhone,
    this.note,
    this.packages = const [],
    this.subOrderId,
    this.sellerName,
    this.trackingToken,
    this.couponDiscount = 0,
    this.pointsDiscount = 0,
    this.dueAmount = 0,
  });

  final String id;
  final String number;
  final String status;
  final List<OrderLine> lines;
  final double total;
  final double subtotal;
  final double shipping;
  final double discount;
  final String? paymentMethod;
  final String? paymentStatus;
  final DateTime? createdAt;
  final String? address;
  final String? customerName;
  final String? customerPhone;
  final String? note;
  final List<OrderPackage> packages;

  /// Set for rows of the My orders list (one row per shop package).
  final String? subOrderId;
  final String? sellerName;
  final String? trackingToken;
  final double couponDiscount;
  final double pointsDiscount;
  final double dueAmount;

  /// Online (gateway) order whose money has not arrived yet.
  bool get awaitingPayment =>
      const {'card', 'mobile_banking', 'online'}.contains(paymentMethod) &&
      paymentStatus != 'paid' &&
      status != 'cancelled';

  OrderStage? get stage => OrderStage.fromApi(status);
  int get itemCount => lines.fold(0, (sum, l) => sum + l.quantity);

  /// Accepts both shapes the API sends:
  ///  * `/orders/my` rows: one package (`_id` = sub-order id, `orderId` = parent)
  ///  * `/orders/:orderId`: the whole order with `totals`, `payment`, `subOrders[]`
  /// [id] is always the PARENT order id.
  factory Order.fromJson(Json j) {
    final packages = asJsonList(j['subOrders']).map(OrderPackage.fromJson).toList();
    var lines = asJsonList(pick(j, ['items', 'orderItems', 'products'])).map(OrderLine.fromJson).toList();
    if (lines.isEmpty) {
      // `/orders/:id` nests the items inside each package.
      lines = [for (final sub in asJsonList(j['subOrders'])) ...asJsonList(sub['items']).map(OrderLine.fromJson)];
    }
    final totals = asJson(j['totals']);
    final payment = asJson(j['payment']);
    final shipping = numOf(
      pick(totals, ['shippingTotal']) ?? pick(j, ['shippingCharge', 'shipping_charge', 'deliveryCharge']),
    );
    final computedSubtotal = lines.fold<double>(0, (s, l) => s + l.price * l.quantity);
    final subtotal = numOf(
      pick(totals, ['subtotal']) ?? pick(j, ['subTotal', 'subtotal', 'itemsTotal']),
      computedSubtotal,
    );
    final discount = numOf(
      pick(totals, ['discountTotal']) ?? pick(j, ['discountAmount', 'discount_amount', 'discount']),
    );
    final couponDiscount = numOf(pick(totals, ['couponDiscount']) ?? j['couponDiscount']);
    final pointsDiscount = numOf(pick(totals, ['pointsDiscount']) ?? j['pointsDiscount']);
    final total = numOf(
      pick(totals, ['grandTotal']) ?? pick(j, ['totalAmount', 'grandTotal', 'total', 'payableAmount', 'netAmount']),
      subtotal + shipping - discount - couponDiscount - pointsDiscount,
    );
    final addr = asJson(pick(j, ['shippingAddress', 'shipping_address']));
    final addressText = [
      addr['address'],
      addr['city'],
      addr['zip'],
    ].where((e) => e != null && e.toString().isNotEmpty).join(', ');
    final seller = asJson(j['seller']);
    final isRow = j['orderId'] != null && j['subOrders'] == null; // /orders/my row
    return Order(
      id: str(pick(j, ['orderId', '_id', 'id'])),
      number: str(pick(j, ['orderNumber', 'orderNo', 'invoiceNumber']), ''),
      status: str(pick(j, ['status', 'orderStatus']), 'pending'),
      lines: lines,
      total: total,
      subtotal: subtotal,
      shipping: shipping,
      discount: discount,
      paymentMethod: strOrNull(pick(j, ['paymentMethod', 'payment_method']) ?? payment['method']),
      paymentStatus: strOrNull(pick(j, ['paymentStatus', 'payment_status']) ?? payment['status']),
      createdAt: dateOf(pick(j, ['createdAt', 'orderDate'])),
      address: addressText.isEmpty ? null : addressText,
      customerName: strOrNull(pick(addr, ['name']) ?? j['name']),
      customerPhone: strOrNull(pick(addr, ['phone']) ?? j['phone']),
      note: strOrNull(j['note']),
      packages: packages,
      subOrderId: isRow ? strOrNull(j['_id']) : null,
      sellerName: strOrNull(seller['name']),
      trackingToken: strOrNull(j['trackingToken']),
      couponDiscount: couponDiscount,
      pointsDiscount: pointsDiscount,
      dueAmount: numOf(payment['dueAmount']),
    );
  }

  String get displayNumber {
    if (number.isNotEmpty) return number.startsWith('#') ? number : '#$number';
    return '#${id.length > 8 ? id.substring(id.length - 8).toUpperCase() : id.toUpperCase()}';
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.isRead,
    this.type,
    this.createdAt,
    this.relatedId,
    this.relatedModel,
  });

  final String id;
  final String title;
  final String message;
  final bool isRead;
  final String? type;
  final DateTime? createdAt;

  /// What the notification is about (`relatedModel` "Inquiry" + its id, ...).
  final String? relatedId;
  final String? relatedModel;

  /// The chat thread this notification opens, if it is about a message.
  String? get inquiryId {
    final isChat = relatedModel == 'Inquiry' || (type ?? '').startsWith('inquiry.');
    return isChat && relatedId != null && relatedId!.isNotEmpty ? relatedId : null;
  }

  factory AppNotification.fromJson(Json j) => AppNotification(
    id: str(pick(j, ['_id', 'id'])),
    title: str(pick(j, ['title', 'subject', 'type']), Strings.active.t('g.fallback.notification')),
    message: str(pick(j, ['message', 'body', 'content', 'description'])),
    isRead: boolOf(pick(j, ['isRead', 'read', 'seen'])),
    type: strOrNull(j['type']),
    createdAt: dateOf(j['createdAt']),
    relatedId:
        strOrNull(j['relatedId'] is Map ? (j['relatedId'] as Map)['_id'] : j['relatedId']) ??
        strOrNull(asJson(j['data'])['inquiryId']),
    relatedModel: strOrNull(j['relatedModel']),
  );
}
