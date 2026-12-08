import '../../core/utils/json.dart';
import 'shop.dart';

/// The signed-in merchant's own shop (`/seller/my-company`).
class MerchantShop {
  const MerchantShop({
    required this.shop,
    this.banners = const [],
    this.contactPhone,
    this.address,
    this.status = 'approved',
    this.commissionRate = 0,
    this.totalSales = 0,
    this.totalOrders = 0,
    this.walletBalance = 0,
  });

  /// Name, slug, logo, rating: the same object shoppers see.
  final Shop shop;

  /// Every banner picture (the public [Shop] keeps only the first).
  final List<String> banners;
  final String? contactPhone;
  final String? address;
  final String status;
  final double commissionRate;
  final double totalSales;
  final int totalOrders;
  final double walletBalance;

  bool get approved => status == 'approved';

  factory MerchantShop.fromJson(Json j) {
    final banners = <String>[];
    final raw = j['banner'];
    for (final e in raw is List ? raw : [raw]) {
      final url = usableImageUrl(e is Map ? pick(asJson(e), ['image', 'url', 'secure_url']) : e);
      if (url != null) banners.add(url);
    }
    final rating = asJson(j['rating']);
    return MerchantShop(
      shop: Shop.fromJson({
        ...j,
        if (j['ratingAvg'] == null) 'ratingAvg': rating['average'],
        if (j['ratingCount'] == null) 'ratingCount': rating['count'],
      }),
      banners: banners,
      contactPhone: strOrNull(j['contactPhone']),
      address: strOrNull(j['address']),
      status: str(j['status'], 'approved'),
      commissionRate: numOf(j['commissionRate']),
      totalSales: numOf(j['totalSales']),
      totalOrders: intOf(j['totalOrders']),
      walletBalance: numOf(j['walletBalance']),
    );
  }
}

/// `/dashboard/stats`: the numbers at the top of the merchant home.
class DashboardStats {
  const DashboardStats({
    this.totalSales = 0,
    this.offlineIncome = 0,
    this.onlineIncome = 0,
    this.todayOnline = 0,
    this.todayOffline = 0,
    this.activeOrders = 0,
    this.lowStockAlerts = 0,
  });

  final double totalSales;
  final double offlineIncome;
  final double onlineIncome;
  final double todayOnline;
  final double todayOffline;
  final int activeOrders;
  final int lowStockAlerts;

  double get todayTotal => todayOnline + todayOffline;

  DashboardStats withLowStock(int count) => DashboardStats(
    totalSales: totalSales,
    offlineIncome: offlineIncome,
    onlineIncome: onlineIncome,
    todayOnline: todayOnline,
    todayOffline: todayOffline,
    activeOrders: activeOrders,
    lowStockAlerts: count,
  );

  factory DashboardStats.fromJson(Json j) {
    final today = asJson(j['today']);
    return DashboardStats(
      totalSales: numOf(j['totalSales']),
      offlineIncome: numOf(j['offlineIncome']),
      onlineIncome: numOf(j['onlineIncome']),
      todayOnline: numOf(today['onlineIncome']),
      todayOffline: numOf(today['offlineIncome']),
      activeOrders: intOf(j['activeOrders']),
      lowStockAlerts: intOf(j['lowStockAlerts']),
    );
  }
}
