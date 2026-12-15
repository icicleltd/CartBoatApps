import '../../core/utils/json.dart';
import 'inventory.dart';

/// A category the shop can file a product under (`GET /category/tree`, a flat list).
class CategoryOption {
  const CategoryOption({
    required this.id,
    required this.name,
    required this.fullPath,
    this.depth = 0,
    this.hasChildren = false,
    this.parentId,
    this.image,
  });

  final String id;
  final String name;
  final String? parentId;
  final String? image;

  /// "Garments > Panjabi"
  final String fullPath;
  final int depth;
  final bool hasChildren;

  factory CategoryOption.fromJson(Json j) => CategoryOption(
    id: str(j['_id'] ?? j['id']),
    name: str(j['name']).trim(),
    fullPath: str(j['fullPath'], str(j['name'])).trim(),
    depth: intOf(j['depth']),
    hasChildren: boolOf(j['hasChildren']),
    parentId: strOrNull(j['parentId']),
    image: usableImageUrl(j['image']),
  );
}

/// A supplier. Opening stock is booked against one.
class Vendor {
  const Vendor({required this.id, required this.name, this.isActive = true});

  final String id;
  final String name;
  final bool isActive;

  factory Vendor.fromJson(Json j) =>
      Vendor(id: str(j['_id'] ?? j['id']), name: str(j['name']), isActive: boolOf(j['isActive'], true));
}

/// Product-level fields of the new-product form that can carry an error. The value is an l10n key.
enum ProductField { name, category, description, specifications, tags }

/// The same for one variant of the new-product form.
enum VariantField { color, photos, sellingPrice, buyingPrice, discount, stock, lowStock, vendor, amount }

/// How the supplier was paid for the opening stock.
enum PayStatus { paid, partial, due }

/// The tags the API knows (`ProductTag` in the backend).
const kProductTags = [
  'NEW_ARRIVAL',
  'FLASH_SALE',
  'TOP_DEALS',
  'BEST_SELLER',
  'FEATURED',
  'TRENDING',
  'POPULAR',
  'HOT',
  'ON_SALE',
  'LIMITED_EDITION',
  'EXCLUSIVE',
  'PRE_ORDER',
  'COMING_SOON',
  'LOW_STOCK',
  'BACK_IN_STOCK',
  'FREE_SHIPPING',
  'TOP_RATED',
  'RECOMMENDED',
  'CLEARANCE',
  'DISCOUNT',
];

/// One variant of a product being added: its look, this shop's price and stock, and the
/// supplier that stock was bought from.
class NewVariantDraft {
  const NewVariantDraft({
    this.color = '',
    this.size = '',
    this.photos = const [],
    this.preOwned = false,
    this.listedOnline = true,
    this.sellingPrice,
    this.buyingPrice,
    this.discountPercent = 0,
    this.stock = 0,
    this.lowStockAlert = 5,
    this.vendorId,
    this.payStatus = PayStatus.paid,
    this.partialAmount,
  });

  final String color;
  final String size;

  /// Uploaded photo URLs; the first one is the cover.
  final List<String> photos;
  final bool preOwned;
  final bool listedOnline;
  final double? sellingPrice;
  final double? buyingPrice;
  final double discountPercent;
  final int stock;
  final int lowStockAlert;
  final String? vendorId;
  final PayStatus payStatus;

  /// What was paid so far, for [PayStatus.partial].
  final double? partialAmount;

  static const maxPhotos = 8;

  /// What the opening stock cost in total.
  double get totalCost => ((buyingPrice ?? 0) * stock * 100).round() / 100;

  String get condition => preOwned ? 'PRE_OWNED' : 'NEW';

  /// Two variants of one product may not share this.
  String get identity => '${color.trim().toLowerCase()}|${size.trim().toLowerCase()}|$condition';

