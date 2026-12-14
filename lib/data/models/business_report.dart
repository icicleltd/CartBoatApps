import 'inventory.dart';
import 'merchant_reports.dart';
import 'sale.dart';

/// Bangladesh time, all year. Report days are cut here, like the server cuts them.
const _dhakaOffset = Duration(hours: 6);

/// The Dhaka calendar day of [instant], as a UTC midnight (a plain date).
DateTime dhakaDay(DateTime instant) {
  final d = instant.toUtc().add(_dhakaOffset);
  return DateTime.utc(d.year, d.month, d.day);
}

/// `2026-12-08`
String isoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

/// The quick choices above a report. [custom] is a range picked on the calendar.
enum RangePreset {
  today('rep.range.today'),
  yesterday('rep.range.yesterday'),
  last7('rep.range.last7'),
  thisMonth('rep.range.thisMonth'),
  lastMonth('rep.range.lastMonth'),
  custom('rep.range.custom');

  const RangePreset(this.labelKey);
  final String labelKey;
}

/// A span of whole days (both ends included). Value-equal, so it can key a provider.
class ReportRange {
  ReportRange({required DateTime from, required DateTime to, this.preset = RangePreset.custom})
    : from = DateTime.utc(from.year, from.month, from.day),
      to = DateTime.utc(to.year, to.month, to.day) {
    assert(!this.to.isBefore(this.from));
  }

  factory ReportRange.preset(RangePreset preset, DateTime now) {
    final today = dhakaDay(now);
    DateTime back(int days) => today.subtract(Duration(days: days));
    return switch (preset) {
      RangePreset.today || RangePreset.custom => ReportRange(from: today, to: today, preset: preset),
      RangePreset.yesterday => ReportRange(from: back(1), to: back(1), preset: preset),
      RangePreset.last7 => ReportRange(from: back(6), to: today, preset: preset),
      RangePreset.thisMonth => ReportRange(from: DateTime.utc(today.year, today.month, 1), to: today, preset: preset),
      // day 0 of this month is the last day of the previous one
      RangePreset.lastMonth => ReportRange(
        from: DateTime.utc(today.year, today.month - 1, 1),
        to: DateTime.utc(today.year, today.month, 0),
        preset: preset,
      ),
    };
  }

  /// The days an Accounts period covers: today, this week (from Saturday) or this month.
  factory ReportRange.forPeriod(ReportPeriod period, DateTime now) {
    final today = dhakaDay(now);
    return switch (period) {
      ReportPeriod.today => ReportRange(from: today, to: today, preset: RangePreset.today),
      // DateTime.weekday: Mon=1 … Sat=6, Sun=7. Days since the last Saturday.
      ReportPeriod.week => ReportRange(
        from: today.subtract(Duration(days: (today.weekday + 1) % 7)),
        to: today,
      ),
      ReportPeriod.month => ReportRange.preset(RangePreset.thisMonth, now),
    };
  }

  /// Two calendar days (any time of day), in either order.
  factory ReportRange.custom(DateTime a, DateTime b) {
    final x = DateTime.utc(a.year, a.month, a.day);
    final y = DateTime.utc(b.year, b.month, b.day);
    return x.isAfter(y) ? ReportRange(from: y, to: x) : ReportRange(from: x, to: y);
  }

  final DateTime from;
  final DateTime to;
  final RangePreset preset;

  int get days => to.difference(from).inDays + 1;
  String get fromIso => isoDay(from);
  String get toIso => isoDay(to);

  /// First and last instant of the range, for APIs that take timestamps.
  DateTime get startInstant => from.subtract(_dhakaOffset);
  DateTime get endInstant =>
      to.add(const Duration(days: 1)).subtract(_dhakaOffset).subtract(const Duration(milliseconds: 1));

  List<DateTime> get dayList => [for (var i = 0; i < days; i++) from.add(Duration(days: i))];

  /// For file names: `2026-12-08` or `2026-12-01_to_2026-12-08`.
  String get fileTag => days == 1 ? fromIso : '${fromIso}_to_$toIso';

  @override
  bool operator ==(Object other) => other is ReportRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

// ─────────────────────────────────────────────────────────────── sales

/// Which sales a report counts.
enum SalesChannel {
  all('rep.ch.all'),
  pos('rep.ch.pos'),
  online('rep.ch.online');

