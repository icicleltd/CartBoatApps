import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/inventory.dart';
import '../../../data/models/product_form.dart';
import '../../../data/repositories/merchant_product_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/image_upload_button.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/merchant_providers.dart';
import '../../../state/stock_providers.dart';
import 'stock_fields.dart';

/// One product of the shop: pictures, name, visibility and every variant's stock and prices.
/// Nothing is sent until "Save changes"; only what moved is sent.
class ProductEditScreen extends ConsumerStatefulWidget {
  const ProductEditScreen({super.key, required this.productId});
  final String productId;

  @override
  ConsumerState<ProductEditScreen> createState() => _ProductEditScreenState();
}

/// The text fields of one variant card.
class _VarForm {
  _VarForm(
    this.original, {
    required String stock,
    required String buying,
    required String selling,
    String discount = '',
    String lowAlert = '',
    String color = '',
    String size = '',
  }) : stock = TextEditingController(text: stock),
       buying = TextEditingController(text: buying),
       selling = TextEditingController(text: selling),
       discount = TextEditingController(text: discount),
       lowAlert = TextEditingController(text: lowAlert),
       color = TextEditingController(text: color),
       size = TextEditingController(text: size),
       discountType = (original != null && original.discountValue > 0)
           ? original.discountType
           : null,
       image = original?.image,
       onSale = original?.isActive ?? true;

  factory _VarForm.of(InventoryVariant v) => _VarForm(
    v,
    stock: '${v.stock}',
    buying: fmtNum(v.buyingPrice),
    selling: fmtNum(v.sellingPrice),
    discount: v.discountValue > 0 ? fmtNum(v.discountValue) : '',
    lowAlert: '${v.lowStockAlert}',
  );

  final InventoryVariant? original;
  final TextEditingController stock,
      buying,
      selling,
      discount,
      lowAlert,
      color,
      size;
  String? discountType;
  String? image;

  /// "Selling this option".
  bool onSale;

  void dispose() {
    for (final c in [stock, buying, selling, discount, lowAlert, color, size]) {
      c.dispose();
    }
  }

  VariantDraft toDraft() {
    final value = double.tryParse(discount.text.trim()) ?? 0;
    return VariantDraft(
      original: original,
      attributes: original != null
          ? original!.attributes
          : [
              VariantAttribute(key: 'color', value: color.text.trim()),
              if (size.text.trim().isNotEmpty)
                VariantAttribute(key: 'size', value: size.text.trim()),
            ],
      stock: int.tryParse(stock.text.trim()) ?? 0,
      buyingPrice: double.tryParse(buying.text.trim()) ?? 0,
      sellingPrice: double.tryParse(selling.text.trim()) ?? 0,
      discountType: value > 0 ? (discountType ?? 'percentage') : null,
      discountValue: value,
      lowStockAlert: int.tryParse(lowAlert.text.trim()) ?? 0,
      image: image,
      isActive: onSale,
    );
  }
}

