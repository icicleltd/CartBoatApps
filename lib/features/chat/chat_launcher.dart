import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../data/repositories/chat_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/engagement_providers.dart';
import '../../core/l10n/strings.dart';

/// Starts a conversation with a shop: asks for a first message, creates the
/// thread, then opens it. Guests are sent to sign in first.
abstract final class ChatLauncher {
  static Future<void> productChat(
    BuildContext context,
    WidgetRef ref, {
    required String offerId,
    required String productName,
  }) => _start(
    context,
    ref,
    title: context.tr('f.ask_the_seller'),
    subtitle: productName,
    hint: context.tr('f.hi_is_this_still_available'),
    create: (repo, message) => repo.startProductChat(offerId: offerId, message: message),
  );

  static Future<void> orderChat(
    BuildContext context,
    WidgetRef ref, {
    required String subOrderId,
    required String shopName,
    String? orderNumber,
  }) => _start(
    context,
    ref,
    title: context.tr('f.message', {'shopName': shopName}),
    subtitle: orderNumber == null
        ? context.tr('f.about_your_order')
        : context.tr('f.about_order', {'orderNumber': orderNumber}),
    hint: context.tr('f.hi_i_have_a_question_about'),
    create: (repo, message) => repo.startOrderChat(subOrderId: subOrderId, message: message),
  );

  static Future<void> _start(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required String subtitle,
    required String hint,
    required Future<String> Function(ChatRepository repo, String message) create,
  }) async {
    if (ref.read(currentUserProvider) == null) {
      // sign in, then carry on with the same conversation instead of making them tap again
      await context.push(Paths.login);
      if (!context.mounted || ref.read(currentUserProvider) == null) return;
    }
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _ComposeSheet(title: title, subtitle: subtitle, hint: hint),
    );
    if (message == null || message.trim().isEmpty || !context.mounted) return;
    try {
      final id = await create(ref.read(chatRepositoryProvider), message);
      ref.invalidate(inboxProvider);
      ref.invalidate(unreadCountsProvider);
      if (context.mounted && id.isNotEmpty) context.push(Paths.chat(id));
    } catch (e) {
      if (context.mounted) AppToast.error(context, ApiException.from(e));
    }
  }
}

class _ComposeSheet extends StatefulWidget {
  const _ComposeSheet({required this.title, required this.subtitle, required this.hint});
  final String title;
  final String subtitle;
  final String hint;

  @override
  State<_ComposeSheet> createState() => _ComposeSheetState();
}

class _ComposeSheetState extends State<_ComposeSheet> {
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title, style: context.text.titleLarge),
          const SizedBox(height: 4),
          Text(widget.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: widget.hint, alignLabelWithHint: true),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: context.tr('f.send_message'),
            loading: _busy,
            onPressed: _text.text.trim().isEmpty
                ? null
                : () {
                    setState(() => _busy = true);
                    Navigator.of(context).pop(_text.text.trim());
                  },
          ),
        ],
      ),
    );
  }
}