  Map<VariantField, String> validate() {
    final e = <VariantField, String>{};
    if (color.trim().isEmpty) e[VariantField.color] = 'm.stock.err.colorNeeded';
    if (photos.isEmpty) e[VariantField.photos] = 'm.stock.err.photos';
    if (sellingPrice == null || sellingPrice! <= 0) e[VariantField.sellingPrice] = 'm.stock.err.sellingPrice';
    if (buyingPrice != null && buyingPrice! < 0) e[VariantField.buyingPrice] = 'm.stock.err.buyingPrice';
    if (discountPercent < 0 || discountPercent > 100) e[VariantField.discount] = 'm.stock.err.discount';
    if (stock < 0) e[VariantField.stock] = 'm.stock.err.stock';
    if (lowStockAlert < 0) e[VariantField.lowStock] = 'm.stock.err.stock';
    if (stock > 0) {
      // the API books a purchase for opening stock: it needs a cost and a supplier
      if (buyingPrice == null || buyingPrice! <= 0) e[VariantField.buyingPrice] = 'm.stock.err.buyingNeeded';
      if (vendorId == null || vendorId!.isEmpty) e[VariantField.vendor] = 'm.stock.err.vendor';
      if (payStatus == PayStatus.partial) {
        final paid = partialAmount ?? 0;
        if (paid <= 0) {
          e[VariantField.amount] = 'm.stock.err.amount';
        } else if (totalCost > 0 && paid >= totalCost) {
          e[VariantField.amount] = 'm.stock.err.amountHigh';
        }
      }
    }
    return e;
  }

  NewVariantDraft copyWith({
    String? color,
    String? size,
    List<String>? photos,
    bool? preOwned,
    bool? listedOnline,
    double? sellingPrice,
    double? buyingPrice,
    double? discountPercent,
    int? stock,
    int? lowStockAlert,
    String? vendorId,
    PayStatus? payStatus,
    double? partialAmount,
  }) => NewVariantDraft(
    color: color ?? this.color,
    size: size ?? this.size,
    photos: photos ?? this.photos,
    preOwned: preOwned ?? this.preOwned,
    listedOnline: listedOnline ?? this.listedOnline,
    sellingPrice: sellingPrice ?? this.sellingPrice,
    buyingPrice: buyingPrice ?? this.buyingPrice,
    discountPercent: discountPercent ?? this.discountPercent,
    stock: stock ?? this.stock,
    lowStockAlert: lowStockAlert ?? this.lowStockAlert,
    vendorId: vendorId ?? this.vendorId,
    payStatus: payStatus ?? this.payStatus,
    partialAmount: partialAmount ?? this.partialAmount,
  );

  /// One entry of `variants` in `POST /products`.
  Json toJson() => {
    'color': color.trim(),
    if (size.trim().isNotEmpty) 'size': size.trim(),
    'images': photos,
    'condition': condition,
    'isListedOnline': listedOnline,
    'sellingPrice': sellingPrice,
    'buyingPrice': buyingPrice ?? 0,
    'discount': discountPercent,
    'stock': stock,
    'lowStockAlert': lowStockAlert,
    if (stock > 0) 'vendorId': ?vendorId,
    'status': payStatus.name,
    'amount': stock > 0 && payStatus == PayStatus.partial ? partialAmount ?? 0 : 0,
  };
}

/// What is wrong with the new-product form: product fields, then one map per variant.
class NewProductErrors {
  const NewProductErrors(this.product, this.variants);

  final Map<ProductField, String> product;
  final List<Map<VariantField, String>> variants;

  bool get isEmpty => product.isEmpty && variants.every((v) => v.isEmpty);
}

/// The new-product form, as typed: what is common to the product once, then its variants.
/// [validate] mirrors the API's rules so mistakes show up before the request.
class NewProductDraft {
  const NewProductDraft({
    this.name = '',
    this.categoryId,
    this.categoryPath = '',
    this.brand = '',
    this.description = '',
    this.specifications = '',
    this.tags = const [],
    this.variants = const [NewVariantDraft()],
  });

  final String name;
  final String? categoryId;
  final String categoryPath;
  final String brand;
  final String description;
  final String specifications;
  final List<String> tags;
  final List<NewVariantDraft> variants;

  static const maxVariants = 50;
  static const maxTags = 10;

