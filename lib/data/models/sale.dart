import '../../core/utils/json.dart';

/// One line of a POS sale.
class SaleLine {
  const SaleLine({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.sku = '',
    this.variantLabel = '',
    this.discountAmount = 0,
    this.image,
  });

  final String name;
  final int quantity;

  /// Price per unit before the line discount (what the shelf says).
  final double unitPrice;

  /// What the customer pays for the line after its own discount.
  final double lineTotal;
  final String sku;

  /// "Red / XL"; empty for a product without options.
  final String variantLabel;
  final double discountAmount;
  final String? image;

  /// `POST /sales` items: `{productName, attributes, sku, quantity, sellingPrice, discountAmount, lineTotal}`.
  factory SaleLine.fromCreateJson(Json j) => SaleLine(
    name: str(j['productName']),
    quantity: intOf(j['quantity'], 1),
    unitPrice: numOf(j['sellingPrice']),
    lineTotal: numOf(j['lineTotal']),
    sku: str(j['sku']),
    variantLabel: asJsonList(j['attributes']).map((a) => str(a['value'])).where((v) => v.isNotEmpty).join(' / '),
    discountAmount: numOf(j['discountAmount']),
    image: usableImageUrl(j['image']),
  );

  /// `GET /sales/my` items: `{name, sku, image, quantity, price, total, discountAmount}`.
  factory SaleLine.fromHistoryJson(Json j) => SaleLine(
    name: str(j['name']),
    quantity: intOf(j['quantity'], 1),
    unitPrice: numOf(j['price']),
    lineTotal: numOf(j['total']),
    sku: str(j['sku']),
    discountAmount: numOf(j['discountAmount']),
    image: usableImageUrl(j['image']),
  );
}

/// Everything a receipt needs: the response of `POST /sales`, or a row of the sales history
/// (which has no payment details, so [paidAmount] etc. are null there).
class SaleReceipt {
  const SaleReceipt({
    required this.id,
    required this.code,
    required this.date,
    required this.lines,
    required this.grossAmount,
    required this.discountTotal,
    required this.netAmount,
    this.customerName,
    this.customerPhone,
    this.posDiscountAmount = 0,
    this.posDiscountType,
    this.posDiscountValue = 0,
    this.paidAmount,
    this.dueAmount,
    this.changeAmount,
    this.paymentMethod,
    this.note,
  });

  final String id;
  final String code;
  final DateTime date;
  final List<SaleLine> lines;
  final double grossAmount;
  final double discountTotal;
  final double netAmount;
  final String? customerName;
  final String? customerPhone;
  final double posDiscountAmount;

  /// `flat` or `percentage`
  final String? posDiscountType;
  final double posDiscountValue;

  /// Null for a receipt rebuilt from the sales history.
  final double? paidAmount;
  final double? dueAmount;
  final double? changeAmount;

  /// `cash`, `cash_on_delivery` or `credit`
  final String? paymentMethod;
  final String? note;

  int get itemCount => lines.fold(0, (a, l) => a + l.quantity);
  bool get hasPaymentDetails => paidAmount != null;

  factory SaleReceipt.fromCreateJson(Json j) {
    final customer = asJson(j['customer']);
    return SaleReceipt(
      id: str(j['_id']),
      code: str(j['saleCode']),
      date: dateOf(j['saleDate']) ?? DateTime.now(),
      lines: asJsonList(j['items']).map(SaleLine.fromCreateJson).toList(),
      grossAmount: numOf(j['grossAmount']),
      discountTotal: numOf(j['discountTotal']),
      netAmount: numOf(j['netAmount']),
      customerName: strOrNull(customer['name']),
      customerPhone: strOrNull(customer['phone']),
      posDiscountAmount: numOf(j['posDiscountAmount']),
      posDiscountType: strOrNull(j['posDiscountType']),
      posDiscountValue: numOf(j['posDiscountValue']),
      paidAmount: numOf(j['paidAmount']),
      dueAmount: numOf(j['dueAmount']),
      changeAmount: numOf(j['changeAmount']),
      paymentMethod: strOrNull(j['paymentMethod']),
      note: strOrNull(j['note']),
    );
  }
}

/// One row of `GET /sales/my` (POS sales and online orders, newest first).
class SaleHistoryRow {
  const SaleHistoryRow({
    required this.id,
    required this.code,
    required this.date,
    required this.amount,
    required this.channel,
    required this.lines,
    this.customerName,
    this.customerPhone,
    this.commission = 0,
    this.earning = 0,
  });

  final String id;
  final String code;
  final DateTime date;
  final double amount;

  /// `pos` or `online`
  final String channel;
  final List<SaleLine> lines;
  final String? customerName;
  final String? customerPhone;
  final double commission;
  final double earning;

  bool get isPos => channel == 'pos';
  int get itemCount => lines.fold(0, (a, l) => a + l.quantity);

  factory SaleHistoryRow.fromJson(Json j) {
    final customer = asJson(j['customer']);
    return SaleHistoryRow(
      id: str(j['_id']),
      code: str(j['code']),
      date: dateOf(j['date']) ?? DateTime.now(),
      amount: numOf(j['amount']),
      channel: str(j['channel'], 'pos'),
      lines: asJsonList(j['items']).map(SaleLine.fromHistoryJson).toList(),
      customerName: strOrNull(customer['name']),
      customerPhone: strOrNull(customer['phone']),
      commission: numOf(j['commission']),
      earning: numOf(j['earning']),
    );
  }

  /// A receipt rebuilt from what the history knows (no payment details).
  SaleReceipt toReceipt() {
    final gross = lines.fold<double>(0, (a, l) => a + l.unitPrice * l.quantity);
    return SaleReceipt(
      id: id,
      code: code,
      date: date,
      lines: lines,
      grossAmount: gross,
      discountTotal: (gross - amount).clamp(0, double.infinity),
      netAmount: amount,
      customerName: customerName,
      customerPhone: customerPhone,
    );
  }
}

/// What `MPaths.posDone` shows: the sale just rung up, or an old one being printed again.
class PosDoneArgs {
  const PosDoneArgs({required this.receipt, this.reprint = false});
  final SaleReceipt receipt;

  /// A reprint skips the "sale complete" celebration and does not auto-print.
  final bool reprint;
}

/// A customer a shop sells to at the counter (`/seller-customers/my`, `POST /customer`).
class PosCustomer {
  const PosCustomer({required this.id, required this.customerId, required this.name, required this.phone, this.due = 0});

  /// The shop's own record of this customer.
  final String id;

  /// The platform customer id: this is what `POST /sales` wants as `customerId`.
  final String customerId;
  final String name;
  final String phone;

  /// What the customer still owes this shop.
  final double due;

  factory PosCustomer.fromJson(Json j) => PosCustomer(
    id: str(j['_id']),
    customerId: str(j['customerId']),
    name: str(j['name']).trim(),
    phone: str(j['phone']),
    due: numOf(j['due']),
  );
}
