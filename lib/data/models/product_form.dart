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
  });

  final String id;
  final String name;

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
  );
}

/// A supplier. New products must name one; the app picks / creates a default.
class Vendor {
  const Vendor({required this.id, required this.name, this.isActive = true});

  final String id;
  final String name;
  final bool isActive;

  factory Vendor.fromJson(Json j) =>
      Vendor(id: str(j['_id'] ?? j['id']), name: str(j['name']), isActive: boolOf(j['isActive'], true));
}

/// Fields of the new-product form that can carry an error. The value is an l10n key.
enum ProductField { name, category, color, sellingPrice, buyingPrice, discount, stock, lowStock, description, photos }

/// The new-product form, as typed. [validate] mirrors the API's rules so mistakes show up
/// before the request (`createProductSchema` in the backend).
class NewProductDraft {
  const NewProductDraft({
    this.name = '',
    this.categoryId,
    this.categoryPath = '',
    this.color = '',
    this.size = '',
    this.sellingPrice,
    this.buyingPrice,
    this.discountPercent = 0,
    this.stock = 0,
    this.lowStockAlert = 5,
    this.description = '',
    this.showOnHomepage = true,
    this.preOwned = false,
    this.photos = const [],
  });

  final String name;
  final String? categoryId;
  final String categoryPath;
  final String color;
  final String size;
  final double? sellingPrice;
  final double? buyingPrice;
  final double discountPercent;
  final int stock;
  final int lowStockAlert;
  final String description;
  final bool showOnHomepage;
  final bool preOwned;

  /// Uploaded photo URLs; the first one is the cover.
  final List<String> photos;

  static const maxPhotos = 5;

  Map<ProductField, String> validate() {
    final e = <ProductField, String>{};
    final n = name.trim();
    if (n.length < 2) e[ProductField.name] = 'm.stock.err.name';
    if (n.length > 200) e[ProductField.name] = 'm.stock.err.nameLong';
    if (categoryId == null || categoryId!.isEmpty) e[ProductField.category] = 'm.stock.err.category';
    if (sellingPrice == null || sellingPrice! <= 0) e[ProductField.sellingPrice] = 'm.stock.err.sellingPrice';
    if (buyingPrice != null && buyingPrice! < 0) e[ProductField.buyingPrice] = 'm.stock.err.buyingPrice';
    // the API refuses stock without a cost, because it books the purchase
    if (stock > 0 && (buyingPrice == null || buyingPrice! <= 0)) e[ProductField.buyingPrice] = 'm.stock.err.buyingNeeded';
    if (discountPercent < 0 || discountPercent > 100) e[ProductField.discount] = 'm.stock.err.discount';
    if (stock < 0) e[ProductField.stock] = 'm.stock.err.stock';
    if (lowStockAlert < 0) e[ProductField.lowStock] = 'm.stock.err.stock';
    if (description.trim().length > 5000) e[ProductField.description] = 'm.stock.err.descriptionLong';
    if (photos.isEmpty) e[ProductField.photos] = 'm.stock.err.photos';
    return e;
  }

  NewProductDraft copyWith({
    String? name,
    String? categoryId,
    String? categoryPath,
    String? color,
    String? size,
    double? sellingPrice,
    double? buyingPrice,
    double? discountPercent,
    int? stock,
    int? lowStockAlert,
    String? description,
    bool? showOnHomepage,
    bool? preOwned,
    List<String>? photos,
  }) => NewProductDraft(
    name: name ?? this.name,
    categoryId: categoryId ?? this.categoryId,
    categoryPath: categoryPath ?? this.categoryPath,
    color: color ?? this.color,
    size: size ?? this.size,
    sellingPrice: sellingPrice ?? this.sellingPrice,
    buyingPrice: buyingPrice ?? this.buyingPrice,
    discountPercent: discountPercent ?? this.discountPercent,
    stock: stock ?? this.stock,
    lowStockAlert: lowStockAlert ?? this.lowStockAlert,
    description: description ?? this.description,
    showOnHomepage: showOnHomepage ?? this.showOnHomepage,
    preOwned: preOwned ?? this.preOwned,
    photos: photos ?? this.photos,
  );