  /// [productCreated]: an earlier attempt already made the product, so only variants are left.
  NewProductErrors validate({bool productCreated = false}) {
    final e = <ProductField, String>{};
    if (!productCreated) {
      final n = name.trim();
      if (n.length < 2) e[ProductField.name] = 'm.stock.err.name';
      if (n.length > 200) e[ProductField.name] = 'm.stock.err.nameLong';
      if (categoryId == null || categoryId!.isEmpty) e[ProductField.category] = 'm.stock.err.category';
      if (description.trim().length > 5000) e[ProductField.description] = 'm.stock.err.descriptionLong';
      if (specifications.trim().length > 5000) e[ProductField.specifications] = 'm.stock.err.descriptionLong';
      if (tags.length > maxTags) e[ProductField.tags] = 'm.stock.tags.limit';
    }
    final seen = <String>{};
    final rows = <Map<VariantField, String>>[];
    for (final v in variants) {
      final errors = v.validate();
      if (v.color.trim().isNotEmpty && !seen.add(v.identity)) errors[VariantField.color] = 'm.stock.err.duplicateVariant';
      rows.add(errors);
    }
    return NewProductErrors(e, rows);
  }

  NewProductDraft copyWith({
    String? name,
    String? categoryId,
    String? categoryPath,
    String? brand,
    String? description,
    String? specifications,
    List<String>? tags,
    List<NewVariantDraft>? variants,
  }) => NewProductDraft(
    name: name ?? this.name,
    categoryId: categoryId ?? this.categoryId,
    categoryPath: categoryPath ?? this.categoryPath,
    brand: brand ?? this.brand,
    description: description ?? this.description,
    specifications: specifications ?? this.specifications,
    tags: tags ?? this.tags,
    variants: variants ?? this.variants,
  );

  /// The common part. With a [productId] the product exists, and the API refuses its details.
  Json _productJson(String? productId) => productId != null
      ? {'productId': productId, 'tags': <String>[]}
      : {
          'name': name.trim(),
          'categoryId': categoryId,
          if (brand.trim().isNotEmpty) 'brand': brand.trim(),
          if (description.trim().isNotEmpty) 'description': description.trim(),
          if (specifications.trim().isNotEmpty) 'specifications': specifications.trim(),
          'tags': tags,
        };

  /// Body of `POST /products`: always a `variants` list, also for a single variant.
  Json toJson({String? productId}) => {
    ..._productJson(productId),
    'variants': [for (final v in variants) v.toJson()],
  };

  /// For a server that does not take `variants` yet: one variant, its fields beside the
  /// product's (pictures are called `variantImages` there).
  Json singleVariantJson(int index, {String? productId}) {
    final variant = variants[index].toJson();
    final images = variant.remove('images');
    return {..._productJson(productId), ...variant, 'variantImages': images};
  }
}

/// One variant on the product screen: the values being edited, next to what was loaded.
class VariantDraft {
  const VariantDraft({
    this.original,
    required this.attributes,
    required this.stock,
    required this.buyingPrice,
    required this.sellingPrice,
    this.discountType,
    this.discountValue = 0,
    this.lowStockAlert = 5,
    this.image,
    this.isActive = true,
  });

  /// Null for a variant added on this screen.
  final InventoryVariant? original;
  final List<VariantAttribute> attributes;
  final int stock;
  final double buyingPrice;
  final double sellingPrice;

  /// `percentage`, `flat` or null
  final String? discountType;
  final double discountValue;
  final int lowStockAlert;
  final String? image;

  /// Off: the shop stops selling this option (there is no delete).
  final bool isActive;

  bool get isNew => original == null;

  factory VariantDraft.of(InventoryVariant v) => VariantDraft(
    original: v,
    attributes: v.attributes,
    stock: v.stock,
    buyingPrice: v.buyingPrice,
    sellingPrice: v.sellingPrice,
    discountType: v.discountValue > 0 ? v.discountType : null,
    discountValue: v.discountValue,
    lowStockAlert: v.lowStockAlert,
    image: v.image,
    isActive: v.isActive,
  );

  String get label => attributes.map((a) => a.value).where((v) => v.isNotEmpty).join(' / ');

  /// Selling price minus cost per unit.
  double get profit => sellingPrice - buyingPrice;

  /// Profit as a share of the selling price, 0 when there is no price.
  double get marginPercent => sellingPrice > 0 ? profit / sellingPrice * 100 : 0;

  bool get stockChanged => original != null && stock != original!.stock;
  bool get priceChanged =>
      original != null && (buyingPrice != original!.buyingPrice || sellingPrice != original!.sellingPrice);