  const SalesChannel(this.labelKey);
  final String labelKey;
}

class ChannelSales {
  const ChannelSales({this.count = 0, this.amount = 0, this.units = 0});
  final int count;
  final double amount;
  final int units;
}

/// One product (one SKU) across all sales of the report.
class ProductSales {
  ProductSales({required this.name, required this.sku});
  final String name;
  final String sku;
  int units = 0;
  int posUnits = 0;
  int onlineUnits = 0;
  double amount = 0;
  double discount = 0;
  final Set<String> _sales = {};

  /// In how many sales it appeared.
  int get salesCount => _sales.length;

  /// Average price actually paid per unit.
  double get avgPrice => units == 0 ? 0 : amount / units;
}

class DaySales {
  DaySales(this.day);
  final DateTime day;
  int count = 0;
  int units = 0;
  double amount = 0;
}

/// A named customer and what they bought in the period (walk-ins are left out).
class CustomerSales {
  CustomerSales({required this.name, required this.phone});
  final String name;
  final String phone;
  int count = 0;
  double amount = 0;
}

/// Every sale of a period, with the totals a shop owner asks about worked out on the phone.
class SalesDetail {
  SalesDetail({required List<SaleHistoryRow> sales, this.truncated = false}) : sales = List.unmodifiable(sales);

  /// Newest first.
  final List<SaleHistoryRow> sales;

  /// True when there were more sales than the app fetched (the totals cover only these).
  final bool truncated;

  bool get isEmpty => sales.isEmpty;
  int get count => sales.length;
  late final double amount = sales.fold(0.0, (a, s) => a + s.amount);
  late final double commission = sales.fold(0.0, (a, s) => a + s.commission);
  late final double earning = sales.fold(0.0, (a, s) => a + (s.isPos ? s.amount : s.earning));
  late final int units = sales.fold(0, (a, s) => a + s.itemCount);
  late final double discount = sales.fold(0.0, (a, s) => a + s.lines.fold<double>(0, (b, l) => b + l.discountAmount));
  double get avgSale => count == 0 ? 0 : amount / count;

  ChannelSales _channel(bool pos) {
    final list = sales.where((s) => s.isPos == pos);
    return ChannelSales(
      count: list.length,
      amount: list.fold(0.0, (a, s) => a + s.amount),
      units: list.fold(0, (a, s) => a + s.itemCount),
    );
  }

  late final ChannelSales pos = _channel(true);
  late final ChannelSales online = _channel(false);

  /// Share of the sales value taken at the counter, 0..1.
  double get posShare => amount <= 0 ? 0 : (pos.amount / amount).clamp(0, 1).toDouble();

  /// Per product, best selling (by value) first.
  late final List<ProductSales> products = () {
    final map = <String, ProductSales>{};
    for (final s in sales) {
      for (final l in s.lines) {
        final key = l.sku.isNotEmpty ? l.sku : l.name.toLowerCase();
        final p = map.putIfAbsent(key, () => ProductSales(name: l.name, sku: l.sku));
        p.units += l.quantity;
        if (s.isPos) {
          p.posUnits += l.quantity;
        } else {
          p.onlineUnits += l.quantity;
        }
        p.amount += l.lineTotal;
        p.discount += l.discountAmount;
        p._sales.add(s.id.isNotEmpty ? s.id : s.code);
      }
    }
    return map.values.toList()..sort((a, b) {
      final c = b.amount.compareTo(a.amount);
      return c != 0 ? c : b.units.compareTo(a.units);
    });
  }();

  /// One entry per day of [range], days without sales included, oldest first.
  List<DaySales> byDay(ReportRange range) {
    final map = {for (final d in range.dayList) d: DaySales(d)};
    for (final s in sales) {
      final d = map[dhakaDay(s.date)];
      if (d == null) continue;
      d.count++;
      d.units += s.itemCount;
      d.amount += s.amount;
    }
    return map.values.toList();
  }

