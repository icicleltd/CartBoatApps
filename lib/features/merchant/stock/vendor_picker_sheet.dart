import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/product_form.dart';
import '../../../data/repositories/merchant_product_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/stock_providers.dart';

/// Opens the supplier picker; null when dismissed.
Future<Vendor?> pickVendor(BuildContext context, {String? selectedId}) {
  return showModalBottomSheet<Vendor>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => VendorPickerSheet(selectedId: selectedId),
  );
}

/// The shop's suppliers, searchable, with a way to add one on the spot.
class VendorPickerSheet extends ConsumerStatefulWidget {
  const VendorPickerSheet({super.key, this.selectedId});
  final String? selectedId;

  @override
  ConsumerState<VendorPickerSheet> createState() => _VendorPickerSheetState();
}

class _VendorPickerSheetState extends ConsumerState<VendorPickerSheet> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _adding = false;
  bool _saving = false;

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _create(String name, String phone) async {
    if (name.trim().length < 2) {
      AppToast.error(context, context.tr('m.stock.supplier.nameShort'));
      return;
    }
    setState(() => _saving = true);
    try {
      final created = await ref.read(merchantProductRepositoryProvider).createVendor(name, phone: phone);
      if (!mounted) return;
      ref.invalidate(vendorsProvider);
      Navigator.pop(context, created);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.error(context, ApiException.from(e));
    }
  }

  Widget _form() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
    children: [
      TextField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: context.tr('m.stock.supplier.name')),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(labelText: context.tr('m.stock.supplier.phone')),
      ),
      const SizedBox(height: 16),
      PrimaryButton(
        label: context.tr('m.stock.save'),
        loading: _saving,
        onPressed: _saving ? null : () => _create(_name.text, _phone.text),
      ),
      TextButton(
        onPressed: () => setState(() => _adding = false),
        child: Text(context.tr('m.stock.cancel')),
      ),
    ],
  );

  Widget _list(List<Vendor> all) {
    final p = context.palette;
    final needle = _search.text.trim().toLowerCase();
    final list = needle.isEmpty ? all : all.where((v) => v.name.toLowerCase().contains(needle)).toList();
    return ListView(
      children: [
        for (final v in list)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text(v.name),
            trailing: v.id == widget.selectedId ? AppIcon(PhosphorIconsFill.checkCircle, color: p.primary) : null,
            onTap: () => Navigator.pop(context, v),
          ),
        if (all.isEmpty)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            enabled: !_saving,
            title: Text(context.tr('m.stock.supplier.own', {'name': context.tr('m.stock.defaultVendor')})),
            subtitle: Text(context.tr('m.stock.supplier.ownHelp')),
            onTap: () => _create(context.tr('m.stock.defaultVendor'), ''),
          ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: AppIcon(PhosphorIconsBold.plus, color: p.primary),
          title: Text(context.tr('m.stock.supplier.add'), style: TextStyle(color: p.primary, fontWeight: FontWeight.w700)),
          onTap: () => setState(() {
            _name.text = _search.text.trim();
            _adding = true;
          }),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final vendors = ref.watch(vendorsProvider);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(_adding ? 'm.stock.supplier.add' : 'm.stock.supplier.pick'),
                        style: context.text.titleLarge,
                      ),
                    ),
                  ],
                ),
              ),
              if (!_adding)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: context.tr('m.stock.supplier.search'),
                      prefixIcon: const AppIcon(PhosphorIconsRegular.magnifyingGlass, size: 20),
                    ),
                  ),
                ),
              Expanded(
                child: _adding
                    ? _form()
                    : vendors.when(
                        loading: () => const Center(child: CircularProgressIndicator()),
                        error: (e, _) => ErrorState(error: e, compact: true, onRetry: () => ref.invalidate(vendorsProvider)),
                        data: _list,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
