import '../../data/models/user.dart';
import 'merchant_paths.dart';
import 'routes.dart';

/// Shopper-only tabs a shop owner never sees, and where they land instead.
const _shopperTabsForMerchant = <String, String>{
  Paths.home: MPaths.store,
  Paths.explore: MPaths.store,
  Paths.cart: MPaths.store,
  Paths.checkout: MPaths.store,
  Paths.account: MPaths.more,
};

/// The role-based part of the router: shoppers and guests never reach `/m/...`, shop owners get
/// their own app instead of the shopper tabs, and a shop that is not approved only sees the
/// waiting screen (sign-in stays reachable). While [shopping] is on, a shop owner may use the
/// shopper app like any customer (the "Shop on CartBoat" button turns it on). Returns null to
/// stay where you are.
String? merchantRedirect(AppUser? user, String location, {bool shopping = false}) {
  final merchant = user?.isMerchant ?? false;
  if (!merchant) return location.startsWith('/m/') ? Paths.home : null;
  if (shopping && !location.startsWith('/m/')) return null;
  if (!user!.shopApproved) {
    return location == MPaths.pending || location == Paths.login ? null : MPaths.pending;
  }
  if (location == MPaths.pending) return MPaths.store;
  return _shopperTabsForMerchant[location];
}
