import '../../core/l10n/strings.dart';
import '../../core/utils/json.dart';

class SellerReply {
  const SellerReply({required this.body, this.at});
  final String body;
  final DateTime? at;
}

class Review {
  const Review({
    required this.id,
    required this.reviewerName,
    required this.rating,
    required this.body,
    this.title,
    this.images = const [],
    this.helpfulCount = 0,
    this.sellerReply,
    this.createdAt,
    this.iVoted = false,
  });

  final String id;
  final String reviewerName;
  final int rating;
  final String? title;
  final String body;
  final List<String> images;
  final int helpfulCount;
  final SellerReply? sellerReply;
  final DateTime? createdAt;

  /// Local-only: set after the signed-in user toggles "helpful".
  final bool iVoted;

  Review copyWith({int? helpfulCount, bool? iVoted}) => Review(
    id: id,
    reviewerName: reviewerName,
    rating: rating,
    title: title,
    body: body,
    images: images,
    helpfulCount: helpfulCount ?? this.helpfulCount,
    sellerReply: sellerReply,
    createdAt: createdAt,
    iVoted: iVoted ?? this.iVoted,
  );

  factory Review.fromJson(Json j) {
    final reply = asJson(j['sellerReply']);
    final replyBody = strOrNull(reply['body']);
    return Review(
      id: str(j['_id']),
      reviewerName: str(j['reviewerName'], 'Customer'),
      rating: intOf(j['rating'], 5).clamp(1, 5),
      title: strOrNull(j['title']),
      body: str(j['body']),
      images: strList(j['images']).where((u) => usableImageUrl(u) != null).toList(),
      helpfulCount: intOf(j['helpfulCount']),
      sellerReply: replyBody == null ? null : SellerReply(body: replyBody, at: dateOf(reply['at'])),
      createdAt: dateOf(j['createdAt']),
    );
  }
}

/// The name shown on a review: first name (max 20 chars) plus the last initial,
/// exactly as the backend masks it. Lets the app recognise the signed-in user's
/// own review without the API exposing who wrote what.
String maskReviewerName(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
  if (parts.isEmpty) return 'Customer';
  final first = parts.first.length > 20 ? parts.first.substring(0, 20) : parts.first;
  final last = parts.length > 1 ? ' ${parts.last.substring(0, 1).toUpperCase()}.' : '';
  return '$first$last';
}

class ReviewSummary {
  const ReviewSummary({this.avg = 0, this.count = 0, this.distribution = const {}});

  final double avg;
  final int count;

  /// star (1..5) -> number of reviews.
  final Map<int, int> distribution;

  int countFor(int star) => distribution[star] ?? 0;

  factory ReviewSummary.fromJson(Json j) {
    final dist = asJson(j['distribution']);
    return ReviewSummary(
      avg: numOf(j['avg']),
      count: intOf(j['count']),
      distribution: {for (var s = 1; s <= 5; s++) s: intOf(dist['$s'])},
    );
  }
}

class ReviewPage {
  const ReviewPage({required this.reviews, required this.summary, required this.hasNext, required this.page});

  final List<Review> reviews;
  final ReviewSummary summary;
  final bool hasNext;
  final int page;
}

/// One thing the buyer can still review inside a delivered package.
class EligibleItem {
  const EligibleItem({required this.productId, required this.name, this.image});
  final String productId;
  final String name;
  final String? image;

  factory EligibleItem.fromJson(Json j) => EligibleItem(
    productId: str(j['productId']),
    name: str(j['name'], Strings.active.t('g.fallback.item')),
    image: usableImageUrl(j['image']),
  );
}

/// A delivered package from `GET /reviews/eligible`.
class EligiblePackage {
  const EligiblePackage({
    required this.subOrderId,
    required this.subOrderNumber,
    required this.sellerName,
    required this.sellerRated,
    required this.items,
    this.deliveredAt,
  });

  final String subOrderId;
  final String subOrderNumber;
  final String sellerName;
  final bool sellerRated;
  final List<EligibleItem> items;
  final DateTime? deliveredAt;

  factory EligiblePackage.fromJson(Json j) {
    final seller = asJson(j['seller']);
    return EligiblePackage(
      subOrderId: str(j['subOrderId']),
      subOrderNumber: str(j['subOrderNumber']),
      sellerName: str(seller['name'], 'Seller'),
      sellerRated: boolOf(seller['rated']),
      items: asJsonList(j['items']).map(EligibleItem.fromJson).toList(),
      deliveredAt: dateOf(j['deliveredAt']),
    );
  }
}
