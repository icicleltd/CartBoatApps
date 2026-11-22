import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/realtime/socket_service.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'state/preferences.dart';

class CartBoatApp extends ConsumerWidget {
  const CartBoatApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final mode = ref.watch(themeModeProvider);
    // Opens the realtime connection once the user is signed in (chat & support).
    ref.watch(socketServiceProvider);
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
    );
  }
}
