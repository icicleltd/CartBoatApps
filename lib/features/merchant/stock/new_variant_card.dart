import 'package:flutter/material.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/product_form.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/image_upload_button.dart';
import '../../../shared/widgets/pressable.dart';
import 'stock_fields.dart';
import 'vendor_picker_sheet.dart';

const _payKeys = {
  PayStatus.paid: 'm.stock.pay.paid',
  PayStatus.partial: 'm.stock.pay.partial',
  PayStatus.due: 'm.stock.pay.due',
};

/// What is being typed for one variant of a new product.
class NewVariantForm {
  NewVariantForm();

  /// "Add another variant": same prices and supplier, its own colour, size, photos and stock.
  NewVariantForm.like(NewVariantForm other)
    : preOwned = other.preOwned,
      online = other.online,
      vendor = other.vendor,
      payStatus = other.payStatus == PayStatus.partial ? PayStatus.paid : other.payStatus {
    selling.text = other.selling.text;
    buying.text = other.buying.text;
    discount.text = other.discount.text;
    lowAlert.text = other.lowAlert.text;
  }

  final key = UniqueKey();
  final color = TextEditingController();
  final size = TextEditingController();
  final selling = TextEditingController();
  final buying = TextEditingController();
  final discount = TextEditingController();
  final stock = TextEditingController(text: '0');

  /// Empty by default: the seller sets their own number, or leaves it for no alert.
  final lowAlert = TextEditingController();
  final amount = TextEditingController();
  List<String> photos = const [];
  bool preOwned = false;
  bool online = true;
  Vendor? vendor;
  PayStatus payStatus = PayStatus.paid;
  bool expanded = true;

  NewVariantDraft toDraft() => NewVariantDraft(
    color: color.text,
    size: size.text,
    photos: photos,
    preOwned: preOwned,
    listedOnline: online,
    sellingPrice: double.tryParse(selling.text.trim()),
    buyingPrice: double.tryParse(buying.text.trim()),
    discountPercent: double.tryParse(discount.text.trim()) ?? 0,
    stock: int.tryParse(stock.text.trim()) ?? 0,
    lowStockAlert: int.tryParse(lowAlert.text.trim()) ?? 0,
    vendorId: vendor?.id,
    payStatus: payStatus,
    partialAmount: double.tryParse(amount.text.trim()),
  );

  void dispose() {
    for (final c in [color, size, selling, buying, discount, stock, lowAlert, amount]) {
      c.dispose();
    }
  }
}

/// One variant on the new-product screen. Collapsing keeps the fields (and a running
/// photo upload) alive.
class NewVariantCard extends StatelessWidget {
  const NewVariantCard({
    super.key,
    required this.number,
    required this.form,
    required this.errors,
    required this.onChanged,
    this.onRemove,
  });

  final int number;
  final NewVariantForm form;

  /// l10n keys; empty until the first attempt to save.
  final Map<VariantField, String> errors;
  final VoidCallback onChanged;

  /// Null when this is the only variant.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final draft = form.toDraft();
    String? err(VariantField f) => errors[f] == null ? null : context.tr(errors[f]!);
    final summary = [
      draft.color.trim(),
      draft.size.trim(),
      if ((draft.sellingPrice ?? 0) > 0) money(draft.sellingPrice!),
    ].where((s) => s.isNotEmpty).join(' · ');

