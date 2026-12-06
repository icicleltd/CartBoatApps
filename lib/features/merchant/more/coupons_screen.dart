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

/// Discount codes of the shop: create one, switch it on or off, remove it.
class CouponsScreen extends ConsumerWidget {
  const CouponsScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final created = await showMoreSheet<bool>(
      context,
      title: context.tr('m.more.cp.newTitle'),
      builder: (_) => const CreateCouponForm(),
    );
    if (created == true) ref.invalidate(shopCouponsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final list = ref.watch(shopCouponsProvider);
    return Scaffold(
      appBar: moreAppBar(
        context,
        context.tr('m.more.coupons'),
        actions: [
          CircleIconButton(
            tooltip: context.tr('m.more.cp.new'),
            icon: PhosphorIconsBold.plus,
            size: 40,
            iconSize: 18,
            onTap: () => _create(context, ref),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: p.primary,
        onRefresh: () async {
          ref.invalidate(shopCouponsProvider);
          await ref.read(shopCouponsProvider.future).then((_) {}).catchError((_) {});
        },
        child: list.when(
          loading: () => ListView(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page),
            children: const [MoreSkeleton(rows: 4, height: 120)],
          ),
          error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(shopCouponsProvider))]),
          data: (coupons) => coupons.isEmpty
              ? ListView(
                  children: [
                    SizedBox(
                      height: 380,
                      child: EmptyState(
                        icon: PhosphorIconsDuotone.ticket,
                        title: context.tr('m.more.cp.emptyTitle'),
                        message: context.tr('m.more.cp.emptyBody'),
                        actionLabel: context.tr('m.more.cp.new'),
                        onAction: () => _create(context, ref),
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, moreBottomPad(context)),
                  itemCount: coupons.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => CouponCard(coupon: coupons[i]),
                ),
        ),
      ),
    );
  }
}

/// "10% off, up to ৳200" / "৳100 off".
String couponOffer(BuildContext context, ShopCoupon c) {
  if (!c.isPercent) return context.tr('m.more.cp.offFlat', {'amount': money(c.value)});
  final base = context.tr('m.more.cp.offPercent', {'value': c.value % 1 == 0 ? c.value.toInt() : c.value});
  return c.maxDiscount == null ? base : '$base, ${context.tr('m.more.cp.upTo', {'amount': money(c.maxDiscount!)})}';
}

class CouponCard extends ConsumerStatefulWidget {
  const CouponCard({super.key, required this.coupon});
  final ShopCoupon coupon;

  @override
  ConsumerState<CouponCard> createState() => _CouponCardState();
}

class _CouponCardState extends ConsumerState<CouponCard> {
  late ShopCoupon _c = widget.coupon;
  bool _busy = false;

  @override
  void didUpdateWidget(covariant CouponCard old) {
    super.didUpdateWidget(old);
    if (old.coupon != widget.coupon) _c = widget.coupon;
  }

  Future<void> _toggle(bool on) async {
    final before = _c;
    setState(() {
      _busy = true;
      _c = _c.copyWith(isActive: on);
    });
    try {
      final saved = await ref.read(merchantReportsRepositoryProvider).setCouponActive(_c.id, on);
      if (mounted) setState(() => _c = saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _c = before);
      AppToast.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmMoreAction(
      context,
      title: context.tr('m.more.cp.deleteTitle', {'code': _c.code}),
      body: context.tr('m.more.cp.deleteBody'),
      confirmLabel: context.tr('m.more.cp.delete'),
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(merchantReportsRepositoryProvider).deleteCoupon(_c.id);
      if (!mounted) return;
      AppToast.success(context, context.tr('m.more.cp.deleted'));
      ref.invalidate(shopCouponsProvider);
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = DateTime.now();
    final c = _c;
    final String? state = c.isExpired(now)
        ? 'm.more.cp.expired'
        : c.usedUp
        ? 'm.more.cp.usedUp'
        : c.isUpcoming(now)
        ? 'm.more.cp.scheduled'
        : null;
    final live = c.isActive && state == null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: Radii.card,
        border: Border.all(color: live ? p.primary.withValues(alpha: 0.35) : p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(c.code, style: context.text.titleMedium?.copyWith(letterSpacing: 0.8)),
                    if (state != null) Pill(context.tr(state), color: p.warning, background: p.warningSoft, dense: true),
                  ],
                ),
              ),
              Semantics(
                label: context.tr('m.more.cp.active'),
                child: Switch(value: c.isActive, onChanged: _busy ? null : _toggle),
              ),
              PopupMenuButton<String>(
                tooltip: context.tr('m.more.cp.more'),
                onSelected: (v) {
                  if (v == 'delete') _delete();
                },
                itemBuilder: (menuContext) => [
                  PopupMenuItem(value: 'delete', child: Text(menuContext.tr('m.more.cp.delete'))),
                ],
              ),
            ],
          ),
          Text(couponOffer(context, c), style: context.text.titleSmall?.copyWith(color: p.primary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              if (c.minOrderAmount > 0)
                _Fact(PhosphorIconsRegular.shoppingBag, context.tr('m.more.cp.minOrder', {'amount': money(c.minOrderAmount)})),
              _Fact(
                PhosphorIconsRegular.users,
                c.usageLimit > 0
                    ? context.tr('m.more.cp.usedOf', {'used': c.usedCount, 'limit': c.usageLimit})
                    : context.tr('m.more.cp.usedFree', {'used': c.usedCount}),
              ),
              _Fact(
                PhosphorIconsRegular.calendar,
                c.expiresAt == null
                    ? context.tr('m.more.cp.noExpiry')
                    : context.tr('m.more.cp.expiresOn', {'date': shortDate(c.expiresAt!)}),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: 14, color: p.muted),
        const SizedBox(width: 5),
        Flexible(child: Text(text, style: context.text.bodySmall)),
      ],
    );
  }
}

