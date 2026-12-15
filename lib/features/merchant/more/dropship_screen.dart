import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/dropship.dart';
import '../../../data/repositories/dropship_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/toast.dart';
import 'dropship_supplier.dart';
import 'more_widgets.dart';

/// Dropshipping. Resell: list another shop's product in my shop; when it sells, they pack
/// and send it and I keep the difference. Supply: let other shops resell my products.
class DropshipScreen extends ConsumerWidget {
  const DropshipScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = _count(ref.watch(dsIncomingProvider).value?.meta['pendingCount']);
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: 64,
          leading: Center(
            child: CircleIconButton(
              tooltip: context.tr('f.back'),
              icon: PhosphorIconsBold.arrowLeft,
              size: 40,
              iconSize: 18,
              onTap: () => moreBack(context),
            ),
          ),
          title: Text(context.tr('m.ds.title')),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: context.tr('m.ds.tab.find')),
              Tab(text: context.tr('m.ds.tab.listings')),
              Tab(
                text: pending > 0 ? '${context.tr('m.ds.tab.requests')} ($pending)' : context.tr('m.ds.tab.requests'),
              ),
              Tab(text: context.tr('m.ds.tab.supply')),
              Tab(text: context.tr('m.ds.tab.earnings')),
            ],
          ),
        ),
        body: const TabBarView(children: [_FindTab(), _ListingsTab(), DsRequestsTab(), DsSupplyTab(), _EarningsTab()]),
      ),
    );
  }
}

int _count(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// A short help line above a tab's list.
class DsHelp extends StatelessWidget {
  const DsHelp(this.textKey, {super.key});
  final String textKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(context.tr(textKey), style: context.text.bodySmall?.copyWith(color: context.palette.muted)),
  );
}

/// A list body for an [AsyncValue] with pull-to-refresh, loading, error and empty states.
Widget dsList<T>({
  required BuildContext context,
  required AsyncValue<List<T>> value,
  required Future<void> Function() onRefresh,
  required VoidCallback onRetry,
  required Widget Function(T) item,
  required String emptyTitle,
  required String emptyBody,
  IconData emptyIcon = PhosphorIconsDuotone.package,
  List<Widget> header = const [],
}) {
  final p = context.palette;
  return RefreshIndicator(
    color: p.primary,
    onRefresh: onRefresh,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(Gap.page, 14, Gap.page, moreBottomPad(context)),
      children: [
        ...header,
        ...value.when(
          loading: () => const [MoreSkeleton(rows: 4, height: 96)],
          error: (e, _) => [ErrorState(error: e, onRetry: onRetry, compact: true)],
          data: (items) => items.isEmpty
              ? [
                  EmptyState(
                    icon: emptyIcon,
                    title: context.tr(emptyTitle),
                    message: context.tr(emptyBody),
                    compact: true,
                  ),
                ]
              : [
                  for (final it in items) ...[item(it), const SizedBox(height: 10)],
                ],
        ),
      ],
    ),
  );
}

/// A card row: picture, title, lines under it, and something on the right or below.
class DsCard extends StatelessWidget {
  const DsCard({
    super.key,
    this.image,
    required this.title,
    this.lines = const [],
    this.trailing,
    this.footer,
    this.onTap,
  });

  final String? image;
  final String title;
  final List<Widget> lines;
  final Widget? trailing;
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(width: 56, height: 56, child: NetImage(image, decodeWidth: 56)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                        for (final l in lines) ...[const SizedBox(height: 2), l],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                ],
              ),
              if (footer != null) ...[const SizedBox(height: 10), footer!],
            ],
          ),
        ),
      ),
    );
  }
}

Widget dsLine(BuildContext context, String text, {Color? color, bool strong = false}) => Text(
  text,
  maxLines: 2,
  overflow: TextOverflow.ellipsis,
  style: context.text.bodySmall?.copyWith(
    color: color ?? context.palette.muted,
    fontWeight: strong ? FontWeight.w700 : null,
  ),
);

