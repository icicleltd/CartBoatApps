import '../../core/l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/user.dart';

class LoginResult {
  const LoginResult(this.user, this.token, {this.refreshToken, this.deviceToken});
  final AppUser? user;
  final String token;

  /// Returned in the body for mobile clients (`X-Client: mobile`).
  final String? refreshToken;

  /// Server-issued id of this device (mobile only); sent back as `X-Device-Id`.
  final String? deviceToken;
}

/// Returned by signup/resend: tells the OTP screen where the code went.
class SignupChallenge {
  const SignupChallenge({required this.identifier, required this.channel, this.resendAfterSeconds = 60, this.password});
  final String identifier;

  /// Kept in memory only, so the OTP screen can sign the person in right after
  /// verification. Never written to storage or logs.
  final String? password;

  SignupChallenge withPassword(String value) => SignupChallenge(
    identifier: identifier,
    channel: channel,
    resendAfterSeconds: resendAfterSeconds,
    password: value,
  );

  /// `sms` or `email`.
  final String channel;
  final int resendAfterSeconds;

  bool get viaSms => channel == 'sms';
}

class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  Future<LoginResult> login({required String identifier, required String password}) async {
    final res = await _api.post('/auth/login', body: {'identifier': identifier, 'password': password});
    final data = asJson(res['data']);
    final token = str(pick(data, ['accessToken', 'token', 'access_token']));
    if (token.isEmpty) throw ApiException(Strings.active.t('g.err.signin_failed'));
    final userJson = asJson(data['user']);
    return LoginResult(
      userJson.isEmpty ? null : AppUser.fromJson(userJson),
      token,
      refreshToken: strOrNull(data['refreshToken']),
      deviceToken: strOrNull(data['deviceToken']),
    );
  }

  /// Best effort: invalidates the server-side session. Never throws.
  Future<void> logout(String? refreshToken) async {
    try {
      await _api.post('/auth/logout', body: {'refreshToken': ?refreshToken});
    } catch (_) {}
  }

  Future<AppUser> me() async {
    final res = await _api.get('/auth/me');
    return AppUser.fromJson(asJson(res['data']));
  }

  SignupChallenge _challenge(Json res, String fallbackIdentifier) {
    final data = asJson(res['data']);
    return SignupChallenge(
      identifier: str(data['identifier'], fallbackIdentifier),
      channel: str(data['channel'], 'sms'),
      resendAfterSeconds: intOf(data['resendAfterSeconds'], 60),
    );
  }

  /// Step 1 of customer signup: creates the pending account and sends an OTP.
  Future<SignupChallenge> signup({
    required String name,
    required String identifier,
    required String password,
    String? referralCode,
  }) async {
    final res = await _api.post(
      '/auth/signup',
      body: {
        'name': name,
        'identifier': identifier,
        'password': password,
        if (referralCode != null && referralCode.trim().isNotEmpty) 'referralCode': referralCode.trim().toUpperCase(),
      },
    );
    return _challenge(res, identifier);
  }

  /// Step 2: confirms the OTP. The account can log in afterwards.
  Future<void> verifySignup({required String identifier, required String code}) async {
    await _api.post('/auth/signup/verify', body: {'identifier': identifier, 'code': code});
  }

  Future<SignupChallenge> resendSignup(String identifier) async {
    final res = await _api.post('/auth/signup/resend', body: {'identifier': identifier});
    return _challenge(res, identifier);
  }

  /// Password recovery step 1. The server answers the same way whether or not the
  /// account exists, so this only tells us the code was *requested*.
  Future<void> forgotPassword(String identifier) async {
    await _api.post('/auth/forgot-password', body: {'identifier': identifier});
  }

  /// Password recovery step 2: the OTP plus the new password. Every device is
  /// signed out by the server afterwards.
  Future<void> resetPassword({required String identifier, required String code, required String newPassword}) async {
    await _api.post('/auth/reset-password', body: {'identifier': identifier, 'code': code, 'newPassword': newPassword});
  }

  Future<String> becomeSeller({
    required String name,
    required String email,
    required String phone,
    required String shopName,
    required String password,
  }) async {
    // The verification code is sent to this number by SMS. The server accepts 01XXXXXXXXX or
    // +8801XXXXXXXXX, so spaces/dashes are dropped and a bare 8801... gets its "+".
    var clean = phone.replaceAll(RegExp(r'[\s-]'), '');
    if (clean.startsWith('8801')) clean = '+$clean';
    final res = await _api.post(
      '/auth/be-seller',
      body: {'name': name, 'email': email, 'phone': clean, 'shopName': shopName, 'password': password},
    );
    return str(res['message'], Strings.active.t('g.otp.sent_sms'));
  }

  /// Returns the shop's status after verification: `pending` (an admin still has
  /// to approve it) or `approved` (it can sign in right away).
  Future<String> verifySellerOtp({required String email, required String otp}) async {
    final res = await _api.post('/auth/be-seller-otp', body: {'email': email, 'otp': otp});
    final data = res['data'];
    final status = data is Map ? str(data['status']) : '';
    return status.isEmpty ? 'pending' : status.toLowerCase();
  }

  Future<String> resendOtp(String email) async {
    final res = await _api.post('/auth/resend-otp', body: {'email': email});
    return str(res['message'], Strings.active.t('g.otp.new_code'));
  }
}

final authRepositoryProvider = Provider((ref) => AuthRepository(ref.watch(apiClientProvider)));
