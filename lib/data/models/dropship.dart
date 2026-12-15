import '../../core/utils/json.dart';

/// "Red / XL" from `[{key, value}]`.
String _attrs(Object? v) => asJsonList(v).map((a) => str(a['value']).trim()).where((s) => s.isNotEmpty).join(' / ');

/// A paged list from the dropship API, with the page's extra totals.
class DsPage<T> {
  const DsPage(this.items, {this.total = 0, this.meta = const {}});
  final List<T> items;
  final int total;
  final Json meta;
}

/// One of my own offers that other shops could resell (`GET /dropship/supplier/offers`).
class DsSupplierOffer {
  const DsSupplierOffer({
    required this.offerId,
    required this.productName,
    this.variant = '',
    this.sku = '',
    this.image,
    this.stock = 0,
    this.buyingPrice,
    this.sellingPrice = 0,
    this.isActive = true,
    this.enabled = false,
    this.wholesalePrice,
    this.minResalePrice,
  });

  final String offerId;
  final String productName;
  final String variant;
  final String sku;
  final String? image;
  final int stock;
  final double? buyingPrice;
  final double sellingPrice;
  final bool isActive;
  final bool enabled;
  final double? wholesalePrice;
  final double? minResalePrice;

  factory DsSupplierOffer.fromJson(Json j) => DsSupplierOffer(
    offerId: str(j['offerId']),
    productName: str(j['productName']),
    variant: _attrs(j['attributes']),
    sku: str(j['sku']),
    image: usableImageUrl(j['image']),
    stock: intOf(j['stock']),
    buyingPrice: j['buyingPrice'] == null ? null : numOf(j['buyingPrice']),
    sellingPrice: numOf(j['sellingPrice']),
    isActive: boolOf(j['isActive'], true),
    enabled: boolOf(j['dropshipEnabled']),
    wholesalePrice: j['wholesalePrice'] == null ? null : numOf(j['wholesalePrice']),
    minResalePrice: j['minResalePrice'] == null ? null : numOf(j['minResalePrice']),
  );
}

/// A product other shops let me resell (`GET /dropship/catalog`).
class DsCatalogItem {
  const DsCatalogItem({
    required this.productId,
    required this.name,
    this.image,
    this.category,
    this.supplierCount = 0,
    this.variantCount = 0,
    this.totalStock = 0,
    this.wholesaleFrom = 0,
    this.suggestedFrom = 0,
    this.alreadyListed = false,
  });

  final String productId;
  final String name;
  final String? image;
  final String? category;
  final int supplierCount;
  final int variantCount;
  final int totalStock;
  final double wholesaleFrom;
  final double suggestedFrom;
  final bool alreadyListed;

  factory DsCatalogItem.fromJson(Json j) => DsCatalogItem(
    productId: str(j['productId']),
    name: str(j['name']),
    image: usableImageUrl(j['image']),
    category: strOrNull(asJson(j['category'])['name']),
    supplierCount: intOf(j['supplierCount']),
    variantCount: intOf(j['variantCount']),
    totalStock: intOf(j['totalStock']),
    wholesaleFrom: numOf(j['wholesaleFrom']),
    suggestedFrom: numOf(j['suggestedRetailFrom']),
    alreadyListed: boolOf(j['alreadyListed']),
  );
}

/// One supplier's offer on a variant (`GET /dropship/catalog/:productId`).
class DsSupplierChoice {
  const DsSupplierChoice({
    required this.offerId,
    required this.supplierName,
    required this.variant,
    this.sku = '',
    this.wholesalePrice = 0,
    this.minResalePrice,
    this.suggestedPrice = 0,
    this.stock = 0,
    this.myStatus = 'none',
  });

  final String offerId;
  final String supplierName;
  final String variant;
  final String sku;
  final double wholesalePrice;
  final double? minResalePrice;
  final double suggestedPrice;
  final int stock;

  /// `none`, `approved` (I already resell this) or `already_selling` (I sell this variant myself).
  final String myStatus;

  /// The lowest price I may sell it for.
  double get floor => minResalePrice != null && minResalePrice! > wholesalePrice ? minResalePrice! : wholesalePrice;
  bool get canRequest => myStatus == 'none' && stock > 0;
}

class DsCatalogDetail {
  const DsCatalogDetail({required this.productId, required this.name, this.image, this.choices = const []});
  final String productId;
  final String name;
  final String? image;
  final List<DsSupplierChoice> choices;

