import 'package:cartboat/data/models/order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('/orders/my row: id is the PARENT order id, package fields are kept', () {
    final o = Order.fromJson({
      '_id': 'sub1',
      'orderId': 'parent1',
      'orderNumber': 'ORD-1',
      'subOrderNumber': 'ORD-1-1',
      'seller': {'_id': 's1', 'name': 'Test Shop'},
      'items': [
        {'name': 'Mug', 'quantity': 2, 'sellingPrice': 100},
      ],
      'total': 260,
      'status': 'partially_shipped',
      'createdAt': '2026-11-22T03:14:51.094Z',
    });
    expect(o.id, 'parent1');
    expect(o.subOrderId, 'sub1');
    expect(o.sellerName, 'Test Shop');
    expect(o.total, 260);
    expect(o.stage, OrderStage.partiallyShipped);
  });

  test('/orders/:id detail: totals, payment and packages with real ids', () {
    final o = Order.fromJson({
      'orderId': 'parent1',
      'orderNumber': 'ORD-1',
      'status': 'returned',
      'trackingToken': 'tok',
      'payment': {'method': 'online', 'status': 'due', 'paidAmount': 0, 'dueAmount': 900},
      'paymentMethod': 'online',
      'totals': {
        'subtotal': 1000,
        'discountTotal': 0,
        'shippingTotal': 60,
        'couponDiscount': 100,
        'pointsDiscount': 60,
        'grandTotal': 900,
      },
      'shippingAddress': {'name': 'A', 'phone': '017', 'address': 'H1', 'city': 'Dhaka', 'zip': null},
      'subOrders': [
        {
          '_id': 'sub1',
          'subOrderNumber': 'ORD-1-1',
          'status': 'pending',
          'seller': {'_id': 's1', 'name': 'Test Shop'},
          'items': [
            {'name': 'Mug', 'quantity': 1, 'sellingPrice': 1000, 'image': null},
          ],
        },
      ],
    });
    expect(o.id, 'parent1');
    expect(o.total, 900);
    expect(o.shipping, 60);
    expect(o.couponDiscount, 100);
    expect(o.pointsDiscount, 60);
    expect(o.trackingToken, 'tok');
    expect(o.packages.single.id, 'sub1');
    expect(o.packages.single.sellerName, 'Test Shop');
    expect(o.stage, OrderStage.returned);
    expect(o.awaitingPayment, isTrue);
  });

  test('legacy "confirmed" maps to processing and returned is its own stage', () {
    expect(OrderStage.fromApi('confirmed'), OrderStage.processing);
    expect(OrderStage.fromApi('returned'), OrderStage.returned);
    expect(OrderStage.filters.map((s) => s.api), containsAll(['returned', 'cancelled']));
  });
}
