import '../../core/utils/json.dart';

/// The three ranges the reports offer. The API names them in [api].
enum ReportPeriod {
  today('today', 'm.more.rep.today'),
  week('this_week', 'm.more.rep.week'),
  month('this_month', 'm.more.rep.month');

  const ReportPeriod(this.api, this.labelKey);
  final String api;
  final String labelKey;

  /// From / to as UTC instants for `/accounts/summary`, matching how `/sales/my-report` cuts its
  /// periods: Dhaka time (UTC+6), a week starts on Saturday, a month on the 1st.
  ({DateTime from, DateTime to}) range(DateTime now) {
    final dhaka = now.toUtc().add(const Duration(hours: 6));
    var day = DateTime.utc(dhaka.year, dhaka.month, dhaka.day);
    if (this == ReportPeriod.week) {
      // DateTime.weekday: Mon=1 … Sat=6, Sun=7. Days since the last Saturday.
      day = day.subtract(Duration(days: (dhaka.weekday + 1) % 7));
    } else if (this == ReportPeriod.month) {
      day = DateTime.utc(dhaka.year, dhaka.month, 1);
    }
    return (from: day.subtract(const Duration(hours: 6)), to: now.toUtc());
  }
}

/// One product row of `/sales/my-report`.
class SalesReportLine {
  const SalesReportLine({
    required this.name,
    required this.quantity,
    required this.total,
    required this.channel,
    this.sku = '',
    this.sellingPrice = 0,
  });

  final String name;
  final int quantity;
  final double total;

  /// `pos` or `online`
  final String channel;
  final String sku;
  final double sellingPrice;

  bool get isPos => channel == 'pos';

  factory SalesReportLine.fromJson(Json j) => SalesReportLine(
    name: str(j['name']),
    quantity: intOf(j['quantity']),
    total: numOf(j['total']),
    channel: str(j['channel'], 'pos'),
    sku: str(j['sku']),
    sellingPrice: numOf(j['sellingPrice']),
  );
}

class ChannelTotal {
  const ChannelTotal({this.amount = 0, this.quantity = 0});
  final double amount;
  final int quantity;

  factory ChannelTotal.fromJson(Json j) => ChannelTotal(amount: numOf(j['amount']), quantity: intOf(j['quantity']));
}

/// `/sales/my-report`: what sold in a period, per product and per channel.
class SalesReport {
  const SalesReport({
    this.lines = const [],
    this.pos = const ChannelTotal(),
    this.online = const ChannelTotal(),
    this.grandAmount = 0,
    this.grandQuantity = 0,
    this.productCount = 0,
  });

  final List<SalesReportLine> lines;
  final ChannelTotal pos;
  final ChannelTotal online;
  final double grandAmount;
  final int grandQuantity;
  final int productCount;

  bool get isEmpty => lines.isEmpty && grandAmount == 0;

  /// Share of the sales value that came over the counter, 0..1 (0 when nothing sold).
  double get posShare => grandAmount <= 0 ? 0 : (pos.amount / grandAmount).clamp(0, 1).toDouble();

  /// Takes the whole response envelope (`data` rows + `meta.summary`).
  factory SalesReport.fromEnvelope(Json res) {
    final summary = asJson(asJson(res['meta'])['summary']);
    final grand = asJson(summary['grandTotal']);
    return SalesReport(
      lines: asJsonList(res['data']).map(SalesReportLine.fromJson).toList(),
      pos: ChannelTotal.fromJson(asJson(summary['pos'])),
      online: ChannelTotal.fromJson(asJson(summary['online'])),
      grandAmount: numOf(grand['amount']),
      grandQuantity: intOf(grand['quantity']),
      productCount: intOf(grand['productCount']),
    );
  }
}

class CategoryTotal {
  const CategoryTotal({required this.category, required this.total, this.count = 0});
  final String category;
  final double total;
  final int count;

  factory CategoryTotal.fromJson(Json j) =>
      CategoryTotal(category: str(j['category']), total: numOf(j['total']), count: intOf(j['count']));
}