/// Asks for a price no lower than [floor]. Null when cancelled.
Future<double?> askDsPrice(
  BuildContext context, {
  required String title,
  required String help,
  required double floor,
  double? initial,
  double? cost,
}) => showMoreSheet<double>(
  context,
  title: title,
  builder: (_) => _PriceForm(help: help, floor: floor, initial: initial, cost: cost),
);

class _PriceForm extends StatefulWidget {
  const _PriceForm({required this.help, required this.floor, this.initial, this.cost});
  final String help;
  final double floor;
  final double? initial;

  /// What one costs me (wholesale); shows the profit per sale as the price is typed.
  final double? cost;

  @override
  State<_PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends State<_PriceForm> {
  late final _c = TextEditingController(text: widget.initial == null ? '' : _plain(widget.initial!));
  String? _error;

  static String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done() {
    final v = double.tryParse(_c.text.trim());
    if (v == null || v <= 0) {
      setState(() => _error = context.tr('m.ds.priceInvalid'));
      return;
    }
    if (v < widget.floor) {
      setState(() => _error = context.tr('m.ds.priceTooLow', {'min': money(widget.floor)}));
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = double.tryParse(_c.text.trim());
    final profit = widget.cost != null && v != null ? v - widget.cost! : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.help, style: context.text.bodySmall?.copyWith(color: p.muted)),
        const SizedBox(height: 12),
        TextField(
          controller: _c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _done(),
          decoration: InputDecoration(
            labelText: context.tr('m.ds.yourPrice'),
            prefixText: '৳ ',
            helperText: context.tr('m.ds.lowest', {'min': money(widget.floor)}),
            errorText: _error,
          ),
        ),
        if (profit != null) ...[
          const SizedBox(height: 8),
          Text(
            context.tr('m.ds.profitEach', {'amount': money(profit)}),
            style: context.text.titleSmall?.copyWith(color: profit > 0 ? p.success : p.danger),
          ),
        ],
        const SizedBox(height: 18),
        PrimaryButton(label: context.tr('m.ds.ok'), onPressed: _done),
      ],
    );
  }
}

// ───────────────────────────────────────────── find products

class _FindTab extends ConsumerStatefulWidget {
  const _FindTab();

  @override
  ConsumerState<_FindTab> createState() => _FindTabState();
}

class _FindTabState extends ConsumerState<_FindTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _q = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final value = ref.watch(dsCatalogProvider(_q));
    return dsList<DsCatalogItem>(
      context: context,
      value: value.whenData((d) => d.items),
      onRefresh: () async => ref.invalidate(dsCatalogProvider(_q)),
      onRetry: () => ref.invalidate(dsCatalogProvider(_q)),
      emptyTitle: 'm.ds.find.empty',
      emptyBody: 'm.ds.find.emptyBody',
      header: [
        const DsHelp('m.ds.find.help'),
        TextField(
          controller: _search,
          onChanged: (v) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 350), () => setState(() => _q = v.trim()));
          },
          decoration: InputDecoration(
            hintText: context.tr('m.ds.find.search'),
            prefixIcon: const AppIcon(PhosphorIconsRegular.magnifyingGlass, size: 20),
          ),
        ),
        const SizedBox(height: 12),
      ],
      item: (it) => DsCard(
        image: it.image,
        title: it.name,
        onTap: () => showMoreSheet<void>(
          context,
          title: it.name,
          builder: (_) => _Suppliers(productId: it.productId),
        ),
        lines: [
          if (it.category != null) dsLine(context, it.category!),
          dsLine(context, context.tr('m.ds.find.cost', {'price': money(it.wholesaleFrom)}), color: p.ink, strong: true),
          dsLine(context, context.tr('m.ds.find.sells', {'price': money(it.suggestedFrom)})),
          dsLine(context, context.tr('m.ds.find.stock', {'n': it.totalStock, 'shops': it.supplierCount})),
        ],
        trailing: it.alreadyListed
            ? Pill(context.tr('m.ds.find.listed'), color: p.success, dense: true)
            : AppIcon(PhosphorIconsBold.caretRight, size: 18, color: p.muted),
      ),
    );
  }
}