  bool get discountChanged {
    final o = original;
    if (o == null) return false;
    final oldType = o.discountValue > 0 ? o.discountType : null;
    return discountValue != o.discountValue || (discountValue > 0 && discountType != oldType);
  }

  /// Anything the stock/price endpoint cannot carry. (The options of an existing variant
  /// cannot be edited here.)
  bool get detailsChanged {
    final o = original;
    if (o == null) return true;
    return discountChanged || lowStockAlert != o.lowStockAlert || isActive != o.isActive;
  }

  bool get changed => stockChanged || priceChanged || detailsChanged;

  /// An error key, or null when the variant can be saved.
  String? validate() {
    if (sellingPrice <= 0) return 'm.stock.err.sellingPrice';
    if (buyingPrice < 0) return 'm.stock.err.buyingPrice';
    if (stock < 0 || lowStockAlert < 0) return 'm.stock.err.stock';
    if (discountValue > 0 && discountType == null) return 'm.stock.err.discount';
    if (discountType == 'percentage' && discountValue > 100) return 'm.stock.err.discount';
    if (discountType == 'flat' && discountValue > sellingPrice) return 'm.stock.err.discountFlat';
    if (isNew && label.isEmpty) return 'm.stock.err.colorNeeded';
    if (isNew && stock > 0 && buyingPrice <= 0) return 'm.stock.err.buyingNeeded';
    return null;
  }

  /// The `offer` part of the product update: only what moved. [online] is sent when the
  /// product's "sell online" switch was changed.
  Json offerChanges({bool? online}) {
    final o = original!;
    return {
      if (stockChanged) ...{'stock': stock, 'previousStock': o.stock},
      if (buyingPrice != o.buyingPrice) 'buyingPrice': buyingPrice,
      if (sellingPrice != o.sellingPrice) 'sellingPrice': sellingPrice,
      if (discountChanged) ...{'discountType': discountValue > 0 ? discountType : null, 'discountValue': discountValue},
      if (lowStockAlert != o.lowStockAlert) 'lowStockAlert': lowStockAlert,
      if (isActive != o.isActive) 'isActive': isActive,
      'isListedOnline': ?online,
    };
  }

  /// One entry of `POST /product-variant/my-inventory/add/:productId`.
  Json newJson(String fallbackImage, {required bool online}) => {
    'attributes': [
      for (final a in attributes)
        if (a.value.trim().isNotEmpty) {'key': a.key, 'value': a.value.trim()},
    ],
    'condition': 'NEW',
    'isListedOnline': online,
    'buyingPrice': buyingPrice,
    'sellingPrice': sellingPrice,
    'discountType': discountValue > 0 ? discountType : null,
    'discountValue': discountValue,
    'stock': stock,
    'lowStockAlert': lowStockAlert,
    'image': image ?? fallbackImage,
  };

  VariantDraft copyWith({
    List<VariantAttribute>? attributes,
    int? stock,
    double? buyingPrice,
    double? sellingPrice,
    String? discountType,
    bool clearDiscountType = false,
    double? discountValue,
    int? lowStockAlert,
    bool? isActive,
  }) => VariantDraft(
    original: original,
    attributes: attributes ?? this.attributes,
    stock: stock ?? this.stock,
    buyingPrice: buyingPrice ?? this.buyingPrice,
    sellingPrice: sellingPrice ?? this.sellingPrice,
    discountType: clearDiscountType ? null : (discountType ?? this.discountType),
    discountValue: discountValue ?? this.discountValue,
    lowStockAlert: lowStockAlert ?? this.lowStockAlert,
    image: image,
    isActive: isActive ?? this.isActive,
  );
}

/// How a product-screen save reaches the API.
enum SaveKind {
  /// Nothing changed.
  none,

  /// Only stock / prices of existing variants: `PATCH /product-variant/update-stock-price/:id`
  /// (it rejects a save when someone else changed the same numbers meanwhile).
  stockPrice,

  /// Names, discounts, options added or switched off: the product update and / or
  /// the add-variants endpoint.
  full,
}

/// Everything edited on the product screen, and the requests it turns into.
class ProductEditDraft {
  const ProductEditDraft({
    required this.name,
    required this.description,
    required this.listedOnline,
    required this.variants,
    this.images = const [],
  });

