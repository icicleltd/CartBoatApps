import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/shop_visuals.dart';
import '../../../state/auth_controller.dart';
import '../../../state/shopping_mode.dart';

/// Shown to a shop owner whose shop is not approved yet (or was rejected / suspended):
/// the selling tools only work for approved shops, so there is nothing else to show.
class MerchantPendingScreen extends ConsumerStatefulWidget {
  const MerchantPendingScreen({super.key});

  @override
  ConsumerState<MerchantPendingScreen> createState() => _MerchantPendingScreenState();
}

class _MerchantPendingScreenState extends ConsumerState<MerchantPendingScreen> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await ref.read(authControllerProvider.notifier).refresh();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final user = ref.watch(currentUserProvider);
    final rejected = user?.shopStatus == 'rejected' || user?.shopStatus == 'suspended';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(Gap.page),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ShopAvatar(name: user?.shopName ?? user?.name ?? '', image: user?.shopLogo, size: 84),
                  const SizedBox(height: 20),
                  AppIcon(
                    rejected ? PhosphorIconsDuotone.warningCircle : PhosphorIconsDuotone.hourglass,
                    size: 34,
                    color: rejected ? p.danger : p.warning,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.tr(rejected ? 'm.home.rejectedTitle' : 'm.home.pendingTitle'),
                    textAlign: TextAlign.center,
                    style: context.text.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr(rejected ? 'm.home.rejectedBody' : 'm.home.pendingBody', {'shop': user?.shopName ?? ''}),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(color: p.muted),
                  ),
                  const SizedBox(height: 24),
                  PrimaryButton(
                    label: context.tr('m.home.pendingCheck'),
                    loading: _checking,
                    onPressed: _checking ? null : _check,
                  ),
                  const SizedBox(height: 10),
                  SecondaryButton(
                    label: context.tr('m.shop.browse'),
                    onPressed: () {
                      ref.read(shoppingModeProvider.notifier).set(true);
                      context.go(Paths.home);
                    },
                  ),
                  const SizedBox(height: 10),
                  SecondaryButton(
                    label: context.tr('acct.signout'),
                    onPressed: () => ref.read(authControllerProvider.notifier).logout(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
