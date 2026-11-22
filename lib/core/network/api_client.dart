import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';
import '../storage/token_store.dart';
import 'session_events.dart';

/// A user-presentable API failure.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.fieldErrors = const {}});

  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;

  bool get isUnauthorized => statusCode == 401;
  bool get isNetwork => statusCode == null;

  static ApiException from(Object error) {
    if (error is ApiException) return error;
    if (error is DioException) {
      final data = error.response?.data;
      final status = error.response?.statusCode;
      if (data is Map) {
        final fields = <String, String>{};
        final errors = data['errors'];
        if (errors is List) {
          for (final e in errors) {
            if (e is Map && e['message'] != null) {
              final field = (e['field'] ?? e['path'] ?? '').toString().split('.').last;
              fields[field] = e['message'].toString();
            }
          }
        }
        var message = (data['message'] ?? '').toString();
        if (message.isEmpty || message == 'Validation failed') {
          message = fields.values.isNotEmpty ? fields.values.first : (message.isEmpty ? _fallback(status) : message);
        }
        return ApiException(_friendly(message), statusCode: status, fieldErrors: fields);
      }
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
          return ApiException('The connection timed out. Please try again.');
        case DioExceptionType.connectionError:
          return ApiException('You appear to be offline. Check your connection and try again.');
        default:
          return ApiException(_fallback(status), statusCode: status);
      }
    }
    return ApiException('Something went wrong. Please try again.');
  }

  static String _fallback(int? status) => switch (status) {
    401 => 'Please sign in to continue.',
    403 => 'You don\'t have access to this.',
    404 => 'We couldn\'t find what you were looking for.',
    429 => 'Too many attempts. Please wait a moment and try again.',
    502 || 503 || 504 => 'Our servers are busy right now. Please try again in a moment.',
    _ => 'Something went wrong. Please try again.',
  };

  /// Known raw backend strings (typos, developer wording) → copy a shopper can act on.
  static String _friendly(String raw) {
    final m = raw.trim();
    final lower = m.toLowerCase();
    if (lower.contains('assess token') || lower.contains('access token is expired')) {
      return 'Your session expired. Please sign in again.';
    }
    if (lower.contains('invalid access token')) return 'Please sign in again to continue.';
    if (lower == 'invalid credentials') return 'That phone/email or password is not right.';
    if (lower.startsWith('route ') && lower.endsWith('not found')) {
      return 'We couldn\'t find what you were looking for.';
    }
    return m;
  }

  @override
  String toString() => message;
}

/// Thin wrapper around Dio that unwraps the backend's
/// `{ success, message, data, pagination }` envelope.
class ApiClient {
  ApiClient(this._dio);

  final Dio _dio;

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get(path, queryParameters: _clean(query)));

  Future<Map<String, dynamic>> post(String path, {Object? body}) => _send(() => _dio.post(path, data: body));

  Future<Map<String, dynamic>> patch(String path, {Object? body}) => _send(() => _dio.patch(path, data: body));

  Future<Map<String, dynamic>> _send(Future<Response<dynamic>> Function() call) async {
    try {
      final res = await call();
      final data = res.data;
      if (data is Map<String, dynamic>) {
        if (data['success'] == false) {
          throw ApiException((data['message'] ?? 'Request failed').toString(), statusCode: res.statusCode);
        }
        return data;
      }
      return {'data': data};
    } catch (e) {
      throw ApiException.from(e);
    }
  }

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    return {
      for (final e in q.entries)
        if (e.value != null && e.value.toString().isNotEmpty) e.key: e.value,
    };
  }
}

const _mobileHeaders = {'Accept': 'application/json', 'X-Client': 'mobile'};

/// Calls whose 401 is a real answer (wrong password, bad OTP, dead refresh
/// token) and must never trigger a refresh. `/auth/me` is NOT in this list: an
/// expired access token on a cold start has to be refreshed, not end the session.
bool _isAuthCall(String path) {
  const skip = ['/auth/login', '/auth/signup', '/auth/refresh', '/auth/logout', '/auth/be-seller', '/auth/resend-otp'];
  return skip.any(path.startsWith);
}