class _ProductEditScreenState extends ConsumerState<ProductEditScreen> {
  InventoryProduct? _product;
  final _name = TextEditingController();
  final _description = TextEditingController();
  bool _online = false;
  bool _active = true;
  List<String> _images = const [];
  final List<_VarForm> _vars = [];
  bool _saving = false;
  bool _togglingActive = false;
  bool _deleting = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    for (final v in _vars) {
      v.dispose();
    }
    super.dispose();
  }

  void _load(InventoryProduct p) {
    _product = p;
    _name.text = p.name;
    _description.text = p.description ?? '';
    _online = p.listedOnline;
    _active = p.isActive;
    _images = p.images;
    _vars
      ..clear()
      ..addAll(p.variants.map(_VarForm.of));
  }

  ProductEditDraft _draft() => ProductEditDraft(
    name: _name.text,
    description: _description.text,
    listedOnline: _online,
    variants: [for (final v in _vars) v.toDraft()],
    images: _images,
  );

  bool get _dirty {
    final p = _product;
    if (p == null) return false;
    final d = _draft();
    return d.kindFor(p) != SaveKind.none || d.imagesChanged(p);
  }

  Future<bool> _confirm({
    required String heading,
    required String body,
    required String action,
    bool danger = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr(heading)),
        content: Text(ctx.tr(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('m.stock.cancel')),
          ),
          FilledButton(
            style: danger
                ? FilledButton.styleFrom(backgroundColor: ctx.palette.danger)
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr(action)),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _toggleActive(bool value) async {
    final p = _product!;
    if (!value &&
        !await _confirm(
          heading: 'm.stock.hide.title',
          body: 'm.stock.hide.body',
          action: 'm.stock.hide.action',
          danger: true,
        )) {
      return;
    }
    setState(() => _togglingActive = true);
    try {
      await ref.read(merchantProductRepositoryProvider).setActive(p, value);
      if (!mounted) return;
      refreshInventory(ref.invalidate);
      setState(() {
        _active = value;
        for (final f in _vars) {
          if (f.original != null) f.onSale = value;
        }
        _product = p.copyWith(variants: [for (final v in p.variants) v.copyWith(isActive: value)]);
      });
      AppToast.success(
        context,
        context.tr(value ? 'm.stock.shown.done' : 'm.stock.hidden.done'),
      );
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    } finally {
      if (mounted) setState(() => _togglingActive = false);
    }
  }

  Future<void> _delete() async {
    final p = _product!;
    if (!await _confirm(
      heading: 'm.stock.delete.title',
      body: 'm.stock.delete.body',
      action: 'm.stock.delete.action',
      danger: true,
    )) {
      return;
    }
    setState(() => _deleting = true);
    try {
      await ref.read(merchantProductRepositoryProvider).deleteProduct(p.id);
      if (!mounted) return;
      refreshInventory(ref.invalidate);
      AppToast.success(context, context.tr('m.stock.delete.done'));
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      final err = ApiException.from(e);
      // sold or bought before: the record must stay, so it can only be hidden
      AppToast.error(
        context,
        err.statusCode == 409 ? context.tr('m.stock.delete.hasHistory') : err,
      );
    }
  }

  /// Only for an option added here and not saved yet.
  Future<void> _removeVariant(int i) async {
    if (!await _confirm(
      heading: 'm.stock.removeVariant.title',
      body: 'm.stock.removeVariant.body',
      action: 'm.stock.removeVariant.action',
      danger: true,
    )) {
      return;
    }
    setState(() => _vars.removeAt(i).dispose());
  }

  void _addVariant() {
    final first = _vars.isNotEmpty ? _vars.first.toDraft() : null;
    setState(() {
      final f = _VarForm(
        null,
        stock: '0',
        buying: first == null ? '' : fmtNum(first.buyingPrice),
        selling: first == null ? '' : fmtNum(first.sellingPrice),
      );
      // its own photo is picked on the card; without one the product cover is used on save
      _vars.add(f);
    });
  }

  Future<void> _save() async {
    final p = _product!;
    final d = _draft();
    final error = d.validate();
    if (error != null) {
      AppToast.error(context, context.tr(error));
      return;
    }
    if (d.missingPhoto(p)) {
      AppToast.error(context, context.tr('m.stock.err.photos'));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(merchantProductRepositoryProvider).saveProduct(p, d);
      if (!mounted) return;
      refreshInventory(ref.invalidate);
      AppToast.success(context, context.tr('m.stock.savedChanges'));
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final err = ApiException.from(e);
      AppToast.error(context, err);
      // someone else (or a sale) changed the same numbers: reload so the next save is accurate
      if (err.statusCode == 409) refreshInventory(ref.invalidate);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final async = ref.watch(stockProductProvider(widget.productId));
    return async.when(
      skipLoadingOnReload: true,
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(
          error: e,
          onRetry: () => ref.invalidate(stockProductProvider(widget.productId)),
        ),
      ),
      data: (product) {
        if (product == null) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              icon: PhosphorIconsDuotone.package,
              title: context.tr('m.stock.notFound'),
              message: context.tr('m.stock.notFoundBody'),
              actionLabel: context.tr('m.stock.back'),
              onAction: () =>
                  context.canPop() ? context.pop() : context.go(Paths.home),
            ),
          );
        }
        if (_product == null) _load(product);
        return _buildForm(context, p, _product!);
      },
    );
  }

  Widget _buildForm(
    BuildContext context,
    AppPalette p,
    InventoryProduct product,
  ) {
    final dirty = _dirty;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return PopScope(
      canPop: !dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirm(
          heading: 'm.stock.discard.title',
          body: 'm.stock.discard.body',
          action: 'm.stock.discard.action',
          danger: true,
        );
        if (leave && context.mounted) context.pop();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 120 + bottom),
            children: [
              Row(
                children: [
                  CircleIconButton(
                    icon: PhosphorIconsBold.caretLeft,
                    tooltip: context.tr('a11y.back'),
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.tr('m.stock.edit.title'),
                      style: context.text.titleLarge,
                    ),
                  ),
                  if (_deleting)
                    const SizedBox(
                      width: 42,
                      height: 42,
                      child: Padding(
                        padding: EdgeInsets.all(11),
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    )
                  else
                    CircleIconButton(
                      icon: PhosphorIconsRegular.trash,
                      color: p.danger,
                      tooltip: context.tr('m.stock.delete.action'),
                      onTap: _saving ? null : _delete,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                [
                  if (product.category != null) product.category!.name,
                  context.tr('m.stock.sku', {'sku': product.sku}),
                ].join(' · '),
                style: context.text.bodySmall?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 12),
              PhotoStrip(
                urls: _images,
                max: 8,
                onChanged: (v) => setState(() => _images = v),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _name,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.sentences,
                maxLength: 200,
                decoration: InputDecoration(
                  labelText: context.tr('m.stock.field.name'),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                onChanged: (_) => setState(() {}),
                textCapitalization: TextCapitalization.sentences,
                minLines: 2,
                maxLines: 5,
                maxLength: 5000,
                decoration: InputDecoration(
                  labelText: context.tr('m.stock.field.description'),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 14),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.tr('m.stock.visible')),
                        subtitle: Text(context.tr('m.stock.visibleHelp')),
                        value: _active,
                        onChanged: _togglingActive ? null : _toggleActive,
                      ),
                      Divider(height: 1, color: p.line),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.tr('m.stock.homepage')),
                        subtitle: Text(context.tr('m.stock.homepageHelp')),
                        value: _online,
                        onChanged: (v) => setState(() => _online = v),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                context.tr('m.stock.variants.title'),
                style: context.text.titleMedium,
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < _vars.length; i++) ...[
                _VariantCard(
                  key: ObjectKey(_vars[i]),
                  form: _vars[i],
                  index: i,
                  canRemove: _vars[i].original == null && _vars.length > 1,
                  canSwitch: _vars[i].original != null && _vars.length > 1,
                  onChanged: () => setState(() {}),
                  onRemove: () => _removeVariant(i),
                ),
                const SizedBox(height: 12),
              ],
              SecondaryButton(
                label: context.tr('m.stock.variant.add'),
                icon: PhosphorIconsBold.plus,
                onPressed: _addVariant,
              ),
            ],
          ),
        ),
        bottomNavigationBar: AnimatedSize(
          duration: Motion.medium,
          curve: Motion.emphasized,
          child: dirty
              ? Container(
                  padding: EdgeInsets.fromLTRB(
                    Gap.page,
                    10,
                    Gap.page,
                    10 + bottom,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    border: Border(top: BorderSide(color: p.line)),
                  ),
                  child: PrimaryButton(
                    label: context.tr('m.stock.saveChanges'),
                    loading: _saving,
                    onPressed: _save,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ),
    );
  }
}

