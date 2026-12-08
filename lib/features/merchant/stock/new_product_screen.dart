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
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/merchant_providers.dart';
import 'category_picker_sheet.dart';
import 'new_variant_card.dart';

String _tagKey(String tag) => 'm.stock.tag.$tag';

/// Add a product: what is common to it once, then one card per variant (its photos,
/// colour, size, price, stock and supplier).
class NewProductScreen extends ConsumerStatefulWidget {
  const NewProductScreen({super.key});

  @override
  ConsumerState<NewProductScreen> createState() => _NewProductScreenState();
}

class _NewProductScreenState extends ConsumerState<NewProductScreen> {
  final _name = TextEditingController();
  final _brand = TextEditingController();
  final _description = TextEditingController();
  final _specifications = TextEditingController();
  CategoryOption? _category;
  List<String> _tags = const [];
  final List<NewVariantForm> _variants = [NewVariantForm()];
  bool _saving = false;

  /// Set when an attempt made the product but not all variants: only the rest are left.
  String? _productId;

  /// Errors only start to show after the first attempt to save.
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    _preselectOnlySupplier();
  }

  /// A shop with exactly one supplier does not need to choose it.
  Future<void> _preselectOnlySupplier() async {
    try {
      final vendors = await ref.read(merchantProductRepositoryProvider).vendors();
      if (!mounted || vendors.length != 1) return;
      setState(() {
        for (final v in _variants) {
          v.vendor ??= vendors.single;
        }
      });
    } catch (_) {
      // the picker shows the error when the merchant opens it
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _brand, _description, _specifications]) {
      c.dispose();
    }
    for (final v in _variants) {
      v.dispose();
    }
    super.dispose();
  }

  NewProductDraft _draft() => NewProductDraft(
    name: _name.text,
    categoryId: _category?.id,
    categoryPath: _category?.fullPath ?? '',
    brand: _brand.text,
    description: _description.text,
    specifications: _specifications.text,
    tags: _tags,
    variants: [for (final v in _variants) v.toDraft()],
  );

  NewProductErrors _check() => _draft().validate(productCreated: _productId != null);

  Future<void> _submit() async {
    setState(() => _tried = true);
    final errors = _check();
    if (!errors.isEmpty) {
      setState(() {
        for (var i = 0; i < _variants.length; i++) {
          if (errors.variants[i].isNotEmpty) _variants[i].expanded = true;
        }
      });
      AppToast.error(context, context.tr('m.stock.err.fix'));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(merchantProductRepositoryProvider).createProduct(_draft(), productId: _productId);
      if (!mounted) return;
      refreshInventory(ref.invalidate);
      AppToast.success(context, context.tr('m.stock.new.done'));
      context.pop();
    } on PartialProductException catch (e) {
      if (!mounted) return;
      refreshInventory(ref.invalidate);
      final done = _variants.sublist(0, e.saved);
      setState(() {
        _saving = false;
        _productId = e.productId;
        _variants.removeRange(0, e.saved);
        _variants.first.expanded = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final v in done) {
          v.dispose();
        }
      });
      AppToast.error(context, context.tr('m.stock.new.partial', {'n': '${e.saved}', 'error': e.cause.message}));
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

  Future<void> _chooseTags() async {
    final picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _TagSheet(selected: _tags),
    );
    if (picked != null && mounted) setState(() => _tags = picked);
  }

  void _addVariant() => setState(() {
    for (final v in _variants) {
      v.expanded = false;
    }
    _variants.add(NewVariantForm.like(_variants.last));
  });

  Future<void> _removeVariant(NewVariantForm form) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('m.stock.removeVariant.title')),
        content: Text(ctx.tr('m.stock.removeVariant.body')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('m.stock.cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('m.stock.removeVariant.action'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _variants.remove(form));
    WidgetsBinding.instance.addPostFrameCallback((_) => form.dispose());
  }

  Widget _section(String key) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(context.tr(key), style: context.text.titleMedium),
  );

  Widget _picker({
    required String label,
    required String value,
    required bool empty,
    required VoidCallback onTap,
    String? errorText,
  }) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          errorText: errorText,
          suffixIcon: const AppIcon(PhosphorIconsBold.caretRight, size: 16),
        ),
        child: Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodyLarge?.copyWith(color: empty ? p.muted : p.ink),
        ),
      ),
    );
  }

  Widget _productFields(NewProductErrors? errors) {
    String? err(ProductField f) {
      final key = errors?.product[f];
      return key == null ? null : context.tr(key);
    }

    void refresh() => setState(() {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          onChanged: (_) => refresh(),
          textCapitalization: TextCapitalization.sentences,
          maxLength: 200,
          decoration: InputDecoration(
            labelText: context.tr('m.stock.field.name'),
            counterText: '',
            errorText: err(ProductField.name),
          ),
        ),
        const SizedBox(height: 12),
        _picker(
          label: context.tr('m.stock.field.category'),
          value: _category?.fullPath ?? context.tr('m.stock.category.pick'),
          empty: _category == null,
          errorText: err(ProductField.category),
          onTap: _chooseCategory,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _brand,
          textCapitalization: TextCapitalization.words,
          maxLength: 100,
          decoration: InputDecoration(labelText: context.tr('m.stock.field.brand'), counterText: ''),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          textCapitalization: TextCapitalization.sentences,
          minLines: 2,
          maxLines: 5,
          maxLength: 5000,
          decoration: InputDecoration(
            labelText: context.tr('m.stock.field.description'),
            counterText: '',
            errorText: err(ProductField.description),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _specifications,
          textCapitalization: TextCapitalization.sentences,
          minLines: 2,
          maxLines: 5,
          maxLength: 5000,
          decoration: InputDecoration(
            labelText: context.tr('m.stock.field.specs'),
            hintText: context.tr('m.stock.field.specsHint'),
            counterText: '',
            errorText: err(ProductField.specifications),
          ),
        ),
        const SizedBox(height: 12),
        _picker(
          label: context.tr('m.stock.tags'),
          value: _tags.isEmpty
              ? context.tr('m.stock.tags.pick')
              : _tags.map((t) => context.tr(_tagKey(t))).join(', '),
          empty: _tags.isEmpty,
          errorText: err(ProductField.tags),
          onTap: _chooseTags,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final errors = _tried ? _check() : null;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        // not a lazy list: a card scrolled away must keep its running photo upload
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 120 + bottom),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleIconButton(
                    icon: PhosphorIconsBold.caretLeft,
                    tooltip: context.tr('a11y.back'),
                    onTap: () => context.pop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(context.tr('m.stock.new.title'), style: context.text.titleLarge)),
                ],
              ),
              if (_productId == null) ...[
                _section('m.stock.new.info'),
                _productFields(errors),
              ] else ...[
                const SizedBox(height: 18),
                Text(context.tr('m.stock.new.locked'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
              ],
              _section('m.stock.variants.title'),
              Text(context.tr('m.stock.new.variantsHint'), style: context.text.bodySmall?.copyWith(color: p.muted)),
              const SizedBox(height: 10),
              for (var i = 0; i < _variants.length; i++) ...[
                NewVariantCard(
                  key: _variants[i].key,
                  number: i + 1,
                  form: _variants[i],
                  errors: errors?.variants[i] ?? const {},
                  onChanged: () => setState(() {}),
                  onRemove: _variants.length > 1 ? () => _removeVariant(_variants[i]) : null,
                ),
                const SizedBox(height: 12),
              ],
              if (_variants.length < NewProductDraft.maxVariants)
                OutlinedButton.icon(
                  onPressed: _saving ? null : _addVariant,
                  icon: const AppIcon(PhosphorIconsBold.plus, size: 18),
                  label: Text(context.tr('m.stock.new.another')),
                ),
            ],
          ),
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

/// Pick up to ten of the tags the API knows.
class _TagSheet extends StatefulWidget {
  const _TagSheet({required this.selected});
  final List<String> selected;

  @override
  State<_TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends State<_TagSheet> {
  late final Set<String> _picked = {...widget.selected};

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('m.stock.tags.pick'), style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(context.tr('m.stock.tags.limit'), style: context.text.bodySmall?.copyWith(color: p.muted)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final tag in kProductTags)
                  FilterChip(
                    label: Text(context.tr(_tagKey(tag))),
                    selected: _picked.contains(tag),
                    onSelected: _picked.contains(tag) || _picked.length < NewProductDraft.maxTags
                        ? (on) => setState(() => on ? _picked.add(tag) : _picked.remove(tag))
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: context.tr('m.stock.tags.done'),
              onPressed: () => Navigator.pop(context, [
                for (final tag in kProductTags)
                  if (_picked.contains(tag)) tag,
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
