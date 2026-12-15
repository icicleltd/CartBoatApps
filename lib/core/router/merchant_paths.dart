/// Routes of the merchant experience (shop owners and staff). Everything lives under `/m`.
///
/// The five tab roots sit inside the merchant shell (bottom navigation). The rest are pushed
/// over it, full screen, so the navigation bar gets out of the way of forms and receipts.
abstract final class MPaths {
  // ── tab roots
  static const store = '/m/store';
  static const pos = '/m/pos';
  static const orders = '/m/orders';
  static const stock = '/m/stock';
  static const more = '/m/more';

  // ── account waiting for approval
  static const pending = '/m/pending';

  // ── POS (pushed over the shell)
  static const posCheckout = '/m/pos/checkout';
  static const posDone = '/m/pos/done';

  // ── orders and sales
  static const sales = '/m/sales';
  static String order(String orderId) => '/m/orders/${Uri.encodeComponent(orderId)}';
  static String sale(String saleId) => '/m/sales/${Uri.encodeComponent(saleId)}';

  // ── stock and products
  static const newProduct = '/m/stock/new';
  static String product(String productId) => '/m/stock/product/${Uri.encodeComponent(productId)}';

  // ── more
  static const reports = '/m/reports';
  static const customers = '/m/customers';
  static const coupons = '/m/coupons';
  static const accounts = '/m/accounts';
  static const printer = '/m/printer';
  static const shop = '/m/shop';
  static const categories = '/m/categories';
  static const qr = '/m/qr';
  static const dropship = '/m/dropship';
}
