import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/review.dart';

/// `recent` | `helpful` | `rating`
enum ReviewSort {
  recent('recent', 'Newest'),
  helpful('helpful', 'Most helpful'),
  rating('rating', 'Highest rated');

  const ReviewSort(this.api, this.label);
  final String api;
  final String label;
}

class ReviewRepository {
  ReviewRepository(this._api);
  final ApiClient _api;

  Future<ReviewPage> forProduct(
    String productId, {
    int page = 1,
    int limit = 10,
    ReviewSort sort = ReviewSort.recent,
  }) async {
    final res = await _api.get('/reviews/product/$productId', query: {'page': page, 'limit': limit, 'sort': sort.api});
    final pagination = asJson(res['pagination']);
    return ReviewPage(
      reviews: asJsonList(res['data']).map(Review.fromJson).toList(),
      summary: ReviewSummary.fromJson(asJson(res['meta'])),
      hasNext: boolOf(pagination['hasNext']),
      page: intOf(pagination['page'], page),
    );
  }

  /// Toggles the signed-in user's "helpful" vote. Returns `(helpful, count)`.
  Future<(bool, int)> toggleHelpful(String reviewId) async {
    final res = await _api.post('/reviews/$reviewId/helpful');
    final d = asJson(res['data']);
    return (boolOf(d['helpful']), intOf(d['helpfulCount']));
  }

  /// Delivered packages with products / sellers the buyer hasn't rated yet.
  Future<List<EligiblePackage>> eligible() async {
    final res = await _api.get('/reviews/eligible');
    return asJsonList(res['data']).map(EligiblePackage.fromJson).toList();
  }

  Future<void> submitReview({
    required String productId,
    required String subOrderId,
    required int rating,
    required String body,
    String? title,
  }) async {
    await _api.post(
      '/reviews',
      body: {
        'productId': productId,
        'subOrderId': subOrderId,
        'rating': rating,
        'body': body,
        if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
        'images': const <String>[],
      },
    );
  }

  Future<void> submitSellerReview({required String subOrderId, required int rating, String? body}) async {
    await _api.post(
      '/reviews/seller',
      body: {
        'subOrderId': subOrderId,
        'rating': rating,
        if (body != null && body.trim().isNotEmpty) 'body': body.trim(),
      },
    );
  }
}

final reviewRepositoryProvider = Provider((ref) => ReviewRepository(ref.watch(apiClientProvider)));
