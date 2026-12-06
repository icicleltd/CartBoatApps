import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True while a shop owner is browsing CartBoat as a customer (home, explore, cart, shops).
/// Only lives for the session: signing out or tapping "Back to my shop" turns it off.
class ShoppingModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final shoppingModeProvider = NotifierProvider<ShoppingModeNotifier, bool>(ShoppingModeNotifier.new);
