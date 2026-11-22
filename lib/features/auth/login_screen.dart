import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/network/api_client.dart';
import '../../core/router/routes.dart';
import '../../data/repositories/auth_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import 'auth_widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  void _close() => context.canPop() ? context.pop() : context.go(Paths.home);

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final user = await ref.read(authControllerProvider.notifier).login(_identifier.text, _password.text);
      if (!mounted) return;
      AppToast.success(
        context,
        user == null ? context.tr('login.signedIn') : context.tr('login.welcome', {'name': user.firstName}),
      );
      _close();
    } catch (e) {
      if (!mounted) return;
      final err = ApiException.from(e);
      if (err.statusCode == 403 && err.message.toLowerCase().contains('verify your account')) {
        await _continueVerification();
        return;
      }
      setState(() => _loading = false);
      AppToast.error(context, e);
    }
  }

  /// The account exists but never finished OTP: send a fresh code and open the
  /// verification screen (the password is passed along in memory for auto sign-in).
  Future<void> _continueVerification() async {
    try {
      final challenge = await ref.read(authRepositoryProvider).resendSignup(_identifier.text.trim());
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(
        context,
        message: context.tr('login.unverified'),
        icon: PhosphorIconsFill.warningCircle,
        tone: ToastTone.neutral,
      );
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
      title: context.tr('login.title'),
      subtitle: context.tr('login.subtitle'),
      onClose: _close,
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              children: [
                AuthField(
                  controller: _identifier,
                  label: context.tr('field.identifier'),
                  icon: PhosphorIconsRegular.user,
                  keyboard: TextInputType.emailAddress,
                  autofill: const [AutofillHints.username, AutofillHints.email, AutofillHints.telephoneNumber],
                  validator: identifierValidator,
                ),
                AuthField(
                  controller: _password,
                  label: context.tr('field.password'),
                  icon: PhosphorIconsRegular.lockSimple,
                  password: true,
                  autofill: const [AutofillHints.password],
                  action: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  validator: (v) => (v == null || v.isEmpty) ? context.tr('login.passwordRequired') : null,
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Pressable(
            minTapTarget: kMinTapTarget,
            onTap: () => context.push(Paths.forgotPassword, extra: _identifier.text.trim()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(context.tr('forgot.link'), style: context.text.labelLarge?.copyWith(color: p.primary)),
            ),
          ),
        ),
        const SizedBox(height: 4),
        PrimaryButton(label: context.tr('login.button'), loading: _loading, onPressed: _submit),
        const SizedBox(height: 22),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(context.tr('login.new'), style: context.text.bodyMedium),
            Pressable(
              minTapTarget: kMinTapTarget,
              onTap: () => context.pushReplacement(Paths.register),
              child: Text(context.tr('login.create'), style: context.text.labelLarge?.copyWith(color: p.primary)),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Pressable(
          onTap: () => context.push(Paths.becomeSeller),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(18)),
            child: Row(
              children: [
                AppIcon(PhosphorIconsDuotone.storefront, color: p.accent, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr('login.sellTitle'), style: context.text.titleSmall),
                      Text(context.tr('login.sellBody'), style: context.text.bodySmall),
                    ],
                  ),
                ),
                AppIcon(PhosphorIconsBold.arrowRight, color: p.accentInk, size: 18),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
