import '../../core/utils/json.dart';

/// A public shop (a seller's storefront) as returned by `/public/shops`.
class Shop {
  const Shop({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    this.image,
    this.banner,
    this.ratingAvg = 0,
    this.ratingCount = 0,
    this.ownerName,
    this.memberSince,
  });

  final String id;
  final String name;
  final String slug;
  final String? description;

  /// The shop logo. Null when the seller never uploaded one.
  final String? image;

  /// A wide cover picture. Null when the seller never uploaded one.
  final String? banner;
  final double ratingAvg;
  final int ratingCount;
  final String? ownerName;
  final DateTime? memberSince;

  bool get hasRating => ratingCount > 0 && ratingAvg > 0;

  /// `Seller.banner` is a list of `{url, ...}` on current shops, but older shops stored
  /// a single URL string (or a single object). Collapse every shape to one URL.
  static String? _bannerUrl(Object? v) {
    if (v is List) {
      for (final e in v) {
        final u = _bannerUrl(e);
        if (u != null) return u;
      }
      return null;
    }
    if (v is Map) return usableImageUrl(pick(asJson(v), ['url', 'secure_url', 'image', 'src']));
    return usableImageUrl(v);
  }

  factory Shop.fromJson(Json j) => Shop(
    id: str(j['_id'] ?? j['id']),
    name: str(j['name']).trim(),
    slug: str(j['slug']),
    description: strOrNull(j['description'])?.trim(),
    image: usableImageUrl(j['image']),
    banner: _bannerUrl(j['banner']),
    ratingAvg: numOf(j['ratingAvg']),
    ratingCount: intOf(j['ratingCount']),
    ownerName: strOrNull(j['ownerName']),
    memberSince: dateOf(j['createdAt']),
  );
}

/// A category a shop sells in (`/public/shops/:slug/categories`).
class ShopCategory {
  const ShopCategory({required this.id, required this.name, required this.slug, required this.slugPath, this.depth = 0});

  final String id;
  final String name;
  final String slug;

  /// The full ancestor chain; the shop products endpoint wants it joined with `/`.
  final List<String> slugPath;
  final int depth;

  String get path => slugPath.isEmpty ? slug : slugPath.join('/');

  factory ShopCategory.fromJson(Json j) => ShopCategory(
    id: str(j['_id'] ?? j['id']),
    name: str(j['name']).trim(),
    slug: str(j['slug']),
    slugPath: strList(j['slugPath']),
    depth: intOf(j['depth']),
  );
}
