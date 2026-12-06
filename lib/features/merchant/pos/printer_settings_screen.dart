import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/printing/print_flow.dart';
import '../../../core/printing/printer_settings.dart';
import '../../../core/printing/receipt_printer.dart';
import '../../../core/printing/receipt_renderer.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/sale.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../state/auth_controller.dart';
import '../../../state/merchant_providers.dart';
import 'printing_animation.dart';

/// Receipt printer options (paper, auto-print, copies, footer) and a test print.
class PrinterSettingsScreen extends ConsumerStatefulWidget {
  const PrinterSettingsScreen({super.key});

  @override
  ConsumerState<PrinterSettingsScreen> createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends ConsumerState<PrinterSettingsScreen> {
  late final TextEditingController _footer = TextEditingController(text: ref.read(printerSettingsProvider).footer);
  Future<PrinterStatus>? _status;
  PrintFlowController? _test;

  @override
  void initState() {
    super.initState();
    _checkPrinter();
  }

  @override
  void dispose() {
    _footer.dispose();
    _test?.dispose();
    super.dispose();
  }

  void _checkPrinter() => setState(() => _status = ref.read(receiptPrinterProvider).status());

  SaleReceipt _sample() {
    String t(String k) => Strings.active.t('m.pos.sample.$k');
    return SaleReceipt(
      id: '',
      code: 'T-0001',
      date: DateTime.now(),
      lines: [
        SaleLine(name: t('item1'), quantity: 2, unitPrice: 450, lineTotal: 900),
        SaleLine(name: t('item2'), quantity: 1, unitPrice: 1200, lineTotal: 1080, discountAmount: 120),
      ],
      grossAmount: 2100,
      discountTotal: 120,
      netAmount: 1980,
      paidAmount: 2000,
      dueAmount: 0,
      changeAmount: 20,
      paymentMethod: 'cash',
    );
  }

  Future<void> _testPrint() async {
    final settings = ref.read(printerSettingsProvider);
    final user = ref.read(currentUserProvider);
    final shop = ref.read(myShopProvider).value;
    _test?.dispose();
    final flow = PrintFlowController(
      printer: ref.read(receiptPrinterProvider),
      render: ref.read(receiptRenderProvider),
      settings: () => ref.read(printerSettingsProvider),
    );
    setState(() => _test = flow);
    await flow.start(
      ReceiptDocument(
        sale: _sample(),
        shop: ReceiptShopInfo(
          name: shop?.shop.name ?? user?.shopName ?? user?.name ?? '',
          address: shop?.address,
          phone: shop?.contactPhone,
        ),
        footer: settings.footer,
        showShopContact: settings.showShopContact,
      ),
      autoPrint: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final settings = ref.watch(printerSettingsProvider);
    final notifier = ref.read(printerSettingsProvider.notifier);
    final test = _test;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('m.pos.printerSettings'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 32),
        children: [
          SurfaceCard(
            child: FutureBuilder<PrinterStatus>(
              future: _status,
              builder: (context, snap) {
                final st = snap.data;
                final waiting = snap.connectionState != ConnectionState.done;
                final (Color c, String text) = waiting
                    ? (p.muted, context.tr('m.pos.printer.checking'))
                    : (st?.available ?? false)
                    ? (st!.warning ? p.warning : p.success, context.tr(st.warning ? 'm.pos.printer.problem' : 'm.pos.printer.ready'))
                    : (p.muted, context.tr('m.pos.printer.none'));
                return Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), shape: BoxShape.circle),
                      child: AppIcon(PhosphorIconsDuotone.printer, color: c, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(text, key: const Key('pos.printerStatus'), style: context.text.titleSmall),
                          if (!waiting && (st?.available ?? false) && st!.detail != null)
                            Text(st.detail!, style: context.text.bodySmall)
                          else if (!waiting)
                            Text(context.tr('m.pos.printer.noneHint'), style: context.text.bodySmall),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('m.pos.printer.recheck'),
                      onPressed: waiting ? null : _checkPrinter,
                      icon: AppIcon(PhosphorIconsRegular.arrowsClockwise, color: p.primary, size: 20),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('m.pos.paper'), style: context.text.titleSmall),
                const SizedBox(height: 4),
                Text(context.tr('m.pos.paperHint'), style: context.text.bodySmall),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final mm in const [58, 80]) ...[
                      if (mm == 80) const SizedBox(width: 8),
                      Expanded(
                        child: _Choice(
                          label: context.tr('m.pos.paperMm', {'mm': mm}),
                          selected: settings.paperMm == mm,
                          onTap: () => notifier.setPaper(mm),
                        ),
                      ),
                    ],
                  ],
                ),
                const Divider(height: 28),
                SwitchListTile.adaptive(
                  key: const Key('pos.autoPrint'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('m.pos.autoPrint')),
                  subtitle: Text(context.tr('m.pos.autoPrintHint')),
                  value: settings.autoPrint,
                  onChanged: notifier.setAutoPrint,
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('m.pos.showContact')),
                  value: settings.showShopContact,
                  onChanged: notifier.setShowShopContact,
                ),
                const SizedBox(height: 6),
                Text(context.tr('m.pos.copies'), style: context.text.titleSmall),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final n in const [1, 2, 3]) ...[
                      if (n > 1) const SizedBox(width: 8),
                      Expanded(
                        child: _Choice(label: '$n', selected: settings.copies == n, onTap: () => notifier.setCopies(n)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _footer,
                  maxLines: 2,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: notifier.setFooter,
                  decoration: InputDecoration(
                    labelText: context.tr('m.pos.footer'),
                    hintText: context.tr('m.pos.footerHint'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            key: const Key('pos.testPrint'),
            label: context.tr('m.pos.testPrint'),
            icon: PhosphorIconsBold.printer,
            onPressed: test != null && (test.phase == PrintPhase.printing || test.phase == PrintPhase.preparing)
                ? null
                : _testPrint,
          ),
          if (test != null) ...[
            const SizedBox(height: 18),
            ListenableBuilder(
              listenable: test,
              builder: (context, _) => Column(
                children: [
                  Center(child: PrintingAnimation(phase: test.phase, receipt: test.rendered?.image, maxPaperHeight: 320)),
                  const SizedBox(height: 10),
                  Text(
                    switch (test.phase) {
                      PrintPhase.printed => context.tr('m.pos.status.printed'),
                      PrintPhase.failed => test.error ?? context.tr('m.pos.print.err.printer'),
                      PrintPhase.unavailable => context.tr('m.pos.status.unavailable'),
                      _ => context.tr('m.pos.status.printing'),
                    },
                    textAlign: TextAlign.center,
                    style: context.text.titleSmall,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap});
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
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? p.primary : p.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(label, style: context.text.labelLarge?.copyWith(color: selected ? p.onPrimary : p.ink)),
      ),
    );
  }
}
