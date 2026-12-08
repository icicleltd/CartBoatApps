import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/auth_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/toast.dart';
import '../auth/auth_widgets.dart';
import '../../core/l10n/strings.dart';

class BecomeSellerScreen extends StatelessWidget {
  const BecomeSellerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: context.tr('f.open_your_shop'),
      subtitle: context.tr('f.sell_to_shoppers_across_cartboat_setup'),
      headerIcon: PhosphorIconsDuotone.storefront,
      closeIcon: PhosphorIconsBold.arrowLeft,
      onClose: () => context.popOrHome(),
      children: const [SellerSignupForm()],
    );
  }
}

/// The shop sign-up: perks, shop details and the button that emails a code. Used on its own
/// screen and as the Merchant tab of Create account.
class SellerSignupForm extends ConsumerStatefulWidget {
  const SellerSignupForm({super.key});

  @override
  ConsumerState<SellerSignupForm> createState() => _SellerSignupFormState();
}

class _SellerSignupFormState extends ConsumerState<SellerSignupForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _shop = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _shop, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      return;
    }
    setState(() => _loading = true);
    try {
      final msg = await ref
          .read(authRepositoryProvider)
          .becomeSeller(
            name: _name.text.trim(),
            email: _email.text.trim(),
            phone: _phone.text,
            shopName: _shop.text.trim(),
            password: _password.text,
          );
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.success(context, msg);
      context.push(Paths.verifyOtp, extra: _email.text.trim());
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget perk(IconData icon, String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: AppIcon(icon, color: Colors.white, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall?.copyWith(color: Colors.white)),
                Text(body, style: context.text.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.75))),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [BrandColors.tide600, BrandColors.tide900],
            ),
          ),
          child: Column(
            children: [
              perk(PhosphorIconsBold.usersThree, context.tr('g.seller.reach'), context.tr('g.seller.reach_body')),
              perk(PhosphorIconsBold.package, context.tr('g.seller.inventory'), context.tr('g.seller.inventory_body')),
              perk(PhosphorIconsBold.receipt, context.tr('g.seller.orders'), context.tr('g.seller.orders_body')),
            ],
          ),
        ),
        const SizedBox(height: 26),
        Text(context.tr('f.shop_details'), style: context.text.titleMedium),
        const SizedBox(height: 14),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              children: [
                AuthField(
                  controller: _name,
                  label: context.tr('f.your_name'),
                  icon: PhosphorIconsRegular.user,
                  capitalization: TextCapitalization.words,
                  autofill: const [AutofillHints.name],
                  validator: (v) => (v == null || v.trim().length < 2) ? context.tr('val.nameRequired') : null,
                ),
                AuthField(
                  controller: _email,
                  label: context.tr('f.business_email'),
                  icon: PhosphorIconsRegular.envelopeSimple,
                  keyboard: TextInputType.emailAddress,
                  autofill: const [AutofillHints.email],
                  validator: emailValidator,
                ),
                AuthField(
                  controller: _phone,
                  label: context.tr('f.phone_number'),
                  icon: PhosphorIconsRegular.phone,
                  keyboard: TextInputType.phone,
                  autofill: const [AutofillHints.telephoneNumber],
                  validator: (v) {
                    final s = (v ?? '').replaceAll(RegExp(r'[\s-]'), '');
                    if (s.isEmpty) return context.tr('val.phoneRequired');
                    return RegExp(r'^(?:\+?88)?01[3-9]\d{8}$').hasMatch(s) ? null : context.tr('val.phoneInvalid');
                  },
                ),
                AuthField(
                  controller: _shop,
                  label: context.tr('f.shop_name'),
                  icon: PhosphorIconsRegular.storefront,
                  capitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().length < 2) ? context.tr('val.shopName') : null,
                ),
                AuthField(
                  controller: _password,
                  label: context.tr('f.password'),
                  icon: PhosphorIconsRegular.lockSimple,
                  password: true,
                  autofill: const [AutofillHints.newPassword],
                  onChanged: (_) => setState(() {}),
                  validator: strongPasswordValidator,
                ),
                PasswordStrength(password: _password.text),
                AuthField(
                  controller: _confirm,
                  label: context.tr('f.confirm_password'),
                  icon: PhosphorIconsRegular.lockSimple,
                  password: true,
                  autofill: const [AutofillHints.newPassword],
                  action: TextInputAction.done,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: confirmPasswordValidator(() => _password.text),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        PrimaryButton(
          label: context.tr('f.send_verification_code'),
          icon: PhosphorIconsBold.paperPlaneTilt,
          loading: _loading,
          onPressed: _submit,
        ),
        const SizedBox(height: 14),
        Text(
          context.tr('f.we_ll_email_a_6_digit'),
          textAlign: TextAlign.center,
          style: context.text.bodySmall?.copyWith(color: p.muted),
        ),
      ],
    );
  }
}
