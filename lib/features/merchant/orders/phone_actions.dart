import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/launchers.dart';
import '../../../shared/widgets/toast.dart';

/// "Call" and "WhatsApp" buttons for a customer's phone. When no app can take the request
/// (no dialer, no WhatsApp and no browser) a short message says so instead of failing silently.
class PhoneActions extends ConsumerWidget {
  const PhoneActions({super.key, required this.phone});
  final String phone;

  Future<void> _run(BuildContext context, Future<bool> Function(PhoneLauncher) go, String failKey, WidgetRef ref) async {
    final ok = await go(ref.read(phoneLauncherProvider));
    if (!ok && context.mounted) AppToast.error(context, context.tr(failKey));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: context.tr('m.orders.call'),
          onPressed: () => _run(context, (l) => l.call(phone), 'm.orders.callFailed', ref),
          icon: AppIcon(PhosphorIconsRegular.phoneCall, color: p.primary, size: 20),
        ),
        IconButton(
          tooltip: context.tr('m.orders.whatsapp'),
          onPressed: () => _run(context, (l) => l.whatsApp(phone), 'm.orders.whatsappFailed', ref),
          icon: AppIcon(PhosphorIconsRegular.whatsappLogo, color: p.primary, size: 20),
        ),
      ],
    );
  }
}
