import '../../core/utils/json.dart';

/// A shop reference is `{_id, name}` on some routes and a bare id on others.
String _refId(Object? v) => v is Map ? str(v['_id'] ?? v['id']) : str(v);
String? _refName(Object? v) => v is Map ? strOrNull(v['name']) : null;
String? _refSlug(Object? v) => v is Map ? strOrNull(v['slug']) : null;

enum ProductCondition {
  brandNew('NEW', 'New'),
  preOwned('PRE_OWNED', 'Pre-owned');

  const ProductCondition(this.api, this.label);
  final String api;
  final String label;

  static ProductCondition fromApi(Object? v) =>
      v?.toString() == 'PRE_OWNED' ? ProductCondition.preOwned : ProductCondition.brandNew;
}

/// The public product list ignores `condition` and cannot sort by price at the moment
/// (the backend drops both). Their controls stay hidden until that is fixed.
const kPublicConditionFilter = false;
const kPublicPriceSort = false;

/// Human labels for the backend's product tag enum.
abstract final class ProductTags {
  static const labels = <String, String>{
    'NEW_ARRIVAL': 'New',
    'FLASH_SALE': 'Flash Sale',
    'TOP_DEALS': 'Top Deal',
    'BEST_SELLER': 'Bestseller',
    'FEATURED': 'Featured',
    'TRENDING': 'Trending',
    'POPULAR': 'Popular',
    'HOT': 'Hot',
    'ON_SALE': 'On Sale',
    'LIMITED_EDITION': 'Limited',
    'EXCLUSIVE': 'Exclusive',
    'PRE_ORDER': 'Pre-order',
    'COMING_SOON': 'Coming Soon',
    'LOW_STOCK': 'Low Stock',
    'BACK_IN_STOCK': 'Back in Stock',
    'FREE_SHIPPING': 'Free Shipping',
    'TOP_RATED': 'Top Rated',
    'RECOMMENDED': 'Recommended',
    'CLEARANCE': 'Clearance',
    'DISCOUNT': 'Discount',
  };

  /// Tags worth surfacing as a filter.
  static const filterable = [
    'FLASH_SALE',
    'TOP_DEALS',
    'NEW_ARRIVAL',
    'BEST_SELLER',
    'TRENDING',
    'FREE_SHIPPING',
    'TOP_RATED',
    'CLEARANCE',
  ];

  static String label(String tag) => labels[tag] ?? tag;
}

double _originalPrice(double price, double discountPercent) {
  if (discountPercent <= 0 || discountPercent >= 100) return price;
  return price / (1 - discountPercent / 100);
}

class CategoryRef {
  const CategoryRef({required this.id, required this.name, required this.slug, this.slugPath = const []});

  final String id;
  final String name;
  final String slug;
  final List<String> slugPath;

  factory CategoryRef.fromJson(Json j) =>
      CategoryRef(id: str(j['_id']), name: str(j['name']), slug: str(j['slug']), slugPath: strList(j['slugPath']));

  Json toJson() => {'_id': id, 'name': name, 'slug': slug, 'slugPath': slugPath};
}

/// The shape returned by product listings — enough for cards and wishlists.
class ProductSummary {
  const ProductSummary({
    required this.id,
    required this.name,
    required this.slug,
    required this.images,
    required this.price,
    required this.discount,
    required this.priceMin,
    required this.priceMax,
    required this.totalStock,
    required this.variantCount,
    required this.condition,
    required this.tags,
    required this.sellerId,
    this.sellerName,
    this.sellerSlug,
    this.category,
    this.description,
  });

  final String id;
  final String name;
  final String slug;
  final List<String> images;
  final double price;
  final double discount;
  final double priceMin;
  final double priceMax;
  final int totalStock;
  final int variantCount;
  final ProductCondition condition;
  final List<String> tags;
  final String sellerId;

  /// The SHOP's name (from `sellerId.name` when the API populates it).
  final String? sellerName;

  /// The shop's URL slug, used to open its page (null on routes that do not return it).
  final String? sellerSlug;
  final CategoryRef? category;
  final String? description;

  String? get image => images.isEmpty ? null : images.first;
  bool get hasDiscount => discount > 0;
  bool get inStock => totalStock > 0;
  bool get hasPriceRange => priceMax > priceMin;
  double get originalPrice => _originalPrice(priceMin > 0 ? priceMin : price, discount);
  double get displayPrice => priceMin > 0 ? priceMin : price;

