/// Merchant mode (shopping as a customer): key → [English, Bangla]. Keys are prefixed `m.shop.`
/// and must stay unique across every l10n table (`test/strings_test.dart` checks).
const Map<String, List<String>> kStringsMShopping = {
  'm.shop.browse': ['Shop on CartBoat', 'CartBoat-এ কেনাকাটা করুন'],
  'm.shop.browse.sub': ['Browse and buy like a customer', 'গ্রাহকের মতো ব্রাউজ করুন ও কিনুন'],
  'm.shop.banner': ['Shopping as a customer', 'গ্রাহক হিসেবে দেখছেন'],
  'm.shop.back': ['Back to my shop', 'আমার দোকানে ফিরুন'],
};
