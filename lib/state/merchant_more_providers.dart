import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../data/models/business_report.dart';
import '../data/models/merchant_reports.dart';
import '../data/repositories/merchant_reports_repository.dart';
import 'merchant_providers.dart' show dashboardStatsProvider;

final salesReportProvider = FutureProvider.autoDispose.family<SalesReport, ReportPeriod>(
  (ref, period) => ref.watch(merchantReportsRepositoryProvider).salesReport(period),
);

final accountsSummaryProvider = FutureProvider.autoDispose.family<AccountsSummary, ReportPeriod>(
  (ref, period) => ref.watch(merchantReportsRepositoryProvider).accountsSummary(period),
);

/// Every sale of a span of days (the detailed sales report).
final salesDetailProvider = FutureProvider.autoDispose.family<SalesDetail, ReportRange>(
  (ref, range) => ref.watch(merchantReportsRepositoryProvider).salesDetail(range),
);

final rangeSummaryProvider = FutureProvider.autoDispose.family<AccountsSummary, ReportRange>(
  (ref, range) => ref.watch(merchantReportsRepositoryProvider).accountsSummaryFor(range),
);

/// Profit and loss for a span of days, with the cost of the goods sold taken off.
final profitLossProvider = FutureProvider.autoDispose.family<ProfitLoss, ReportRange>((ref, range) async {
  final accounts = ref.watch(rangeSummaryProvider(range).future);
  final sales = ref.watch(salesDetailProvider(range).future);
  final stock = ref.watch(stockReportProvider.future);
  return ProfitLoss(accounts: await accounts, sales: await sales, stock: await stock);
});

/// The whole inventory as report rows.
final stockReportProvider = FutureProvider.autoDispose<StockReport>(
  (ref) => ref.watch(merchantReportsRepositoryProvider).stockReport(),
);

final accountEntriesProvider = FutureProvider.autoDispose<EntryPage>(
  (ref) => ref.watch(merchantReportsRepositoryProvider).entries(),
);

/// What the customers screen asks for.
class CustomerQuery {
  const CustomerQuery({this.search = '', this.onlyDue = false});
  final String search;
  final bool onlyDue;

  @override
  bool operator ==(Object other) => other is CustomerQuery && other.search == search && other.onlyDue == onlyDue;

  @override
  int get hashCode => Object.hash(search, onlyDue);
}

final shopCustomersProvider = FutureProvider.autoDispose.family<CustomerPage, CustomerQuery>(
  (ref, q) => ref.watch(merchantReportsRepositoryProvider).customers(limit: 100, search: q.search, onlyDue: q.onlyDue),
);

final shopCouponsProvider = FutureProvider.autoDispose<List<ShopCoupon>>(
  (ref) => ref.watch(merchantReportsRepositoryProvider).coupons(),
);

final shopProfileProvider = FutureProvider.autoDispose<ShopProfile>(
  (ref) => ref.watch(merchantReportsRepositoryProvider).profile(),
);

/// A collected payment changes the customer, the books and the home figures.
void refreshAfterSettlement(void Function(ProviderOrFamily provider) invalidate) {
  invalidate(shopCustomersProvider);
  invalidate(accountsSummaryProvider);
  invalidate(accountEntriesProvider);
  invalidate(salesReportProvider);
  invalidate(salesDetailProvider);
  invalidate(rangeSummaryProvider);
  invalidate(dashboardStatsProvider);
}