    Future<void> chooseVendor() async {
      final picked = await pickVendor(context, selectedId: form.vendor?.id);
      if (picked == null) return;
      form.vendor = picked;
      onChanged();
    }

    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Pressable(
                    scale: 0.99,
                    semanticLabel: context.tr('m.stock.new.variantN', {'n': '$number'}),
                    onTap: () {
                      form.expanded = !form.expanded;
                      onChanged();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          AppIcon(
                            form.expanded ? PhosphorIconsBold.caretDown : PhosphorIconsBold.caretRight,
                            size: 16,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.tr('m.stock.new.variantN', {'n': '$number'}), style: context.text.titleMedium),
                                if (summary.isNotEmpty)
                                  Text(
                                    summary,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(color: p.muted),
                                  ),
                                if (!form.expanded && errors.isNotEmpty)
                                  Text(context.tr('m.stock.err.fix'), style: context.text.bodySmall?.copyWith(color: p.danger)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: context.tr('m.stock.removeVariant.action'),
                    onPressed: onRemove,
                    icon: AppIcon(PhosphorIconsRegular.trash, color: p.danger, size: 20),
                  ),
              ],
            ),
            Visibility(
              visible: form.expanded,
              maintainState: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PhotoStrip(
                    urls: form.photos,
                    max: NewVariantDraft.maxPhotos,
                    errorText: err(VariantField.photos),
                    onChanged: (v) {
                      form.photos = v;
                      onChanged();
                    },
                  ),
                  const SizedBox(height: 4),
                  Text(context.tr('m.stock.photos.variantHint'), style: context.text.bodySmall?.copyWith(color: p.muted)),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: form.color,
                          onChanged: (_) => onChanged(),
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: context.tr('m.stock.field.color'),
                            helperText: context.tr('m.stock.field.colorHint'),
                            helperMaxLines: 2,
                            errorText: err(VariantField.color),
                            errorMaxLines: 3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: form.size,
                          onChanged: (_) => onChanged(),
                          decoration: InputDecoration(labelText: context.tr('m.stock.field.size')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(context.tr('m.stock.condition'), style: context.text.labelLarge),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final used in [false, true])
                        ChoiceChip(
                          label: Text(context.tr(used ? 'm.stock.condition.used' : 'm.stock.condition.new')),
                          selected: form.preOwned == used,
                          onSelected: (_) {
                            form.preOwned = used;
                            onChanged();
                          },
                        ),
                    ],
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('m.stock.homepage')),
                    subtitle: Text(context.tr('m.stock.homepageHelp')),
                    value: form.online,
                    onChanged: (v) {
                      form.online = v;
                      onChanged();
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: NumberField(
                          controller: form.selling,
                          label: context.tr('m.stock.field.selling'),
                          decimal: true,
                          errorText: err(VariantField.sellingPrice),
                          onChanged: onChanged,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: NumberField(
                          controller: form.buying,
                          label: context.tr('m.stock.field.buying'),
                          decimal: true,
                          errorText: err(VariantField.buyingPrice),
                          onChanged: onChanged,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  NumberField(
                    controller: form.discount,
                    label: context.tr('m.stock.field.discountPercent'),
                    decimal: true,
                    errorText: err(VariantField.discount),
                    onChanged: onChanged,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: NumberField(
                          controller: form.stock,
                          label: context.tr('m.stock.field.openingStock'),
                          errorText: err(VariantField.stock),
                          onChanged: onChanged,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: NumberField(
                          controller: form.lowAlert,
                          label: context.tr('m.stock.field.lowAlert'),
                          hintText: context.tr('m.stock.field.lowAlertHint'),
                          errorText: err(VariantField.lowStock),
                          onChanged: onChanged,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Pressable(
                    onTap: chooseVendor,
                    semanticLabel: context.tr('m.stock.supplier'),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: context.tr('m.stock.supplier'),
                        helperText: context.tr('m.stock.supplier.help'),
                        helperMaxLines: 2,
                        errorText: err(VariantField.vendor),
                        suffixIcon: const AppIcon(PhosphorIconsBold.caretRight, size: 16),
                      ),
                      child: Text(
                        form.vendor?.name ?? context.tr('m.stock.supplier.pick'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyLarge?.copyWith(color: form.vendor == null ? p.muted : p.ink),
                      ),
                    ),
                  ),
                  if (draft.stock > 0) ...[
                    const SizedBox(height: 12),
                    Text(context.tr('m.stock.pay'), style: context.text.labelLarge),
                    if (draft.totalCost > 0)
                      Text(
                        context.tr('m.stock.pay.total', {'amount': money(draft.totalCost)}),
                        style: context.text.bodySmall?.copyWith(color: p.muted),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final status in PayStatus.values)
                          ChoiceChip(
                            label: Text(context.tr(_payKeys[status]!)),
                            selected: form.payStatus == status,
                            onSelected: (_) {
                              form.payStatus = status;
                              onChanged();
                            },
                          ),
                      ],
                    ),
                    if (form.payStatus == PayStatus.partial) ...[
                      const SizedBox(height: 12),
                      NumberField(
                        controller: form.amount,
                        label: context.tr('m.stock.pay.amount'),
                        decimal: true,
                        errorText: err(VariantField.amount),
                        onChanged: onChanged,
                      ),
                    ],
                  ],
                  const SizedBox(height: 14),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