class DailyPoint {
  const DailyPoint({required this.date, this.income = 0, this.expense = 0, this.profit = 0});
  final String date;
  final double income;
  final double expense;
  final double profit;

  factory DailyPoint.fromJson(Json j) => DailyPoint(
    date: str(j['date']),
    income: numOf(j['income']),
    expense: numOf(j['expense']),
    profit: numOf(j['profit']),
  );
}

/// `/accounts/summary`: income (orders + POS + manual), expense, profit and the stock value.
class AccountsSummary {
  const AccountsSummary({
    this.incomeOrders = 0,
    this.incomePos = 0,
    this.incomeManual = 0,
    this.incomeTotal = 0,
    this.ordersCount = 0,
    this.posCount = 0,
    this.expenseTotal = 0,
    this.expenseByCategory = const [],
    this.profit = 0,
    this.stockUnits = 0,
    this.stockCost = 0,
    this.stockRetail = 0,
    this.lowStockCount = 0,
    this.daily = const [],
  });

  final double incomeOrders;
  final double incomePos;
  final double incomeManual;
  final double incomeTotal;
  final int ordersCount;
  final int posCount;
  final double expenseTotal;
  final List<CategoryTotal> expenseByCategory;
  final double profit;
  final int stockUnits;
  final double stockCost;
  final double stockRetail;
  final int lowStockCount;
  final List<DailyPoint> daily;

  AccountsSummary withStock({required int units, required double cost, required double retail, required int low}) =>
      AccountsSummary(
        incomeOrders: incomeOrders,
        incomePos: incomePos,
        incomeManual: incomeManual,
        incomeTotal: incomeTotal,
        ordersCount: ordersCount,
        posCount: posCount,
        expenseTotal: expenseTotal,
        expenseByCategory: expenseByCategory,
        profit: profit,
        stockUnits: units,
        stockCost: cost,
        stockRetail: retail,
        lowStockCount: low,
        daily: daily,
      );

  factory AccountsSummary.fromJson(Json j) {
    final income = asJson(j['income']);
    final expense = asJson(j['expense']);
    final inv = asJson(j['inventory']);
    return AccountsSummary(
      incomeOrders: numOf(income['orders']),
      incomePos: numOf(income['pos']),
      incomeManual: numOf(income['manual']),
      incomeTotal: numOf(income['total']),
      ordersCount: intOf(income['ordersCount']),
      posCount: intOf(income['posCount']),
      expenseTotal: numOf(expense['total']),
      expenseByCategory: asJsonList(expense['byCategory']).map(CategoryTotal.fromJson).toList(),
      profit: numOf(j['profit']),
      stockUnits: intOf(inv['totalUnits']),
      stockCost: numOf(inv['costValue']),
      stockRetail: numOf(inv['retailValue']),
      lowStockCount: intOf(inv['lowStockCount']),
      daily: asJsonList(j['daily']).map(DailyPoint.fromJson).toList(),
    );
  }
}

/// A manual ledger line (rent, salary, extra income...).
class AccountEntry {
  const AccountEntry({
    required this.id,
    required this.isIncome,
    required this.category,
    required this.amount,
    required this.date,
    this.note,
  });

  final String id;
  final bool isIncome;
  final String category;
  final double amount;
  final DateTime date;
  final String? note;

  factory AccountEntry.fromJson(Json j) => AccountEntry(
    id: str(j['_id'] ?? j['id']),
    isIncome: str(j['type']) == 'income',
    category: str(j['category']),
    amount: numOf(j['amount']),
    date: dateOf(j['date']) ?? DateTime.now(),
    note: strOrNull(j['note']),
  );
}

/// A customer of the shop (`/seller-customers/my`): who bought over the counter or online,
/// how much, and what they still owe.
class ShopCustomer {
  const ShopCustomer({
    required this.id,
    required this.name,
    required this.phone,
    this.source = 'pos',
    this.totalOrders = 0,
    this.totalPurchased = 0,
    this.totalPaid = 0,
    this.due = 0,
    this.credit = 0,
    this.lastPurchasedAt,
  });

  final String id;
  final String name;
  final String phone;