  /// Customers who spent the most (walk-ins are left out).
  late final List<CustomerSales> customers = () {
    final map = <String, CustomerSales>{};
    for (final s in sales) {
      final name = (s.customerName ?? '').trim();
      final phone = (s.customerPhone ?? '').trim();
      if (name.isEmpty && phone.isEmpty) continue;
      final c = map.putIfAbsent(
        phone.isNotEmpty ? phone : name.toLowerCase(),
        () => CustomerSales(name: name, phone: phone),
      );
      c.count++;
      c.amount += s.amount;
    }
    return map.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));
  }();

  /// The same report narrowed to one channel and / or a search over sale code, customer
  /// and product names.
  SalesDetail where({SalesChannel channel = SalesChannel.all, String search = ''}) {
    final needle = search.trim().toLowerCase();
    if (channel == SalesChannel.all && needle.isEmpty) return this;
    bool matches(SaleHistoryRow s) {
      if (channel == SalesChannel.pos && !s.isPos) return false;
      if (channel == SalesChannel.online && s.isPos) return false;
      if (needle.isEmpty) return true;
      return s.code.toLowerCase().contains(needle) ||
          (s.customerName ?? '').toLowerCase().contains(needle) ||
          (s.customerPhone ?? '').contains(needle) ||
          s.lines.any((l) => l.name.toLowerCase().contains(needle) || l.sku.toLowerCase().contains(needle));
    }

    return SalesDetail(sales: sales.where(matches).toList(), truncated: truncated);
  }
}

// ─────────────────────────────────────────────────────────────── stock

enum StockSort {
  name('rep.sort.name'),
  stockLow('rep.sort.stockLow'),
  stockHigh('rep.sort.stockHigh'),
  valueHigh('rep.sort.valueHigh');

  const StockSort(this.labelKey);
  final String labelKey;
}

/// One offer of the shop (a colour / size of a product) and what its stock is worth.
class StockRow {
  const StockRow({required this.product, required this.variant});
  final InventoryProduct product;
  final InventoryVariant variant;

  String get name => product.name;
  String get label => variant.label;
  String get sku => variant.sku.isNotEmpty ? variant.sku : product.sku;
  String get category => product.category?.name ?? '';
  int get stock => variant.stock;
  bool get isOut => variant.isOut;
  bool get isLow => variant.isLow;
  bool get stopped => !variant.isActive || !product.catalogActive;

  /// Buying price × stock.
  double get cost => variant.buyingPrice * (stock < 0 ? 0 : stock);

  /// What the stock brings in at today's price (after the variant's own discount).
  double get value => variant.unitPrice * (stock < 0 ? 0 : stock);
  double get profit => value - cost;
}

class CategoryStock {
  CategoryStock(this.name);
  final String name;
  final Set<String> _products = {};
  int units = 0;
  double cost = 0;
  double value = 0;
  int get products => _products.length;
}

/// The whole inventory as one list of rows, with totals.
class StockReport {
  StockReport({required List<StockRow> rows, this.truncated = false}) : rows = List.unmodifiable(rows);

  factory StockReport.fromProducts(List<InventoryProduct> products, {bool truncated = false}) => StockReport(
    rows: [
      for (final p in products)
        for (final v in p.variants) StockRow(product: p, variant: v),
    ],
    truncated: truncated,
  );

  final List<StockRow> rows;
  final bool truncated;

  bool get isEmpty => rows.isEmpty;
  late final int productCount = rows.map((r) => r.product.id).toSet().length;
  int get variantCount => rows.length;
  late final int units = rows.fold(0, (a, r) => a + (r.stock < 0 ? 0 : r.stock));
  late final double cost = rows.fold(0.0, (a, r) => a + r.cost);
  late final double value = rows.fold(0.0, (a, r) => a + r.value);
  double get profit => value - cost;
  late final int lowCount = rows.where((r) => r.isLow).length;
  late final int outCount = rows.where((r) => r.isOut).length;
  int get inStockCount => rows.length - outCount;

