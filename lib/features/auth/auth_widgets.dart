import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/cartboat_logo.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/content_width.dart';
import 'password_rules.dart';

export 'password_rules.dart';

/// Shared chrome for auth & seller flows: brand header, scrollable form.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.onClose,
    this.closeIcon = PhosphorIconsBold.x,
    this.closeTooltip,
    this.headerIcon,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;
  final VoidCallback? onClose;
  final IconData closeIcon;

  /// Spoken label of the close/back button; defaults to the localized "Close".
  final String? closeTooltip;
  final IconData? headerIcon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: SafeArea(
        child: ContentWidth(
          child: ListView(
            // keep every form field mounted while scrolled: Form.validate() skips fields the lazy list
            // has dropped, and the password checklist makes these forms long enough for that to happen
            scrollCacheExtent: const ScrollCacheExtent.pixels(4000),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 32),
            children: [
              Row(
                children: [
                  CircleIconButton(
                    tooltip: closeTooltip ?? context.tr('a11y.close'),
                    icon: closeIcon,
                    size: 42,
                    iconSize: 18,
                    onTap: onClose ?? () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Align(
                alignment: Alignment.centerLeft,
                child: headerIcon == null
                    ? const CartBoatMark(size: 60)
                    : Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(18)),
                        child: AppIcon(headerIcon, color: p.primary, size: 30),
                      ),
              ).animate().scale(begin: const Offset(0.7, 0.7), duration: 500.ms, curve: Curves.easeOutBack).fadeIn(),
              const SizedBox(height: 22),
              Text(
                title,
                style: context.text.headlineLarge,
              ).animate().fadeIn(delay: 80.ms, duration: 360.ms).slideY(begin: 0.25, curve: Motion.emphasized),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: context.text.bodyLarge?.copyWith(color: p.muted),
              ).animate().fadeIn(delay: 140.ms, duration: 360.ms).slideY(begin: 0.25, curve: Motion.emphasized),
              const SizedBox(height: 30),
              // a fixed lift, not a share of the height: a whole form can be one tall child
              ...children
                  .animate(interval: 50.ms, delay: 200.ms)
                  .fadeIn(duration: 360.ms)
                  .moveY(begin: 12, curve: Motion.emphasized),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.validator,
    this.keyboard,
    this.password = false,
    this.autofill,
    this.action = TextInputAction.next,
    this.onSubmitted,
    this.capitalization = TextCapitalization.none,
    this.onChanged,
    this.autovalidateMode,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String? Function(String?)? validator;
  final TextInputType? keyboard;
  final bool password;
  final Iterable<String>? autofill;
  final TextInputAction action;
  final ValueChanged<String>? onSubmitted;
  final TextCapitalization capitalization;
  final ValueChanged<String>? onChanged;
  final AutovalidateMode? autovalidateMode;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: widget.controller,
        // validators are plain functions returning English; translate the message when it is shown
        validator: widget.validator == null
            ? null
            : (v) {
                final message = widget.validator!(v);
                return message == null ? null : context.trText(message);
              },
        keyboardType: widget.keyboard,
        obscureText: widget.password && _hidden,
        autofillHints: widget.autofill,
        textInputAction: widget.action,
        onFieldSubmitted: widget.onSubmitted,
        onChanged: widget.onChanged,
        autovalidateMode: widget.autovalidateMode,
        textCapitalization: widget.capitalization,
        autocorrect: !widget.password,
        enableSuggestions: !widget.password,
        style: context.text.bodyLarge?.copyWith(color: context.palette.ink),
        decoration: InputDecoration(
          labelText: widget.label,
          prefixIcon: AppIcon(widget.icon, size: 20),
          suffixIcon: widget.password
              ? IconButton(
                  tooltip: context.tr(_hidden ? 'a11y.showPassword' : 'a11y.hidePassword'),
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: AnimatedSwitcher(
                    duration: Motion.fast,
                    child: AppIcon(
                      _hidden ? PhosphorIconsRegular.eye : PhosphorIconsRegular.eyeSlash,
                      key: ValueKey(_hidden),
                      size: 20,
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

String? emailValidator(String? v) {
  if (v == null || v.trim().isEmpty) return 'Email is required';
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim()) ? null : 'Enter a valid email';
}

/// Accepts an email or a Bangladeshi mobile number (01XXXXXXXXX, +8801XXXXXXXXX).
String? identifierValidator(String? v) {
  final s = (v ?? '').trim();
  if (s.isEmpty) return 'Phone number or email is required';
  if (s.contains('@')) {
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s) ? null : 'Enter a valid email';
  }
  final digits = s.replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^(?:\+?88)?01[3-9]\d{8}$').hasMatch(digits) ? null : 'Enter a valid phone number or email';
}

/// Live checklist for a NEW password: one row per requirement (a green check once it is met,
/// an empty circle until then) plus a strength bar. Rules live in `password_rules.dart`, shared
/// with [strongPasswordValidator].
class PasswordStrength extends StatelessWidget {
  const PasswordStrength({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final checks = passwordChecks(password);
    final score = passwordScore(password);
    final colors = [p.danger, p.danger, p.warning, BrandColors.tide500, p.success];
    final labels = [
      context.tr('g.pw.too_short'),
      context.tr('g.pw.weak'),
      context.tr('g.pw.okay'),
      context.tr('g.pw.good'),
      context.tr('g.pw.strong'),
    ];
    final requirements = [
      context.tr('pw.req.length'),
      context.tr('pw.req.lower'),
      context.tr('pw.req.upper'),
      context.tr('pw.req.digit'),
      context.tr('pw.req.special'),
    ];
    final met = checks.all;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, left: 4, right: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedOpacity(
            duration: Motion.medium,
            opacity: password.isEmpty ? 0 : 1,
            child: ExcludeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        for (var i = 0; i < 4; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: Motion.medium,
                              curve: Motion.emphasized,
                              height: 5,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: i < score ? colors[score] : p.line,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      labels[score],
                      textAlign: TextAlign.end,
                      style: context.text.labelSmall?.copyWith(color: colors[score]),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < requirements.length; i++)
            Semantics(
              container: true,
              excludeSemantics: true,
              label: context.tr(met[i] ? 'pw.req.met' : 'pw.req.unmet', {'req': requirements[i]}),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: Motion.fast,
                          child: met[i]
                              ? AppIcon(
                                  PhosphorIconsFill.checkCircle,
                                  key: const ValueKey('met'),
                                  size: 18,
                                  color: p.success,
                                )
                              : Container(
                                  key: const ValueKey('unmet'),
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: p.muted, width: 1.5),
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AnimatedDefaultTextStyle(
                        duration: Motion.fast,
                        style: (context.text.bodySmall ?? const TextStyle()).copyWith(
                          color: met[i] ? p.success : p.muted,
                        ),
                        child: Text(requirements[i]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
