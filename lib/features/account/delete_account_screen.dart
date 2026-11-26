import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/config/env.dart';
import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../auth/auth_widgets.dart';

/// The word the person types to confirm. Not translated on purpose: it has to
/// be easy to type on any keyboard, and the same word is shown in both languages.
const kDeleteConfirmWord = 'DELETE';

/// Google Play requires every app that lets people create an account to offer
/// in-app deletion (and a web link for people who no longer have the app).
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  /// Web page that does the same thing without the app.
  static String get webUrl => '${Env.webBaseUrl}/delete-account';

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? _passwordRule(String? v) => (v == null || v.isEmpty) ? 'Enter your password' : null;

  String? _wordRule(String? v) => (v ?? '').trim().toUpperCase() == kDeleteConfirmWord ? null : 'Type DELETE to confirm';

  Future<void> _delete() async {
    FocusScope.of(context).unfocus();
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await ref.read(authControllerProvider.notifier).deleteAccount(_password.text);
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      // The account is gone: leave the screen first, then confirm with a toast.
      context.go(Paths.home);
      AppToast.success(context, context.tr('s.del.done'));
    } catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _busy = false);
      // wrong password, or a shop / staff account (409): the server's wording is shown as is
      AppToast.error(context, e);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: webUrl));
    if (mounted) AppToast.success(context, context.tr('s.del.copied'));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = context.text;
    // Destructive button: white text on the light-theme red, dark text on the dark-theme coral.
    final onDanger = p.danger.computeLuminance() > 0.35 ? const Color(0xFF1A0507) : Colors.white;

    Widget block(String titleKey, String bodyKey, IconData icon, Color color) => SurfaceCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: AppIcon(icon, size: 22, color: color)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr(titleKey), style: textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(context.tr(bodyKey), style: textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );

    return AuthScaffold(
      title: context.tr('s.del.title'),
      subtitle: context.tr('s.del.subtitle'),
      headerIcon: PhosphorIconsFill.warningCircle,
      closeIcon: PhosphorIconsBold.arrowLeft,
      closeTooltip: context.tr('a11y.back'),
      onClose: () => context.popOrHome(),
      children: [
        block('s.del.removed_title', 's.del.removed_body', Icons.delete_outline_rounded, p.danger),
        block('s.del.kept_title', 's.del.kept_body', PhosphorIconsDuotone.notebook, p.muted),
        const SizedBox(height: 8),
        Form(
          key: _form,
          child: Column(
            children: [
              AuthField(
                controller: _password,
                label: context.tr('s.del.password'),
                icon: PhosphorIconsRegular.lockSimple,
                password: true,
                autofill: const [AutofillHints.password],
                validator: _passwordRule,
              ),
              AuthField(
                controller: _confirm,
                label: context.tr('s.del.confirm_label', {'word': kDeleteConfirmWord}),
                icon: Icons.warning_amber_rounded,
                action: TextInputAction.done,
                capitalization: TextCapitalization.characters,
                onSubmitted: (_) => _delete(),
                validator: _wordRule,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        PrimaryButton(
          label: context.tr('s.del.button'),
          loading: _busy,
          color: p.danger,
          foreground: onDanger,
          onPressed: _delete,
        ),
        const SizedBox(height: 28),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('s.del.web_title'), style: textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(context.tr('s.del.web_body'), style: textTheme.bodyMedium),
              const SizedBox(height: 8),
              SelectableText(webUrl, style: textTheme.bodyMedium?.copyWith(color: p.primary)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SecondaryButton(
                      label: context.tr('s.del.web_open'),
                      height: 48,
                      onPressed: () => context.push(Paths.legalPage('deleteAccount')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SecondaryButton(label: context.tr('s.del.copy'), height: 48, onPressed: _copy),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
