import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/dropship.dart';
import '../../../data/repositories/dropship_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/toast.dart';
import 'dropship_screen.dart';
import 'more_widgets.dart';

// ───────────────────────────────────────────── requests from other shops

class DsRequestsTab extends ConsumerWidget {
  const DsRequestsTab({super.key});

  Future<void> _reject(BuildContext context, WidgetRef ref, DsRequest r) async {
    final reason = await showMoreSheet<String>(
      context,
      title: context.tr('m.ds.req.rejectTitle'),
      builder: (_) => const _ReasonForm(),
    );
    if (reason == null || !context.mounted) return;
    await _decide(context, ref, () => ref.read(dropshipRepositoryProvider).reject(r.id, reason), 'm.ds.req.rejected');
  }

  Future<void> _decide(BuildContext context, WidgetRef ref, Future<void> Function() f, String okKey) async {
    try {
      await f();
      if (!context.mounted) return;
      AppToast.success(context, context.tr(okKey));
      ref.invalidate(dsIncomingProvider);
    } catch (e) {
      if (context.mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return dsList<DsRequest>(
      context: context,
      value: ref.watch(dsIncomingProvider).whenData((d) => d.items),
      onRefresh: () async => ref.invalidate(dsIncomingProvider),
      onRetry: () => ref.invalidate(dsIncomingProvider),
      emptyTitle: 'm.ds.req.empty',
      emptyBody: 'm.ds.req.emptyBody',
      emptyIcon: PhosphorIconsDuotone.handshake,
      header: const [DsHelp('m.ds.req.help')],
      item: (r) => DsCard(
        image: r.image,
        title: r.productName ?? '—',
        lines: [
          dsLine(
            context,
            [
              if (r.variant.isNotEmpty) r.variant,
              context.tr('m.ds.req.from', {'shop': r.shop ?? '—'}),
            ].join(' · '),
          ),
          dsLine(
            context,
            context.tr('m.ds.req.prices', {'cost': money(r.wholesalePrice), 'sell': money(r.resellerPrice)}),
            color: p.ink,
            strong: true,
          ),
          if (r.createdAt != null) dsLine(context, shortDate(r.createdAt!)),
          if (r.reason != null && r.status == 'rejected')
            dsLine(context, context.tr('m.ds.req.reason', {'reason': r.reason!}), color: p.danger),
        ],
        trailing: r.pending
            ? null
            : Pill(
                context.tr(switch (r.status) {
                  'approved' => 'm.ds.req.approved',
                  'rejected' => 'm.ds.req.rejected',
                  'cancelled' => 'm.ds.req.cancelled',
                  _ => 'm.ds.req.pending',
                }),
                color: switch (r.status) {
                  'approved' => p.success,
                  'rejected' => p.danger,
                  _ => p.muted,
                },
                dense: true,
              ),
        footer: !r.pending
            ? null
            : Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _reject(context, ref, r),
                      style: OutlinedButton.styleFrom(foregroundColor: p.danger),
                      child: Text(context.tr('m.ds.req.reject')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _decide(
                        context,
                        ref,
                        () => ref.read(dropshipRepositoryProvider).approve(r.id),
                        'm.ds.req.approved',
                      ),
                      child: Text(context.tr('m.ds.req.approve')),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ReasonForm extends StatefulWidget {
  const _ReasonForm();

  @override
  State<_ReasonForm> createState() => _ReasonFormState();
}

class _ReasonFormState extends State<_ReasonForm> {
  final _c = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _c,
        autofocus: true,
        maxLength: 500,
        maxLines: 3,
        onChanged: (_) => setState(() => _error = null),
        decoration: InputDecoration(labelText: context.tr('m.ds.req.reasonLabel'), errorText: _error),
      ),
      const SizedBox(height: 12),
      PrimaryButton(
        label: context.tr('m.ds.req.reject'),
        color: context.palette.danger,
        onPressed: () {
          final t = _c.text.trim();
          if (t.length < 5) {
            setState(() => _error = context.tr('m.ds.req.reasonShort'));
            return;
          }
          Navigator.pop(context, t);
        },
      ),
    ],
  );
}

// ───────────────────────────────────────────── my products for other shops

class DsSupplyTab extends ConsumerStatefulWidget {
  const DsSupplyTab({super.key});

  @override
  ConsumerState<DsSupplyTab> createState() => _DsSupplyTabState();
}

class _DsSupplyTabState extends ConsumerState<DsSupplyTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _q = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _edit(DsSupplierOffer o) async {
    final saved = await showMoreSheet<bool>(
      context,
      title: o.productName,
      builder: (_) => DsOfferForm(offer: o),
    );
    if (saved == true) ref.invalidate(dsMyOffersProvider(_q));
  }

  Future<void> _off(DsSupplierOffer o) async {
    try {
      await ref.read(dropshipRepositoryProvider).setOffer(o.offerId, enabled: false);
      if (!mounted) return;
      AppToast.success(context, context.tr('m.ds.sup.offDone'));
      ref.invalidate(dsMyOffersProvider(_q));
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return dsList<DsSupplierOffer>(
      context: context,
      value: ref.watch(dsMyOffersProvider(_q)).whenData((d) => d.items),
      onRefresh: () async => ref.invalidate(dsMyOffersProvider(_q)),
      onRetry: () => ref.invalidate(dsMyOffersProvider(_q)),
      emptyTitle: 'm.stock.empty.title',
      emptyBody: 'm.ds.sup.emptyBody',
      header: [
        const DsHelp('m.ds.sup.help'),
        TextField(
          controller: _search,
          onChanged: (v) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 350), () => setState(() => _q = v.trim()));
          },
          decoration: InputDecoration(
            hintText: context.tr('m.stock.searchHint'),
            prefixIcon: const AppIcon(PhosphorIconsRegular.magnifyingGlass, size: 20),
          ),
        ),
        const SizedBox(height: 12),
      ],
      item: (o) => DsCard(
        image: o.image,
        title: o.productName,
        onTap: () => _edit(o),
        lines: [
          dsLine(
            context,
            [
              if (o.variant.isNotEmpty) o.variant,
              context.tr('m.ds.inStock', {'n': o.stock}),
            ].join(' · '),
          ),
          dsLine(
            context,
            o.enabled
                ? context.tr('m.ds.sup.onPrices', {
                    'w': money(o.wholesalePrice ?? 0),
                    'min': money(o.minResalePrice ?? o.wholesalePrice ?? 0),
                  })
                : context.tr('m.ds.sup.offLine', {'price': money(o.sellingPrice)}),
            color: o.enabled ? p.success : p.muted,
            strong: o.enabled,
          ),
        ],
        trailing: Switch(value: o.enabled, onChanged: !o.isActive ? null : (on) => on ? _edit(o) : _off(o)),
      ),
    );
  }
}

/// Turns dropshipping on for one offer: the price other shops pay me, and the lowest
/// price they may sell it at.
class DsOfferForm extends ConsumerStatefulWidget {
  const DsOfferForm({super.key, required this.offer});
  final DsSupplierOffer offer;