  /// Body of `POST /products`. The API takes one cover `image`; the rest are added after.
  Json toJson({required String vendorId}) => {
    'name': name.trim(),
    'productType': preOwned ? 'PRE_OWNED' : 'NEW',
    'categoryId': categoryId,
    // optional: a plain product has no colour / type, and the API then stores no attributes
    if (color.trim().isNotEmpty) 'color': color.trim(),
    'size': size.trim(),
    'sellingPrice': sellingPrice,
    'buyingPrice': buyingPrice ?? 0,
    'discount': discountPercent,
    'stock': stock,
    'lowStockAlert': lowStockAlert,
    'description': description.trim(),
    'tags': <String>[],
    'showOnHomepage': showOnHomepage,
    if (photos.isNotEmpty) 'image': photos.first,
    'vendorId': vendorId,
    'status': 'paid',
    'amount': 0,
  };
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
  );

  String get label => attributes.map((a) => a.value).where((v) => v.isNotEmpty).join(' / ');

  /// Selling price minus cost per unit.
  double get profit => sellingPrice - buyingPrice;

  /// Profit as a share of the selling price, 0 when there is no price.
  double get marginPercent => sellingPrice > 0 ? profit / sellingPrice * 100 : 0;

  bool get stockChanged => original != null && stock != original!.stock;
  bool get priceChanged =>
      original != null && (buyingPrice != original!.buyingPrice || sellingPrice != original!.sellingPrice);

  /// Anything the stock/price endpoint cannot carry.
  bool get detailsChanged {
    final o = original;
    if (o == null) return true;
    final sameAttrs =
        attributes.length == o.attributes.length &&
        [for (var i = 0; i < attributes.length; i++) attributes[i].key == o.attributes[i].key && attributes[i].value == o.attributes[i].value].every((x) => x);
    final oldType = o.discountValue > 0 ? o.discountType : null;
    return !sameAttrs || discountValue != o.discountValue || (discountValue > 0 && discountType != oldType) || lowStockAlert != o.lowStockAlert;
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
    if (isNew && stock > 0 && buyingPrice <= 0) return 'm.stock.err.buyingNeeded';
    return null;
  }

  Json toJson(String fallbackImage) => {
    if (original != null) '_id': original!.id,
    'attributes': [
      for (final a in attributes)
        if (a.value.trim().isNotEmpty) {'key': a.key, 'value': a.value.trim()},
    ],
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
  );
}

/// How a product-screen save reaches the API.
enum SaveKind {
  /// Nothing changed.
  none,

  /// Only stock / prices of existing variants: `PATCH /product-variant/update-stock-price/:id`
  /// (it rejects a save when someone else changed the same numbers meanwhile).
  stockPrice,

  /// Names, discounts, variants added / removed...: `PATCH /product-variant/inventory/update/:id`.
  full,
}

/// Everything edited on the product screen, and the request it turns into.
class ProductEditDraft {
  const ProductEditDraft({
    required this.name,
    required this.description,
    required this.showOnHomepage,
    required this.variants,
    this.removed = const [],
    this.images = const [],
  });

  final String name;
  final String description;
  final bool showOnHomepage;
  final List<VariantDraft> variants;
  final List<InventoryVariant> removed;
  final List<String> images;

  factory ProductEditDraft.of(InventoryProduct p) => ProductEditDraft(
    name: p.name,
    description: p.description ?? '',
    showOnHomepage: p.showOnHomepage,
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

  bool productFieldsChanged(InventoryProduct p) =>
      name.trim() != p.name || description.trim() != (p.description ?? '').trim() || showOnHomepage != p.showOnHomepage;

  SaveKind kindFor(InventoryProduct p) {
    final structural = productFieldsChanged(p) || removed.isNotEmpty || variants.any((v) => v.isNew || v.detailsChanged);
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
    // a lone variant may have no options; with several, each needs some to be told apart
    if (variants.length > 1 && variants.any((v) => v.label.isEmpty)) return 'm.stock.err.color';
    // two variants may not share the same options
    final seen = <String>{};
    for (final v in variants) {
      final key = (v.attributes.map((a) => '${a.key.toLowerCase()}:${a.value.trim().toLowerCase()}').toList()..sort()).join('|');
      if (!seen.add(key)) return 'm.stock.err.duplicateVariant';
    }
    return null;
  }

  /// A full save needs a picture for every variant (the API refuses a variant without one).
  bool missingPhoto(InventoryProduct p) {
    final cover = images.isNotEmpty ? images.first : p.image;
    return cover == null && variants.any((v) => v.image == null);
  }

  /// Stock / price edits of the variants that moved (for [SaveKind.stockPrice]).
  List<StockPriceEdit> stockEdits() => [
    for (final v in variants)
      if (!v.isNew && (v.stockChanged || v.priceChanged))
        StockPriceEdit(variant: v.original!, stock: v.stock, buyingPrice: v.buyingPrice, sellingPrice: v.sellingPrice),
  ];

  /// Body of the full update; [categoryId] and [vendorId] are required by the API.
  Json fullBody(InventoryProduct p, {required String categoryId, required String vendorId}) {
    final fallback = images.isNotEmpty ? images.first : (p.image ?? '');
    return {
      'productId': p.id,
      'productType': p.productType,
      'name': name.trim(),
      'categoryId': categoryId,
      'vendorId': vendorId,
      if (description.trim().isNotEmpty) 'description': description.trim(),
      'showOnHomepage': showOnHomepage,
      'variants': [for (final v in variants) v.toJson(fallback)],
      'removedVariantIds': [for (final r in removed) r.id],
    };
  }
}
