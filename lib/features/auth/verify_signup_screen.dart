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
import '../../state/auth_controller.dart';
import 'auth_widgets.dart';
import 'otp_boxes.dart';

/// Step 2 of customer signup: enter the code sent by SMS or email.
class VerifySignupScreen extends ConsumerStatefulWidget {
  const VerifySignupScreen({super.key, required this.challenge});
  final SignupChallenge challenge;

  @override
  ConsumerState<VerifySignupScreen> createState() => _VerifySignupScreenState();
}

class _VerifySignupScreenState extends ConsumerState<VerifySignupScreen> {
  static const _length = 6;
  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;
  late int _cooldown;
  bool _verifying = false;
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    _startCooldown(widget.challenge.resendAfterSeconds);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _startCooldown(int seconds) {
    _timer?.cancel();
    setState(() => _cooldown = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_cooldown <= 1) t.cancel();
      setState(() => _cooldown = (_cooldown - 1).clamp(0, 3600));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_code.text.length != _length || _verifying) return;
    setState(() => _verifying = true);
    try {
      await ref.read(authRepositoryProvider).verifySignup(identifier: widget.challenge.identifier, code: _code.text);
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      final password = widget.challenge.password;
      if (password != null) {
        // Sign in with what the person just typed, so verification doesn't end
        // at a login form asking for the same details again.
        try {
          final user = await ref.read(authControllerProvider.notifier).login(widget.challenge.identifier, password);
          if (!mounted) return;
          AppToast.success(
            context,
            user == null
                ? context.tr('f.account_verified')
                : context.tr('f.welcome_to_cartboat', {'firstName': user.firstName}),
          );
          context.go(Paths.home);
          return;
        } catch (_) {
          // fall through to the manual sign-in below
        }
      }
      if (!mounted) return;
      AppToast.success(context, context.tr('f.account_verified_sign_in_to_continue'));
      context.go(Paths.login);
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _verifying = false;
        _shake++;
        _code.clear();
      });
      AppToast.error(context, e);
    }
  }

  Future<void> _resend() async {
    try {
      final next = await ref.read(authRepositoryProvider).resendSignup(widget.challenge.identifier);
      if (!mounted) return;
      _startCooldown(next.resendAfterSeconds);
      AppToast.success(context, context.tr('f.a_new_code_is_on_its'));
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = widget.challenge;
    final mins = (_cooldown ~/ 60).toString();
    final secs = (_cooldown % 60).toString().padLeft(2, '0');

    return AuthScaffold(
      title: c.viaSms ? context.tr('f.check_your_messages') : context.tr('f.check_your_inbox'),
      subtitle: context.tr('f.enter_the_6_digit_code_we', {'identifier': c.identifier}),
      headerIcon: c.viaSms ? PhosphorIconsDuotone.deviceMobile : PhosphorIconsDuotone.envelopeOpen,
      closeIcon: PhosphorIconsBold.arrowLeft,
      onClose: () => context.popOrHome(),
      children: [
        OtpCodeBoxes(
          controller: _code,
          focus: _focus,
          length: _length,
          shake: _shake,
          onChanged: (_) {
            setState(() {});
            if (_code.text.length == _length) _verify();
          },
        ),
        const SizedBox(height: 26),
        PrimaryButton(
          label: context.tr('verify.button'),
          loading: _verifying,
          onPressed: _code.text.length == _length ? _verify : null,
        ),
        const SizedBox(height: 20),
        Center(
          child: _cooldown > 0
              ? Text(
                  context.tr('f.resend_code_in', {'mins': mins, 'secs': secs}),
                  style: context.text.bodyMedium?.copyWith(color: p.muted),
                )
              : Pressable(
                  minTapTarget: kMinTapTarget,
                  onTap: _resend,
                  child: Text(context.tr('verify.resend'), style: context.text.labelLarge?.copyWith(color: p.primary)),
                ),
        ),
      ],
    );
  }
}
