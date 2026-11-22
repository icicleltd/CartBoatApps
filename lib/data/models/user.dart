import '../../core/l10n/strings.dart';
import '../../core/utils/json.dart';

class AppUser {
  const AppUser({required this.id, required this.name, this.email, this.phone, this.role, this.avatar, this.shopName});

  final String id;
  final String name;

  /// Null for phone-only accounts. Never show a placeholder address.
  final String? email;
  final String? phone;
  final String? role;
  final String? avatar;
  final String? shopName;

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
  };

  factory AppUser.fromJson(Json j) {
    // /auth/me populates the profile under `profileId`; login/older shapes use `profile`.
    final profile = asJson(j['profileId'] is Map ? j['profileId'] : j['profile']);
    return AppUser(
      id: str(pick(j, ['_id', 'id'])),
      name: str(pick(j, ['name', 'fullName']) ?? pick(profile, ['name']), Strings.active.t('g.fallback.shopper')),
      email: strOrNull(j['email']),
      phone: strOrNull(pick(j, ['phone', 'phoneNumber']) ?? pick(profile, ['phone'])),
      role: strOrNull(pick(j, ['role', 'userType', 'profileType'])),
      avatar: usableImageUrl(pick(j, ['avatar', 'image', 'photo']) ?? pick(profile, ['avatar', 'image'])),
      shopName: strOrNull(pick(j, ['shopName']) ?? pick(profile, ['shopName'])),
    );
  }
}
