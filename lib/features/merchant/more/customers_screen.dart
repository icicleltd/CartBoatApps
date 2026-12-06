import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/merchant_reports.dart';
import '../../../data/repositories/merchant_reports_repository.dart';
import '../../../shared/widgets/category_visuals.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/merchant_more_providers.dart';
import 'more_widgets.dart';

/// A Bangladeshi mobile number, with or without the country code.
final _phonePattern = RegExp(r'^(?:\+?88)?01[3-9]\d{8}$');

bool isValidBdPhone(String raw) => _phonePattern.hasMatch(raw.replaceAll(RegExp(r'[\s-]'), ''));

/// Everyone who bought from the shop, over the counter or online, with what they still owe.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _onlyDue = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = v.trim());
    });
  }

  CustomerQuery get _q => CustomerQuery(search: _query, onlyDue: _onlyDue);

  Future<void> _add() async {
    final added = await showMoreSheet<bool>(
      context,
      title: context.tr('m.more.cus.addTitle'),
      builder: (_) => const AddCustomerForm(),
    );
    if (added == true) ref.invalidate(shopCustomersProvider);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final list = ref.watch(shopCustomersProvider(_q));
    return Scaffold(
      appBar: moreAppBar(
        context,
        context.tr('m.more.customers'),
        actions: [
          CircleIconButton(
            tooltip: context.tr('m.more.cus.add'),
            icon: PhosphorIconsBold.plus,
            size: 40,
            iconSize: 18,
            onTap: _add,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 8),
            child: TextField(
              controller: _search,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: context.tr('m.more.cus.search'),
                prefixIcon: Padding(
                  padding: const EdgeInsets.all(12),
                  child: AppIcon(PhosphorIconsRegular.magnifyingGlass, color: p.muted, size: 20),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, 8),
            child: Row(
              children: [
                ChoiceChipTile(
                  label: context.tr('m.more.cus.onlyDue'),
                  icon: PhosphorIconsBold.warningCircle,
                  selected: _onlyDue,
                  onTap: () => setState(() => _onlyDue = !_onlyDue),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: list.maybeWhen(
                    data: (page) => Text(
                      _summary(context, page),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                    orElse: () => const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: p.primary,
              onRefresh: () async {
                ref.invalidate(shopCustomersProvider(_q));
                await ref.read(shopCustomersProvider(_q).future).then((_) {}).catchError((_) {});
              },
              child: list.when(
                loading: () => ListView(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  children: const [MoreSkeleton(rows: 5, height: 84)],
                ),
                error: (e, _) => ListView(
                  children: [ErrorState(error: e, onRetry: () => ref.invalidate(shopCustomersProvider(_q)))],
                ),
                data: (page) => page.items.isEmpty
                    ? ListView(
                        children: [
                          SizedBox(
                            height: 360,
                            child: EmptyState(
                              icon: PhosphorIconsDuotone.users,
                              title: context.tr(_query.isEmpty && !_onlyDue ? 'm.more.cus.emptyTitle' : 'm.more.cus.noMatchTitle'),
                              message: context.tr(_query.isEmpty && !_onlyDue ? 'm.more.cus.emptyBody' : 'm.more.cus.noMatchBody'),
                              actionLabel: _query.isEmpty && !_onlyDue ? context.tr('m.more.cus.add') : null,
                              onAction: _add,
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, moreBottomPad(context)),
                        itemCount: page.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => _CustomerCard(customer: _dueFirst(page.items)[i]),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Who owes money comes first, biggest due on top; everyone else keeps the server's order.
  List<ShopCustomer> _dueFirst(List<ShopCustomer> items) {
    final owing = items.where((c) => c.hasDue).toList()..sort((a, b) => b.due.compareTo(a.due));
    return [...owing, ...items.where((c) => !c.hasDue)];
  }

  double _totalDue(CustomerPage page) => page.items.fold(0, (a, c) => a + c.due);

  /// "12 customers" or "12 customers, total due ৳4,500".
  String _summary(BuildContext context, CustomerPage page) {
    final due = _totalDue(page);
    if (due <= 0) return context.tr('m.more.cus.count', {'n': page.total});
    return context.tr('m.more.cus.countDue', {'n': page.total, 'amount': money(due)});
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.customer});
  final ShopCustomer customer;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = customer;
    final tint = categoryTint(c.name);
    return Pressable(
      onTap: () => showMoreSheet<void>(context, title: c.name, builder: (_) => CustomerDetail(customer: c)),
      scale: 0.98,
      semanticLabel: c.name,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: Radii.card,
          border: Border.all(color: p.line),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tint.withValues(alpha: 0.16), shape: BoxShape.circle),
              child: Text(
                initials(c.name),
                maxLines: 1,
                style: TextStyle(color: tint, fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                  Text(c.phone, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                  const SizedBox(height: 2),
                  Text(
                    c.lastPurchasedAt == null
                        ? context.tr('m.more.cus.neverBought')
                        : context.tr('m.more.cus.lastBought', {'when': context.ago(c.lastPurchasedAt!)}),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(money(c.totalPurchased), style: context.text.titleSmall),
                const SizedBox(height: 4),
                if (c.hasDue)
                  Pill(
                    context.tr('m.more.cus.due', {'amount': money(c.due)}),
                    color: p.danger,
                    background: p.dangerSoft,
                    dense: true,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// What the sheet shows for one customer. Collecting a payment updates it in place.
class CustomerDetail extends ConsumerStatefulWidget {
  const CustomerDetail({super.key, required this.customer});
  final ShopCustomer customer;

  @override
  ConsumerState<CustomerDetail> createState() => _CustomerDetailState();
}

class _CustomerDetailState extends ConsumerState<CustomerDetail> {
  late ShopCustomer _c = widget.customer;

  Future<void> _collect() async {
    final before = _c.due;
    final updated = await showMoreSheet<ShopCustomer>(
      context,
      title: context.tr('m.more.cus.collectTitle'),
      builder: (_) => SettleDueForm(customer: _c),
    );
    if (updated == null || !mounted) return;
    setState(() => _c = updated);
    refreshAfterSettlement(ref.invalidate);
    final got = before - updated.due;
    AppToast.success(
      context,
      context.tr(
        updated.hasDue ? 'm.more.cus.collectedLeft' : 'm.more.cus.collectedAll',
        {'amount': money(got), 'left': money(updated.due)},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = _c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(c.phone, style: context.text.bodyMedium),
        const SizedBox(height: 14),
        StatGrid(
          children: [
            StatCard(label: context.tr('m.more.cus.purchased'), value: money(c.totalPurchased), icon: PhosphorIconsDuotone.coins),
            StatCard(
              label: context.tr('m.more.cus.paid'),
              value: money(c.totalPaid),
              icon: PhosphorIconsDuotone.handCoins,
              color: p.success,
            ),
            StatCard(
              label: context.tr('m.more.cus.dueLabel'),
              value: money(c.due),
              icon: PhosphorIconsDuotone.warningCircle,
              color: c.hasDue ? p.danger : p.muted,
              hint: c.hasDue ? context.tr('m.more.cus.dueNote') : null,
            ),
            StatCard(
              label: context.tr('m.more.cus.credit'),
              value: money(c.credit),
              icon: PhosphorIconsDuotone.wallet,
              color: p.seafoam,
            ),
          ],
        ),
        const SizedBox(height: 14),
        SummaryRow(context.tr('m.more.cus.source'), context.tr(c.source == 'online' ? 'm.more.cus.sourceOnline' : 'm.more.cus.sourcePos')),
        if (c.totalOrders > 0) SummaryRow(context.tr('m.more.cus.orders'), '${c.totalOrders}'),
        if (c.lastPurchasedAt != null) SummaryRow(context.tr('m.more.cus.last'), dateTime(c.lastPurchasedAt!)),
        const SizedBox(height: 14),
        if (c.hasDue) ...[
          PrimaryButton(icon: PhosphorIconsBold.handCoins, label: context.tr('m.more.cus.collect'), onPressed: _collect),
          const SizedBox(height: 10),
        ],
        SecondaryButton(
          icon: PhosphorIconsBold.copy,
          label: context.tr('m.more.cus.copy'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: c.phone));
            if (context.mounted) AppToast.success(context, context.tr('m.more.cus.copied'));
          },
        ),
      ],
    );
  }
}

/// Asks how much of a customer's due was just paid and how. Closes the sheet with the updated
/// [ShopCustomer] the server returns; the server is the judge of the amount, this only catches the
/// obvious mistakes early.
class SettleDueForm extends ConsumerStatefulWidget {
  const SettleDueForm({super.key, required this.customer});
  final ShopCustomer customer;

  @override
  ConsumerState<SettleDueForm> createState() => _SettleDueFormState();
}

class _SettleDueFormState extends ConsumerState<SettleDueForm> {
  static const _methods = [
    ('cash', 'm.more.cus.methodCash'),
    ('mobile_banking', 'm.more.cus.methodMobile'),
    ('bank', 'm.more.cus.methodBank'),
  ];

  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _method = 'cash';
  bool _saving = false;

  double get _due => widget.customer.due;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String _plain(double v) => v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  String? _validate(String? v) {
    final text = (v ?? '').trim();
    final n = double.tryParse(text);
    if (n == null || n <= 0) return context.tr('m.more.cus.collectBad');
    if (text.contains('.') && text.split('.').last.length > 2) return context.tr('m.more.cus.collectPaisa');
    if (n > _due) return context.tr('m.more.cus.collectOver', {'amount': money(_due)});
    return null;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(merchantReportsRepositoryProvider)
          .settleDue(
            customerId: widget.customer.id,
            amount: double.parse(_amount.text.trim()),
            method: _method,
            note: _note.text,
          );
      if (!mounted) return;
      Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('m.more.cus.collectOwes', {'name': widget.customer.name, 'amount': money(_due)}),
            style: context.text.bodyMedium?.copyWith(color: p.danger, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: context.tr('m.more.cus.collectAmount'), prefixText: '৳ '),
            validator: _validate,
          ),
          const SizedBox(height: 10),
          ChoiceChipTile(
            label: context.tr('m.more.cus.collectFull', {'amount': money(_due)}),
            icon: PhosphorIconsBold.checks,
            selected: _amount.text.trim() == _plain(_due),
            onTap: () => setState(() => _amount.text = _plain(_due)),
          ),
          const SizedBox(height: 16),
          Text(context.tr('m.more.cus.collectMethod'), style: context.text.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, key) in _methods)
                ChoiceChipTile(label: context.tr(key), selected: _method == value, onTap: () => setState(() => _method = value)),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _note,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(labelText: context.tr('m.more.cus.collectNote')),
            onFieldSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 8),
          PrimaryButton(label: context.tr('m.more.cus.collectSave'), loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}

/// Name + mobile number. Closes the sheet with `true` once the customer is saved.
class AddCustomerForm extends ConsumerStatefulWidget {
  const AddCustomerForm({super.key});

  @override
  ConsumerState<AddCustomerForm> createState() => _AddCustomerFormState();
}

class _AddCustomerFormState extends ConsumerState<AddCustomerForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(merchantReportsRepositoryProvider).addCustomer(name: _name.text, phone: _phone.text);
      if (!mounted) return;
      AppToast.success(context, context.tr('m.more.cus.added'));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        children: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: context.tr('m.more.cus.name')),
            validator: (v) => (v ?? '').trim().length < 3 ? context.tr('m.more.cus.nameShort') : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s-]'))],
            decoration: InputDecoration(
              labelText: context.tr('m.more.cus.phone'),
              helperText: context.tr('m.more.cus.phoneHelp'),
            ),
            validator: (v) => isValidBdPhone(v ?? '') ? null : context.tr('m.more.cus.phoneBad'),
            onFieldSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 18),
          PrimaryButton(label: context.tr('m.more.cus.save'), loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}
