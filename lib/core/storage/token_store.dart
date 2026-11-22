import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists the access + refresh tokens in the platform keystore and keeps an
/// in-memory copy so request interceptors can read them synchronously.
class TokenStore {
  TokenStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'cb_access_token';
  static const _refreshKey = 'cb_refresh_token';
  final FlutterSecureStorage _storage;
  String? _cached;
  String? _cachedRefresh;

  String? get cached => _cached;
  String? get cachedRefresh => _cachedRefresh;

  Future<String?> load() async {
    try {
      _cached = await _storage.read(key: _key);
      _cachedRefresh = await _storage.read(key: _refreshKey);
    } catch (_) {
      _cached = null;
      _cachedRefresh = null;
    }
    return _cached;
  }

  Future<void> save(String token, {String? refreshToken}) async {
    _cached = token;
    if (refreshToken != null && refreshToken.isNotEmpty) _cachedRefresh = refreshToken;
    try {
      await _storage.write(key: _key, value: token);
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _storage.write(key: _refreshKey, value: refreshToken);
      }
    } catch (_) {}
  }

  Future<void> clear() async {
    _cached = null;
    _cachedRefresh = null;
    try {
      await _storage.delete(key: _key);
      await _storage.delete(key: _refreshKey);
    } catch (_) {}
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore());
