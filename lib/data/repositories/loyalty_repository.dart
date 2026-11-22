import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/loyalty.dart';

class LoyaltyRepository {
  LoyaltyRepository(this._api);
  final ApiClient _api;

  /// Public reward rules (also usable by guests, e.g. on the signup screen).
  Future<ProgramSettings> settings() async {
    final res = await _api.get('/settings/public');
    return ProgramSettings.fromJson(asJson(res['data']));
  }

  /// Balance, referral code and a page of the points ledger. Signed-in only.
  Future<LoyaltyAccount> me({int page = 1, int limit = 20}) async {
    final res = await _api.get('/loyalty/me', query: {'page': page, 'limit': limit});
    return LoyaltyAccount.fromJson(asJson(res['data']));
  }

  Future<List<ReferralEntry>> referrals() async {
    final res = await _api.get('/loyalty/referrals');
    return asJsonList(res['data']).map(ReferralEntry.fromJson).toList();
  }

  Future<List<FacebookProof>> proofs() async {
    final res = await _api.get('/loyalty/facebook-proofs');
    return asJsonList(res['data']).map(FacebookProof.fromJson).toList();
  }

  Future<void> submitProof({required String kind, required String postUrl}) async {
    await _api.post('/loyalty/facebook-proofs', body: {'kind': kind, 'postUrl': postUrl});
  }

  /// Server-side coupon check for the current cart. The final discount is
  /// always re-priced by `POST /orders`; this is only a preview.
  Future<CouponCheck> validateCoupon({required String code, required List<Map<String, dynamic>> items}) async {
    final res = await _api.post('/coupons/validate', body: {'code': code.trim().toUpperCase(), 'items': items});
    return CouponCheck.fromJson(asJson(res['data']));
  }
}

final loyaltyRepositoryProvider = Provider((ref) => LoyaltyRepository(ref.watch(apiClientProvider)));