  /// Category names in use, A to Z.
  late final List<String> categories = (rows.map((r) => r.category).where((c) => c.isNotEmpty).toSet().toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));

  /// Per category, most valuable stock first.
  late final List<CategoryStock> byCategory = () {
    final map = <String, CategoryStock>{};
    for (final r in rows) {
      final c = map.putIfAbsent(r.category, () => CategoryStock(r.category));
      c._products.add(r.product.id);
      c.units += r.stock < 0 ? 0 : r.stock;
      c.cost += r.cost;
      c.value += r.value;
    }
    return map.values.toList()..sort((a, b) => b.value.compareTo(a.value));
  }();

  StockReport where({
    StockFilter status = StockFilter.all,
    String? category,
    String search = '',
    StockSort sort = StockSort.name,
  }) {
    final needle = search.trim().toLowerCase();
    final list = rows.where((r) {
      final okStatus = switch (status) {
        StockFilter.all => true,
        StockFilter.low => r.isLow,
        StockFilter.out => r.isOut,
        StockFilter.inStock => !r.isOut,
      };
      if (!okStatus) return false;
      if (category != null && r.category != category) return false;
      if (needle.isEmpty) return true;
      return r.name.toLowerCase().contains(needle) ||
          r.label.toLowerCase().contains(needle) ||
          r.sku.toLowerCase().contains(needle);
    }).toList();
    int byName(StockRow a, StockRow b) {
      final c = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return c != 0 ? c : a.label.toLowerCase().compareTo(b.label.toLowerCase());
    }

    list.sort(switch (sort) {
      StockSort.name => byName,
      StockSort.stockLow => (a, b) {
        final c = a.stock.compareTo(b.stock);
        return c != 0 ? c : byName(a, b);
      },
      StockSort.stockHigh => (a, b) {
        final c = b.stock.compareTo(a.stock);
        return c != 0 ? c : byName(a, b);
      },
      StockSort.valueHigh => (a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : byName(a, b);
      },
    });
    return StockReport(rows: list, truncated: truncated);
  }
}

/// Profit and loss for a span of days.
///
/// The server's "profit" is income minus expenses, which leaves out what the goods cost, so it
/// equals the income whenever no expense is written down. Here the cost of every unit sold is
/// taken off too: each sold line is matched to its product (by SKU, else by name and colour /
/// size) and costed at that product's buying price. The server does not keep the cost of a sale, so today's buying price stands in,
/// and units whose product has no buying price (or is gone) are counted as [unpricedUnits].
class ProfitLoss {
  ProfitLoss._({
    required this.accounts,
    required this.costOfGoods,
    required this.unitsSold,
    required this.unpricedUnits,
    required this.salesTruncated,
  });

  factory ProfitLoss({required AccountsSummary accounts, required SalesDetail sales, required StockReport stock}) {
    String key(String s) => s.trim().toLowerCase();
    final costBySku = <String, double>{};
    final costByNameLabel = <String, double>{};
    // per product name, its buying prices; usable when every colour / size costs the same
    final pricesByName = <String, Set<double>>{};
    for (final r in stock.rows) {
      final c = r.variant.buyingPrice;
      if (c <= 0) continue;
      if (r.sku.isNotEmpty) costBySku[key(r.sku)] = c;
      costByNameLabel['${key(r.name)}|${key(r.label)}'] = c;
      pricesByName.putIfAbsent(key(r.name), () => {}).add(c);
    }
    double? costOf(SaleLine l) {
      if (l.sku.isNotEmpty && costBySku[key(l.sku)] != null) return costBySku[key(l.sku)];
      final byLabel = costByNameLabel['${key(l.name)}|${key(l.variantLabel)}'];
      if (byLabel != null) return byLabel;
      final prices = pricesByName[key(l.name)];
      return prices != null && prices.length == 1 ? prices.first : null;
    }

    var cost = 0.0;
    var units = 0;
    var unpriced = 0;
    for (final sale in sales.sales) {
      for (final line in sale.lines) {
        if (line.quantity <= 0) continue;
        units += line.quantity;
        final unitCost = costOf(line);
        if (unitCost == null) {
          unpriced += line.quantity;
        } else {
          cost += unitCost * line.quantity;
        }
      }
    }
    return ProfitLoss._(
      accounts: accounts,
      costOfGoods: cost,
      unitsSold: units,
      unpricedUnits: unpriced,
      salesTruncated: sales.truncated || stock.truncated,
    );
  }

  final AccountsSummary accounts;

  /// What the units sold cost the shop to buy.
  final double costOfGoods;
  final int unitsSold;

  /// Units sold whose buying price is unknown; they add nothing to [costOfGoods].
  final int unpricedUnits;

  /// Not every sale or product could be loaded, so the cost may be low.
  final bool salesTruncated;

  /// Delivered orders (after commission) and POS sales.
  double get salesIncome => accounts.incomeOrders + accounts.incomePos;
  double get otherIncome => accounts.incomeManual;
  double get income => accounts.incomeTotal;
  double get expenses => accounts.expenseTotal;

  /// Sales income minus what the goods cost.
  double get grossProfit => salesIncome - costOfGoods;

  /// Everything earned minus the cost of the goods and the expenses.
  double get profit => income - costOfGoods - expenses;

  /// Profit as a share of income (0 when there is no income).
  double get margin => income <= 0 ? 0 : profit / income;
}
