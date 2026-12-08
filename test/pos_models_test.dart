import 'package:cartboat/core/utils/json.dart';
import 'package:cartboat/data/models/inventory.dart';
import 'package:cartboat/data/models/sale.dart';
import 'package:cartboat/state/pos_cart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/merchant_fixtures.dart';

List<InventoryProduct> _inventory() => asJsonList(fixtureData('inventory')).map(InventoryProduct.fromJson).toList();

void main() {
  group('sale models read the real API', () {
    test('POST /sales (cash, with a customer and a 5% discount)', () {
      final r = SaleReceipt.fromCreateJson(asJson(fixtureData('sale_cash')));
      expect(r.code, startsWith('SL-'));
      expect(r.customerName, 'Karim Ahmed');
      expect(r.lines, hasLength(2));
      expect(r.lines[1].quantity, 2);
      expect(r.lines[1].unitPrice, 1200);
      expect(r.lines[1].lineTotal, 2160);
      expect(r.lines[1].discountAmount, 240);
      expect(r.lines[0].variantLabel, 'Blue');
      expect(r.grossAmount, 5100);
      expect(r.posDiscountAmount, 243);
      expect(r.posDiscountType, 'percentage');
      expect(r.discountTotal, 483);
      expect(r.netAmount, 4617);
      expect(r.paidAmount, 6000);
      expect(r.changeAmount, 1383);
      expect(r.dueAmount, 0);
      expect(r.paymentMethod, 'cash');
      expect(r.hasPaymentDetails, isTrue);
      expect(r.itemCount, 3);
    });

    test('a walk-in sale has no customer', () {
      final r = SaleReceipt.fromCreateJson(asJson(fixtureData('sale_walkin_cash')));
      expect(r.customerName, isNull);
      expect(r.netAmount, 1800);
    });

    test('a credit sale collects nothing and leaves everything due', () {
      final r = SaleReceipt.fromCreateJson(asJson(fixtureData('sale_partial_credit')));
      expect(r.paymentMethod, 'credit');
      expect(r.paidAmount, 0);
      expect(r.dueAmount, r.netAmount);
    });

    test('GET /sales/my rows can be turned back into a receipt', () {
      final rows = asJsonList(fixture('sales_my')['data']).map(SaleHistoryRow.fromJson).toList();
      expect(rows, isNotEmpty);
      final row = rows.first;
      expect(row.isPos, isTrue);
      final receipt = row.toReceipt();
      expect(receipt.code, row.code);
      expect(receipt.netAmount, row.amount);
      expect(receipt.hasPaymentDetails, isFalse);
      expect(receipt.lines.first.name, isNotEmpty);
    });

    test('customers: POST /customer and GET /seller-customers/my', () {
      final created = PosCustomer.fromJson(asJson(fixtureData('pos_customer_create')));
      expect(created.name, 'Karim Ahmed');
      expect(created.customerId, isNot(created.id), reason: 'the sale wants customerId, not the shop record id');
      final listed = asJsonList(fixture('pos_customers_my')['data']).map(PosCustomer.fromJson).toList();
      expect(listed.single.due, 1080);
      expect(listed.single.customerId, created.customerId);
    });
  });

  group('inventory', () {
    test('reads products, variants, category and stock flags', () {
      final products = _inventory();
      expect(products, hasLength(3));
      final silk = products.firstWhere((p) => p.name == 'Silk Saree Red');
      expect(silk.variants, hasLength(2));
      expect(silk.category?.name, 'Sarees');
      expect(silk.hasVariants, isTrue);
      final blue = silk.variants.firstWhere((v) => v.label == 'Blue');
      expect(blue.sellingPrice, 2700);
      expect(blue.isLow, isTrue); // 3 left, alert at 5
      final cotton = products.firstWhere((p) => p.name == 'Cotton Saree').variants.single;
      expect(cotton.unitPrice, 1080); // 10% off 1200
      expect(cotton.hasDiscount, isTrue);
    });
  });

  group('cart', () {
    ProviderContainer container() {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      return c;
    }

    test('lines never go over the stock on hand', () {
      final c = container();
      final speaker = _inventory().firstWhere((p) => p.name == 'Bluetooth Speaker');
      final v = speaker.variants.single; // 2 in stock
      final cart = c.read(posCartProvider.notifier);
      expect(cart.add(speaker, v), CartAdd.added);
      expect(cart.add(speaker, v), CartAdd.added);
      expect(cart.add(speaker, v), CartAdd.maxReached);
      expect(c.read(posCartCountProvider), 2);
      cart.setQuantity(v.key, 9);
      expect(c.read(posCartProvider).single.quantity, 2);
      cart.remove(v.key);
      expect(c.read(posCartProvider), isEmpty);
    });

    test('an out-of-stock variant cannot be added', () {
      final c = container();
      final p = _inventory().first;
      const none = InventoryVariant(id: 'x', productId: 'p', sku: 's', sellingPrice: 10, buyingPrice: 5, stock: 0);
      expect(c.read(posCartProvider.notifier).add(p, none), CartAdd.outOfStock);
    });

    test('totals match what the server returned for sale_cash.json', () {
      final c = container();
      final products = _inventory();
      final silk = products.firstWhere((p) => p.name == 'Silk Saree Red');
      final cotton = products.firstWhere((p) => p.name == 'Cotton Saree');
      final cart = c.read(posCartProvider.notifier);
      cart.add(silk, silk.variants.firstWhere((v) => v.label == 'Blue'));
      cart.add(cotton, cotton.variants.single);
      cart.add(cotton, cotton.variants.single);

      final lines = c.read(posCartProvider);
      final totals = PosMath.totals(lines, discountType: 'percentage', discountValue: 5);
      final server = SaleReceipt.fromCreateJson(asJson(fixtureData('sale_cash')));
      expect(totals.gross, 5100);
      expect(totals.itemDiscount, 240);
      expect(totals.posDiscount, 243);
      expect(totals.net, 4617);
      expect(totals.gross, server.grossAmount);
      expect(totals.discountTotal, server.discountTotal);
      expect(totals.net, server.netAmount);

      final pay = PosMath.payment(totals.net, method: 'cash', paid: 6000);
      expect(pay.change, 1383);
      expect(pay.change, server.changeAmount);
      expect(pay.due, 0);
    });

    test('paying less in cash leaves the rest due; credit collects nothing', () {
      final part = PosMath.payment(1000, method: 'cash', paid: 400);
      expect((part.paid, part.change, part.due), (400.0, 0.0, 600.0));
      final credit = PosMath.payment(1000, method: 'credit', paid: 1000);
      expect((credit.paid, credit.change, credit.due), (0.0, 0.0, 1000.0));
    });

    test('discounts are clamped like the server does', () {
      final c = container();
      final cotton = _inventory().firstWhere((p) => p.name == 'Cotton Saree');
      c.read(posCartProvider.notifier).add(cotton, cotton.variants.single); // 1080 after its own 10%
      final lines = c.read(posCartProvider);
      expect(PosMath.totals(lines, discountType: 'flat', discountValue: 99999).net, 0);
      expect(PosMath.totals(lines, discountType: 'percentage', discountValue: 250).net, 0);
      expect(PosMath.totals(lines, discountType: 'flat', discountValue: 80).net, 1000);
    });

    test('quick cash amounts: the exact total, then the next notes up', () {
      expect(PosMath.quickAmounts(4617), [4617, 4650, 4700, 5000]);
      expect(PosMath.quickAmounts(1000), [1000, 1050, 1100, 1500, 2000]);
      expect(PosMath.quickAmounts(0), isEmpty);
    });
  });
}
