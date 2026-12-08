import '../../core/utils/json.dart';
import 'product.dart';

/// One option of a variant ("color: Red"). The variant label is the values joined.
class VariantAttribute {
  const VariantAttribute({required this.key, required this.value});

  final String key;
  final String value;

  factory VariantAttribute.fromJson(Json j) => VariantAttribute(key: str(j['key']), value: str(j['value']));
}

/// One of the shop's offers, as `/product-variant/my-inventory` returns it: a colour /
/// size of a catalogue product with this shop's price and stock. [id] is the VARIANT id;
/// the same variant can appear twice (new and pre-owned), so [key] is what tells rows apart.
class InventoryVariant {
  const InventoryVariant({
    required this.id,
    this.offerId = '',
    this.condition = 'NEW',
    this.isListedOnline = true,
    required this.productId,
    required this.sku,
    required this.sellingPrice,
    required this.buyingPrice,
    required this.stock,
    this.lowStockAlert = 5,
    this.isActive = true,
    this.attributes = const [],
    this.image,
    this.discountType,
    this.discountValue = 0,
    this.todayPos = 0,
    this.todayOnline = 0,
  });

  final String id;
  final String offerId;

  /// `NEW` or `PRE_OWNED`
  final String condition;
  final bool isListedOnline;
  final String productId;
  final String sku;
  final double sellingPrice;
  final double buyingPrice;
  final int stock;
  final int lowStockAlert;
  final bool isActive;
  final List<VariantAttribute> attributes;
  final String? image;

  /// `percentage` or `flat`; null when the variant has no discount of its own.
  final String? discountType;
  final double discountValue;
  final int todayPos;
  final int todayOnline;

  String get key => offerId.isNotEmpty ? offerId : id;

  /// "Red / XL"; empty for a product without options.
  String get label => attributes.map((a) => a.value).where((v) => v.isNotEmpty).join(' / ');

  /// What the shopper (and the POS) pays per unit after the variant's own discount.
  double get unitPrice {
    if (discountType == 'percentage' && discountValue > 0) {
      return (sellingPrice * (100 - discountValue.clamp(0, 100)) / 100);
    }
    if (discountType == 'flat' && discountValue > 0) {
      return (sellingPrice - discountValue).clamp(0, double.infinity);
    }
    return sellingPrice;
  }

  /// A copy with other stock / prices (e.g. after a successful stock edit).
  InventoryVariant copyWith({int? stock, double? buyingPrice, double? sellingPrice, bool? isActive}) => InventoryVariant(
    id: id,
    offerId: offerId,
    condition: condition,
    isListedOnline: isListedOnline,
    productId: productId,
    sku: sku,
    sellingPrice: sellingPrice ?? this.sellingPrice,
    buyingPrice: buyingPrice ?? this.buyingPrice,
    stock: stock ?? this.stock,
    lowStockAlert: lowStockAlert,
    isActive: isActive ?? this.isActive,
    attributes: attributes,
    image: image,
    discountType: discountType,
    discountValue: discountValue,
    todayPos: todayPos,
    todayOnline: todayOnline,
  );

  bool get hasDiscount => unitPrice < sellingPrice;
  bool get isOut => stock <= 0;
  bool get isLow => stock > 0 && stock <= lowStockAlert;
  int get todaySold => todayPos + todayOnline;

  factory InventoryVariant.fromJson(Json j) {
    final today = asJson(j['todaySale']);
    return InventoryVariant(
      id: str(j['_id'] ?? j['id']),
      offerId: str(j['offerId']),
      condition: str(j['condition'], 'NEW'),
      isListedOnline: boolOf(j['isListedOnline'], true),
      productId: str(j['productId']),
      sku: str(j['sku']),
      sellingPrice: numOf(j['sellingPrice']),
      buyingPrice: numOf(j['buyingPrice']),
      stock: intOf(j['stock']),
      lowStockAlert: intOf(j['lowStockAlert'], 5),
      isActive: boolOf(j['isActive'], true),
      attributes: asJsonList(j['attributes']).map(VariantAttribute.fromJson).toList(),
      image: usableImageUrl(j['image']),
      discountType: strOrNull(j['discountType']),
      discountValue: numOf(j['discountValue']),
      todayPos: intOf(today['pos']),
      todayOnline: intOf(today['online']),
    );
  }
}

/// A catalogue product with this shop's offers on it (stopped ones included).
class InventoryProduct {
  const InventoryProduct({
    required this.id,
    required this.name,
    required this.slug,
    required this.sku,
    required this.images,
    required this.variants,
    this.catalogActive = true,
    this.category,
    this.priceMin = 0,
    this.priceMax = 0,
    this.description,
  });

  final String id;
  final String name;
  final String slug;

  /// The catalogue's product code.
  final String sku;
  final List<String> images;
  final String? description;
  final bool catalogActive;
  final List<InventoryVariant> variants;
  final CategoryRef? category;
  final double priceMin;
  final double priceMax;

