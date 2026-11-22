import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../data/repositories/auth_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/toast.dart';
import '../auth/auth_widgets.dart';
import '../auth/otp_boxes.dart';

/// Seller signup, step 2: confirm the e-mail with a code.
///
/// What happens next depends on the shop status the server returns:
/// `approved` → the shop can sign in right away; anything else (`pending`) →
/// an admin still has to approve it, and we say so instead of promising a shop
/// that cannot sign in yet.
class VerifyOtpScreen extends ConsumerStatefulWidget {
  const VerifyOtpScreen({super.key, required this.email});
  final String email;

  @override
  ConsumerState<VerifyOtpScreen> createState() => _VerifyOtpScreenState();
}

class _VerifyOtpScreenState extends ConsumerState<VerifyOtpScreen> {
  static const _length = 6;
  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;
  int _cooldown = 60;
  bool _verifying = false;
  String? _shopStatus; // set after a successful verification
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    _startCooldown();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_cooldown <= 1) t.cancel();
      setState(() => _cooldown = (_cooldown - 1).clamp(0, 60));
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
      final status = await ref.read(authRepositoryProvider).verifySellerOtp(email: widget.email, otp: _code.text);
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _verifying = false;
        _shopStatus = status;
      });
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
      final msg = await ref.read(authRepositoryProvider).resendOtp(widget.email);
      if (!mounted) return;
      _startCooldown();
      AppToast.success(context, msg);
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final status = _shopStatus;
    if (status != null) {
      final approved = status == 'approved' || status == 'active';
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(Gap.page),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(color: approved ? p.successSoft : p.warningSoft, shape: BoxShape.circle),
                  child: AppIcon(
                    approved ? PhosphorIconsFill.sealCheck : PhosphorIconsFill.hourglassMedium,
                    color: approved ? p.success : p.warning,
                    size: 64,
                  ),
                ).animate().scale(begin: const Offset(0.5, 0.5), duration: 600.ms, curve: Curves.elasticOut),
                const SizedBox(height: 26),
                Text(
                  context.tr(approved ? 'seller.otp.readyTitle' : 'seller.otp.pendingTitle'),
                  style: context.text.headlineMedium,
                  textAlign: TextAlign.center,
                ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.3, curve: Motion.emphasized),
                const SizedBox(height: 10),
                Text(
                  context.tr(approved ? 'seller.otp.readyBody' : 'seller.otp.pendingBody', {'email': widget.email}),
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium?.copyWith(color: p.muted),
                ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.3, curve: Motion.emphasized),
                const Spacer(),
                PrimaryButton(
                  label: context.tr(approved ? 'login.button' : 'seller.otp.backHome'),
                  onPressed: () => context.go(approved ? Paths.login : Paths.home),
                ).animate().fadeIn(delay: 400.ms),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      );
    }

    return AuthScaffold(
      title: context.tr('seller.otp.title'),
      subtitle: context.tr('seller.otp.subtitle', {
        'email': widget.email.isEmpty ? context.tr('seller.otp.yourEmail') : widget.email,
      }),
      headerIcon: PhosphorIconsDuotone.envelopeOpen,
      closeIcon: PhosphorIconsBold.arrowLeft,
      closeTooltip: context.tr('a11y.back'),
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
          label: context.tr('seller.otp.verify'),
          loading: _verifying,
          onPressed: _code.text.length == _length ? _verify : null,
        ),
        const SizedBox(height: 20),
        Center(
          child: AnimatedSwitcher(
            duration: Motion.medium,
            child: _cooldown > 0
                ? Text(
                    context.tr('forgot.resendIn', {'time': '0:${_cooldown.toString().padLeft(2, '0')}'}),
                    key: const ValueKey('wait'),
                    style: context.text.bodyMedium?.copyWith(color: p.muted),
                  )
                : Pressable(
                    minTapTarget: kMinTapTarget,
                    key: const ValueKey('resend'),
                    onTap: _resend,
                    child: Text(
                      context.tr('verify.resend'),
                      style: context.text.labelLarge?.copyWith(color: p.primary),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
