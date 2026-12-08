import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/segmented_tabs.dart';
import '../../shared/widgets/toast.dart';
import '../../data/repositories/auth_repository.dart';
import '../../state/engagement_providers.dart';
import '../legal/legal_page_screen.dart';
import '../seller/become_seller_screen.dart';
import 'auth_widgets.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.merchant = false});

  /// Open on the Merchant tab.
  final bool merchant;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _referral = TextEditingController();
  bool _agreed = false;
  bool _loading = false;
  bool _agreeError = false;
  late bool _merchant = widget.merchant;

  @override
  void dispose() {
    _name.dispose();
    _identifier.dispose();
    _password.dispose();
    _confirm.dispose();
    _referral.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final valid = _form.currentState!.validate();
    setState(() => _agreeError = !_agreed);
    if (!valid || !_agreed) {
      HapticFeedback.heavyImpact();
      return;
    }
    setState(() => _loading = true);
    try {
      final challenge = await ref
          .read(authRepositoryProvider)
          .signup(
            name: _name.text.trim(),
            identifier: _identifier.text.trim(),
            password: _password.text,
            referralCode: _referral.text,
          );
      if (!mounted) return;
      setState(() => _loading = false);
      context.push(Paths.verifySignup, extra: challenge.withPassword(_password.text));
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AuthScaffold(
      title: context.tr('register.title'),
      subtitle: context.tr(_merchant ? 'register.merchantSub' : 'f.use_your_phone_number_or_email'),
      closeIcon: PhosphorIconsBold.arrowLeft,
      onClose: () => context.canPop() ? context.pop() : context.go(Paths.home),
      children: [
        SegmentedTabs(
          labels: [context.tr('register.tab.customer'), context.tr('register.tab.merchant')],
          index: _merchant ? 1 : 0,
          onChanged: (i) {
            FocusScope.of(context).unfocus();
            setState(() => _merchant = i == 1);
          },
        ),
        const SizedBox(height: 22),
        // each tab keeps its own fields; switching back does not lose what was typed
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Offstage(offstage: _merchant, child: _customerForm(context, p)),
            Offstage(offstage: !_merchant, child: const SellerSignupForm()),
          ],
        ),
        const SizedBox(height: 22),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(context.tr('register.have'), style: context.text.bodyMedium),
            Pressable(
              minTapTarget: kMinTapTarget,
              onTap: () => context.pushReplacement(Paths.login),
              child: Text(context.tr('login.button'), style: context.text.labelLarge?.copyWith(color: p.primary)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _customerForm(BuildContext context, AppPalette p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              children: [
                AuthField(
                  controller: _name,
                  label: context.tr('f.full_name'),
                  icon: PhosphorIconsRegular.user,
                  autofill: const [AutofillHints.name],
                  capitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().length < 2) ? context.tr('val.nameTell') : null,
                ),
                AuthField(
                  controller: _identifier,
                  label: context.tr('f.phone_number_or_email'),
                  icon: PhosphorIconsRegular.phone,
                  keyboard: TextInputType.emailAddress,
                  autofill: const [AutofillHints.telephoneNumber, AutofillHints.email],
                  validator: identifierValidator,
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
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: confirmPasswordValidator(() => _password.text),
                ),
                if (ref.watch(programSettingsProvider).value?.referralEnabled ?? true) ...[
                  const SizedBox(height: 14),
                  AuthField(
                    controller: _referral,
                    label: context.tr('f.referral_code_optional'),
                    icon: PhosphorIconsRegular.tag,
                    capitalization: TextCapitalization.characters,
                    action: TextInputAction.done,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty || RegExp(r'^[A-Za-z0-9]{6,12}$').hasMatch(v.trim()))
                        ? null
                        : context.tr('val.codeFormat'),
                  ),
                ],
              ],
            ),
          ),
        ),
        Pressable(
          semanticLabel: context.tr('f.i_agree_to_the_terms_and'),
          selected: _agreed,
          minTapTarget: kMinTapTarget,
          onTap: () => setState(() {
            _agreed = !_agreed;
            if (_agreed) _agreeError = false;
          }),
          child: AnimatedContainer(
            duration: Motion.medium,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _agreeError ? p.dangerSoft : p.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: Motion.fast,
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: _agreed ? p.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: _agreed ? p.primary : (_agreeError ? p.danger : p.muted), width: 1.6),
                  ),
                  child: _agreed ? AppIcon(PhosphorIconsBold.check, size: 14, color: p.onPrimary) : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.tr('legal.agree'),
                    style: context.text.bodySmall?.copyWith(color: _agreeError ? p.danger : p.inkSoft),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 18,
          children: [
            for (final kind in LegalKind.values)
              Pressable(
                semanticLabel: context.tr(kind.titleKey),
                minTapTarget: kMinTapTarget,
                onTap: () => context.push(Paths.legalPage(kind.name)),
                child: Text(
                  context.tr(kind.titleKey),
                  style: context.text.labelMedium?.copyWith(color: p.primary, decoration: TextDecoration.underline),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        PrimaryButton(label: context.tr('register.button'), loading: _loading, onPressed: _submit),
      ],
    );
  }
}
