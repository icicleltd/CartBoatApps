import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/sale.dart';
import '../../../data/repositories/sales_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../state/merchant_providers.dart';
import '../../../state/pos_cart.dart';
import 'customer_sheet.dart';
import 'payment_success_animation.dart';

/// Review the cart, choose the customer / discount / payment, take the money.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _discount = TextEditingController();
  final _paid = TextEditingController();
  final _note = TextEditingController();

  PosCustomer? _customer;
  String _discountType = 'flat';
  String _method = 'cash';
  bool _paidEdited = false;
  bool _submitting = false;
  String? _error;
  SaleReceipt? _done;

  double get _discountValue => double.tryParse(_discount.text.trim()) ?? 0;

  /// What the customer hands over: the exact total until the cashier types something else.
  /// Nothing on credit.
  double _paidValue(double net) {
    if (_method != 'cash') return 0;
    if (!_paidEdited) return net;
    return double.tryParse(_paid.text.trim()) ?? 0;
  }

  @override
  void dispose() {
    _discount.dispose();
    _paid.dispose();
    _note.dispose();
    super.dispose();
  }

  String _fmt(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  Future<void> _pickCustomer() async {
    final c = await showCustomerSheet(context);
    if (c != null && mounted) setState(() => _customer = c);
  }

  Future<void> _charge(List<PosCartLine> lines, PosTotals totals) async {
    final payment = PosMath.payment(totals.net, method: _method, paid: _paidValue(totals.net));
    if (_customer == null && payment.due > 0) {
      setState(() => _error = context.tr('m.pos.needCustomer'));
      HapticFeedback.heavyImpact();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final receipt = await ref
          .read(salesRepositoryProvider)
          .createSale(
            SaleRequest(
              items: [
                for (final l in lines)
                  {
                    'productId': l.product.id,
                    'variantId': l.variant.id,
                    if (l.variant.offerId.isNotEmpty) 'offerId': l.variant.offerId,
                    'quantity': l.quantity,
                  },
              ],
              paymentMethod: _method,
              paidAmount: _method == 'cash' ? _paidValue(totals.net) : 0,
              customerId: _customer?.customerId,
              discountType: _discountType,
              discountValue: _discountValue,
              note: _note.text,
            ),
          );
      if (!mounted) return;
      ref.read(posCartProvider.notifier).clear();
      refreshInventory(ref.invalidate);
      setState(() {
        _submitting = false;
        _done = receipt;
      });
    } catch (e) {
      if (!mounted) return;
      refreshInventory(ref.invalidate); // stock may have changed under us
      HapticFeedback.heavyImpact();
      setState(() {
        _submitting = false;
        _error = ApiException.from(e).message;
      });
    }
  }

  void _finish() {
    final receipt = _done;
    if (receipt == null || !mounted) return;
    context.pushReplacement(MPaths.posDone, extra: PosDoneArgs(receipt: receipt));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lines = ref.watch(posCartProvider);
    final totals = PosMath.totals(lines, discountType: _discountType, discountValue: _discountValue);
    final payment = PosMath.payment(totals.net, method: _method, paid: _paidValue(totals.net));

    // the cart emptied (all lines removed): nothing left to check out
    if (lines.isEmpty && _done == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('m.pos.checkout'))),
        body: EmptyState(
          icon: PhosphorIconsDuotone.shoppingBag,
          title: context.tr('m.pos.emptyCartTitle'),
          message: context.tr('m.pos.emptyCartBody'),
          actionLabel: context.tr('m.pos.backToSelling'),
          onAction: () => context.canPop() ? context.pop() : context.go(MPaths.pos),
        ),
      );
    }

    return Stack(
      children: [
        Scaffold(
          appBar: AppBar(title: Text(context.tr('m.pos.checkout'))),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        key: const Key('pos.error'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: p.dangerSoft, borderRadius: BorderRadius.circular(14)),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppIcon(PhosphorIconsFill.warningCircle, color: p.danger, size: 20),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_error!, style: context.text.bodyMedium?.copyWith(color: p.ink))),
                          ],
                        ),
                      ),
                    ),
                  PrimaryButton(
                    key: const Key('pos.charge'),
                    label: context.tr('m.pos.chargeAmount', {'amount': money(totals.net)}),
                    icon: PhosphorIconsBold.check,
                    loading: _submitting,
                    onPressed: () => _charge(lines, totals),
                  ),
                ],
              ),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 24),
            children: [
              _section(context, context.tr('m.pos.items', {'n': lines.fold<int>(0, (a, l) => a + l.quantity)}), [
                for (var i = 0; i < lines.length; i++) ...[
                  if (i > 0) Divider(height: 18, color: p.line),
                  _LineTile(line: lines[i]),
                ],
              ]),
              const SizedBox(height: 12),
              _section(context, context.tr('m.pos.customer'), [
                Pressable(
                  onTap: _pickCustomer,
                  minTapTarget: kMinTapTarget,
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: p.primarySoft, shape: BoxShape.circle),
                        child: AppIcon(PhosphorIconsDuotone.user, color: p.primary, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _customer?.name ?? context.tr('m.pos.walkIn'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall,
                            ),
                            Text(
                              _customer == null
                                  ? context.tr('m.pos.walkInHint')
                                  : (_customer!.due > 0
                                        ? '${_customer!.phone} · ${context.tr('m.pos.owes', {'amount': money(_customer!.due)})}'
                                        : _customer!.phone),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (_customer != null)
                        IconButton(
                          tooltip: context.tr('m.pos.removeCustomer'),
                          onPressed: () => setState(() => _customer = null),
                          icon: AppIcon(PhosphorIconsRegular.x, color: p.muted, size: 18),
                        )
                      else
                        AppIcon(PhosphorIconsBold.caretRight, color: p.muted, size: 16),
                    ],
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              _section(context, context.tr('m.pos.discount'), [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('pos.discount'),
                        controller: _discount,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(hintText: '0', labelText: context.tr('m.pos.discountAmount')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _Toggle(
                      options: const ['flat', 'percentage'],
                      labels: [Text(context.tr('m.pos.flat')), const Text('%')],
                      value: _discountType,
                      onChanged: (v) => setState(() => _discountType = v),
                    ),
                  ],
                ),
              ]),
              const SizedBox(height: 12),
              _section(context, context.tr('m.pos.payment'), [
                _Toggle(
                  options: const ['cash', 'credit'],
                  labels: [Text(context.tr('m.pos.cash')), Text(context.tr('m.pos.credit'))],
                  value: _method,
                  expand: true,
                  onChanged: (v) => setState(() {
                    _method = v;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (_method == 'cash') ...[
                  TextField(
                    key: const Key('pos.paid'),
                    controller: _paid,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    onChanged: (_) => setState(() => _paidEdited = true),
                    decoration: InputDecoration(
                      labelText: context.tr('m.pos.received'),
                      hintText: _fmt(totals.net),
                      prefixText: '৳ ',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final amount in PosMath.quickAmounts(totals.net))
                        _QuickAmount(
                          label: amount == totals.net ? context.tr('m.pos.exact') : money(amount),
                          selected: _paidEdited && (double.tryParse(_paid.text) ?? -1) == amount,
                          onTap: () => setState(() {
                            _paid.text = _fmt(amount);
                            _paidEdited = true;
                          }),
                        ),
                    ],
                  ),
                ] else
                  Text(context.tr('m.pos.creditHint'), style: context.text.bodySmall),
              ]),
              const SizedBox(height: 12),
              _section(context, context.tr('m.pos.note'), [
                TextField(
                  controller: _note,
                  maxLines: 2,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: context.tr('m.pos.noteHint')),
                ),
              ]),
              const SizedBox(height: 12),
              SurfaceCard(
                child: Column(
                  children: [
                    SummaryRow(context.tr('m.pos.subtotal'), money(totals.gross)),
                    if (totals.itemDiscount > 0)
                      SummaryRow(context.tr('m.pos.itemDiscounts'), '-${money(totals.itemDiscount)}', valueColor: p.success),
                    if (totals.posDiscount > 0)
                      SummaryRow(context.tr('m.pos.discount'), '-${money(totals.posDiscount)}', valueColor: p.success),
                    Divider(height: 16, color: p.line),
                    SummaryRow(context.tr('m.pos.total'), money(totals.net), emphasize: true),
                    if (_method == 'cash' && payment.change > 0)
                      SummaryRow(context.tr('m.pos.change'), money(payment.change), valueColor: p.success),
                    if (payment.due > 0)
                      SummaryRow(context.tr('m.pos.dueNow'), money(payment.due), valueColor: p.danger),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_done != null)
          Positioned.fill(
            child: Material(
              key: const Key('pos.successOverlay'),
              color: p.background,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PaymentSuccessAnimation(onCompleted: _finish),
                    const SizedBox(height: 8),
                    Text(context.tr('m.pos.paymentReceived'), style: context.text.titleLarge),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> children) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.text.titleSmall),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _LineTile extends ConsumerWidget {
  const _LineTile({required this.line});
  final PosCartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final v = line.variant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox.square(dimension: 48, child: NetImage(line.product.image, decodeWidth: 100)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(line.product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                  if (v.label.isNotEmpty) Text(v.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${money(v.unitPrice)} × ${line.quantity}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall,
                        ),
                      ),
                      if (v.hasDiscount) ...[
                        const SizedBox(width: 6),
                        Text(
                          money(v.sellingPrice),
                          style: context.text.bodySmall?.copyWith(decoration: TextDecoration.lineThrough),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            QuantityStepper(
              value: line.quantity,
              min: 1,
              max: v.stock < 1 ? 1 : v.stock,
              compact: true,
              onChanged: (q) => ref.read(posCartProvider.notifier).setQuantity(line.key, q),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: context.tr('m.pos.removeLine'),
              onPressed: () => ref.read(posCartProvider.notifier).remove(line.key),
              icon: AppIcon(PhosphorIconsRegular.trash, color: p.danger, size: 20),
            ),
            const Spacer(),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(money(line.total), style: context.text.titleMedium),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Two or three side-by-side choices; the chosen one is filled.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.options, required this.labels, required this.value, required this.onChanged, this.expand = false});

  final List<String> options;
  final List<Widget> labels;
  final String value;
  final ValueChanged<String> onChanged;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final items = [
      for (var i = 0; i < options.length; i++)
        Pressable(
          onTap: () => onChanged(options[i]),
          selected: options[i] == value,
          minTapTarget: kMinTapTarget,
          child: AnimatedContainer(
            duration: Motion.fast,
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: options[i] == value ? p.primary : p.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
            ),
            child: DefaultTextStyle.merge(
              style: context.text.labelLarge?.copyWith(color: options[i] == value ? p.onPrimary : p.ink),
              child: labels[i],
            ),
          ),
        ),
    ];
    if (expand) {
      return Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: items[i]),
          ],
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: 6), items[i]],
      ],
    );
  }
}

class _QuickAmount extends StatelessWidget {
  const _QuickAmount({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      selected: selected,
      minTapTarget: kMinTapTarget,
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? p.primarySoft : p.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? p.primary : p.fieldLine),
        ),
        child: Text(label, style: context.text.labelLarge?.copyWith(color: selected ? p.primary : p.ink)),
      ),
    );
  }
}
