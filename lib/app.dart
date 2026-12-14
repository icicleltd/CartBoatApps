import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/strings.dart';
import 'core/network/session_events.dart';
import 'core/push/order_alerts.dart';
import 'core/realtime/socket_service.dart';
import 'core/router/app_router.dart';
import 'core/router/routes.dart';
import 'core/theme/app_theme.dart';
import 'shared/widgets/content_width.dart';
import 'shared/widgets/toast.dart';
import 'state/auth_controller.dart';
import 'state/preferences.dart';

class CartBoatApp extends ConsumerWidget {
  const CartBoatApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final mode = ref.watch(themeModeProvider);
    final lang = ref.watch(languageProvider);
    // Opens the realtime connection once the user is signed in (chat & support).
    ref.watch(socketServiceProvider);
    // Shop owners: a new online order rings the phone (registers it after sign-in).
    ref.watch(orderAlertsProvider);
    // The HTTP layer could not refresh the session: sign out once, explain why.
    ref.listen<int>(sessionExpiredProvider, (prev, next) async {
      await ref.read(authControllerProvider.notifier).expireSession();
      router.go(Paths.login);
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        AppToast.show(ctx, message: Strings.active.t('g.err.session_expired'), tone: ToastTone.error);
      }
    });
    return MaterialApp.router(
      title: 'CartBoat',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      themeAnimationDuration: const Duration(milliseconds: 360),
      themeAnimationCurve: Curves.easeOutCubic,
      scrollBehavior: const CartBoatScrollBehavior(),
      routerConfig: router,
      builder: (context, child) => StringsScope(
        strings: Strings(lang),
        child: AppFrame(background: Theme.of(context).scaffoldBackgroundColor, child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
