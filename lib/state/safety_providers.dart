import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/safety.dart';
import '../data/repositories/safety_repository.dart';
import 'auth_controller.dart';

/// Shops the signed-in customer blocked. Empty for guests (no request is made).
final blockedShopsProvider = FutureProvider.autoDispose<List<BlockedShop>>((ref) async {
  if (ref.watch(currentUserProvider) == null) return const [];
  return ref.watch(safetyRepositoryProvider).blocked();
});
