import 'package:cartboat/core/router/merchant_paths.dart';
import 'package:cartboat/core/router/merchant_redirect.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:flutter_test/flutter_test.dart';

AppUser _user(String role, {String? status}) => AppUser(id: '1', name: 'A', role: role, shopStatus: status);

void main() {
  group('role based routing', () {
    test('a shop owner never lands on the shopper tabs', () {
      final owner = _user('seller', status: 'approved');
      expect(merchantRedirect(owner, Paths.home), MPaths.store);
      expect(merchantRedirect(owner, Paths.explore), MPaths.store);
      expect(merchantRedirect(owner, Paths.cart), MPaths.store);
      expect(merchantRedirect(owner, Paths.checkout), MPaths.store);
      expect(merchantRedirect(owner, Paths.account), MPaths.more);
    });

    test('shop staff get the merchant app too', () {
      expect(merchantRedirect(_user('seller_staff', status: 'approved'), Paths.home), MPaths.store);
    });

    test('merchant screens and shared screens stay reachable', () {
      final owner = _user('seller', status: 'approved');
      for (final path in [MPaths.store, MPaths.pos, MPaths.orders, MPaths.stock, MPaths.more, MPaths.reports]) {
        expect(merchantRedirect(owner, path), isNull, reason: path);
      }
      for (final path in [Paths.notifications, Paths.shop('blue-door'), Paths.messages, Paths.support, Paths.about]) {
        expect(merchantRedirect(owner, path), isNull, reason: path);
      }
    });

    test('shoppers and guests cannot open merchant screens', () {
      expect(merchantRedirect(null, MPaths.pos), Paths.home);
      expect(merchantRedirect(_user('customer'), MPaths.stock), Paths.home);
      expect(merchantRedirect(null, Paths.home), isNull);
      expect(merchantRedirect(_user('customer'), Paths.cart), isNull);
    });

    test('a shop that is not approved only sees the waiting screen', () {
      final pending = _user('seller', status: 'pending');
      expect(merchantRedirect(pending, Paths.home), MPaths.pending);
      expect(merchantRedirect(pending, MPaths.pos), MPaths.pending);
      expect(merchantRedirect(pending, MPaths.pending), isNull);
      expect(merchantRedirect(pending, Paths.login), isNull);
    });

    test('an approved shop leaves the waiting screen', () {
      expect(merchantRedirect(_user('seller', status: 'approved'), MPaths.pending), MPaths.store);
    });
  });
}
