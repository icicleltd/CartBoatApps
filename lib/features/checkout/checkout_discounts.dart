import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/loyalty.dart';
import '../../data/repositories/loyalty_repository.dart';
import '../../shared/widgets/common.dart';
import '../../state/auth_controller.dart';
import '../../state/cart_controller.dart';
import '../../state/engagement_providers.dart';
import '../../core/l10n/strings.dart';

/// What the buyer chose to apply. These are PREVIEW numbers: `POST /orders`
/// re-checks the coupon and points and re-prices everything on the server.
class DiscountSelection {
  const DiscountSelection({this.couponCode, this.couponDiscount = 0, this.points = 0, this.pointsDiscount = 0});

  final String? couponCode;
  final double couponDiscount;
  final int points;
  final double pointsDiscount;

  static const none = DiscountSelection();

  /// Combined discount, never more than the items subtotal (the server caps it
  /// the same way so shipping is always charged).
  double total(double itemsSubtotal) => (couponDiscount + pointsDiscount).clamp(0, itemsSubtotal).toDouble();
}

/// "Coupon & points" card for checkout.
class CheckoutDiscounts extends ConsumerStatefulWidget {
  const CheckoutDiscounts({super.key, required this.summary, required this.onChanged});

  final CartSummary summary;
  final ValueChanged<DiscountSelection> onChanged;

  @override
  ConsumerState<CheckoutDiscounts> createState() => _CheckoutDiscountsState();
}

class _CheckoutDiscountsState extends ConsumerState<CheckoutDiscounts> {
  final _code = TextEditingController();
  bool _checking = false;
  String? _error;
  String? _appliedCode;
  double _couponDiscount = 0;
  int _points = 0;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  DiscountSelection _selection(ProgramSettings? s) => DiscountSelection(
    couponCode: _appliedCode,
    couponDiscount: _couponDiscount,
    points: _points,
    pointsDiscount: _points * (s?.pointValueBdt ?? 1),
  );

  void _emit(ProgramSettings? s) => widget.onChanged(_selection(s));

