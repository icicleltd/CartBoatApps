import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/config/env.dart';
import '../../core/network/api_client.dart';
import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import 'payment_webview_screen.dart' show PaymentExit;
import '../../core/storage/prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/order.dart';
import '../../data/repositories/order_repository.dart';
import '../../shared/widgets/animated_money.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/content_width.dart';
import '../../shared/widgets/net_image.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/cart_controller.dart';
import '../../state/engagement_providers.dart';
import '../../state/preferences.dart';
import 'checkout_discounts.dart';

enum _PayOutcome { paid, failed, unknown, left }

enum _ConfirmChoice { retry, orders }

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _recipient = TextEditingController();
  final _recipientPhone = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _zip = TextEditingController();
  final _note = TextEditingController();

  bool _sameAsContact = true;
  String _payment = PaymentMethodOption.all.first.value;
  bool _placing = false;
  DiscountSelection _discounts = DiscountSelection.none;
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    final last = ref.read(lastCheckoutProvider);
    _name.text = (last['name'] as String?) ?? user?.name ?? '';
    _phone.text = (last['phone'] as String?) ?? user?.phone ?? '';
    _email.text = (last['email'] as String?) ?? user?.email ?? '';
    _address.text = (last['address'] as String?) ?? '';
    _city.text = (last['city'] as String?) ?? '';
    _zip.text = (last['zip'] as String?) ?? '';
    // Prices and stock may have changed since the item was added.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPrices());
  }

  Future<void> _refreshPrices() async {
    try {
      final buyNow = ref.read(buyNowProvider) != null;
      final changed = buyNow
          ? await ref.read(buyNowProvider.notifier).refreshPrice()
          : await ref.read(cartProvider.notifier).refreshPrices();
      if (changed && mounted) {
        AppToast.show(
          context,
          message: 'Some prices or stock levels were updated',
          icon: PhosphorIconsFill.warningCircle,
          bottomOffset: 110,
        );
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _recipient, _recipientPhone, _address, _city, _zip, _note]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  BuildContext? _firstInvalid(BuildContext? root) {
    BuildContext? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is FormFieldState && (e.state as FormFieldState).hasError) {
        found = e;
        return;
      }
      e.visitChildren(visit);
    }

    (root as Element?)?.visitChildren(visit);
    return found;
  }

  String? _required(String? v, String label) => (v == null || v.trim().isEmpty) ? '$label is required' : null;

  String? _phoneRule(String? v) {
    if (v == null || v.trim().isEmpty) return 'Phone number is required';
    final digits = v.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10 || digits.length > 15) return 'Enter a valid phone number';
    return null;
  }

  String? _emailRule(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim()) ? null : 'Enter a valid email';
  }

  Future<void> _placeOrder() async {
    // A second tap while an order is in flight must never create a second order.
    if (_placing) return;
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      HapticFeedback.heavyImpact();
      // Bring the first invalid field into view.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final field = _firstInvalid(_form.currentContext);
        if (field != null) {
          Scrollable.ensureVisible(field, duration: Motion.slow, curve: Motion.emphasized, alignment: 0.2);
        }
      });
      AppToast.show(
        context,
        message: 'Please fix the highlighted fields',
        icon: PhosphorIconsFill.warningCircle,
        tone: ToastTone.error,
        bottomOffset: 110,
      );
      return;
    }
    final summary = ref.read(checkoutSummaryProvider);
    if (summary.groups.isEmpty) return;
    final soldOut = [for (final g in summary.groups) ...g.items.where((i) => i.stock <= 0)];
    if (soldOut.isNotEmpty) {
      HapticFeedback.heavyImpact();
      AppToast.show(
        context,
        message: '${soldOut.first.name} is out of stock. Remove it to continue.',
        icon: PhosphorIconsFill.warningCircle,
        tone: ToastTone.error,
        bottomOffset: 110,
      );
      return;
    }

    setState(() => _placing = true);
    final shipping = {
      'name': _sameAsContact ? _name.text.trim() : _recipient.text.trim(),
      'phone': _sameAsContact ? _phone.text.trim() : _recipientPhone.text.trim(),
      'address': _address.text.trim(),
      'city': _city.text.trim(),
      'zip': _zip.text.trim().isEmpty ? null : _zip.text.trim(),
    };
    final repo = ref.read(orderRepositoryProvider);

    PlacedOrder placed;
    try {
      // One request; the backend splits the cart into per-seller sub-orders.
      placed = await repo.create({
        'phone': _phone.text.trim(),
        'name': _name.text.trim(),
        'email': _email.text.trim().isEmpty ? null : _email.text.trim(),
        'items': [
          for (final g in summary.groups)
            for (final i in g.items) {'variantId': i.variantId, 'quantity': i.quantity},
        ],
        'shippingAddress': shipping,
        'paymentMethod': _payment,
        'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
        'platform': 'mobile',
        // The server re-validates both and re-prices the order.
        if (_discounts.couponCode != null) 'couponCode': _discounts.couponCode,
        if (_discounts.points > 0) 'redeemPoints': _discounts.points,
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _placing = false);
      HapticFeedback.heavyImpact();
      AppToast.error(context, ApiException.from(e));
      return;
    }
    if (!mounted) return;

    ref.read(prefsProvider).writeJsonList(PrefKeys.lastCheckout, [
      {
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        'address': _address.text.trim(),
        'city': _city.text.trim(),
        'zip': _zip.text.trim(),
      },
    ]);
    ref.invalidate(lastCheckoutProvider);
    ref.invalidate(loyaltyProvider); // points were spent / will be earned

    // Online methods: pay through SSLCommerz before touching the cart. The
    // server only marks the order paid after verifying with the gateway.
    if (placed.needsOnlinePayment) {
      var outcome = await _payOnline(repo, placed);
      // Not confirmed yet: never claim "not charged" and never place a second order.
      while (mounted && outcome == _PayOutcome.unknown) {
        final choice = await _askConfirmingPayment();
        if (!mounted) return;
        if (choice == _ConfirmChoice.orders) {
          setState(() => _placing = false);
          context.go(Paths.orders); // the cart stays until the payment is confirmed
          return;
        }
        outcome = await _verifyPayment(repo, placed.tranId!);
      }
      if (!mounted) return;
      if (outcome != _PayOutcome.paid) {
        setState(() => _placing = false);
        AppToast.show(
          context,
          message: outcome == _PayOutcome.left
              ? 'Payment not completed. Your unpaid order will be released automatically.'
              : 'The payment did not go through, so this order was cancelled. You were not charged.',
          icon: PhosphorIconsFill.warningCircle,
          tone: ToastTone.error,
          bottomOffset: 110,
        );
        return;
      }
    }

    if (ref.read(buyNowProvider) != null) {
      ref.read(buyNowProvider.notifier).clear(); // "Buy now": the cart was never touched
    } else {
      final cart = ref.read(cartProvider.notifier);
      for (final g in summary.groups) {
        for (final i in g.items) {
          cart.remove(i.variantId);
        }
      }
    }
    HapticFeedback.heavyImpact();
    final query = {
      if (placed.id.isNotEmpty) 'orderId': placed.id,
      if (placed.trackingToken != null && placed.trackingToken!.isNotEmpty) 't': placed.trackingToken!,
    };
    context.go(
      Uri(path: Paths.orderSuccess, queryParameters: query.isEmpty ? null : query).toString(),
      extra: [placed],
    );
  }

  /// Opens the gateway, then asks the server what really happened. The WebView's
  /// own result is only a hint (it can be wrong, skipped or killed).
  Future<_PayOutcome> _payOnline(OrderRepository repo, PlacedOrder placed) async {
    PaymentExit? exit;
    try {
      exit = await context.push<PaymentExit>(Paths.payment, extra: placed.paymentUrl);
    } catch (_) {}
    if (!mounted) return _PayOutcome.unknown;
    if (exit == PaymentExit.left) {
      // The person chose to leave: one quick check (they may have paid a moment
      // ago), but no 15-second wait. Anything but `paid` is final for this attempt.
      final quick = await _verifyPayment(repo, placed.tranId!, attempts: 1);
      return quick == _PayOutcome.paid ? quick : _PayOutcome.left;
    }
    return _verifyPayment(repo, placed.tranId!);
  }

  /// Polls `/payments/status/:tranId` with a growing delay (1s, 2s, 3s, …).
  /// `pending` or a network error both mean "don't know yet".
  Future<_PayOutcome> _verifyPayment(OrderRepository repo, String tranId, {int attempts = 6}) async {
    for (var i = 0; i < attempts; i++) {
      try {
        final status = await repo.paymentStatus(tranId);
        if (status == 'paid') return _PayOutcome.paid;
        if (status == 'failed' || status == 'refunded') return _PayOutcome.failed;
      } catch (_) {
        // offline / 5xx: treat as unknown and keep trying
      }
      if (i < attempts - 1) await Future<void>.delayed(Duration(seconds: i + 1));
      if (!mounted) return _PayOutcome.unknown;
    }
    return _PayOutcome.unknown;
  }

  Future<_ConfirmChoice> _askConfirmingPayment() async {
    final choice = await showDialog<_ConfirmChoice>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Confirming your payment'),
          content: const Text(
            'We have not heard back from the payment provider yet. If you already paid, it can take a '
            'minute to show up, and your order is safe. Please do not place the order again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, _ConfirmChoice.orders),
              child: const Text('Go to my orders'),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx, _ConfirmChoice.retry), child: const Text('Check again')),
          ],
        ),
      ),
    );
    return choice ?? _ConfirmChoice.orders;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final summary = ref.watch(checkoutSummaryProvider);

    if (summary.groups.isEmpty && !_placing) {
      return Scaffold(
        appBar: _appBar(context),
        body: EmptyState(
          title: context.tr('checkout.empty.title'),
          message: context.tr('checkout.empty.message'),
          actionLabel: context.tr('checkout.empty.action'),
          onAction: () => context.go(Paths.home),
        ),
      );
    }

    Widget section(int i, String title, IconData icon, Widget child) =>
        Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: SurfaceCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(10)),
                          child: AppIcon(icon, size: 17, color: p.primary),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(title, style: context.text.titleMedium)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    child,
                  ],
                ),
              ),
            )
            .animate()
            .fadeIn(delay: (60 * i).ms, duration: 360.ms)
            .slideY(begin: 0.05, delay: (60 * i).ms, duration: 480.ms, curve: Motion.emphasized);

    return PopScope(
      // While the order request / payment check is running, leaving would lose the result.
      canPop: !_placing,
      child: Scaffold(
        appBar: _appBar(context),
        body: Form(
          key: _form,
          autovalidateMode: _autovalidate,
          // Not a lazy ListView: every field must stay mounted so validation
          // covers sections that are scrolled off-screen.
          child: ContentWidth(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  section(
                    0,
                    'Contact',
                    PhosphorIconsBold.user,
                    Column(
                      children: [
                        _Field(
                          controller: _name,
                          label: 'Full name',
                          icon: PhosphorIconsRegular.user,
                          validator: (v) => _required(v, 'Name'),
                          textCapitalization: TextCapitalization.words,
                          autofill: const [AutofillHints.name],
                        ),
                        _Field(
                          controller: _phone,
                          label: 'Phone',
                          icon: PhosphorIconsRegular.phone,
                          validator: _phoneRule,
                          keyboard: TextInputType.phone,
                          autofill: const [AutofillHints.telephoneNumber],
                          hint: '+8801XXXXXXXXX',
                        ),
                        _Field(
                          controller: _email,
                          label: 'Email (optional)',
                          hint: "Skip it and we'll SMS your tracking link",
                          icon: PhosphorIconsRegular.envelopeSimple,
                          validator: _emailRule,
                          keyboard: TextInputType.emailAddress,
                          autofill: const [AutofillHints.email],
                          last: true,
                        ),
                      ],
                    ),
                  ),
                  section(
                    1,
                    'Delivery address',
                    PhosphorIconsBold.mapPin,
                    Column(
                      children: [
                        _ToggleRow(
                          title: 'I am the recipient',
                          subtitle: 'Use my contact details for the recipient',
                          value: _sameAsContact,
                          onChanged: (v) => setState(() => _sameAsContact = v),
                        ),
                        AnimatedSize(
                          duration: Motion.medium,
                          curve: Motion.emphasized,
                          alignment: Alignment.topCenter,
                          child: _sameAsContact
                              ? const SizedBox(width: double.infinity, height: 14)
                              : Padding(
                                  padding: const EdgeInsets.only(top: 14),
                                  child: Column(
                                    children: [
                                      _Field(
                                        controller: _recipient,
                                        label: 'Recipient name',
                                        icon: PhosphorIconsRegular.userCircle,
                                        validator: (v) => _required(v, 'Recipient name'),
                                        textCapitalization: TextCapitalization.words,
                                      ),
                                      _Field(
                                        controller: _recipientPhone,
                                        label: 'Recipient phone',
                                        icon: PhosphorIconsRegular.phone,
                                        validator: _phoneRule,
                                        keyboard: TextInputType.phone,
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        _Field(
                          controller: _address,
                          label: 'Street address',
                          icon: PhosphorIconsRegular.house,
                          validator: (v) => _required(v, 'Address'),
                          maxLines: 2,
                          autofill: const [AutofillHints.fullStreetAddress],
                          hint: 'House, road, area',
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: _Field(
                                controller: _city,
                                label: 'City',
                                icon: PhosphorIconsRegular.buildings,
                                validator: (v) => _required(v, 'City'),
                                textCapitalization: TextCapitalization.words,
                                autofill: const [AutofillHints.addressCity],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: _Field(
                                controller: _zip,
                                label: 'ZIP',
                                keyboard: TextInputType.number,
                                autofill: const [AutofillHints.postalCode],
                                last: true,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  section(
                    2,
                    'Payment',
                    PhosphorIconsBold.wallet,
                    Column(
                      children: [
                        for (final m in PaymentMethodOption.all)
                          _PaymentTile(
                            option: m,
                            selected: _payment == m.value,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _payment = m.value);
                            },
                          ),
                      ],
                    ),
                  ),
                  section(
                    3,
                    'Coupon & points',
                    PhosphorIconsBold.percent,
                    CheckoutDiscounts(summary: summary, onChanged: (d) => setState(() => _discounts = d)),
                  ),
                  section(
                    4,
                    'Order note',
                    PhosphorIconsBold.notePencil,
                    _Field(
                      controller: _note,
                      label: 'Anything the shop should know? (optional)',
                      maxLines: 3,
                      last: true,
                    ),
                  ),
                  section(5, 'Review', PhosphorIconsBold.receipt, _Review(summary: summary, discounts: _discounts)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppIcon(PhosphorIconsFill.shieldCheck, size: 15, color: p.muted),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Your details are only shared with the shops you buy from',
                          style: context.text.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: Container(
          padding: EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, MediaQuery.paddingOf(context).bottom + 12),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(top: BorderSide(color: p.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('To pay', style: context.text.bodySmall),
                    AnimatedMoney(summary.total - _discounts.total(summary.subtotal), style: context.text.titleLarge),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: PrimaryButton(label: context.tr('checkout.place'), loading: _placing, onPressed: _placeOrder),
              ),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _appBar(BuildContext context) {
    final p = context.palette;
    return AppBar(
      leadingWidth: 64,
      leading: Center(
        child: CircleIconButton(
          tooltip: 'Back',
          icon: PhosphorIconsBold.arrowLeft,
          size: 40,
          iconSize: 18,
          onTap: () {
            if (_placing) return;
            context.popOrHome();
          },
        ),
      ),
      title: Text(context.tr('checkout.title')),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Pill('Secure', icon: PhosphorIconsFill.lockSimple, color: p.success, background: p.successSoft),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.icon,
    this.validator,
    this.keyboard,
    this.maxLines = 1,
    this.hint,
    this.textCapitalization = TextCapitalization.none,
    this.autofill,
    this.last = false,
  });

  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final String? Function(String?)? validator;
  final TextInputType? keyboard;
  final int maxLines;
  final String? hint;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofill;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: TextFormField(
        controller: controller,
        validator: validator,
        keyboardType: maxLines > 1 ? TextInputType.multiline : keyboard,
        maxLines: maxLines,
        minLines: 1,
        textCapitalization: textCapitalization,
        autofillHints: autofill,
        textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
        style: context.text.bodyLarge?.copyWith(color: context.palette.ink),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: icon == null ? null : AppIcon(icon, size: 20),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.title, required this.subtitle, required this.value, required this.onChanged});

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    // One screen-reader node: "<title>, <subtitle>, switch, on/off".
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall),
                Text(subtitle, style: context.text.bodySmall),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.option, required this.selected, required this.onTap});

  final PaymentMethodOption option;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => switch (option.value) {
    'cash_on_delivery' => PhosphorIconsDuotone.money,
    'mobile_banking' => PhosphorIconsDuotone.deviceMobileCamera,
    'card' => PhosphorIconsDuotone.creditCard,
    _ => PhosphorIconsDuotone.globe,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      selected: selected,
      scale: 0.98,
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.emphasized,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? p.primarySoft : p.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? p.primary : p.line, width: selected ? 1.8 : 1.2),
        ),
        child: Row(
          children: [
            AppIcon(_icon, color: selected ? p.primary : p.inkSoft, size: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(option.label, style: context.text.titleSmall),
                  Text(option.hint, style: context.text.bodySmall),
                ],
              ),
            ),
            AnimatedContainer(
              duration: Motion.medium,
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? p.primary : p.line, width: selected ? 6.5 : 2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Review extends StatelessWidget {
  const _Review({required this.summary, required this.discounts});
  final CartSummary summary;
  final DiscountSelection discounts;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < summary.groups.length; i++) ...[
          Row(
            children: [
              AppIcon(PhosphorIconsFill.storefront, size: 14, color: p.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  summary.groups[i].sellerName ?? 'Shop ${i + 1}',
                  style: context.text.labelMedium?.copyWith(color: p.muted),
                ),
              ),
              Text(
                '${summary.groups[i].items.length} item${summary.groups[i].items.length == 1 ? '' : 's'}',
                style: context.text.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 54,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: summary.groups[i].items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, j) {
                final item = summary.groups[i].items[j];
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(width: 54, height: 54, child: NetImage(item.image, decodeWidth: 80)),
                    ),
                    if (item.quantity > 1)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Pill('×${item.quantity}', color: p.background, background: p.ink, dense: true),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),
        ],
        Divider(color: p.line),
        const SizedBox(height: 6),
        SummaryRow('Subtotal', _m(summary.subtotal)),
        SummaryRow('Delivery (${summary.groups.length} × ${_m(Env.shippingPerSeller)})', _m(summary.shipping)),
        if (summary.savings > 0) SummaryRow('You save', '−${_m(summary.savings)}', valueColor: context.palette.success),
        if (discounts.couponDiscount > 0)
          SummaryRow(
            'Coupon ${discounts.couponCode ?? ''}'.trim(),
            '−${_m(discounts.couponDiscount)}',
            valueColor: context.palette.success,
          ),
        if (discounts.pointsDiscount > 0)
          SummaryRow(
            'Points (${discounts.points})',
            '−${_m(discounts.pointsDiscount)}',
            valueColor: context.palette.success,
          ),
        const SizedBox(height: 4),
        SummaryRow('Total', _m(summary.total - discounts.total(summary.subtotal)), emphasize: true),
      ],
    );
  }

  String _m(double v) => money(v.roundToDouble());
}