  factory DsCatalogDetail.fromJson(Json j) => DsCatalogDetail(
    productId: str(j['productId']),
    name: str(j['name']),
    image: usableImageUrl(j['image']),
    choices: [
      for (final v in asJsonList(j['variants']))
        for (final s in asJsonList(v['suppliers']))
          DsSupplierChoice(
            offerId: str(s['offerId']),
            supplierName: str(asJson(s['seller'])['name']),
            variant: _attrs(v['attributes']),
            sku: str(v['sku']),
            wholesalePrice: numOf(s['wholesalePrice']),
            minResalePrice: s['minResalePrice'] == null ? null : numOf(s['minResalePrice']),
            suggestedPrice: numOf(s['suggestedPrice']),
            stock: intOf(s['stock']),
            myStatus: str(s['myStatus'], 'none'),
          ),
    ],
  );
}

/// A request from another shop to resell one of my offers (`GET /dropship/requests/incoming`).
class DsRequest {
  const DsRequest({
    required this.id,
    required this.status,
    this.shop,
    this.productName,
    this.image,
    this.variant = '',
    this.wholesalePrice = 0,
    this.resellerPrice = 0,
    this.margin = 0,
    this.reason,
    this.createdAt,
  });

  final String id;

  /// pending, approved, rejected or cancelled
  final String status;
  final String? shop;
  final String? productName;
  final String? image;
  final String variant;
  final double wholesalePrice;
  final double resellerPrice;
  final double margin;
  final String? reason;
  final DateTime? createdAt;

  bool get pending => status == 'pending';

  factory DsRequest.fromJson(Json j) => DsRequest(
    id: str(j['_id']),
    status: str(j['status'], 'pending'),
    shop: strOrNull(j['resellerShop']),
    productName: strOrNull(j['productName']),
    image: usableImageUrl(j['image']),
    variant: _attrs(j['attributes']),
    wholesalePrice: numOf(j['wholesalePrice']),
    resellerPrice: numOf(j['resellerPrice']),
    margin: numOf(j['marginPerUnit']),
    reason: strOrNull(j['rejectionReason']),
    createdAt: DateTime.tryParse(str(j['createdAt']))?.toLocal(),
  );
}

/// A product I resell from another shop (`GET /dropship/listings`).
class DsListing {
  const DsListing({
    required this.offerId,
    this.productName,
    this.image,
    this.variant = '',
    this.supplierName,
    this.wholesalePrice,
    this.minResalePrice,
    this.sellingPrice = 0,
    this.margin,
    this.stock = 0,
    this.isActive = true,
    this.syncStatus,
  });

  final String offerId;
  final String? productName;
  final String? image;
  final String variant;
  final String? supplierName;
  final double? wholesalePrice;
  final double? minResalePrice;
  final double sellingPrice;
  final double? margin;
  final int stock;
  final bool isActive;

  /// ok, supplier_disabled, supplier_unavailable, out_of_stock, price_below_floor
  final String? syncStatus;

  double get floor {
    final w = wholesalePrice ?? 0;
    final m = minResalePrice ?? 0;
    return m > w ? m : w;
  }

  factory DsListing.fromJson(Json j) => DsListing(
    offerId: str(j['offerId']),
    productName: strOrNull(j['productName']),
    image: usableImageUrl(j['image']),
    variant: _attrs(j['attributes']),
    supplierName: strOrNull(j['supplierName']),
    wholesalePrice: j['wholesalePrice'] == null ? null : numOf(j['wholesalePrice']),
    minResalePrice: j['minResalePrice'] == null ? null : numOf(j['minResalePrice']),
    sellingPrice: numOf(j['sellingPrice']),
    margin: j['marginPerUnit'] == null ? null : numOf(j['marginPerUnit']),
    stock: intOf(j['stock']),
    isActive: boolOf(j['isActive'], true),
    syncStatus: strOrNull(j['syncStatus']),
  );
}

/// One line of what I earned reselling (`GET /dropship/earnings`).
class DsEarning {
  const DsEarning({
    required this.id,
    this.subOrderNumber = '',
    this.supplierName,
    this.profit = 0,
    this.wholesale = 0,
    this.status = 'held',
    this.createdAt,
  });

  final String id;
  final String subOrderNumber;
  final String? supplierName;
  final double profit;
  final double wholesale;

  /// held, released or reversed
  final String status;
  final DateTime? createdAt;

  factory DsEarning.fromJson(Json j) => DsEarning(
    id: str(j['_id']),
    subOrderNumber: str(j['subOrderNumber']),
    supplierName: strOrNull(j['supplierName']),
    profit: numOf(j['resellerProfit']),
    wholesale: numOf(j['wholesaleAmount']),
    status: str(j['status'], 'held'),
    createdAt: DateTime.tryParse(str(j['createdAt']))?.toLocal(),
  );
}