  factory ProductSummary.fromJson(Json j) {
    final images = strList(j['images']).map(usableImageUrl).whereType<String>().toList();
    final cat = j['categoryId'];
    final price = numOf(j['sellingPrice'], numOf(j['displayPriceMin'])); // the catalogue list has no sellingPrice
    return ProductSummary(
      id: str(j['_id']),
      name: str(j['name']).trim(),
      slug: str(j['slug']),
      images: images,
      price: price,
      discount: numOf(j['discount']),
      priceMin: numOf(j['displayPriceMin'], price),
      priceMax: numOf(j['displayPriceMax'], price),
      totalStock: intOf(j['totalStock'], intOf(j['stock'])),
      variantCount: intOf(j['variantCount'], 1),
      condition: ProductCondition.fromApi(j['productType']),
      tags: strList(j['tags']),
      sellerId: _refId(j['sellerId']),
      sellerName: _refName(j['sellerId']) ?? strOrNull(j['sellerName']),
      sellerSlug: _refSlug(j['sellerId']) ?? strOrNull(j['sellerSlug']),
      category: cat is Map ? CategoryRef.fromJson(asJson(cat)) : null,
      description: strOrNull(j['description']),
    );
  }

  Json toJson() => {
    '_id': id,
    'name': name,
    'slug': slug,
    'images': images,
    'sellingPrice': price,
    'discount': discount,
    'displayPriceMin': priceMin,
    'displayPriceMax': priceMax,
    'totalStock': totalStock,
    'variantCount': variantCount,
    'productType': condition.api,
    'tags': tags,
    'sellerId': sellerId,
    if (sellerName != null) 'sellerName': sellerName,
    if (sellerSlug != null) 'sellerSlug': sellerSlug,
    if (category != null) 'categoryId': category!.toJson(),
  };
}

class VariantAttribute {
  const VariantAttribute(this.key, this.value);
  final String key;
  final String value;

  factory VariantAttribute.fromJson(Json j) => VariantAttribute(str(j['key']), str(j['value']));
  Json toJson() => {'key': key, 'value': value};
}

/// One shop's price and stock for a variant (`variants[].offers[]` on the product
/// page, `offers[]` on `cart/view`). The shopper buys an offer, not a product.
class ProductOffer {
  const ProductOffer({
    required this.id,
    required this.price,
    required this.listPrice,
    required this.stock,
    this.condition = ProductCondition.brandNew,
    this.sellerId = '',
    this.sellerName,
    this.sellerSlug,
  });

  final String id;

  /// What the shopper pays for one, after the shop's discount.
  final double price;

  /// Before the discount.
  final double listPrice;

  /// Capped by the server (it never reveals the real shelf count).
  final int stock;
  final ProductCondition condition;
  final String sellerId;
  final String? sellerName;
  final String? sellerSlug;

  factory ProductOffer.fromJson(Json j) {
    final seller = asJson(j['seller']);
    final list = numOf(j['sellingPrice']);
    return ProductOffer(
      id: str(j['offerId'] ?? j['_id']),
      price: numOf(j['finalPrice'], list),
      listPrice: list,
      stock: intOf(j['stock']),
      condition: ProductCondition.fromApi(j['condition']),
      sellerId: str(seller['_id']),
      sellerName: strOrNull(seller['name']),
      sellerSlug: strOrNull(seller['slug']),
    );
  }
}

/// A colour / size of a product, priced by the chosen [offer].
class ProductVariant {
  const ProductVariant({
    required this.id,
    required this.attributes,
    required this.sku,
    this.image,
    this.offers = const [],
    this.offer,
  });

  final String id;
  final List<VariantAttribute> attributes;
  final String sku;
  final String? image;

  /// Every shop that sells this variant online, cheapest first.
  final List<ProductOffer> offers;

  /// Null when no shop has it right now.
  final ProductOffer? offer;

  String get offerId => offer?.id ?? '';
  String get sellerId => offer?.sellerId ?? '';
  double get price => offer?.price ?? 0;
  int get stock => offer?.stock ?? 0;
  bool get inStock => stock > 0;

  double get originalPrice {
    final list = offer?.listPrice ?? 0;
    return list > price ? list : price;
  }

  double get discountPercent => originalPrice <= price ? 0 : (originalPrice - price) / originalPrice * 100;

  /// The same variant bought from another shop; unknown ids keep the current one.
  ProductVariant withOffer(String? offerId) {
    final match = offers.where((o) => o.id == offerId).firstOrNull;
    if (match == null) return this;
    return ProductVariant(id: id, attributes: attributes, sku: sku, image: image, offers: offers, offer: match);
  }

  String? valueOf(String key) {
    for (final a in attributes) {
      if (a.key == key) return a.value;
    }
    return null;
  }

  String get label => attributes.map((a) => a.value).join(' · ');

