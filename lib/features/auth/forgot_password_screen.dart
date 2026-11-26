import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/auth_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/toast.dart';
import 'auth_widgets.dart';
import 'otp_boxes.dart';

/// Password recovery in two steps on one screen:
///  1. phone / email → the server sends a 6-digit code (it answers the same way
///     whether or not the account exists, so we never reveal that);
///  2. the code + a new password → back to sign-in.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialIdentifier});

  /// Prefilled from the sign-in form when the person already typed it there.
  final String? initialIdentifier;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  static const _length = 6;
  final _identifierForm = GlobalKey<FormState>();
  final _resetForm = GlobalKey<FormState>();
  late final _identifier = TextEditingController(text: widget.initialIdentifier ?? '');
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _focus = FocusNode();

  bool _codeSent = false;
  bool _busy = false;
  int _shake = 0;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _identifier.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _startCooldown([int seconds = 60]) {
    _timer?.cancel();
    setState(() => _cooldown = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_cooldown <= 1) t.cancel();
      setState(() => _cooldown = (_cooldown - 1).clamp(0, 3600));
    });
  }

  Future<void> _sendCode() async {
    FocusScope.of(context).unfocus();
    if (_busy || !(_identifierForm.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).forgotPassword(_identifier.text.trim());
      if (!mounted) return;
      setState(() {
        _busy = false;
        _codeSent = true;
      });
      _startCooldown();
      AppToast.success(context, context.tr('forgot.sent'));
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.error(context, e);
    }
  }

  Future<void> _reset() async {
    FocusScope.of(context).unfocus();
    if (_busy) return;
    if (_code.text.length != _length) {
      setState(() => _shake++);
      AppToast.error(context, context.tr('forgot.codeNeeded'));
      return;
    }
    if (!(_resetForm.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .resetPassword(identifier: _identifier.text.trim(), code: _code.text, newPassword: _password.text);
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      AppToast.success(context, context.tr('forgot.done'));
      context.go(Paths.login);
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _busy = false;
        _shake++;
        _code.clear();
      });
      AppToast.error(context, e);
    }
  }

  Future<void> _resend() async {
    if (_busy || _cooldown > 0) return;
    try {
      await ref.read(authRepositoryProvider).forgotPassword(_identifier.text.trim());
      if (!mounted) return;
      _startCooldown();
      AppToast.success(context, context.tr('forgot.sent'));
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    }
  }

  void _back() {
    if (_codeSent) {
      setState(() {
        _codeSent = false;
        _code.clear();
        _password.clear();
        _confirm.clear();
      });
      return;
    }
    context.popOrHome();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final time = '${_cooldown ~/ 60}:${(_cooldown % 60).toString().padLeft(2, '0')}';
    return AuthScaffold(
      title: context.tr(_codeSent ? 'forgot.codeTitle' : 'forgot.title'),
      subtitle: _codeSent
          ? context.tr('forgot.codeSubtitle', {'id': _identifier.text.trim()})
          : context.tr('forgot.subtitle'),
      headerIcon: _codeSent ? PhosphorIconsFill.shieldCheck : PhosphorIconsFill.lockSimple,
      closeIcon: PhosphorIconsBold.arrowLeft,
      closeTooltip: context.tr('a11y.back'),
      onClose: _back,
      children: _codeSent
          ? [
              OtpCodeBoxes(
                controller: _code,
                focus: _focus,
                length: _length,
                shake: _shake,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 22),
              Form(
                key: _resetForm,
                child: AutofillGroup(
                  child: Column(
                    children: [
                      AuthField(
                        controller: _password,
                        label: context.tr('forgot.newPassword'),
                        icon: PhosphorIconsRegular.lockSimple,
                        password: true,
                        autofill: const [AutofillHints.newPassword],
                        validator: strongPasswordValidator,
                        onChanged: (_) => setState(() {}),
                      ),
                      PasswordStrength(password: _password.text),
                      AuthField(
                        controller: _confirm,
                        label: context.tr('forgot.confirm'),
                        icon: PhosphorIconsRegular.lockSimple,
                        password: true,
                        autofill: const [AutofillHints.newPassword],
                        action: TextInputAction.done,
                        onSubmitted: (_) => _reset(),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        validator: confirmPasswordValidator(() => _password.text),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              PrimaryButton(label: context.tr('forgot.reset'), loading: _busy, onPressed: _reset),
              const SizedBox(height: 20),
              Center(
                child: _cooldown > 0
                    ? Text(
                        context.tr('forgot.resendIn', {'time': time}),
                        style: context.text.bodyMedium?.copyWith(color: p.muted),
                      )
                    : Pressable(
                        minTapTarget: kMinTapTarget,
                        onTap: _resend,
                        child: Text(
                          context.tr('verify.resend'),
                          style: context.text.labelLarge?.copyWith(color: p.primary),
                        ),
                      ),
              ),
            ]
          : [
              Form(
                key: _identifierForm,
                child: AuthField(
                  controller: _identifier,
                  label: context.tr('field.identifier'),
                  icon: PhosphorIconsRegular.user,
                  keyboard: TextInputType.emailAddress,
                  autofill: const [AutofillHints.username, AutofillHints.email, AutofillHints.telephoneNumber],
                  action: TextInputAction.done,
                  onSubmitted: (_) => _sendCode(),
                  validator: identifierValidator,
                ),
              ),
              const SizedBox(height: 8),
              PrimaryButton(label: context.tr('forgot.send'), loading: _busy, onPressed: _sendCode),
              const SizedBox(height: 20),
              Center(
                child: Pressable(
                  minTapTarget: kMinTapTarget,
                  onTap: () => context.go(Paths.login),
                  child: Text(
                    context.tr('forgot.backToSignIn'),
                    style: context.text.labelLarge?.copyWith(color: p.primary),
                  ),
                ),
              ),
            ],
    );
  }
}
