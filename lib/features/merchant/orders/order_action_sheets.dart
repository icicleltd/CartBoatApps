import 'package:flutter/material.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/seller_order.dart';
import '../../../shared/widgets/common.dart';

/// Asks for the courier and tracking number before a package is marked shipped.
/// Returns null when dismissed.
Future<ShipDetails?> showShipSheet(BuildContext context) {
  return showModalBottomSheet<ShipDetails>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => const ShipSheet(),
  );
}

class ShipSheet extends StatefulWidget {
  const ShipSheet({super.key});

  @override
  State<ShipSheet> createState() => _ShipSheetState();
}

class _ShipSheetState extends State<ShipSheet> {
  final _courier = TextEditingController();
  final _tracking = TextEditingController();
  String? _errorKey;

  @override
  void dispose() {
    _courier.dispose();
    _tracking.dispose();
    super.dispose();
  }

  void _submit() {
    final details = ShipDetails(courierName: _courier.text, trackingNumber: _tracking.text);
    final error = details.error;
    if (error != null) {
      setState(() => _errorKey = error);
      return;
    }
    Navigator.of(context).pop(details);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, MediaQuery.viewInsetsOf(context).bottom + Gap.page),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('m.orders.ship.sheetTitle'), style: context.text.titleLarge),
            const SizedBox(height: 6),
            Text(context.tr('m.orders.ship.sheetBody'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
            const SizedBox(height: 16),
            TextField(
              controller: _courier,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: context.tr('m.orders.ship.courierField')),
              onChanged: (_) => setState(() => _errorKey = null),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tracking,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.tr('m.orders.ship.trackingField'),
                errorText: _errorKey == null ? null : context.tr(_errorKey!),
              ),
              onChanged: (_) => setState(() => _errorKey = null),
            ),
            const SizedBox(height: 20),
            PrimaryButton(label: context.tr('m.orders.action.ship'), onPressed: _submit),
          ],
        ),
      ),
    );
  }
}

/// "Cancel this order?" with an optional reason. Returns the reason (maybe empty) when the
/// shop confirms, null when it keeps the order.
Future<String?> showCancelSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => const CancelSheet(),
  );
}

class CancelSheet extends StatefulWidget {
  const CancelSheet({super.key});

  @override
  State<CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<CancelSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, MediaQuery.viewInsetsOf(context).bottom + Gap.page),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('m.orders.cancel.title'), style: context.text.titleLarge),
            const SizedBox(height: 6),
            Text(context.tr('m.orders.cancel.body'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
            const SizedBox(height: 16),
            TextField(
              controller: _reason,
              maxLength: 300,
              maxLines: 2,
              decoration: InputDecoration(labelText: context.tr('m.orders.cancel.reason')),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: context.tr('m.orders.cancel.confirm'),
              color: p.danger,
              onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
            ),
            const SizedBox(height: 10),
            SecondaryButton(label: context.tr('m.orders.cancel.keep'), onPressed: () => Navigator.of(context).pop()),
          ],
        ),
      ),
    );
  }
}

/// "Mark as delivered?" confirmation.
Future<bool> confirmDelivered(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('m.orders.deliver.title')),
      content: Text(context.tr('m.orders.deliver.body')),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(context.tr('m.orders.notNow'))),
        TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(context.tr('m.orders.deliver.confirm'))),
      ],
    ),
  );
  return ok ?? false;
}

/// "Mark as returned?" with the choice to put the goods back in stock.
/// Returns whether to restock, or null when cancelled.
Future<bool?> askReturned(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (_) => const _ReturnedDialog(),
  );
}

class _ReturnedDialog extends StatefulWidget {
  const _ReturnedDialog();

  @override
  State<_ReturnedDialog> createState() => _ReturnedDialogState();
}

class _ReturnedDialogState extends State<_ReturnedDialog> {
  bool _restock = true;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('m.orders.return.title')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('m.orders.return.body')),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _restock,
              onChanged: (v) => setState(() => _restock = v ?? false),
              title: Text(context.tr('m.orders.return.restock')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('m.orders.notNow'))),
        TextButton(onPressed: () => Navigator.of(context).pop(_restock), child: Text(context.tr('m.orders.return.confirm'))),
      ],
    );
  }
}
