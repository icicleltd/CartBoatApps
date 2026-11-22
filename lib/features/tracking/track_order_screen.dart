import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/router/routes.dart';
import '../../data/repositories/tracking_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/toast.dart';
import '../auth/auth_widgets.dart';

/// Guest-friendly lookup: order number + the phone used on the order.
class TrackOrderScreen extends ConsumerStatefulWidget {
  const TrackOrderScreen({super.key});

  @override
  ConsumerState<TrackOrderScreen> createState() => _TrackOrderScreenState();
}

class _TrackOrderScreenState extends ConsumerState<TrackOrderScreen> {
  final _form = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _phone = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _number.dispose();
    _phone.dispose();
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
      final order = await ref
          .read(trackingRepositoryProvider)
          .lookup(orderNumber: _number.text.trim(), phone: _phone.text.trim());
      if (!mounted) return;
      setState(() => _loading = false);
      context.push(Paths.trackResult, extra: order);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      HapticFeedback.heavyImpact();
      AppToast.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Track your order',
      subtitle: 'Enter your order number and the phone number you used at checkout.',
      headerIcon: PhosphorIconsDuotone.truck,
      closeIcon: PhosphorIconsBold.arrowLeft,
      onClose: () => context.popOrHome(),
      children: [
        Form(
          key: _form,
          child: Column(
            children: [
              AuthField(
                controller: _number,
                label: 'Order number',
                icon: PhosphorIconsRegular.tag,
                capitalization: TextCapitalization.characters,
                validator: (v) => (v == null || v.trim().length < 3) ? 'Enter your order number' : null,
              ),
              AuthField(
                controller: _phone,
                label: 'Phone number',
                icon: PhosphorIconsRegular.phone,
                keyboard: TextInputType.phone,
                autofill: const [AutofillHints.telephoneNumber],
                action: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                validator: (v) => (v == null || v.trim().length < 8) ? 'Enter the phone number on the order' : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        PrimaryButton(label: 'Track order', icon: PhosphorIconsBold.magnifyingGlass, loading: _loading, onPressed: _submit),
      ],
    );
  }
}
