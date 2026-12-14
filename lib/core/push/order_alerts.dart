import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/user.dart';
import '../../state/auth_controller.dart';
import '../../state/seller_order_providers.dart';
import '../l10n/strings.dart';
import '../network/api_client.dart';
import '../router/app_router.dart';
import '../router/merchant_paths.dart';
import 'push_platform.dart';

/// The phone's push service. Overridden in tests.
final pushPlatformProvider = Provider<PushPlatform>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? FirebasePushPlatform() : const NoPushPlatform(),
);

/// Opens a seller package (the alert's tap target). Overridden in tests.
final openSellerOrderProvider = Provider<void Function(String subOrderId)>(
  (ref) =>
      (id) => ref.read(routerProvider).push(MPaths.order(id)),
);

/// The new-order alert for shop owners: registers the phone with the backend after
/// sign-in, rings when an order comes in while the app is open, and opens the
/// order when the alert is tapped. Kept alive by the app root.
final orderAlertsProvider = Provider<OrderAlerts>((ref) {
  final alerts = OrderAlerts(ref);
  ref.onDispose(alerts.dispose);
  unawaited(alerts.start());
  return alerts;
});

/// Only the owner gets order pushes from the backend, so only the owner is asked.
bool _getsOrderAlerts(AppUser? u) => u != null && (u.role ?? '').toLowerCase() == 'seller';

class OrderAlerts {
  OrderAlerts(this._ref);

  final Ref _ref;
  final _subs = <StreamSubscription<Object?>>[];
  ProviderSubscription<AppUser?>? _userSub;
  bool _on = false;
  bool _disposed = false;

  /// The token the backend has for the signed-in owner (null when none).
  String? _registered;
  String? _registeredFor;

  /// An alert tapped before the owner's session was ready.
  String? _pendingOrder;

  PushPlatform get _push => _ref.read(pushPlatformProvider);

  Future<void> start() async {
    final s = Strings.active;
    final ok = await _push.start(channelName: s.t('push.channel'), channelDescription: s.t('push.channelHelp'));
    if (!ok || _disposed) return;
    _on = true;
    _subs
      ..add(_push.foreground.listen(_onForeground))
      ..add(_push.opened.listen((m) => _open(m.newOrderId)))
      ..add(_push.tokenRefresh.listen((t) => _register(_ref.read(currentUserProvider), token: t)));
    _userSub = _ref.listen<AppUser?>(currentUserProvider, (prev, next) => _sync(prev, next), fireImmediately: true);
    final launch = await _push.launchMessage();
    if (launch != null) _open(launch.newOrderId);
  }

  void _onForeground(PushMessage m) {
    if (m.newOrderId == null) return;
    unawaited(_push.ring(m));
    // the lists and the home counters pick the order up straight away
    refreshOrders(_ref.invalidate);
  }

  void _open(String? subOrderId) {
    if (subOrderId == null || subOrderId.isEmpty) return;
    if (!_getsOrderAlerts(_ref.read(currentUserProvider))) {
      _pendingOrder = subOrderId; // opened before sign-in finished: go there once it has
      return;
    }
    _pendingOrder = null;
    refreshOrders(_ref.invalidate);
    _ref.read(openSellerOrderProvider)(subOrderId);
  }

  void _sync(AppUser? prev, AppUser? next) {
    if (_getsOrderAlerts(next)) {
      unawaited(_register(next));
      final pending = _pendingOrder;
      if (pending != null) scheduleMicrotask(() => _open(pending));
    } else if (_registered != null || _getsOrderAlerts(prev)) {
      // signed out (or the session ended): this phone must stop ringing for that shop
      _registered = _registeredFor = null;
      unawaited(_push.forgetToken().catchError((_) {}));
    }
  }

  Future<void> _register(AppUser? user, {String? token}) async {
    if (!_on || !_getsOrderAlerts(user)) return;
    try {
      if (token == null) await _push.requestPermission();
      final t = token ?? await _push.token();
      if (t == null || t.isEmpty) return;
      if (t == _registered && user!.id == _registeredFor) return;
      await _ref.read(apiClientProvider).post('/devices', body: {'token': t, 'platform': _push.platformName});
      _registered = t;
      _registeredFor = user!.id;
    } catch (e) {
      debugPrint('[Push] could not register this phone: $e'); // tried again on next start or token change
    }
  }

  /// Sign-out: tell the backend while the session still works. Never blocks sign-out for long.
  Future<void> signOut() async {
    final t = _registered;
    if (!_on || t == null) return;
    try {
      await _ref.read(apiClientProvider).delete('/devices', body: {'token': t}).timeout(const Duration(seconds: 4));
    } catch (_) {
      // the token is deleted on the phone right after, so the backend drops it on its next send anyway
    }
  }

  void dispose() {
    _disposed = true;
    _userSub?.close();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
  }
}
