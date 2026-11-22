import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/network/session_events.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/core/storage/token_store.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/state/auth_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Scripted HTTP layer: no server needed. Every request is recorded.
class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions) handler;
  final List<RequestOptions> seen = [];

  int count(String path) => seen.where((r) => r.path == path).length;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    seen.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

/// In-memory token store (the real one needs the platform keystore).
class MemoryTokenStore extends TokenStore {
  MemoryTokenStore({String? access, String? refresh}) : _a = access, _r = refresh;
  String? _a;
  String? _r;

  @override
  String? get cached => _a;
  @override
  String? get cachedRefresh => _r;
  @override
  Future<String?> load() async => _a;
  @override
  Future<void> save(String token, {String? refreshToken}) async {
    _a = token;
    if (refreshToken != null && refreshToken.isNotEmpty) _r = refreshToken;
  }

  @override
  Future<void> clear() async {
    _a = null;
    _r = null;
  }
}

ProviderContainer makeContainer(ScriptedAdapter adapter, MemoryTokenStore tokens, {SharedPreferences? prefs}) {
  final c = ProviderContainer(
    overrides: [
      httpClientAdapterProvider.overrideWithValue(adapter),
      tokenStoreProvider.overrideWithValue(tokens),
      if (prefs != null) prefsProvider.overrideWithValue(prefs),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

const _userJson = {
  '_id': 'u1',
  'name': 'Rahim Uddin',
  'email': null,
  'phone': '+8801712345678',
  'role': 'user',
  'isActive': true,
};

void main() {
  group('token refresh (single-flight, outage, rejection)', () {
    test('three parallel 401s share ONE refresh call and all succeed with the new token', () async {
      final adapter = ScriptedAdapter((o) async {
        if (o.path == '/auth/refresh') {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return json(200, {
            'success': true,
            'data': {'accessToken': 'new-access', 'refreshToken': 'new-refresh'},
          });
        }
        final auth = o.headers['Authorization'];
        if (auth == 'Bearer old-access') return json(401, {'success': false, 'message': 'Assess token is expired'});
        return json(200, {
          'success': true,
          'data': {'ok': o.path},
        });
      });
      final tokens = MemoryTokenStore(access: 'old-access', refresh: 'old-refresh');
      final c = makeContainer(adapter, tokens);
      final api = c.read(apiClientProvider);

      final results = await Future.wait([api.get('/loyalty/me'), api.get('/orders/my'), api.get('/settings/public')]);

      expect(results.length, 3);
      expect(adapter.count('/auth/refresh'), 1, reason: 'parallel 401s must share one refresh');
      expect(tokens.cached, 'new-access');
      expect(tokens.cachedRefresh, 'new-refresh');
      expect(c.read(sessionExpiredProvider), 0);
      expect(c.read(tokenRefreshedProvider), 1, reason: 'the socket re-authenticates after a refresh');
    });

    test('/auth/me IS refreshed: an expired token on a cold start keeps the user signed in', () async {
      final adapter = ScriptedAdapter((o) async {
        if (o.path == '/auth/refresh') {
          return json(200, {
            'success': true,
            'data': {'accessToken': 'fresh'},
          });
        }
        if (o.headers['Authorization'] == 'Bearer stale') return json(401, {'success': false, 'message': 'expired'});
        return json(200, {'success': true, 'data': _userJson});
      });
      final tokens = MemoryTokenStore(access: 'stale', refresh: 'r');
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = makeContainer(adapter, tokens, prefs: prefs);

      final user = await c.read(authControllerProvider.future);

      expect(user, isA<AppUser>());
      expect(user!.id, 'u1');
      expect(tokens.cached, 'fresh');
      expect(adapter.count('/auth/refresh'), 1);
    });

    test('a refresh token the server rejects ends the session exactly once (even with parallel 401s)', () async {
      final adapter = ScriptedAdapter((o) async {
        if (o.path == '/auth/refresh') return json(401, {'success': false, 'message': 'Session expired'});
        return json(401, {'success': false, 'message': 'Assess token is expired'});
      });
      final tokens = MemoryTokenStore(access: 'old', refresh: 'dead');
      final c = makeContainer(adapter, tokens);
      final api = c.read(apiClientProvider);

      final outcomes = await Future.wait([
        api.get('/loyalty/me').then<Object>((_) => 'ok').catchError((Object e) => e),
        api.get('/orders/my').then<Object>((_) => 'ok').catchError((Object e) => e),
        api.get('/settings/public').then<Object>((_) => 'ok').catchError((Object e) => e),
      ]);

      expect(outcomes.every((e) => e is ApiException && e.isUnauthorized), isTrue);
      expect(tokens.cached, isNull, reason: 'tokens are cleared');
      expect(c.read(sessionExpiredProvider), 1, reason: '"session expired" is announced once, not per request');
    });

    test('refresh endpoint offline / 5xx: the session is KEPT and the error reads as a connection problem', () async {
      for (final outage in [503, 502]) {
        final adapter = ScriptedAdapter((o) async {
          if (o.path == '/auth/refresh') return json(outage, {'success': false, 'message': 'bad gateway'});
          return json(401, {'success': false, 'message': 'expired'});
        });
        final tokens = MemoryTokenStore(access: 'old', refresh: 'ok-refresh');
        final c = makeContainer(adapter, tokens);

        Object? caught;
        try {
          await c.read(apiClientProvider).get('/loyalty/me');
        } catch (e) {
          caught = e;
        }

        expect(caught, isA<ApiException>(), reason: 'outage $outage');
        expect((caught as ApiException).isNetwork, isTrue, reason: 'not a 401, so callers do not sign the user out');
        expect(tokens.cached, 'old', reason: 'tokens are untouched during an outage ($outage)');
        expect(tokens.cachedRefresh, 'ok-refresh');
        expect(c.read(sessionExpiredProvider), 0);
      }
    });

    test('login / signup / refresh 401s are real answers and never trigger a refresh', () async {
      final adapter = ScriptedAdapter((o) async => json(401, {'success': false, 'message': 'Invalid credentials'}));
      final tokens = MemoryTokenStore(access: 'tok', refresh: 'r');
      final c = makeContainer(adapter, tokens);
      final api = c.read(apiClientProvider);

      await expectLater(api.post('/auth/login', body: {}), throwsA(isA<ApiException>()));
      await expectLater(api.post('/auth/signup/verify', body: {}), throwsA(isA<ApiException>()));

      expect(adapter.count('/auth/refresh'), 0);
      expect(tokens.cached, 'tok');
    });
  });

  group('AuthController keeps the session through outages', () {
    test('cold start offline: cached user is returned and tokens are kept', () async {
      SharedPreferences.setMockInitialValues({
        PrefKeys.cachedUser: jsonEncode(AppUser.fromJson(_userJson).toCacheJson()),
      });
      final prefs = await SharedPreferences.getInstance();
      final adapter = ScriptedAdapter((o) async {
        if (o.path == '/auth/refresh') return json(503, {'success': false, 'message': 'down'});
        return json(401, {'success': false, 'message': 'expired'});
      });
      final tokens = MemoryTokenStore(access: 'stale', refresh: 'r');
      final c = makeContainer(adapter, tokens, prefs: prefs);

      final user = await c.read(authControllerProvider.future);

      expect(user?.id, 'u1', reason: 'looks signed in from the cache');
      expect(tokens.cached, 'stale', reason: 'tokens survive the outage');
      expect(c.read(sessionExpiredProvider), 0);
    });

    test('cold start with a dead refresh token signs out cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final adapter = ScriptedAdapter((o) async {
        if (o.path == '/auth/refresh') return json(401, {'success': false, 'message': 'Session expired'});
        return json(401, {'success': false, 'message': 'expired'});
      });
      final tokens = MemoryTokenStore(access: 'stale', refresh: 'dead');
      final c = makeContainer(adapter, tokens, prefs: prefs);

      final user = await c.read(authControllerProvider.future);

      expect(user, isNull);
      expect(tokens.cached, isNull);
    });
  });
}
