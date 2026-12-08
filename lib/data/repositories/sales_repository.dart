import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/sale.dart';

/// What the cashier chose at checkout (the server re-prices everything).
class SaleRequest {
  const SaleRequest({
    required this.items,
    required this.paymentMethod,
    required this.paidAmount,
    this.customerId,
    this.discountType = 'flat',
    this.discountValue = 0,
    this.note,
  });

  /// `{productId, variantId, offerId, quantity}` per cart line.
  final List<Map<String, Object>> items;

  /// `cash` or `credit` at the counter (`cash_on_delivery` also exists on the API).
  final String paymentMethod;
  final double paidAmount;

  /// [PosCustomer.customerId]; null for a walk-in.
  final String? customerId;
  final String discountType;
  final double discountValue;
  final String? note;

  Map<String, Object?> toJson() => {
    'customerId': customerId,
    'items': items,
    'paymentMethod': paymentMethod,
    'paidAmount': paidAmount,
    'discountValue': discountValue,
    'discountType': discountType,
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
  };
}

class SalesRepository {
  SalesRepository(this._api);
  final ApiClient _api;

  Future<SaleReceipt> createSale(SaleRequest request) async {
    final res = await _api.post('/sales', body: request.toJson());
    return SaleReceipt.fromCreateJson(asJson(res['data']));
  }

  /// The shop's own customers, optionally filtered by name or phone.
  Future<List<PosCustomer>> customers({String search = ''}) async {
    final res = await _api.get('/seller-customers/my', query: {'search': search.trim(), 'limit': 30});
    return asJsonList(res['data']).map(PosCustomer.fromJson).where((c) => c.customerId.isNotEmpty).toList();
  }

  Future<PosCustomer> createCustomer({required String name, required String phone}) async {
    final res = await _api.post('/customer', body: {'name': name.trim(), 'phone': phone.trim()});
    return PosCustomer.fromJson(asJson(res['data']));
  }

  Future<void> emailReceipt(String saleId, String email) async {
    await _api.post('/sales/$saleId/email-receipt', body: {'email': email.trim()});
  }
}

final salesRepositoryProvider = Provider((ref) => SalesRepository(ref.watch(apiClientProvider)));
