import '../../core/l10n/strings.dart';
import '../../core/utils/json.dart';

class TrackEvent {
  const TrackEvent({required this.status, this.at, this.note});
  final String status;
  final DateTime? at;
  final String? note;

  factory TrackEvent.fromJson(Json j) =>
      TrackEvent(status: str(j['status']), at: dateOf(j['at']), note: strOrNull(j['note']));
}

class TrackItem {
  const TrackItem({required this.name, required this.quantity, this.image});
  final String name;
  final int quantity;
  final String? image;

  factory TrackItem.fromJson(Json j) => TrackItem(
    name: str(j['name'], Strings.active.t('g.fallback.item')),
    quantity: intOf(j['quantity'], 1),
    image: usableImageUrl(j['image']),
  );
}

/// One seller's package inside a tracked order.
class TrackPackage {
  const TrackPackage({
    required this.number,
    required this.seller,
    required this.status,
    required this.total,
    required this.timeline,
    required this.items,
    this.courierName,
    this.trackingNumber,
    this.shippedAt,
    this.deliveredAt,
  });

  final String number;
  final String seller;
  final String status;
  final double total;
  final String? courierName;
  final String? trackingNumber;
  final DateTime? shippedAt;
  final DateTime? deliveredAt;
  final List<TrackEvent> timeline;
  final List<TrackItem> items;

  factory TrackPackage.fromJson(Json j) => TrackPackage(
    number: str(j['subOrderNumber']),
    seller: str(j['seller'], 'Seller'),
    status: str(j['status'], 'pending'),
    total: numOf(j['total']),
    courierName: strOrNull(j['courierName']),
    trackingNumber: strOrNull(j['trackingNumber']),
    shippedAt: dateOf(j['shippedAt']),
    deliveredAt: dateOf(j['deliveredAt']),
    timeline: asJsonList(j['timeline']).map(TrackEvent.fromJson).toList(),
    items: asJsonList(j['items']).map(TrackItem.fromJson).toList(),
  );
}

/// Public, login-free view of an order (from `/track/...`).
class TrackedOrder {
  const TrackedOrder({
    required this.orderNumber,
    required this.status,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.grandTotal,
    required this.dueAmount,
    required this.shipName,
    required this.shipCity,
    required this.shipPhone,
    required this.packages,
    this.placedAt,
  });

  final String orderNumber;
  final DateTime? placedAt;

  /// Overall: pending | processing | shipped | delivered | cancelled | returned
  /// | partially_shipped | partially_delivered.
  final String status;
  final String? paymentMethod;
  final String paymentStatus;
  final double grandTotal;
  final double dueAmount;
  final String shipName;
  final String shipCity;
  final String shipPhone;
  final List<TrackPackage> packages;

  factory TrackedOrder.fromJson(Json j) {
    final payment = asJson(j['payment']);
    final ship = asJson(j['shipTo']);
    return TrackedOrder(
      orderNumber: str(j['orderNumber']),
      placedAt: dateOf(j['placedAt']),
      status: str(j['status'], 'pending'),
      paymentMethod: strOrNull(payment['method']),
      paymentStatus: str(payment['status'], 'due'),
      grandTotal: numOf(payment['grandTotal']),
      dueAmount: numOf(payment['dueAmount']),
      shipName: str(ship['name']),
      shipCity: str(ship['city']),
      shipPhone: str(ship['phone']),
      packages: asJsonList(j['packages']).map(TrackPackage.fromJson).toList(),
    );
  }
}