final _codePattern = RegExp(r'^[A-Z0-9_-]{3,24}$');

/// Checks a coupon code the way the API does (letters, digits, `-`, `_`; 3-24 characters).
bool isValidCouponCode(String code) => _codePattern.hasMatch(code.trim().toUpperCase());

class CreateCouponForm extends ConsumerStatefulWidget {
  const CreateCouponForm({super.key});

  @override
  ConsumerState<CreateCouponForm> createState() => _CreateCouponFormState();
}

class _CreateCouponFormState extends ConsumerState<CreateCouponForm> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _value = TextEditingController();
  final _max = TextEditingController();
  final _min = TextEditingController();
  final _usage = TextEditingController(text: '0');
  final _perUser = TextEditingController(text: '1');
  bool _percent = true;
  DateTime? _expires;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_code, _value, _max, _min, _usage, _perUser]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _expires ?? now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 3)),
    );
    if (d != null) setState(() => _expires = DateTime(d.year, d.month, d.day, 23, 59, 59));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(merchantReportsRepositoryProvider)
          .createCoupon(
            code: _code.text,
            percent: _percent,
            value: double.parse(_value.text.trim()),
            maxDiscount: _percent && _max.text.trim().isNotEmpty ? double.tryParse(_max.text.trim()) : null,
            minOrderAmount: double.tryParse(_min.text.trim()) ?? 0,
            expiresAt: _expires,
            usageLimit: int.tryParse(_usage.text.trim()) ?? 0,
            perUserLimit: int.tryParse(_perUser.text.trim()) ?? 1,
          );
      if (!mounted) return;
      AppToast.success(context, context.tr('m.more.cp.created'));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.error(context, e);
    }
  }

  InputDecoration _dec(String key, {String? helper}) =>
      InputDecoration(labelText: context.tr(key), helperText: helper, helperMaxLines: 2);

  @override
  Widget build(BuildContext context) {
    final numbers = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            decoration: _dec('m.more.cp.code', helper: context.tr('m.more.cp.codeHelp')),
            validator: (v) => isValidCouponCode(v ?? '') ? null : context.tr('m.more.cp.codeBad'),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ChoiceChipTile(
                  label: context.tr('m.more.cp.percent'),
                  selected: _percent,
                  onTap: () => setState(() => _percent = true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChipTile(
                  label: context.tr('m.more.cp.flat'),
                  selected: !_percent,
                  onTap: () => setState(() => _percent = false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _value,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: numbers,
            textInputAction: TextInputAction.next,
            decoration: _dec(_percent ? 'm.more.cp.valuePercent' : 'm.more.cp.valueFlat'),
            validator: (v) {
              final n = double.tryParse((v ?? '').trim());
              if (n == null || n <= 0) return context.tr('m.more.cp.valueBad');
              if (_percent && n > 100) return context.tr('m.more.cp.percentBad');
              return null;
            },
          ),
          if (_percent) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _max,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: numbers,
              textInputAction: TextInputAction.next,
              decoration: _dec('m.more.cp.maxDiscount', helper: context.tr('m.more.cp.optional')),
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _min,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: numbers,
            textInputAction: TextInputAction.next,
            decoration: _dec('m.more.cp.minOrderField', helper: context.tr('m.more.cp.optional')),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _usage,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  textInputAction: TextInputAction.next,
                  decoration: _dec('m.more.cp.usageLimit'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _perUser,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  decoration: _dec('m.more.cp.perUser'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SecondaryButton(
            icon: PhosphorIconsBold.calendar,
            label: _expires == null
                ? context.tr('m.more.cp.pickExpiry')
                : context.tr('m.more.cp.expiresOn', {'date': shortDate(_expires!)}),
            onPressed: _pickDate,
          ),
          if (_expires != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _expires = null),
                child: Text(context.tr('m.more.cp.clearExpiry')),
              ),
            ),
          const SizedBox(height: 14),
          PrimaryButton(label: context.tr('m.more.cp.create'), loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}
