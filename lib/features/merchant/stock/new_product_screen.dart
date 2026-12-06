import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/product_form.dart';
import '../../../data/repositories/merchant_product_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/image_upload_button.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/merchant_providers.dart';
import 'category_picker_sheet.dart';
import 'stock_fields.dart';

/// Add a product: pictures, name, category, price and opening stock on one page.
class NewProductScreen extends ConsumerStatefulWidget {
  const NewProductScreen({super.key});

  @override
  ConsumerState<NewProductScreen> createState() => _NewProductScreenState();
}

class _NewProductScreenState extends ConsumerState<NewProductScreen> {
  final _name = TextEditingController();
  final _color = TextEditingController();
  final _size = TextEditingController();
  final _selling = TextEditingController();
  final _buying = TextEditingController();
  final _discount = TextEditingController();
  final _stock = TextEditingController(text: '0');
  final _lowAlert = TextEditingController(text: '5');
  final _description = TextEditingController();
  CategoryOption? _category;
  List<String> _photos = const [];
  bool _homepage = true;
  bool _preOwned = false;
  bool _saving = false;

  /// Errors only start to show after the first attempt to save.
  bool _tried = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _color,
      _size,
      _selling,
      _buying,
      _discount,
      _stock,
      _lowAlert,
      _description,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  NewProductDraft _draft() => NewProductDraft(
    name: _name.text,
    categoryId: _category?.id,
    categoryPath: _category?.fullPath ?? '',
    color: _color.text,
    size: _size.text,
    sellingPrice: double.tryParse(_selling.text.trim()),
    buyingPrice: double.tryParse(_buying.text.trim()),
    discountPercent: double.tryParse(_discount.text.trim()) ?? 0,
    stock: int.tryParse(_stock.text.trim()) ?? 0,
    lowStockAlert: int.tryParse(_lowAlert.text.trim()) ?? 5,
    description: _description.text,
    showOnHomepage: _homepage,
    preOwned: _preOwned,
    photos: _photos,
  );

  Map<ProductField, String> get _errors =>
      _tried ? _draft().validate() : const {};

  String? _err(ProductField f) {
    final key = _errors[f];
    return key == null ? null : context.tr(key);
  }

  Future<void> _submit() async {
    setState(() => _tried = true);
    final draft = _draft();
    if (draft.validate().isNotEmpty) {
      AppToast.error(context, context.tr('m.stock.err.fix'));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(merchantProductRepositoryProvider).createProduct(draft);
      if (!mounted) return;
      refreshInventory(ref.invalidate);
      AppToast.success(context, context.tr('m.stock.new.done'));
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.error(context, ApiException.from(e));
    }
  }

  Future<void> _chooseCategory() async {
    final picked = await pickCategory(context, selectedId: _category?.id);
    if (picked != null && mounted) setState(() => _category = picked);
  }

  Widget _section(String key) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(context.tr(key), style: context.text.titleMedium),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottom = MediaQuery.paddingOf(context).bottom;
    void refresh() => setState(() {});
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 120 + bottom),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Row(
              children: [
                CircleIconButton(
                  icon: PhosphorIconsBold.caretLeft,
                  tooltip: context.tr('a11y.back'),
                  onTap: () => context.pop(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.tr('m.stock.new.title'),
                    style: context.text.titleLarge,
                  ),
                ),
              ],
            ),
            _section('m.stock.photos'),
            PhotoStrip(
              urls: _photos,
              max: NewProductDraft.maxPhotos,
              onChanged: (v) => setState(() => _photos = v),
              errorText: _err(ProductField.photos),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('m.stock.photos.hint'),
              style: context.text.bodySmall?.copyWith(color: p.muted),
            ),
            _section('m.stock.new.basics'),
            TextField(
              controller: _name,
              onChanged: (_) => refresh(),
              textCapitalization: TextCapitalization.sentences,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: context.tr('m.stock.field.name'),
                counterText: '',
                errorText: _err(ProductField.name),
              ),
            ),
            const SizedBox(height: 12),
            Pressable(
              onTap: _chooseCategory,
              semanticLabel: context.tr('m.stock.field.category'),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: context.tr('m.stock.field.category'),
                  errorText: _err(ProductField.category),
                  suffixIcon: const AppIcon(
                    PhosphorIconsBold.caretRight,
                    size: 16,
                  ),
                ),
                child: Text(
                  _category?.fullPath ?? context.tr('m.stock.category.pick'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyLarge?.copyWith(
                    color: _category == null ? p.muted : p.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _color,
                    onChanged: (_) => refresh(),
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: context.tr('m.stock.field.color'),
                      helperText: context.tr('m.stock.field.colorHint'),
                      helperMaxLines: 2,
                      errorText: _err(ProductField.color),
                      errorMaxLines: 2,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _size,
                    onChanged: (_) => refresh(),
                    decoration: InputDecoration(
                      labelText: context.tr('m.stock.field.size'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              onChanged: (_) => refresh(),
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 5,
              maxLength: 5000,
              decoration: InputDecoration(
                labelText: context.tr('m.stock.field.description'),
                counterText: '',
                errorText: _err(ProductField.description),
              ),
            ),
            _section('m.stock.new.pricing'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: NumberField(
                    controller: _selling,
                    label: context.tr('m.stock.field.selling'),
                    decimal: true,
                    errorText: _err(ProductField.sellingPrice),
                    onChanged: refresh,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NumberField(
                    controller: _buying,
                    label: context.tr('m.stock.field.buying'),
                    decimal: true,
                    errorText: _err(ProductField.buyingPrice),
                    onChanged: refresh,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NumberField(
              controller: _discount,
              label: context.tr('m.stock.field.discountPercent'),
              decimal: true,
              errorText: _err(ProductField.discount),
              onChanged: refresh,
            ),
            _section('m.stock.new.stockSection'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: NumberField(
                    controller: _stock,
                    label: context.tr('m.stock.field.openingStock'),
                    errorText: _err(ProductField.stock),
                    onChanged: refresh,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NumberField(
                    controller: _lowAlert,
                    label: context.tr('m.stock.field.lowAlert'),
                    errorText: _err(ProductField.lowStock),
                    onChanged: refresh,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('m.stock.homepage')),
                      subtitle: Text(context.tr('m.stock.homepageHelp')),
                      value: _homepage,
                      onChanged: (v) => setState(() => _homepage = v),
                    ),
                    Divider(height: 1, color: p.line),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('m.stock.preOwned')),
                      value: _preOwned,
                      onChanged: (v) => setState(() => _preOwned = v),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 10 + bottom),
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(top: BorderSide(color: p.line)),
        ),
        child: PrimaryButton(
          label: context.tr('m.stock.new.publish'),
          loading: _saving,
          onPressed: _saving ? null : _submit,
        ),
      ),
    );
  }
}