  Future<void> _apply(ProgramSettings? settings) async {
    final code = _code.text.trim();
    if (code.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final items = [
        for (final g in widget.summary.groups)
          for (final i in g.items) {'variantId': i.variantId, 'quantity': i.quantity},
      ];
      final result = await ref.read(loyaltyRepositoryProvider).validateCoupon(code: code, items: items);
      if (!mounted) return;
      if (!result.valid) {
        setState(() {
          _checking = false;
          _error = result.message.isEmpty ? context.tr('val.couponCant') : result.message;
        });
        return;
      }
      HapticFeedback.mediumImpact();
      setState(() {
        _checking = false;
        _appliedCode = code.toUpperCase();
        _couponDiscount = result.discountAmount;
        // a bigger coupon may leave less room for points
        _points = math.min(_points, _maxPoints(settings, _balance(), couponDiscount: _couponDiscount));
      });
      _emit(settings);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = ApiException.from(e).message;
      });
    }
  }

  void _removeCoupon(ProgramSettings? settings) {
    setState(() {
      _appliedCode = null;
      _couponDiscount = 0;
      _error = null;
      _code.clear();
    });
    _emit(settings);
  }

  int _balance() => ref.read(isSignedInProvider) ? (ref.read(loyaltyProvider).value?.balance ?? 0) : 0;

  /// Most points usable on this cart: balance, the "% of the order" cap, and
  /// whatever the coupon hasn't already discounted.
  int _maxPoints(ProgramSettings? s, int balance, {double couponDiscount = 0}) {
    if (s == null || !s.loyaltyEnabled || s.pointValueBdt <= 0) return 0;
    final sub = widget.summary.subtotal;
    final byPercent = sub * s.maxRedeemPercent / 100;
    final byRoom = sub - couponDiscount;
    final capBdt = math.min(byPercent, byRoom);
    if (capBdt <= 0) return 0;
    return math.min(balance, (capBdt / s.pointValueBdt).floor());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final signedIn = ref.watch(isSignedInProvider);
    final account = signedIn ? ref.watch(loyaltyProvider).value : null;
    final settings = account?.settings;
    final maxPoints = _maxPoints(settings, account?.balance ?? 0, couponDiscount: _couponDiscount);
    if (_points > maxPoints) {
      // balance / cap shrank (e.g. coupon applied): clamp quietly after this frame
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _points = maxPoints);
        _emit(settings);
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('f.coupon_code'), style: context.text.labelLarge),
        const SizedBox(height: 8),
        if (_appliedCode == null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _apply(settings),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  decoration: InputDecoration(
                    hintText: context.tr('f.enter_code'),
                    prefixIcon: const AppIcon(PhosphorIconsBold.percent, size: 18),
                    errorText: _error,
                    errorMaxLines: 2,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 96,
                child: PrimaryButton(
                  label: context.tr('f.apply'),
                  height: 56,
                  loading: _checking,
                  onPressed: () => _apply(settings),
                ),
              ),
            ],
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.successSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.success.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                AppIcon(PhosphorIconsFill.checkCircle, color: p.success, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_appliedCode!, style: context.text.titleSmall),
                      Text(
                        context.tr('f.you_save', {'couponDiscount': money(_couponDiscount)}),
                        style: context.text.bodySmall?.copyWith(color: p.success),
                      ),
                    ],
                  ),
                ),
                TextButton(onPressed: () => _removeCoupon(settings), child: Text(context.tr('f.remove'))),
              ],
            ),
          ),
        const SizedBox(height: 18),
        Divider(color: p.line, height: 1),
        const SizedBox(height: 14),
        Text(context.tr('f.reward_points'), style: context.text.labelLarge),
        const SizedBox(height: 8),
        if (!signedIn)
          Row(
            children: [
              Expanded(child: Text(context.tr('f.sign_in_to_pay_with_your'), style: context.text.bodyMedium)),
              TextButton(onPressed: () => context.push(Paths.login), child: Text(context.tr('f.sign_in'))),
            ],
          )
        else if (account == null)
          Text(context.tr('f.checking_your_points'), style: context.text.bodySmall)
        else if (!account.settings.loyaltyEnabled)
          Text(context.tr('f.paying_with_points_is_paused_right'), style: context.text.bodyMedium)
        else if (account.balance <= 0)
          Text(context.tr('f.you_have_no_points_yet_earn'), style: context.text.bodyMedium)
        else if (maxPoints <= 0)
          Text(
            context.tr('f.you_have_points_but_they_can', {'balance': account.balance}),
            style: context.text.bodyMedium,
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('f.you_have_points', {
                        'balance': account.balance,
                        'balanceValueBdt': money(account.balanceValueBdt),
                      }),
                      style: context.text.bodyMedium,
                    ),
                  ),
                  Text(
                    _points == 0
                        ? context.tr('f.not_using')
                        : context.tr('f.using', {
                            'points': _points,
                            'pointValueBdt': money(_points * account.settings.pointValueBdt),
                          }),
                    style: context.text.labelMedium?.copyWith(color: _points == 0 ? p.muted : p.success),
                  ),
                ],
              ),
              Slider(
                value: _points.toDouble().clamp(0, maxPoints.toDouble()),
                max: maxPoints.toDouble(),
                divisions: maxPoints > 1 && maxPoints <= 200 ? maxPoints : null,
                label: '$_points',
                onChanged: (v) {
                  setState(() => _points = v.round());
                  _emit(settings);
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _points == 0
                        ? null
                        : () {
                            setState(() => _points = 0);
                            _emit(settings);
                          },
                    child: Text(context.tr('f.don_t_use')),
                  ),
                  Text(
                    context.tr('f.up_to_of_items', {
                      'maxRedeemPercent': account.settings.maxRedeemPercent.toStringAsFixed(0),
                    }),
                    style: context.text.bodySmall,
                  ),
                  TextButton(
                    onPressed: _points == maxPoints
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            setState(() => _points = maxPoints);
                            _emit(settings);
                          },
                    child: Text(context.tr('f.use_max')),
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}
