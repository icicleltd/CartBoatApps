import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../../core/config/env.dart';
import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/qr_labels.dart';
import '../../../data/models/inventory.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/net_image.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/auth_controller.dart';
import '../../../state/merchant_providers.dart';
import 'more_widgets.dart';
import 'report_export.dart';

/// QR codes: one for the shop (to put on the counter or door) and labels for products
/// (scan → the product page). Both open as A4 pages to download, share or print.
class QrScreen extends StatelessWidget {
  const QrScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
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
          title: Text(context.tr('m.qr.title')),
          bottom: TabBar(
            tabs: [
              Tab(text: context.tr('m.qr.tab.shop')),
              Tab(text: context.tr('m.qr.tab.products')),
            ],
          ),
        ),
        body: const TabBarView(children: [_ShopQr(), _ProductLabels()]),
      ),
    );
  }
}

void _openPages(BuildContext context, ReportFile file) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => ReportPreviewScreen(file: file)));

class _ShopQr extends ConsumerWidget {
  const _ShopQr();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final user = ref.watch(currentUserProvider);
    final shop = ref.watch(myShopProvider).value?.shop;
    final slug = shop?.slug ?? user?.shopSlug;
    final name = (shop?.name.trim().isNotEmpty == true ? shop!.name : user?.shopName) ?? '';
    if (slug == null || slug.isEmpty) {
      return EmptyState(
        icon: PhosphorIconsDuotone.qrCode,
        title: context.tr('m.qr.noShop'),
        message: context.tr('m.qr.noShopBody'),
      );
    }
    final link = shopLink(Env.webBaseUrl, slug);
    return ListView(
      padding: EdgeInsets.fromLTRB(Gap.page, 20, Gap.page, moreBottomPad(context)),
      children: [
        Text(
          context.tr('m.qr.shopHelp'),
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 20),
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.line),
            ),
            child: Column(
              children: [
                if (name.isNotEmpty) ...[
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium?.copyWith(color: const Color(0xFF0F1B24)),
                  ),
                  const SizedBox(height: 10),
                ],
                QrBox(data: link, size: 230, semanticLabel: context.tr('m.qr.shopQr')),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: SelectableText(
                link,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: context.tr('m.qr.copy'),
              icon: AppIcon(PhosphorIconsRegular.copy, size: 20, color: p.primary),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: link));
                if (context.mounted) AppToast.success(context, context.tr('m.qr.copied'));
              },
            ),
          ],
        ),
        const SizedBox(height: 20),
        PrimaryButton(
          label: context.tr('m.qr.poster'),
          icon: PhosphorIconsBold.printer,
          onPressed: () {
            final scan = context.tr('m.qr.scanLine');
            _openPages(
              context,
              ReportFile(
                titleKey: 'm.qr.poster',
                subtitleKey: 'm.qr.posterSub',
                baseName: 'cartboat-shop-qr-$slug',
                pages: () => renderShopPoster(shopName: name.isEmpty ? slug : name, link: link, scanLine: scan),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Only these open a working page when scanned: the product and the variant are on sale online.
bool labelReady(InventoryProduct p, InventoryVariant v) =>
    p.catalogActive && p.slug.isNotEmpty && v.isActive && v.isListedOnline && v.id.isNotEmpty;

class _ProductLabels extends ConsumerStatefulWidget {
  const _ProductLabels();

  @override
  ConsumerState<_ProductLabels> createState() => _ProductLabelsState();
}

class _ProductLabelsState extends ConsumerState<_ProductLabels> {
  final _search = TextEditingController();

  /// Picked variants, by [InventoryVariant.key].
  final _picked = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<QrLabel> _labels(List<InventoryProduct> all) => [
    for (final p in all)
      for (final v in p.variants)
        if (_picked.contains(v.key) && labelReady(p, v))
          QrLabel(
            link: productLink(Env.webBaseUrl, p.slug, v.id),
            name: p.name,
            detail: v.label,
            sku: v.sku,
            price: money(v.unitPrice),
          ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inv = ref.watch(allInventoryProvider);
    final q = _search.text.trim().toLowerCase();
    return inv.when(
      loading: () =>
          ListView(padding: const EdgeInsets.all(Gap.page), children: const [MoreSkeleton(rows: 6, height: 64)]),
      error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(allInventoryProvider)),
      data: (all) {
        final shown = [
          for (final prod in all)
            if (q.isEmpty ||
                prod.name.toLowerCase().contains(q) ||
                prod.variants.any((v) => v.sku.toLowerCase().contains(q)))
              prod,
        ];
        final ready = [
          for (final prod in shown)
            for (final v in prod.variants)
              if (labelReady(prod, v)) v.key,
        ];
        final labels = _labels(all);
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Gap.page, 14, Gap.page, 16),
                children: [
                  Text(context.tr('m.qr.labelsHelp'), style: context.text.bodySmall?.copyWith(color: p.muted)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: context.tr('m.stock.searchHint'),
                      prefixIcon: const AppIcon(PhosphorIconsRegular.magnifyingGlass, size: 20),
                    ),
                  ),
                  if (ready.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => setState(() {
                          final all = ready.every(_picked.contains);
                          all ? _picked.removeAll(ready) : _picked.addAll(ready);
                        }),
                        child: Text(context.tr(ready.every(_picked.contains) ? 'm.qr.clearAll' : 'm.qr.pickAll')),
                      ),
                    ),
                  if (shown.isEmpty)
                    EmptyState(
                      icon: PhosphorIconsDuotone.package,
                      title: context.tr(all.isEmpty ? 'm.stock.empty.title' : 'm.stock.noMatch.title'),
                      message: context.tr(all.isEmpty ? 'm.stock.empty.body' : 'm.stock.noMatch.body'),
                      compact: true,
                    ),
                  for (final prod in shown) ...[
                    for (final v in prod.variants)
                      _VariantPick(
                        product: prod,
                        variant: v,
                        picked: _picked.contains(v.key),
                        onChanged: (on) => setState(() => on ? _picked.add(v.key) : _picked.remove(v.key)),
                      ),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(Gap.page, 10, Gap.page, 10),
                decoration: BoxDecoration(
                  color: p.surface,
                  border: Border(top: BorderSide(color: p.line)),
                ),
                child: PrimaryButton(
                  label: context.tr('m.qr.makeLabels', {'n': labels.length}),
                  icon: PhosphorIconsBold.printer,
                  onPressed: labels.isEmpty
                      ? null
                      : () {
                          final title = context.tr('m.qr.labelsTitle');
                          _openPages(
                            context,
                            ReportFile(
                              titleKey: 'm.qr.labelsTitle',
                              subtitleKey: 'm.qr.labelsHelp',
                              baseName: 'cartboat-qr-labels',
                              pages: () => renderLabelPages(title, labels),
                            ),
                          );
                        },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _VariantPick extends StatelessWidget {
  const _VariantPick({required this.product, required this.variant, required this.picked, required this.onChanged});

  final InventoryProduct product;
  final InventoryVariant variant;
  final bool picked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ok = labelReady(product, variant);
    final detail = [
      if (variant.label.isNotEmpty) variant.label,
      if (variant.sku.isNotEmpty) context.tr('f.sku', {'sku': variant.sku}),
      money(variant.unitPrice),
    ].join(' · ');
    return CheckboxListTile(
      value: ok && picked,
      onChanged: ok ? (v) => onChanged(v ?? false) : null,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.trailing,
      secondary: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(width: 44, height: 44, child: NetImage(variant.image ?? product.image, decodeWidth: 44)),
      ),
      title: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
      subtitle: Text(
        ok ? detail : context.tr('m.qr.notOnline'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.text.bodySmall?.copyWith(color: ok ? p.muted : p.warning),
      ),
    );
  }
}
