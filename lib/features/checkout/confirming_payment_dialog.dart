import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';

/// What the person chose in the "Confirming your payment" dialog.
enum ConfirmChoice {
  /// Ask the server again.
  retry,

  /// Leave checkout for My orders (the cart is kept until the payment is confirmed).
  orders,
}

/// Shown when the server has not confirmed a gateway payment yet. It cannot be
/// dismissed by tapping outside or going back, so the person always picks: wait
/// and re-check, or go to My orders. It deliberately never says "not charged".
Future<ConfirmChoice> showConfirmingPaymentDialog(BuildContext context) async {
  final choice = await showDialog<ConfirmChoice>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(ctx.tr('pay.confirm.title')),
        content: Text(ctx.tr('pay.confirm.body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, ConfirmChoice.orders),
            child: Text(ctx.tr('pay.confirm.orders')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ConfirmChoice.retry),
            child: Text(ctx.tr('pay.confirm.retry')),
          ),
        ],
      ),
    ),
  );
  return choice ?? ConfirmChoice.orders;
}
