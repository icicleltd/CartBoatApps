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
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/merchant_more_providers.dart';
import 'more_widgets.dart';

/// Income, expenses and profit for a period, and the manual ledger (rent, salary, ads...).
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  ReportPeriod _period = ReportPeriod.month;

  Future<void> _add({required bool income}) async {
    final saved = await showMoreSheet<bool>(
      context,
      title: context.tr(income ? 'm.more.acc.addIncome' : 'm.more.acc.addExpense'),
      builder: (_) => AddEntryForm(income: income),
    );
    if (saved == true) {
      ref.invalidate(accountEntriesProvider);
      ref.invalidate(accountsSummaryProvider);
      ref.invalidate(rangeSummaryProvider);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(accountsSummaryProvider(_period));
    ref.invalidate(accountEntriesProvider);
    await Future.wait([
      ref.read(accountsSummaryProvider(_period).future).then((_) {}).catchError((_) {}),
      ref.read(accountEntriesProvider.future).then((_) {}).catchError((_) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final summary = ref.watch(accountsSummaryProvider(_period));
    final entries = ref.watch(accountEntriesProvider);
    return Scaffold(
      appBar: moreAppBar(context, context.tr('m.more.accounts')),
      body: RefreshIndicator(
        color: p.primary,
        onRefresh: _refresh,
        child: ListView(
          padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, moreBottomPad(context)),
          children: [
            PeriodChips(selected: _period, onChanged: (v) => setState(() => _period = v)),
            const SizedBox(height: 16),
            summary.when(
              loading: () => const MoreSkeleton(rows: 2, height: 90),
              error: (e, _) => InlineError(onRetry: () => ref.invalidate(accountsSummaryProvider(_period))),
              data: (s) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatGrid(
                    children: [
                      StatCard(
                        label: context.tr('m.more.rep.income'),
                        value: money(s.incomeTotal),
                        icon: PhosphorIconsDuotone.trendUp,
                        color: p.success,
                      ),
                      StatCard(
                        label: context.tr('m.more.rep.expense'),
                        value: money(s.expenseTotal),
                        icon: PhosphorIconsDuotone.trendDown,
                        color: p.danger,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SurfaceCard(
                    child: Column(
                      children: [
                        SummaryRow(context.tr('m.more.rep.fromPos'), money(s.incomePos)),
                        SummaryRow(context.tr('m.more.rep.fromOrders'), money(s.incomeOrders)),
                        SummaryRow(context.tr('m.more.rep.fromOther'), money(s.incomeManual)),
                        const Divider(),
                        SummaryRow(
                          context.tr(s.profit < 0 ? 'm.more.rep.loss' : 'm.more.rep.profitLabel'),
                          money(s.profit),
                          emphasize: true,
                          valueColor: s.profit < 0 ? p.danger : p.success,
                        ),
                      ],
                    ),
                  ),
                  if (s.expenseByCategory.isNotEmpty) ...[
                    MoreSectionTitle(context.tr('m.more.acc.expenseBy')),
                    SurfaceCard(
                      child: Column(
                        children: [for (final c in s.expenseByCategory) SummaryRow(context.trValue(c.category), money(c.total))],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    height: 48,
                    icon: PhosphorIconsBold.plus,
                    label: context.tr('m.more.acc.addIncome'),
                    color: p.success,
                    onPressed: () => _add(income: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    height: 48,
                    icon: PhosphorIconsBold.minus,
                    label: context.tr('m.more.acc.addExpense'),
                    color: p.danger,
                    onPressed: () => _add(income: false),
                  ),
                ),
              ],
            ),
            MoreSectionTitle(context.tr('m.more.acc.entries')),
            entries.when(
              loading: () => const MoreSkeleton(rows: 3, height: 68),
              error: (e, _) => InlineError(onRetry: () => ref.invalidate(accountEntriesProvider)),
              data: (page) => page.items.isEmpty
                  ? SurfaceCard(
                      child: EmptyState(
                        compact: true,
                        icon: PhosphorIconsDuotone.notebook,
                        title: context.tr('m.more.acc.emptyTitle'),
                        message: context.tr('m.more.acc.emptyBody'),
                      ),
                    )
                  : Container(
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: Radii.card,
                        border: Border.all(color: p.line),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (var i = 0; i < page.items.length; i++) ...[
                            if (i > 0) Divider(height: 1, color: p.line),
                            _EntryRow(entry: page.items[i]),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends ConsumerWidget {
  const _EntryRow({required this.entry});
  final AccountEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final e = entry;
    final tone = e.isIncome ? p.success : p.danger;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
            child: AppIcon(e.isIncome ? PhosphorIconsBold.arrowDown : PhosphorIconsBold.arrowUp, size: 16, color: tone),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.trValue(e.category), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                Text(
                  e.note == null ? shortDate(e.date) : '${shortDate(e.date)} · ${e.note}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${e.isIncome ? '+' : '-'}${money(e.amount)}',
            style: context.text.titleSmall?.copyWith(color: tone),
          ),
          IconButton(
            tooltip: context.tr('m.more.acc.delete'),
            constraints: const BoxConstraints(minWidth: kMinInteractiveDimension, minHeight: kMinInteractiveDimension),
            icon: AppIcon(PhosphorIconsRegular.trash, size: 18, color: p.muted),
            onPressed: () async {
              final ok = await confirmMoreAction(
                context,
                title: context.tr('m.more.acc.deleteTitle'),
                body: context.tr('m.more.acc.deleteBody', {'amount': money(e.amount)}),
                confirmLabel: context.tr('m.more.acc.delete'),
              );
              if (!ok || !context.mounted) return;
              try {
                await ref.read(merchantReportsRepositoryProvider).deleteEntry(e.id);
                ref.invalidate(accountEntriesProvider);
                ref.invalidate(accountsSummaryProvider);
                ref.invalidate(rangeSummaryProvider);
              } catch (err) {
                if (context.mounted) AppToast.error(context, err);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// The categories offered as quick picks. The API keeps the English word.
const kEntryCategories = ['Rent', 'Salary', 'Ads', 'Transport', 'Utilities', 'Other'];

class AddEntryForm extends ConsumerStatefulWidget {
  const AddEntryForm({super.key, required this.income});
  final bool income;

  @override
  ConsumerState<AddEntryForm> createState() => _AddEntryFormState();
}

class _AddEntryFormState extends ConsumerState<AddEntryForm> {
  final _form = GlobalKey<FormState>();
  final _category = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _category.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(merchantReportsRepositoryProvider)
          .addEntry(
            income: widget.income,
            category: _category.text,
            amount: double.parse(_amount.text.trim()),
            note: _note.text,
          );
      if (!mounted) return;
      AppToast.success(context, context.tr('m.more.acc.saved'));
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: context.tr('m.more.acc.amount'), prefixText: '৳ '),
            validator: (v) {
              final n = double.tryParse((v ?? '').trim());
              return n == null || n <= 0 ? context.tr('m.more.acc.amountBad') : null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _category,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: context.tr('m.more.acc.category')),
            validator: (v) => (v ?? '').trim().length < 2 ? context.tr('m.more.acc.categoryBad') : null,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final c in kEntryCategories)
                ActionChip(
                  label: Text(context.trValue(c)),
                  onPressed: () => setState(() => _category.text = c),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _note,
            maxLength: 500,
            maxLines: 2,
            decoration: InputDecoration(labelText: context.tr('m.more.acc.note')),
          ),
          const SizedBox(height: 8),
          PrimaryButton(label: context.tr('m.more.acc.save'), loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}
