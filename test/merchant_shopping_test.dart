import 'package:cartboat/core/router/merchant_paths.dart';
import 'package:cartboat/core/router/merchant_redirect.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/state/shopping_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

AppUser _user(String role, {String? status}) => AppUser(id: '1', name: 'A', role: role, shopStatus: status);

void main() {
  group('a shop owner shopping as a customer', () {
    test('the shopper tabs stay open while shopping is on', () {
      final owner = _user('seller', status: 'approved');
      for (final path in [Paths.home, Paths.explore, Paths.cart, Paths.checkout, Paths.account]) {
        expect(merchantRedirect(owner, path, shopping: true), isNull, reason: path);
      }
    });

    test('a shop that is still in review can browse too', () {
      final pending = _user('seller', status: 'pending');
      expect(merchantRedirect(pending, Paths.home, shopping: true), isNull);
      expect(merchantRedirect(pending, Paths.explore, shopping: true), isNull);
    });

    test('the shop screens still follow the normal rules', () {
      final pending = _user('seller', status: 'pending');
      expect(merchantRedirect(pending, MPaths.pos, shopping: true), MPaths.pending);
      expect(merchantRedirect(_user('seller', status: 'approved'), MPaths.pending, shopping: true), MPaths.store);
    });

    test('shopping off sends the owner back to the shop tabs', () {
      expect(merchantRedirect(_user('seller', status: 'approved'), Paths.home), MPaths.store);
    });

    test('shoppers are not affected by the flag', () {
      expect(merchantRedirect(_user('customer'), MPaths.pos, shopping: true), Paths.home);
      expect(merchantRedirect(null, Paths.home, shopping: true), isNull);
    });

    test('the mode starts off and can be switched', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(shoppingModeProvider), isFalse);
      c.read(shoppingModeProvider.notifier).set(true);
      expect(c.read(shoppingModeProvider), isTrue);
    });
  });
}
