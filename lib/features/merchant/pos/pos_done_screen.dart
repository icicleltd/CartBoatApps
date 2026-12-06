import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/printing/print_flow.dart';
import '../../../core/printing/printer_settings.dart';
import '../../../core/printing/receipt_printer.dart';
import '../../../core/printing/receipt_renderer.dart';
import '../../../core/router/merchant_paths.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/sale.dart';
import '../../../data/repositories/sales_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/auth_controller.dart';
import '../../../state/merchant_providers.dart';
import 'printing_animation.dart';

/// After a sale: the amount, the change, and the receipt coming out of the printer.
/// Also used to print an old sale again ([PosDoneArgs.reprint]).
class PosDoneScreen extends ConsumerStatefulWidget {
  const PosDoneScreen({super.key, required this.args});

  final PosDoneArgs args;

  @override
  ConsumerState<PosDoneScreen> createState() => _PosDoneScreenState();
}

class _PosDoneScreenState extends ConsumerState<PosDoneScreen> {
  late final PrintFlowController _flow = PrintFlowController(
    printer: ref.read(receiptPrinterProvider),
    render: ref.read(receiptRenderProvider),
    settings: () => ref.read(printerSettingsProvider),
  );
  late final SaleReceipt _sale = widget.args.receipt;
  bool get _reprint => widget.args.reprint;

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  Future<ReceiptShopInfo> _shop() async {
    final user = ref.read(currentUserProvider);
    try {
      final s = await ref.read(myShopProvider.future).timeout(const Duration(seconds: 3));
      if (s != null) {
        return ReceiptShopInfo(name: s.shop.name, address: s.address, phone: s.contactPhone);
      }
    } catch (_) {}
    return ReceiptShopInfo(name: user?.shopName ?? user?.name ?? '', phone: user?.phone);
  }

  Future<void> _boot() async {
    final settings = ref.read(printerSettingsProvider);
    final shop = await _shop();
    if (!mounted) return;
    await _flow.start(
      ReceiptDocument(sale: _sale, shop: shop, footer: settings.footer, showShopContact: settings.showShopContact),
      autoPrint: !_reprint && settings.autoPrint,
    );
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  void _leave() {
    if (_reprint && context.canPop()) {
      context.pop();
    } else {
      context.go(MPaths.pos);
    }
  }

  Future<void> _email() async {
    final email = await showDialog<String>(context: context, builder: (_) => const _EmailDialog());
    if (email == null || !mounted) return;
    try {
      await ref.read(salesRepositoryProvider).emailReceipt(_sale.id, email);
      if (mounted) AppToast.success(context, context.tr('m.pos.emailSent'));
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final height = MediaQuery.sizeOf(context).height;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: _reprint ? BackButton(onPressed: _leave) : null,
          title: Text(context.tr(_reprint ? 'm.pos.receipt' : 'm.pos.saleComplete')),
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _flow,
            builder: (context, _) {
              final phase = _flow.phase;
              final busy = phase == PrintPhase.preparing || phase == PrintPhase.printing;
              final sale = _sale;
              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 12),
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(money(sale.netAmount), style: context.text.displaySmall),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [sale.code, if (sale.customerName != null) sale.customerName!].join(' · '),
                            textAlign: TextAlign.center,
                            style: context.text.bodyMedium?.copyWith(color: p.muted),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if ((sale.changeAmount ?? 0) > 0)
                                Pill(
                                  context.tr('m.pos.changeDue', {'amount': money(sale.changeAmount!)}),
                                  color: p.success,
                                  icon: PhosphorIconsBold.coins,
                                ),
                              if ((sale.dueAmount ?? 0) > 0)
                                Pill(
                                  context.tr('m.pos.dueLeft', {'amount': money(sale.dueAmount!)}),
                                  color: p.danger,
                                  icon: PhosphorIconsBold.warningCircle,
                                ),
                              if (sale.hasPaymentDetails && (sale.dueAmount ?? 0) <= 0 && (sale.changeAmount ?? 0) <= 0)
                                Pill(context.tr('m.pos.paidInFull'), color: p.success, icon: PhosphorIconsBold.check),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Center(
                            child: PrintingAnimation(
                              phase: phase,
                              receipt: _flow.rendered?.image,
                              maxPaperHeight: math.min(340, height * 0.34),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _StatusLine(phase: phase, error: _flow.error, status: _flow.printerStatus),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SecondaryButton(
                                key: const Key('pos.printAgain'),
                                label: context.tr(switch (phase) {
                                  PrintPhase.ready || PrintPhase.preparing => 'm.pos.printReceipt',
                                  PrintPhase.failed => 'm.pos.retry',
                                  PrintPhase.unavailable => 'm.pos.tryPrinter',
                                  _ => 'm.pos.printAgain',
                                }),
                                icon: PhosphorIconsRegular.printer,
                                onPressed: busy || _flow.rendered == null ? null : _flow.print,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SecondaryButton(
                                key: const Key('pos.email'),
                                label: context.tr('m.pos.emailReceipt'),
                                icon: PhosphorIconsRegular.envelope,
                                onPressed: _sale.id.isEmpty ? null : _email,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        PrimaryButton(
                          key: const Key('pos.newSale'),
                          label: context.tr(_reprint ? 'm.pos.done' : 'm.pos.newSale'),
                          icon: _reprint ? PhosphorIconsBold.check : PhosphorIconsBold.plus,
                          onPressed: _leave,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.phase, required this.error, required this.status});

  final PrintPhase phase;
  final String? error;
  final PrinterStatus? status;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (IconData icon, Color color, String text) = switch (phase) {
      PrintPhase.preparing => (PhosphorIconsRegular.receipt, p.muted, context.tr('m.pos.status.preparing')),
      PrintPhase.ready => (PhosphorIconsRegular.receipt, p.muted, context.tr('m.pos.status.ready')),
      PrintPhase.printing => (PhosphorIconsRegular.printer, p.primary, context.tr('m.pos.status.printing')),
      PrintPhase.printed => (PhosphorIconsFill.checkCircle, p.success, context.tr('m.pos.status.printed')),
      PrintPhase.failed => (PhosphorIconsFill.warningCircle, p.danger, error ?? context.tr('m.pos.print.err.printer')),
      PrintPhase.unavailable => (PhosphorIconsRegular.printer, p.warning, context.tr('m.pos.status.unavailable')),
    };
    return Row(
      key: Key('pos.status.${phase.name}'),
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Flexible(
          child: Text(text, textAlign: TextAlign.center, style: context.text.titleSmall?.copyWith(color: color)),
        ),
      ],
    );
  }
}

class _EmailDialog extends StatefulWidget {
  const _EmailDialog();

  @override
  State<_EmailDialog> createState() => _EmailDialogState();
}

class _EmailDialogState extends State<_EmailDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final v = _controller.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
      setState(() => _error = context.tr('m.pos.emailInvalid'));
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('m.pos.emailReceipt')),
      content: TextField(
        key: const Key('pos.email.field'),
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        onSubmitted: (_) => _send(),
        decoration: InputDecoration(labelText: context.tr('m.pos.emailLabel'), errorText: _error),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('m.pos.cancel'))),
        FilledButton(onPressed: _send, child: Text(context.tr('m.pos.send'))),
      ],
    );
  }
}
