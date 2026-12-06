import '../../core/l10n/strings.dart';
import '../../core/utils/json.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    this.email,
    this.phone,
    this.role,
    this.avatar,
    this.shopName,
    this.shopId,
    this.shopSlug,
    this.shopLogo,
    this.shopStatus,
  });

  final String id;
  final String name;

  /// Null for phone-only accounts. Never show a placeholder address.
  final String? email;
  final String? phone;
  final String? role;
  final String? avatar;
  final String? shopName;

  /// Set for shop owners / staff: the shop they sell for (from `sellerId` / `profileId`).
  final String? shopId;
  final String? shopSlug;
  final String? shopLogo;

  /// `approved`, `pending`, `rejected`... as the API names it. Null when unknown.
  final String? shopStatus;

  /// A shop owner or shop staff member. The whole app switches to the merchant experience
  /// (own store as home, POS, orders, stock, reports) for these accounts.
  bool get isMerchant {
    final r = role?.toLowerCase() ?? '';
    return r == 'seller' || r == 'seller_staff';
  }

  /// Only an approved shop can sell; a pending one sees a waiting screen instead of the tools.
  bool get shopApproved => shopStatus == null || shopStatus == 'approved';

  bool get isSeller {
    final r = role?.toLowerCase() ?? '';
    return r.contains('seller') || r.contains('admin') || r.contains('owner');
  }

  /// What to show under the name: email when there is one, else the phone.
  String get contact => email ?? phone ?? '';

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  /// Shape read back by [AppUser.fromJson] (used for the offline session cache).
  Map<String, dynamic> toCacheJson() => {
    '_id': id,
    'name': name,
    'email': email,
    'phone': phone,
    'role': role,
    'avatar': avatar,
    'shopName': shopName,
    'shopId': shopId,
    'shopSlug': shopSlug,
    'shopLogo': shopLogo,
    'shopStatus': shopStatus,
  };

  factory AppUser.fromJson(Json j) {
    // /auth/me populates the profile under `profileId`; login/older shapes use `profile`.
    final profile = asJson(j['profileId'] is Map ? j['profileId'] : j['profile']);
    // The populated shop: `/auth/me` carries it under `sellerId` (full) and `profileId` (short).
    final shop = j['sellerId'] is Map ? asJson(j['sellerId']) : profile;
    final isShopRole = str(j['role']).toLowerCase().startsWith('seller');
    return AppUser(
      id: str(pick(j, ['_id', 'id'])),
      name: str(pick(j, ['name', 'fullName']) ?? pick(profile, ['name']), Strings.active.t('g.fallback.shopper')),
      email: strOrNull(j['email']),
      phone: strOrNull(pick(j, ['phone', 'phoneNumber']) ?? pick(profile, ['phone'])),
      role: strOrNull(pick(j, ['role', 'userType', 'profileType'])),
      avatar: usableImageUrl(pick(j, ['avatar', 'image', 'photo']) ?? pick(profile, ['avatar', 'image'])),
      shopName: strOrNull(pick(j, ['shopName']) ?? pick(profile, ['shopName']) ?? (isShopRole ? pick(shop, ['name']) : null)),
      shopId: isShopRole ? strOrNull(pick(shop, ['_id', 'id']) ?? (j['sellerId'] is String ? j['sellerId'] : null)) : null,
      shopSlug: isShopRole ? strOrNull(pick(shop, ['slug'])) : null,
      shopLogo: isShopRole ? usableImageUrl(pick(shop, ['image', 'logo'])) : null,
      shopStatus: isShopRole ? strOrNull(pick(shop, ['status'])) : strOrNull(j['shopStatus']),
    );
  }
}
