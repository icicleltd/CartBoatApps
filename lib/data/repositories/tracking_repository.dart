import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/tracking.dart';

/// Public order tracking: no sign-in needed, the token or order number + phone
/// is the credential.
class TrackingRepository {
  TrackingRepository(this._api);
  final ApiClient _api;

  Future<TrackedOrder> byToken(String token) async {
    final res = await _api.get('/track/${Uri.encodeComponent(token)}');
    return TrackedOrder.fromJson(asJson(res['data']));
  }

  Future<TrackedOrder> lookup({required String orderNumber, required String phone}) async {
    final res = await _api.post('/track/lookup', body: {'orderNumber': orderNumber, 'phone': phone});
    return TrackedOrder.fromJson(asJson(res['data']));
  }
}

final trackingRepositoryProvider = Provider((ref) => TrackingRepository(ref.watch(apiClientProvider)));

final trackedOrderByTokenProvider = FutureProvider.autoDispose.family<TrackedOrder, String>(
  (ref, token) => ref.watch(trackingRepositoryProvider).byToken(token),
);
