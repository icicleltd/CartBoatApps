import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/sale.dart';
import '../data/repositories/sales_repository.dart';

/// The shop's customers matching a name / phone search ("" = the latest ones).
final posCustomersProvider = FutureProvider.autoDispose.family<List<PosCustomer>, String>((ref, search) {
  return ref.watch(salesRepositoryProvider).customers(search: search);
});
