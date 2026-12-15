import 'package:flutter/material.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/inventory.dart';

// Column colours, as on the web inventory table: what is in inventory (blue),
// sold in the shop today (violet), sold online today (orange), all of today (plain).
const _violet = Color(0xFF7C3AED);
const _orange = Color(0xFFEA580C);
const _sky = Color(0xFF0284C7);
const _emerald = Color(0xFF059669);

/// A colour name as a dot ("Red" → red). Unknown names get no dot.
Color? swatchOf(String name) => switch (name.trim().toLowerCase()) {
  'red' || 'লাল' => const Color(0xFFDC2626),
  'blue' || 'নীল' => const Color(0xFF2563EB),
  'navy' => const Color(0xFF1E3A8A),
  'green' || 'সবুজ' => const Color(0xFF16A34A),
  'yellow' || 'হলুদ' => const Color(0xFFEAB308),
  'orange' || 'কমলা' => const Color(0xFFEA580C),
  'purple' || 'বেগুনি' => const Color(0xFF7C3AED),
  'pink' || 'গোলাপি' => const Color(0xFFDB2777),
  'black' || 'কালো' => const Color(0xFF111827),
  'white' || 'সাদা' => const Color(0xFFF9FAFB),
  'gray' || 'grey' || 'ধূসর' => const Color(0xFF9CA3AF),
  'brown' || 'বাদামি' => const Color(0xFF92400E),
  'maroon' => const Color(0xFF7F1D1D),
  'golden' || 'gold' => const Color(0xFFCA8A04),
  'silver' => const Color(0xFFC0C0C0),
  _ => null,
};

/// Each variant of a product in a row of coloured boxes: how many are in inventory, sold in
/// the shop today, sold online today, and sold in all today. Low counts turn amber, none red.
class VariantStockTable extends StatelessWidget {
  const VariantStockTable({super.key, required this.product});
  final InventoryProduct product;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final vs = product.variants;
    final head = context.text.labelSmall?.copyWith(color: p.muted, fontWeight: FontWeight.w700, height: 1.15);
    Widget h(String key, Color color) => Expanded(
      child: Text(
        context.tr(key),
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: head?.copyWith(color: color),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(flex: 2, child: Text(context.tr('m.stock.t.variant'), maxLines: 1, style: head)),
            h('m.stock.t.have', _sky),
            h('m.stock.t.pos', _violet),
            h('m.stock.t.online', _orange),
            h('m.stock.t.today', p.ink),
          ],
        ),
        const SizedBox(height: 6),
        for (final v in vs) ...[
          _Row(
            label: v.label.isEmpty ? context.tr('m.stock.variant.default') : v.label,
            swatch: v.attributes
                .where((a) => a.key.toLowerCase() == 'color' || a.key.toLowerCase() == 'colour')
                .map((a) => swatchOf(a.value))
                .firstOrNull,
            have: v.stock,
            haveColor: v.isOut ? p.danger : (v.isLow ? p.warning : _sky),
            pos: v.todayPos,
            online: v.todayOnline,
          ),
          const SizedBox(height: 4),
        ],
        if (vs.length > 1)
          _Row(
            label: context.tr('m.stock.t.total'),
            have: product.totalStock,
            haveColor: _sky,
            pos: vs.fold(0, (a, v) => a + v.todayPos),
            online: vs.fold(0, (a, v) => a + v.todayOnline),
            strong: true,
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.have,
    required this.haveColor,
    required this.pos,
    required this.online,
    this.swatch,
    this.strong = false,
  });

  final String label;
  final Color? swatch;
  final int have;
  final Color haveColor;
  final int pos;
  final int online;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Row(
            children: [
              if (swatch != null) ...[
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.line),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: (strong ? context.text.labelMedium : context.text.bodySmall)?.copyWith(
                    fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                    color: p.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
        _Box(value: have, color: haveColor, strong: strong),
        _Box(value: pos, color: _violet, strong: strong),
        _Box(value: online, color: _orange, strong: strong),
        _Box(value: pos + online, color: p.ink, strong: strong),
      ],
    );
  }
}

/// A number in a box tinted with its column colour; zero is faded.
class _Box extends StatelessWidget {
  const _Box({required this.value, required this.color, this.strong = false});
  final int value;
  final Color color;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final zero = value == 0;
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: zero ? 0.05 : 0.13),
          borderRadius: BorderRadius.circular(8),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$value',
            maxLines: 1,
            style: context.text.labelLarge?.copyWith(
              color: color.withValues(alpha: zero ? 0.4 : 1),
              fontWeight: strong ? FontWeight.w900 : FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// What a product's inventory is worth: at what you paid, and at what you sell for.
class ProductStockMoney extends StatelessWidget {
  const ProductStockMoney({super.key, required this.product});
  final InventoryProduct product;

  @override
  Widget build(BuildContext context) {
    final cost = product.variants.fold<double>(0, (a, v) => a + v.buyingPrice * v.stock);
    final sell = product.variants.fold<double>(0, (a, v) => a + v.sellingPrice * v.stock);
    Widget box(String key, double amount, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(key),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                money(amount),
                maxLines: 1,
                style: context.text.labelLarge?.copyWith(color: color, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        box('m.stock.t.costValue', cost, _sky),
        const SizedBox(width: 8),
        box('m.stock.t.sellValue', sell, _emerald),
      ],
    );
  }
}

/// The money in inventory, written out as a sum: selling-price total − buying-price total
/// = the profit if everything sells.
class InventoryMoney extends StatelessWidget {
  const InventoryMoney({super.key, required this.cost, required this.value, required this.profit});
  final double cost;
  final double value;
  final double profit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget line(String sign, String key, String hintKey, double amount, Color color, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 18,
            child: Text(sign, style: context.text.titleSmall?.copyWith(color: p.muted)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(key),
                  style: (strong ? context.text.titleSmall : context.text.bodyMedium)?.copyWith(
                    fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                Text(context.tr(hintKey), style: context.text.bodySmall?.copyWith(color: p.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            money(amount),
            style: (strong ? context.text.titleMedium : context.text.titleSmall)?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line('', 'm.stock.sum.value', 'm.stock.sum.valueHint', value, _emerald),
        line('−', 'm.stock.sum.cost', 'm.stock.sum.costHint', cost, _sky),
        Divider(height: 14, color: p.line),
        line(
          '=',
          'm.stock.sum.profit',
          'm.stock.sum.profitHint',
          profit,
          profit < 0 ? p.danger : p.success,
          strong: true,
        ),
      ],
    );
  }
}