  factory ProductVariant.fromJson(Json j) {
    final offers = asJsonList(j['offers']).map(ProductOffer.fromJson).where((o) => o.id.isNotEmpty).toList();
    final best = asJson(j['bestOffer']);
    return ProductVariant(
      id: str(j['_id']),
      attributes: asJsonList(j['attributes']).map(VariantAttribute.fromJson).toList(),
      sku: str(j['sku']),
      image: strList(j['images']).map(usableImageUrl).whereType<String>().firstOrNull,
      offers: offers,
      offer: (best.isEmpty ? null : offers.where((o) => o.id == str(best['_id'] ?? best['offerId'])).firstOrNull) ??
          offers.firstOrNull,
    );
  }
}

class ProductDetail {
  const ProductDetail({required this.summary, required this.variants, this.specification});

  final ProductSummary summary;
  final List<ProductVariant> variants;
  final String? specification;

  List<String> get images {
    final all = <String>[...summary.images];
    for (final v in variants) {
      if (v.image != null && !all.contains(v.image)) all.add(v.image!);
    }
    return all;
  }

  /// Attribute keys in first-seen order, e.g. `[color, size]`.
  List<String> get attributeKeys {
    final keys = <String>[];
    for (final v in variants) {
      for (final a in v.attributes) {
        if (!keys.contains(a.key)) keys.add(a.key);
      }
    }
    return keys;
  }

  List<String> valuesFor(String key) {
    final values = <String>[];
    for (final v in variants) {
      final val = v.valueOf(key);
      if (val != null && !values.contains(val)) values.add(val);
    }
    return values;
  }

  factory ProductDetail.fromJson(Json data) {
    final p = asJson(data['product']);
    final variants = asJsonList(data['variants']).map(ProductVariant.fromJson).toList();
    // the product itself has no stock any more: add up what the shops offer, so a
    // product saved to the wishlist from here does not look sold out
    final stock = variants.fold<int>(0, (a, v) => a + v.offers.fold<int>(0, (b, o) => b + o.stock));
    return ProductDetail(
      summary: ProductSummary.fromJson({...p, 'totalStock': stock}),
      variants: variants,
      specification: strOrNull(p['specification']),
    );
  }
}

class Paged<T> {
  const Paged({required this.items, required this.page, required this.total, required this.hasNext});

  final List<T> items;
  final int page;
  final int total;
  final bool hasNext;
}

enum ProductSort {
  recommended('Recommended', 'updatedAt', 'desc'),
  newest('Newest first', 'createdAt', 'desc'),
  priceLow('Price: low to high', 'sellingPrice', 'asc'),
  priceHigh('Price: high to low', 'sellingPrice', 'desc'),
  nameAz('Name: A to Z', 'name', 'asc');

  const ProductSort(this.label, this.field, this.order);
  final String label;
  final String field;
  final String order;

  /// The sort choices to offer.
  static List<ProductSort> get offered =>
      [for (final s in values) if (kPublicPriceSort || (s != priceLow && s != priceHigh)) s];
}

/// Everything that identifies a product listing. Value-equal so it can key
/// Riverpod families.
class ProductQuery {
  const ProductQuery({
    this.search,
    this.categorySlug,
    this.tag,
    this.condition,
    this.onlyDiscounted = false,
    this.sort = ProductSort.recommended,
  });

  final String? search;
  final String? categorySlug;
  final String? tag;
  final ProductCondition? condition;
  final bool onlyDiscounted;
  final ProductSort sort;

  int get activeFilterCount =>
      (tag != null ? 1 : 0) + (condition != null ? 1 : 0) + (onlyDiscounted ? 1 : 0) + (categorySlug != null ? 1 : 0);

  ProductQuery copyWith({
    String? search,
    String? categorySlug,
    String? tag,
    ProductCondition? condition,
    bool? onlyDiscounted,
    ProductSort? sort,
    bool clearCategory = false,
    bool clearTag = false,
    bool clearCondition = false,
  }) => ProductQuery(
    search: search ?? this.search,
    categorySlug: clearCategory ? null : (categorySlug ?? this.categorySlug),
    tag: clearTag ? null : (tag ?? this.tag),
    condition: clearCondition ? null : (condition ?? this.condition),
    onlyDiscounted: onlyDiscounted ?? this.onlyDiscounted,
    sort: sort ?? this.sort,
  );

  Map<String, dynamic> toQuery({int page = 1, int limit = 20}) => {
    'page': page,
    'limit': limit,
    'search': search,
    'categorySlug': categorySlug,
    'tags': tag,
    'condition': condition?.api,
    if (onlyDiscounted) 'hasDiscount': 'true',
    'sortBy': sort.field,
    'sortOrder': sort.order,
  };

  @override
  bool operator ==(Object other) =>
      other is ProductQuery &&
      other.search == search &&
      other.categorySlug == categorySlug &&
      other.tag == tag &&
      other.condition == condition &&
      other.onlyDiscounted == onlyDiscounted &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(search, categorySlug, tag, condition, onlyDiscounted, sort);
}
