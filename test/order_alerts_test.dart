import 'dart:async';

import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/push/order_alerts.dart';
import 'package:cartboat/core/push/push_platform.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/state/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePush implements PushPlatform {
  _FakePush({this.works = true});
  final bool works;
  String? currentToken = 'tok-1';
  var permissionAsks = 0;
  var forgets = 0;
  PushMessage? launch;
  final rung = <PushMessage>[];
  final refresh = StreamController<String>.broadcast();
  final fg = StreamController<PushMessage>.broadcast();
  final taps = StreamController<PushMessage>.broadcast();

  @override
  String get platformName => 'android';
  @override
  Future<bool> start({required String channelName, required String channelDescription}) async => works;
  @override
  Future<bool> requestPermission() async {
    permissionAsks++;
    return true;
  }

  @override
  Future<String?> token() async => currentToken;
  @override
  Stream<String> get tokenRefresh => refresh.stream;
  @override
  Stream<PushMessage> get foreground => fg.stream;
  @override
  Stream<PushMessage> get opened => taps.stream;
  @override
  Future<PushMessage?> launchMessage() async => launch;
  @override
  Future<void> ring(PushMessage m) async => rung.add(m);
  @override
  Future<void> forgetToken() async => forgets++;
}

class _FakeApi implements ApiClient {
  final calls = <String>[];
  var failNext = false;

  @override
  Future<Map<String, dynamic>> post(String path, {Object? body}) async {
    if (failNext) {
      failNext = false;
      throw ApiException('offline');
    }
    calls.add('POST $path ${(body as Map)['token']} ${body['platform']}');
    return const {};
  }

  @override
  Future<Map<String, dynamic>> delete(String path, {Object? body}) async {
    calls.add('DELETE $path ${(body as Map)['token']}');
    return const {};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User extends Notifier<AppUser?> {
  @override
  AppUser? build() => null;
  void set(AppUser? u) => state = u;
}

final _userProvider = NotifierProvider<_User, AppUser?>(_User.new);

const owner = AppUser(id: 'u-owner', name: 'Rina', role: 'seller', shopId: 's1');
const staff = AppUser(id: 'u-staff', name: 'Karim', role: 'seller_staff', shopId: 's1');
const buyer = AppUser(id: 'u-buyer', name: 'Asha', role: 'customer');
const order = PushMessage(
  title: 'New order #ORD-1-1',
  body: 'Asha · ৳960 · 1 item',
  data: {'type': 'order.created', 'orderId': 'o1', 'subOrderId': 'sub-1', 'subOrderNumber': 'ORD-1-1'},
);

void main() {
  late _FakePush push;
  late _FakeApi api;
  late List<String> opened;
  late ProviderContainer c;

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

  Future<OrderAlerts> boot({_FakePush? platform}) async {
    push = platform ?? _FakePush();
    api = _FakeApi();
    opened = [];
    c = ProviderContainer(
      overrides: [
        pushPlatformProvider.overrideWithValue(push),
        apiClientProvider.overrideWithValue(api),
        currentUserProvider.overrideWith((ref) => ref.watch(_userProvider)),
        openSellerOrderProvider.overrideWithValue(opened.add),
      ],
    );
    addTearDown(c.dispose);
    final alerts = c.read(orderAlertsProvider);
    await settle();
    return alerts;
  }

  void signIn(AppUser? u) => c.read(_userProvider.notifier).set(u);

  test('a shop owner signing in registers this phone once', () async {
    await boot();
    expect(api.calls, isEmpty);
    signIn(owner);
    await settle();
    expect(api.calls, ['POST /devices tok-1 android']);
    expect(push.permissionAsks, 1);
    signIn(const AppUser(id: 'u-owner', name: 'Rina B', role: 'seller', shopId: 's1')); // profile refresh
    await settle();
    expect(api.calls, hasLength(1));
  });

  test('customers and shop staff are not asked and not registered', () async {
    await boot();
    signIn(buyer);
    await settle();
    signIn(staff);
    await settle();
    expect(api.calls, isEmpty);
    expect(push.permissionAsks, 0);
  });

  test('a renewed token is sent again; a failed register is retried then', () async {
    await boot();
    api.failNext = true;
    signIn(owner);
    await settle();
    expect(api.calls, isEmpty);
    push.refresh.add('tok-2');
    await settle();
    expect(api.calls, ['POST /devices tok-2 android']);
  });

  test('an order while the app is open rings; other pushes do not', () async {
    await boot();
    signIn(owner);
    await settle();
    push.fg.add(const PushMessage(title: 'Hi', data: {'type': 'promo'}));
    push.fg.add(order);
    await settle();
    expect(push.rung.map((m) => m.newOrderId), ['sub-1']);
    expect(opened, isEmpty);
  });

  test('tapping the alert opens that order', () async {
    await boot();
    signIn(owner);
    await settle();
    push.taps.add(order);
    await settle();
    expect(opened, ['sub-1']);
  });

  test('an alert that started the app opens its order once the owner is signed in', () async {
    final p = _FakePush()..launch = order;
    await boot(platform: p);
    expect(opened, isEmpty);
    signIn(owner);
    await settle();
    expect(opened, ['sub-1']);
  });

  test('sign-out tells the backend, then the phone forgets its token', () async {
    final alerts = await boot();
    signIn(owner);
    await settle();
    await alerts.signOut();
    expect(api.calls.last, 'DELETE /devices tok-1');
    signIn(null);
    await settle();
    expect(push.forgets, 1);
    signIn(owner); // next sign-in registers again
    await settle();
    expect(api.calls.last, 'POST /devices tok-1 android');
  });

  test('without Firebase nothing is asked or sent', () async {
    final alerts = await boot(platform: _FakePush(works: false));
    signIn(owner);
    await settle();
    await alerts.signOut();
    expect(api.calls, isEmpty);
    expect(push.permissionAsks, 0);
  });

  test('payload round-trips through the local notification', () {
    expect(PushMessage.decode(order.encode())?.newOrderId, 'sub-1');
    expect(PushMessage.decode('not json'), isNull);
    expect(const PushMessage(data: {'type': 'order.created'}).newOrderId, isNull);
  });
}
