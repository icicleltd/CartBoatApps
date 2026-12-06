import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/sale.dart';
import '../../../data/repositories/sales_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../state/pos_providers.dart';

/// Pick one of the shop's customers or add a new one. Returns the chosen customer
/// (null when closed without choosing).
Future<PosCustomer?> showCustomerSheet(BuildContext context) {
  return showModalBottomSheet<PosCustomer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => const _CustomerSheet(),
  );
}

class _CustomerSheet extends ConsumerStatefulWidget {
  const _CustomerSheet();

  @override
  ConsumerState<_CustomerSheet> createState() => _CustomerSheetState();
}

class _CustomerSheetState extends ConsumerState<_CustomerSheet> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String _term = '';
  bool _adding = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    if (name.length < 3 || phone.length < 10) {
      setState(() => _error = context.tr('m.pos.customerInvalid'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final c = await ref.read(salesRepositoryProvider).createCustomer(name: name, phone: phone);
      if (mounted) Navigator.of(context).pop(c);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ApiException.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final customers = ref.watch(posCustomersProvider(_term));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                context.tr(_adding ? 'm.pos.newCustomer' : 'm.pos.chooseCustomer'),
                style: context.text.titleLarge,
              ),
              const SizedBox(height: 12),
              if (_adding) ...[
                TextField(
                  key: const Key('pos.customer.name'),
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: context.tr('m.pos.customerName')),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('pos.customer.phone'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: context.tr('m.pos.customerPhone')),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: context.text.bodySmall?.copyWith(color: p.danger)),
                ],
                const SizedBox(height: 14),
                PrimaryButton(label: context.tr('m.pos.saveCustomer'), loading: _saving, onPressed: _create),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _saving ? null : () => setState(() => _adding = false),
                  child: Text(context.tr('m.pos.backToList')),
                ),
              ] else ...[
                TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _term = v.trim()),
                  decoration: InputDecoration(
                    hintText: context.tr('m.pos.searchCustomer'),
                    prefixIcon: AppIcon(PhosphorIconsRegular.magnifyingGlass, color: p.muted, size: 20),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: customers.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
                    ),
                    error: (e, _) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: InlineError(onRetry: () => ref.invalidate(posCustomersProvider(_term)), message: ApiException.from(e).message),
                    ),
                    data: (list) => list.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Text(context.tr('m.pos.noCustomers'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: list.length,
                            separatorBuilder: (_, _) => Divider(height: 1, color: p.line),
                            itemBuilder: (context, i) {
                              final c = list[i];
                              return Pressable(
                                onTap: () => Navigator.of(context).pop(c),
                                minTapTarget: kMinTapTarget,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                                            Text(c.phone, style: context.text.bodySmall),
                                          ],
                                        ),
                                      ),
                                      if (c.due > 0)
                                        Text(
                                          context.tr('m.pos.owes', {'amount': money(c.due)}),
                                          style: context.text.labelMedium?.copyWith(color: p.danger),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: context.tr('m.pos.newCustomer'),
                  icon: PhosphorIconsBold.plus,
                  onPressed: () => setState(() {
                    _adding = true;
                    _error = null;
                  }),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
