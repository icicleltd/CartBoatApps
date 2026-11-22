import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists the access + refresh tokens (and the server-issued device id) in the
/// platform keystore and keeps an in-memory copy so request interceptors can
/// read them synchronously.
///
/// The device token is what makes this phone a "known device" for the backend's
/// login lockout. It must SURVIVE sign-out, so [clear] never removes it.
class TokenStore {
  TokenStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'cb_access_token';
  static const _refreshKey = 'cb_refresh_token';
  static const _deviceKey = 'cb_device_token';
  final FlutterSecureStorage _storage;
  String? _cached;
  String? _cachedRefresh;
  String? _cachedDevice;

  String? get cached => _cached;
  String? get cachedRefresh => _cachedRefresh;

  /// Sent as `X-Device-Id` on every request once the server has issued one.
  String? get cachedDevice => _cachedDevice;

  Future<String?> load() async {
    try {
      _cached = await _storage.read(key: _key);
      _cachedRefresh = await _storage.read(key: _refreshKey);
      _cachedDevice = await _storage.read(key: _deviceKey);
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

  /// Remembers the device token returned by login (null / empty is ignored).
  Future<void> saveDevice(String? deviceToken) async {
    if (deviceToken == null || deviceToken.isEmpty) return;
    _cachedDevice = deviceToken;
    try {
      await _storage.write(key: _deviceKey, value: deviceToken);
    } catch (_) {}
  }

  /// Signs out: drops the access + refresh tokens but KEEPS the device token, so
  /// this phone stays a known device for the next login.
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