  @override
  ConsumerState<DsOfferForm> createState() => _DsOfferFormState();
}

class _DsOfferFormState extends ConsumerState<DsOfferForm> {
  late final _w = TextEditingController(text: _plain(widget.offer.wholesalePrice));
  late final _min = TextEditingController(text: _plain(widget.offer.minResalePrice));
  String? _error;
  bool _saving = false;

  static String _plain(double? v) =>
      v == null ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2));

  @override
  void dispose() {
    _w.dispose();
    _min.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final o = widget.offer;
    final w = double.tryParse(_w.text.trim());
    final minText = _min.text.trim();
    final min = minText.isEmpty ? null : double.tryParse(minText);
    final lo = o.buyingPrice ?? 0;
    if (w == null || w <= 0 || w < lo || w > o.sellingPrice) {
      setState(() => _error = context.tr('m.ds.sup.wRange', {'lo': money(lo), 'hi': money(o.sellingPrice)}));
      return;
    }
    if (minText.isNotEmpty && (min == null || min < w)) {
      setState(() => _error = context.tr('m.ds.sup.minLow'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(dropshipRepositoryProvider).setOffer(o.offerId, enabled: true, wholesale: w, minResale: min);
      if (!mounted) return;
      AppToast.success(context, context.tr('m.ds.sup.onDone'));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = ApiException.from(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final o = widget.offer;
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [
            if (o.variant.isNotEmpty) o.variant,
            if (o.buyingPrice != null) context.tr('m.ds.sup.bought', {'price': money(o.buyingPrice!)}),
            context.tr('m.ds.sup.sell', {'price': money(o.sellingPrice)}),
          ].join(' · '),
          style: context.text.bodySmall?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _w,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: digits,
          decoration: InputDecoration(
            labelText: context.tr('m.ds.sup.wholesale'),
            helperText: context.tr('m.ds.sup.wholesaleHelp'),
            helperMaxLines: 2,
            prefixText: '৳ ',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _min,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: digits,
          decoration: InputDecoration(
            labelText: context.tr('m.ds.sup.minResale'),
            helperText: context.tr('m.ds.sup.minResaleHelp'),
            helperMaxLines: 2,
            prefixText: '৳ ',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: context.text.bodyMedium?.copyWith(color: p.danger)),
        ],
        const SizedBox(height: 18),
        PrimaryButton(label: context.tr('m.ds.sup.turnOn'), loading: _saving, onPressed: _saving ? null : _save),
      ],
    );
  }
}