/// Test seam: the HTTP adapter both Dio clients use. `null` (the default) means
/// the real network; tests provide a scripted adapter to drive refresh / 401
/// flows without a server.
final httpClientAdapterProvider = Provider<HttpClientAdapter?>((ref) => null);

BaseOptions _baseOptions() => BaseOptions(
  baseUrl: Env.apiBaseUrl,
  connectTimeout: const Duration(seconds: 20),
  receiveTimeout: const Duration(seconds: 30),
  headers: _mobileHeaders,
  contentType: Headers.jsonContentType,
);

/// A bare client for `/auth/refresh`: no interceptors, so it can never loop.
/// Injectable (override this provider) so the refresh flow can be tested.
final refreshDioProvider = Provider<Dio>((ref) {
  final dio = Dio(_baseOptions());
  final adapter = ref.watch(httpClientAdapterProvider);
  if (adapter != null) dio.httpClientAdapter = adapter;
  return dio;
});

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(_baseOptions());
  final adapter = ref.watch(httpClientAdapterProvider);
  if (adapter != null) dio.httpClientAdapter = adapter;
  final refreshDio = ref.watch(refreshDioProvider);

  // Single-flight: parallel 401s share one refresh call.
  Future<_RefreshOutcome>? inflight;

  Future<_RefreshOutcome> refreshTokens() {
    return inflight ??= () async {
      final tokens = ref.read(tokenStoreProvider);
      final refresh = tokens.cachedRefresh;
      if (refresh == null || refresh.isEmpty) return _RefreshOutcome.rejected;
      try {
        final res = await refreshDio.post('/auth/refresh', data: {'refreshToken': refresh});
        final body = res.data;
        final data = body is Map ? body['data'] : null;
        final access = data is Map ? data['accessToken']?.toString() : null;
        if (access == null || access.isEmpty) return _RefreshOutcome.rejected;
        final newRefresh = data is Map ? data['refreshToken']?.toString() : null;
        await tokens.save(access, refreshToken: newRefresh);
        ref.read(tokenRefreshedProvider.notifier).fire(); // socket re-authenticates
        return _RefreshOutcome.ok;
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        // Only a definite "no" from the server ends the session. Offline / 5xx
        // keeps the tokens so the user stays signed in.
        return (code == 400 || code == 401 || code == 403) ? _RefreshOutcome.rejected : _RefreshOutcome.unreachable;
      } catch (_) {
        return _RefreshOutcome.unreachable;
      }
    }().whenComplete(() => inflight = null);
  }

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = ref.read(tokenStoreProvider).cached;
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (err, handler) async {
        final req = err.requestOptions;
        final sentToken = (req.headers['Authorization']?.toString() ?? '').startsWith('Bearer ');
        if (err.response?.statusCode != 401 || !sentToken || _isAuthCall(req.path) || req.extra['retried'] == true) {
          return handler.next(err);
        }
        final outcome = await refreshTokens();
        switch (outcome) {
          case _RefreshOutcome.ok:
            try {
              final retry = req.copyWith(
                headers: {...req.headers, 'Authorization': 'Bearer ${ref.read(tokenStoreProvider).cached}'},
                extra: {...req.extra, 'retried': true},
              );
              return handler.resolve(await dio.fetch<dynamic>(retry));
            } on DioException catch (e) {
              return handler.next(e);
            }
          case _RefreshOutcome.rejected:
            // Parallel 401s: only the first one that still sees a token announces it.
            final hadSession = ref.read(tokenStoreProvider).cached != null;
            await ref.read(tokenStoreProvider).clear();
            if (hadSession) ref.read(sessionExpiredProvider.notifier).fire();
            return handler.next(err);
          case _RefreshOutcome.unreachable:
            // The refresh endpoint could not be reached (offline / 5xx). Report a
            // network error instead of the 401 so callers keep the session.
            return handler.next(
              DioException(requestOptions: req, type: DioExceptionType.connectionError, error: 'refresh unavailable'),
            );
        }
      },
    ),
  );
  return dio;
});

enum _RefreshOutcome { ok, rejected, unreachable }

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(ref.watch(dioProvider)));