/// The shops that supply one product, per variant, with a button to ask to resell.
class _Suppliers extends ConsumerWidget {
  const _Suppliers({required this.productId});
  final String productId;

  Future<void> _ask(BuildContext context, WidgetRef ref, DsSupplierChoice c) async {
    final price = await askDsPrice(
      context,
      title: context.tr('m.ds.ask.title'),
      help: context.tr('m.ds.ask.help', {'shop': c.supplierName}),
      floor: c.floor,
      initial: c.suggestedPrice,
      cost: c.wholesalePrice,
    );
    if (price == null || !context.mounted) return;
    try {
      await ref.read(dropshipRepositoryProvider).request(c.offerId, price);
      if (!context.mounted) return;
      AppToast.success(context, context.tr('m.ds.ask.sent'));
      ref.invalidate(dsCatalogItemProvider(productId));
    } catch (e) {
      if (context.mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final detail = ref.watch(dsCatalogItemProvider(productId));
    return detail.when(
      loading: () => const MoreSkeleton(rows: 2, height: 90),
      error: (e, _) =>
          ErrorState(error: e, compact: true, onRetry: () => ref.invalidate(dsCatalogItemProvider(productId))),
      data: (d) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr('m.ds.ask.pick'), style: context.text.bodySmall?.copyWith(color: p.muted)),
          const SizedBox(height: 10),
          for (final c in d.choices) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.supplierName, style: context.text.titleSmall),
                        if (c.variant.isNotEmpty) dsLine(context, c.variant),
                        dsLine(
                          context,
                          context.tr('m.ds.find.cost', {'price': money(c.wholesalePrice)}),
                          color: p.ink,
                          strong: true,
                        ),
                        dsLine(context, context.tr('m.ds.lowest', {'min': money(c.floor)})),
                        dsLine(context, context.tr('m.ds.inStock', {'n': c.stock})),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (c.canRequest)
                    FilledButton(onPressed: () => _ask(context, ref, c), child: Text(context.tr('m.ds.ask.button')))
                  else
                    Pill(
                      context.tr(c.myStatus == 'approved' ? 'm.ds.find.listed' : 'm.ds.ask.ownVariant'),
                      color: p.muted,
                      dense: true,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

// ───────────────────────────────────────────── my listings

String _syncKey(String? s) => switch (s) {
  'supplier_disabled' => 'm.ds.sync.disabled',
  'supplier_unavailable' => 'm.ds.sync.unavailable',
  'out_of_stock' => 'm.ds.sync.out',
  'price_below_floor' => 'm.ds.sync.price',
  _ => '',
};

class _ListingsTab extends ConsumerWidget {
  const _ListingsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final repo = ref.read(dropshipRepositoryProvider);
    Future<void> act(Future<void> Function() f, String okKey) async {
      try {
        await f();
        if (!context.mounted) return;
        AppToast.success(context, context.tr(okKey));
        ref.invalidate(dsListingsProvider);
      } catch (e) {
        if (context.mounted) AppToast.error(context, ApiException.from(e));
      }
    }

    return dsList<DsListing>(
      context: context,
      value: ref.watch(dsListingsProvider).whenData((d) => d.items),
      onRefresh: () async => ref.invalidate(dsListingsProvider),
      onRetry: () => ref.invalidate(dsListingsProvider),
      emptyTitle: 'm.ds.list.empty',
      emptyBody: 'm.ds.list.emptyBody',
      header: const [DsHelp('m.ds.list.help')],
      item: (l) {
        final problem = _syncKey(l.syncStatus);
        return DsCard(
          image: l.image,
          title: l.productName ?? '—',
          lines: [
            dsLine(
              context,
              [if (l.variant.isNotEmpty) l.variant, if (l.supplierName != null) l.supplierName!].join(' · '),
            ),
            dsLine(
              context,
              context.tr('m.ds.list.prices', {'sell': money(l.sellingPrice), 'cost': money(l.wholesalePrice ?? 0)}),
              color: p.ink,
              strong: true,
            ),
            if (l.margin != null)
              dsLine(context, context.tr('m.ds.profitEach', {'amount': money(l.margin!)}), color: p.success),
            if (problem.isNotEmpty) dsLine(context, context.tr(problem), color: p.warning),
          ],
          trailing: Switch(
            value: l.isActive,
            onChanged: (on) =>
                act(() => repo.updateListing(l.offerId, isActive: on), on ? 'm.ds.list.on' : 'm.ds.list.off'),
          ),
          footer: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () async {
                  final price = await askDsPrice(
                    context,
                    title: context.tr('m.ds.list.changePrice'),
                    help: context.tr('m.ds.list.priceHelp'),
                    floor: l.floor,
                    initial: l.sellingPrice,
                    cost: l.wholesalePrice,
                  );
                  if (price != null) await act(() => repo.updateListing(l.offerId, price: price), 'm.ds.list.saved');
                },
                child: Text(context.tr('m.ds.list.changePrice')),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: p.danger),
                onPressed: () async {
                  final ok = await confirmMoreAction(
                    context,
                    title: context.tr('m.ds.list.removeTitle'),
                    body: context.tr('m.ds.list.removeBody'),
                    confirmLabel: context.tr('m.cat.remove'),
                  );
                  if (ok) await act(() => repo.removeListing(l.offerId), 'm.ds.list.removed');
                },
                child: Text(context.tr('m.cat.remove')),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────────────────────────── earnings

class _EarningsTab extends ConsumerWidget {
  const _EarningsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final value = ref.watch(dsEarningsProvider);
    final meta = value.value?.meta ?? const {};
    double m(String k) => (meta[k] is num) ? (meta[k] as num).toDouble() : 0;
    Widget total(String key, double amount, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr(key), maxLines: 2, style: context.text.labelSmall?.copyWith(color: color)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                money(amount),
                style: context.text.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
    return dsList<DsEarning>(
      context: context,
      value: value.whenData((d) => d.items),
      onRefresh: () async => ref.invalidate(dsEarningsProvider),
      onRetry: () => ref.invalidate(dsEarningsProvider),
      emptyTitle: 'm.ds.earn.empty',
      emptyBody: 'm.ds.earn.emptyBody',
      emptyIcon: PhosphorIconsDuotone.wallet,
      header: [
        const DsHelp('m.ds.earn.help'),
        if (value.hasValue) ...[
          Row(
            children: [
              total('m.ds.earn.held', m('held'), p.warning),
              const SizedBox(width: 8),
              total('m.ds.earn.released', m('released'), p.success),
              const SizedBox(width: 8),
              total('m.ds.earn.reversed', m('reversed'), p.danger),
            ],
          ),
          const SizedBox(height: 14),
        ],
      ],
      item: (e) => DsCard(
        title: context.tr('m.ds.earn.order', {'n': e.subOrderNumber}),
        lines: [
          if (e.supplierName != null) dsLine(context, e.supplierName!),
          if (e.createdAt != null) dsLine(context, shortDate(e.createdAt!)),
        ],
        trailing: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(money(e.profit), style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Pill(
              context.tr(switch (e.status) {
                'released' => 'm.ds.earn.released',
                'reversed' => 'm.ds.earn.reversed',
                _ => 'm.ds.earn.held',
              }),
              color: switch (e.status) {
                'released' => p.success,
                'reversed' => p.danger,
                _ => p.warning,
              },
              dense: true,
            ),
          ],
        ),
      ),
    );
  }
}
