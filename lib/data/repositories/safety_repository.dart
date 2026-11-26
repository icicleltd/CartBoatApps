import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/safety.dart';

/// Account deletion, content reports and shop blocks: the three things the
/// Google Play user-data and user-generated-content policies require.
class SafetyRepository {
  SafetyRepository(this._api);
  final ApiClient _api;

  /// Permanently deletes the signed-in customer's account (`DELETE /auth/me`).
  /// The server asks for the password again, and refuses shop / staff accounts (409).
  Future<void> deleteAccount(String password) async {
    await _api.delete('/auth/me', body: {'password': password});
  }

  /// Reports a review or a chat message. A second report of the same thing is a
  /// 409, which callers show as "already reported".
  Future<void> report({
    required ReportTarget target,
    required String targetId,
    required ReportReason reason,
    String? inquiryId,
    String? note,
  }) async {
    await _api.post(
      '/reports',
      body: {
        'targetType': target.api,
        'targetId': targetId,
        if (inquiryId != null && inquiryId.isNotEmpty) 'inquiryId': inquiryId,
        'reason': reason.api,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
  }

  Future<List<BlockedShop>> blocked() async {
    final res = await _api.get('/blocks');
    return asJsonList(res['data']).map(BlockedShop.fromJson).where((b) => b.sellerId.isNotEmpty).toList();
  }

  Future<void> block(String sellerId) async {
    await _api.post('/blocks', body: {'sellerId': sellerId});
  }

  Future<void> unblock(String sellerId) async {
    await _api.delete('/blocks/${Uri.encodeComponent(sellerId)}');
  }
}

final safetyRepositoryProvider = Provider((ref) => SafetyRepository(ref.watch(apiClientProvider)));