class _VariantCard extends StatelessWidget {
  const _VariantCard({
    super.key,
    required this.form,
    required this.index,
    required this.canRemove,
    required this.canSwitch,
    required this.onChanged,
    required this.onRemove,
  });

  final _VarForm form;
  final int index;
  final bool canRemove;
  final bool canSwitch;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = form.toDraft();
    final original = form.original;
    final title = original == null
        ? context.tr('m.stock.variant.new')
        : (original.label.isEmpty
              ? context.tr('m.stock.variant.default')
              : original.label);
    final profitColor = d.profit >= 0 ? p.success : p.danger;
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
              ),
              if (original != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Pill(
                    original.isOut
                        ? context.tr('m.stock.pill.out')
                        : original.isLow
                        ? context.tr('m.stock.pill.low', {'n': original.stock})
                        : context.tr('m.stock.pill.in', {'n': original.stock}),
                    color: original.isOut
                        ? p.danger
                        : (original.isLow ? p.warning : p.success),
                    dense: true,
                  ),
                ),
              ],
              if (canRemove)
                IconButton(
                  tooltip: context.tr('m.stock.removeVariant.action'),
                  onPressed: onRemove,
                  icon: AppIcon(
                    PhosphorIconsRegular.trash,
                    size: 20,
                    color: p.danger,
                  ),
                ),
            ],
          ),
          if (original != null)
            Text(
              context.tr('m.stock.sku', {'sku': original.sku}),
              style: context.text.bodySmall?.copyWith(color: p.muted),
            ),
          if (canSwitch)
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(context.tr('m.stock.variant.selling')),
                value: form.onSale,
                onChanged: (v) {
                  form.onSale = v;
                  onChanged();
                },
              ),
            ),
          const SizedBox(height: 12),
          if (original == null) ...[
            PhotoStrip(
              urls: [?form.image],
              max: 1,
              onChanged: (v) {
                form.image = v.isEmpty ? null : v.first;
                onChanged();
              },
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('m.stock.photos.newVariantHint'),
              style: context.text.bodySmall?.copyWith(color: p.muted),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: form.color,
                    onChanged: (_) => onChanged(),
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: context.tr('m.stock.field.color'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: form.size,
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                      labelText: context.tr('m.stock.field.size'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: NumberField(
                  controller: form.stock,
                  label: context.tr('m.stock.field.stock'),
                  onChanged: onChanged,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NumberField(
                  controller: form.lowAlert,
                  label: context.tr('m.stock.field.lowAlert'),
                  hintText: context.tr('m.stock.field.lowAlertHint'),
                  onChanged: onChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: NumberField(
                  controller: form.buying,
                  label: context.tr('m.stock.field.buying'),
                  decimal: true,
                  onChanged: onChanged,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NumberField(
                  controller: form.selling,
                  label: context.tr('m.stock.field.selling'),
                  decimal: true,
                  onChanged: onChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  key: ValueKey('${form.hashCode}-${form.discountType}'),
                  initialValue: form.discountType,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.tr('m.stock.field.discount'),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(context.tr('m.stock.discount.none')),
                    ),
                    DropdownMenuItem(
                      value: 'percentage',
                      child: Text(context.tr('m.stock.discount.percent')),
                    ),
                    DropdownMenuItem(
                      value: 'flat',
                      child: Text(context.tr('m.stock.discount.flat')),
                    ),
                  ],
                  onChanged: (v) {
                    form.discountType = v;
                    if (v == null) form.discount.clear();
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NumberField(
                  controller: form.discount,
                  label: context.tr('m.stock.field.discountValue'),
                  decimal: true,
                  enabled: form.discountType != null,
                  onChanged: onChanged,
                ),
              ),
            ],
          ),
          if (d.sellingPrice > 0) ...[
            const SizedBox(height: 10),
            Text(
              d.profit >= 0
                  ? context.tr('m.stock.profit', {
                      'profit': money(d.profit),
                      'margin': d.marginPercent.toStringAsFixed(0),
                    })
                  : context.tr('m.stock.loss', {
                      'profit': money(d.profit.abs()),
                    }),
              style: context.text.bodySmall?.copyWith(
                color: profitColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
