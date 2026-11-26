import '../../core/utils/json.dart';

/// A shop the signed-in customer blocked (it can no longer message them).
class BlockedShop {
  const BlockedShop({required this.sellerId, required this.shopName, this.createdAt});

  final String sellerId;
  final String shopName;
  final DateTime? createdAt;

  factory BlockedShop.fromJson(Json j) => BlockedShop(
    sellerId: str(j['sellerId']),
    shopName: str(j['shopName']),
    createdAt: dateOf(j['createdAt']),
  );
}

/// What kind of content a report is about (`POST /reports` → `targetType`).
enum ReportTarget {
  review('review'),
  sellerReview('seller_review'),
  inquiryMessage('inquiry_message');

  const ReportTarget(this.api);
  final String api;
}

/// Why the content is being reported. [api] is the value the server expects.
enum ReportReason {
  spam('spam', 's.rep.spam'),
  abusive('abusive', 's.rep.abusive'),
  scam('scam', 's.rep.scam'),
  inappropriate('inappropriate', 's.rep.inappropriate'),
  other('other', 's.rep.other');

  const ReportReason(this.api, this.labelKey);
  final String api;
  final String labelKey;
}

/// A chat message the server hid after moderation comes back with this body.
const kRemovedMessageBody = '[message removed]';