  final String name;
  final String description;
  final bool listedOnline;
  final List<VariantDraft> variants;
  final List<String> images;

  factory ProductEditDraft.of(InventoryProduct p) => ProductEditDraft(
    name: p.name,
    description: p.description ?? '',
    listedOnline: p.listedOnline,
    variants: p.variants.map(VariantDraft.of).toList(),
    images: p.images,
  );

  bool imagesChanged(InventoryProduct p) {
    if (images.length != p.images.length) return true;
    for (var i = 0; i < images.length; i++) {
      if (images[i] != p.images[i]) return true;
    }
    return false;
  }

  bool nameChanged(InventoryProduct p) => name.trim() != p.name;
  bool descriptionChanged(InventoryProduct p) => description.trim() != (p.description ?? '').trim();

  SaveKind kindFor(InventoryProduct p) {
    final structural =
        nameChanged(p) ||
        descriptionChanged(p) ||
        listedOnline != p.listedOnline ||
        variants.any((v) => v.isNew || v.detailsChanged);
    if (structural) return SaveKind.full;
    if (variants.any((v) => v.stockChanged || v.priceChanged)) return SaveKind.stockPrice;
    return SaveKind.none;
  }

  /// An error key for the first problem found, or null.
  String? validate() {
    if (name.trim().length < 2) return 'm.stock.err.name';
    if (variants.isEmpty) return 'm.stock.err.noVariants';
    for (final v in variants) {
      final e = v.validate();
      if (e != null) return e;
    }
    // a new option may not repeat one that is already there
    String options(VariantDraft v) => (v.attributes
            .where((a) => a.value.trim().isNotEmpty)
            .map((a) => '${a.key.toLowerCase()}:${a.value.trim().toLowerCase()}')
            .toList()
          ..sort())
        .join('|');
    final seen = {for (final v in variants) if (!v.isNew) options(v)};
    for (final v in variants) {
      if (v.isNew && !seen.add(options(v))) return 'm.stock.err.duplicateVariant';
    }
    return null;
  }

  /// A new variant needs a picture (the API refuses one without).
  bool missingPhoto(InventoryProduct p) {
    final cover = images.isNotEmpty ? images.first : p.image;
    return cover == null && variants.any((v) => v.isNew && v.image == null);
  }

  /// Stock / price edits of the variants that moved (for [SaveKind.stockPrice]).
  List<StockPriceEdit> stockEdits() => [
    for (final v in variants)
      if (!v.isNew && (v.stockChanged || v.priceChanged))
        StockPriceEdit(variant: v.original!, stock: v.stock, buyingPrice: v.buyingPrice, sellingPrice: v.sellingPrice),
  ];

  /// Body of `PATCH /product-variant/inventory/update/:id`, or null when nothing it covers
  /// changed. Name and description are sent only when edited: a product that other shops
  /// also sell refuses catalogue changes.
  Json? updateBody(InventoryProduct p) {
    final online = listedOnline != p.listedOnline ? listedOnline : null;
    final catalog = <String, Object?>{
      if (nameChanged(p)) 'name': name.trim(),
      if (descriptionChanged(p)) 'description': description.trim().isEmpty ? null : description.trim(),
    };
    final existing = [for (final v in variants) if (!v.isNew) v];
    Json row(VariantDraft v, Json offer) => {
      '_id': v.original!.id,
      'offerId': v.original!.offerId,
      if (offer.isNotEmpty) 'offer': offer,
    };
    var rows = <Json>[
      for (final v in existing)
        if (v.offerChanges(online: online) case final offer when offer.isNotEmpty) row(v, offer),
    ];
    if (rows.isEmpty) {
      if (catalog.isEmpty || existing.isEmpty) return null;
      rows = [row(existing.first, <String, dynamic>{})]; // the API wants at least one row
    }
    return {...catalog, 'variants': rows};
  }

  /// Options added on this screen, ready for the add-variants endpoint.
  List<Json> newVariants(InventoryProduct p) {
    final fallback = images.isNotEmpty ? images.first : (p.image ?? '');
    return [for (final v in variants) if (v.isNew) v.newJson(fallback, online: listedOnline)];
  }
}
