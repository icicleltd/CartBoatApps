import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/push/order_alerts.dart';
import '../core/network/api_client.dart';
import '../core/storage/prefs.dart';
import '../core/storage/token_store.dart';
import '../data/models/user.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/safety_repository.dart';
import 'cart_controller.dart';
import 'preferences.dart';

/// Signed-in user, or `null` for guests.
class AuthController extends AsyncNotifier<AppUser?> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);
  TokenStore get _tokens => ref.read(tokenStoreProvider);

  AppUser? _readCachedUser() {
    try {
      final raw = ref.read(prefsProvider).getString(PrefKeys.cachedUser);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? AppUser.fromJson(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheUser(AppUser? user) async {
    final prefs = ref.read(prefsProvider);
    if (user == null) {
      await prefs.remove(PrefKeys.cachedUser);
    } else {
      await prefs.setString(PrefKeys.cachedUser, jsonEncode(user.toCacheJson()));
    }
  }

  @override
  Future<AppUser?> build() async {
    final token = await _tokens.load();
    if (token == null || token.isEmpty) return null;
    try {
      final user = await _repo.me();
      await _cacheUser(user);
      return user;
    } on ApiException catch (e) {
      // The HTTP layer already tried a refresh; a 401 that survives it means the
      // session is really over.
      if (e.isUnauthorized) {
        await _tokens.clear();
        await _cacheUser(null);
        return null;
      }
      // Offline / 5xx / timeout: keep the session instead of looking signed out.
      final cached = _readCachedUser();
      if (cached != null) {
        Future.delayed(const Duration(seconds: 20), () {
          if (ref.mounted) refresh();
        });
      }
      return cached;
    }
  }

  /// [identifier] is an email or a Bangladeshi mobile number.
  Future<AppUser?> login(String identifier, String password) async {
    final result = await _repo.login(identifier: identifier.trim(), password: password);
    await _tokens.save(result.token, refreshToken: result.refreshToken);
    await _tokens.saveDevice(result.deviceToken);
    AppUser? user = result.user;
    try {
      user = await _repo.me();
    } catch (_) {}
    await _cacheUser(user);
    state = AsyncData(user);
    return user;
  }

  Future<void> refresh() async {
    if (_tokens.cached == null) return;
    try {
      final user = await _repo.me();
      await _cacheUser(user);
      state = AsyncData(user);
    } on ApiException catch (e) {
      if (e.isUnauthorized) await _clearLocal();
    }
  }

  /// Signs out on this device and, best effort, on the server.
  Future<void> logout() async {
    final refresh = _tokens.cachedRefresh;
    // while the session still works: this phone stops getting the shop's order alerts
    await ref.read(orderAlertsProvider).signOut();
    unawaited(_repo.logout(refresh));
    await _clearLocal();
  }

  /// Local-only sign-out (also used when the server already ended the session).
  Future<void> _clearLocal() async {
    await _tokens.clear();
    await _cacheUser(null);
    // Don't leave this person's contact details prefilled for the next user.
    await ref.read(prefsProvider).remove(PrefKeys.lastCheckout);
    ref.invalidate(lastCheckoutProvider);
    state = const AsyncData(null);
  }

  /// Deletes the account on the server (password re-checked there), then wipes
  /// everything this device kept for the person: tokens, cached user, checkout
  /// details, cart and saved items. Throws the server's message on failure
  /// (wrong password, shop / staff account) and leaves the session untouched.
  Future<void> deleteAccount(String password) async {
    await ref.read(safetyRepositoryProvider).deleteAccount(password);
    ref.read(cartProvider.notifier).clear();
    ref.read(wishlistProvider.notifier).clear();
    await _clearLocal();
  }

  /// Called when the HTTP layer says the session expired.
  Future<void> expireSession() => _clearLocal();
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);

/// Convenience: the current user (null while loading or signed out).
final currentUserProvider = Provider<AppUser?>((ref) => ref.watch(authControllerProvider).value);
final isSignedInProvider = Provider<bool>((ref) => ref.watch(currentUserProvider) != null);
