import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bumped by the HTTP layer when the session could not be refreshed (the
/// refresh token was rejected). `CartBoatApp` listens, signs the user out
/// locally and sends them to the login screen with a "session expired" toast.
class SessionExpiredNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void fire() => state = state + 1;
}

final sessionExpiredProvider = NotifierProvider<SessionExpiredNotifier, int>(SessionExpiredNotifier.new);

/// Bumped each time the HTTP layer rotates the access token after a refresh.
/// The realtime socket authenticates once at connect time, so it listens to
/// this and reconnects with the new token instead of failing with an old one.
class TokenRefreshedNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void fire() => state = state + 1;
}

final tokenRefreshedProvider = NotifierProvider<TokenRefreshedNotifier, int>(TokenRefreshedNotifier.new);