  /// `pos` or `online`
  final String source;
  final int totalOrders;
  final double totalPurchased;
  final double totalPaid;
  final double due;
  final double credit;
  final DateTime? lastPurchasedAt;

  bool get hasDue => due > 0;

  factory ShopCustomer.fromJson(Json j) => ShopCustomer(
    id: str(j['_id'] ?? j['id']),
    name: str(j['name']).trim(),
    phone: str(j['phone']),
    source: str(j['source'], 'pos'),
    totalOrders: intOf(j['totalOrders']),
    totalPurchased: numOf(j['totalPurchased']),
    totalPaid: numOf(j['totalPaid']),
    due: numOf(j['due']),
    credit: numOf(j['credit']),
    lastPurchasedAt: dateOf(j['lastPurchasedAt']),
  );
}

/// A coupon the shop created.
class ShopCoupon {
  const ShopCoupon({
    required this.id,
    required this.code,
    required this.isPercent,
    required this.value,
    this.maxDiscount,
    this.minOrderAmount = 0,
    this.startsAt,
    this.expiresAt,
    this.usageLimit = 0,
    this.perUserLimit = 1,
    this.usedCount = 0,
    this.isActive = true,
  });

  final String id;
  final String code;
  final bool isPercent;
  final double value;
  final double? maxDiscount;
  final double minOrderAmount;
  final DateTime? startsAt;
  final DateTime? expiresAt;

  /// 0 = unlimited
  final int usageLimit;
  final int perUserLimit;
  final int usedCount;
  final bool isActive;

  bool isExpired(DateTime now) => expiresAt != null && expiresAt!.isBefore(now);
  bool isUpcoming(DateTime now) => startsAt != null && startsAt!.isAfter(now);
  bool get usedUp => usageLimit > 0 && usedCount >= usageLimit;

  ShopCoupon copyWith({bool? isActive}) => ShopCoupon(
    id: id,
    code: code,
    isPercent: isPercent,
    value: value,
    maxDiscount: maxDiscount,
    minOrderAmount: minOrderAmount,
    startsAt: startsAt,
    expiresAt: expiresAt,
    usageLimit: usageLimit,
    perUserLimit: perUserLimit,
    usedCount: usedCount,
    isActive: isActive ?? this.isActive,
  );

  factory ShopCoupon.fromJson(Json j) => ShopCoupon(
    id: str(j['_id'] ?? j['id']),
    code: str(j['code']),
    isPercent: str(j['type']) == 'percent',
    value: numOf(j['value']),
    maxDiscount: j['maxDiscount'] == null ? null : numOf(j['maxDiscount']),
    minOrderAmount: numOf(j['minOrderAmount']),
    startsAt: dateOf(j['startsAt']),
    expiresAt: dateOf(j['expiresAt']),
    usageLimit: intOf(j['usageLimit']),
    perUserLimit: intOf(j['perUserLimit'], 1),
    usedCount: intOf(j['usedCount']),
    isActive: boolOf(j['isActive'], true),
  );
}

/// The editable part of the shop profile (`PATCH /seller/update-profile`).
class ShopProfile {
  const ShopProfile({
    required this.name,
    this.description = '',
    this.address = '',
    this.contactPhone,
    this.socials = const {},
  });

  final String name;
  final String description;
  final String address;
  final String? contactPhone;

  /// platform → url (`facebook`, `instagram`, `whatsapp`, `website`...)
  final Map<String, String> socials;

  /// The platforms the editor offers (the API knows a few more).
  static const editablePlatforms = ['facebook', 'instagram', 'whatsapp', 'tiktok', 'youtube', 'website'];

  factory ShopProfile.fromJson(Json j) => ShopProfile(
    name: str(j['name']).trim(),
    description: str(j['description']),
    address: str(j['address']),
    contactPhone: strOrNull(j['contactPhone']),
    socials: {
      for (final s in asJsonList(j['socialMedia']))
        if (str(s['platform']).isNotEmpty && str(s['url']).isNotEmpty) str(s['platform']): str(s['url']),
    },
  );
}