  /// The shop is selling it (online and / or at the counter).
  bool get isActive => catalogActive && (variants.isEmpty || variants.any((v) => v.isActive));

  /// Customers can order it on CartBoat.
  bool get listedOnline => variants.any((v) => v.isListedOnline);

  String? get image => images.isNotEmpty ? images.first : (variants.isNotEmpty ? variants.first.image : null);
  int get totalStock => variants.fold(0, (a, v) => a + v.stock);
  bool get hasVariants => variants.length > 1 || (variants.length == 1 && variants.first.label.isNotEmpty);
  bool get isOut => variants.isNotEmpty && variants.every((v) => v.isOut);
  bool get hasLow => variants.any((v) => v.isLow);
  int get todaySold => variants.fold(0, (a, v) => a + v.todaySold);

  /// Cheapest price a customer would pay.
  double get fromPrice =>
      variants.isEmpty ? priceMin : variants.map((v) => v.unitPrice).reduce((a, b) => a < b ? a : b);

  InventoryProduct copyWith({List<InventoryVariant>? variants}) => InventoryProduct(
    id: id,
    name: name,
    slug: slug,
    sku: sku,
    images: images,
    catalogActive: catalogActive,
    variants: variants ?? this.variants,
    category: category,
    priceMin: priceMin,
    priceMax: priceMax,
    description: description,
  );

  factory InventoryProduct.fromJson(Json j) {
    final cat = asJson(j['category']);
    return InventoryProduct(
      id: str(j['_id'] ?? j['id']),
      name: str(j['name']).trim(),
      slug: str(j['slug']),
      sku: str(j['productCode'], str(j['sku'])),
      images: strList(j['images']).map(usableImageUrl).whereType<String>().toList(),
      catalogActive: boolOf(j['isActive'], true),
      variants: asJsonList(j['variants']).map(InventoryVariant.fromJson).toList(),
      category: cat.isEmpty ? null : CategoryRef.fromJson(cat),
      priceMin: numOf(j['displayPriceMin']),
      priceMax: numOf(j['displayPriceMax']),
      description: strOrNull(j['description']),
    );
  }
}

class InventoryPage extends Paged<InventoryProduct> {
  const InventoryPage({required super.items, required super.page, required super.total, required super.hasNext});
}

/// "grandTotal" of `/product-variant/my-inventory/report`: the shop's stock at a glance.
class InventoryTotals {
  const InventoryTotals({
    this.totalProducts = 0,
    this.totalStock = 0,
    this.stockCost = 0,
    this.stockValue = 0,
    this.expectedProfit = 0,
    this.soldToday = 0,
  });

  final int totalProducts;
  final int totalStock;

  /// Buying price × stock.
  final double stockCost;

  /// Selling price × stock.
  final double stockValue;
  final double expectedProfit;
  final int soldToday;

  factory InventoryTotals.fromReport(Json data) {
    final g = asJson(data['grandTotal']);
    final today = asJson(data['todaySale']);
    return InventoryTotals(
      totalProducts: intOf(g['totalProducts']),
      totalStock: intOf(g['totalStock']),
      stockCost: numOf(g['totalBuyingPrice']),
      stockValue: numOf(g['totalSellingPrice']),
      expectedProfit: numOf(g['expectedProfit']),
      soldToday: intOf(today['total']),
    );
  }
}

/// What the stock list can be narrowed to (the API's `status` filter).
enum StockFilter {
  all(null),
  low('lowStock'),
  inStock('inStock'),
  out('outOfStock');

  const StockFilter(this.api);
  final String? api;
}

/// One list request. Value-equal, so it can key a family provider.
class InventoryQuery {
  const InventoryQuery({this.search = '', this.filter = StockFilter.all, this.categorySlug});

  final String search;
  final StockFilter filter;
  final String? categorySlug;

  @override
  bool operator ==(Object other) =>
      other is InventoryQuery && other.search == search && other.filter == filter && other.categorySlug == categorySlug;

  @override
  int get hashCode => Object.hash(search, filter, categorySlug);
}

/// Body of `PATCH /product-variant/update-stock-price/:productId` for one variant.
/// The API wants the old values next to the new ones and the two `changed` flags to
/// agree with them, so this class derives the flags.
class StockPriceEdit {
  const StockPriceEdit({required this.variant, required this.stock, required this.buyingPrice, required this.sellingPrice});

  final InventoryVariant variant;
  final int stock;
  final double buyingPrice;
  final double sellingPrice;

  bool get stockChanged => stock != variant.stock;
  bool get priceChanged => buyingPrice != variant.buyingPrice || sellingPrice != variant.sellingPrice;
  bool get changed => stockChanged || priceChanged;

  Json toJson() => {
    'offerId': variant.offerId,
    'previousStock': variant.stock,
    'stock': stock,
    'previousBuyingPrice': variant.buyingPrice,
    'buyingPrice': buyingPrice,
    'previousSellingPrice': variant.sellingPrice,
    'sellingPrice': sellingPrice,
    'stockChanged': stockChanged,
    'priceChanged': priceChanged,
  };
}
