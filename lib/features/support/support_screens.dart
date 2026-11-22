import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/chat.dart';
import '../../data/repositories/chat_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/engagement_providers.dart';
import '../../core/l10n/strings.dart';

({String label, Color fg, Color bg}) _statusStyle(BuildContext context, String status) {
  final p = context.palette;
  return switch (status) {
    'resolved' => (label: context.tr('f.resolved'), fg: p.success, bg: p.successSoft),
    'closed' => (label: context.tr('f.closed'), fg: p.muted, bg: p.surfaceAlt),
    'pending' => (label: context.tr('f.replied'), fg: p.primary, bg: p.primarySoft),
    _ => (label: context.tr('f.open_2'), fg: p.warning, bg: p.warningSoft),
  };
}

/// "Help & support": the customer's tickets with CartBoat.
class SupportScreen extends ConsumerWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: Center(
          child: CircleIconButton(
            tooltip: context.tr('f.back'),
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: Text(context.tr('f.help_support')),
      ),
      body: !signedIn
          ? EmptyState(
              icon: PhosphorIconsDuotone.headphones,
              title: context.tr('f.we_re_here_to_help'),
              message: context.tr('f.sign_in_to_contact_cartboat_support'),
              actionLabel: context.tr('f.sign_in'),
              onAction: () => context.push(Paths.login),
            )
          : ref
                .watch(ticketsProvider)
                .when(
                  skipLoadingOnReload: true,
                  data: (data) => RefreshIndicator(
                    onRefresh: () async => ref.refresh(ticketsProvider.future),
                    child: data.items.isEmpty
                        ? LayoutBuilder(
                            builder: (context, c) => ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(
                                  height: c.maxHeight,
                                  child: EmptyState(
                                    icon: PhosphorIconsDuotone.headphones,
                                    title: context.tr('f.no_requests_yet'),
                                    message: context.tr('f.need_a_hand_with_an_order'),
                                    actionLabel: context.tr('f.new_request'),
                                    onAction: () => context.push(Paths.supportNew),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              Gap.page,
                              8,
                              Gap.page,
                              MediaQuery.paddingOf(context).bottom + 100,
                            ),
                            itemCount: data.items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, i) => _TicketTile(ticket: data.items[i]),
                          ),
                  ),
                  loading: () => const Shimmer(
                    child: Padding(
                      padding: EdgeInsets.all(Gap.page),
                      child: Column(
                        children: [
                          Skeleton(height: 84, radius: 20),
                          SizedBox(height: 10),
                          Skeleton(height: 84, radius: 20),
                        ],
                      ),
                    ),
                  ),
                  error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(ticketsProvider)),
                ),
      bottomNavigationBar: !signedIn
          ? null
          : Container(
              padding: EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, MediaQuery.paddingOf(context).bottom + 12),
              decoration: BoxDecoration(
                color: context.palette.surface,
                border: Border(top: BorderSide(color: context.palette.line)),
              ),
              child: PrimaryButton(
                label: context.tr('f.new_request'),
                icon: PhosphorIconsBold.plus,
                onPressed: () => context.push(Paths.supportNew),
              ),
            ),
    );
  }
}

class _TicketTile extends StatelessWidget {
  const _TicketTile({required this.ticket});
  final SupportTicket ticket;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final st = _statusStyle(context, ticket.status);
    final unread = ticket.unread > 0;
    return Pressable(
      scale: 0.98,
      onTap: () => context.push(Paths.ticket(ticket.id)),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: unread ? p.primarySoft : p.surface,
          borderRadius: Radii.card,
          border: Border.all(color: unread ? p.primary.withValues(alpha: 0.4) : p.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ticket.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall?.copyWith(fontWeight: unread ? FontWeight.w800 : null),
                  ),
                ),
                Pill(st.label, dense: true, color: st.fg, background: st.bg),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [ticket.ticketNumber, context.trValue(ticket.category)].where((e) => e.isNotEmpty).join(' · '),
              style: context.text.labelSmall?.copyWith(color: p.muted),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    ticket.preview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ),
                if (ticket.lastMessageAt != null) ...[
                  const SizedBox(width: 8),
                  Text(context.ago(ticket.lastMessageAt!), style: context.text.bodySmall),
                ],
                if (unread)
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// New ticket form. [orderId] is passed from order details to attach the order.
class NewTicketScreen extends ConsumerStatefulWidget {
  const NewTicketScreen({super.key, this.orderId, this.orderNumber});

  final String? orderId;
  final String? orderNumber;

  @override
  ConsumerState<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends ConsumerState<NewTicketScreen> {
  final _form = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _message = TextEditingController();
  String _category = 'other';
  bool _busy = false;

  static const _categories = [
    ('order', 'Order'),
    ('payment', 'Payment'),
    ('account', 'Account'),
    ('product', 'Product'),
    ('other', 'Other'),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.orderId != null || widget.orderNumber != null) {
      _category = 'order';
      if (widget.orderNumber != null) _subject.text = context.tr('g.support.help_order', {'n': widget.orderNumber});
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final id = await ref
          .read(chatRepositoryProvider)
          .createTicket(subject: _subject.text, category: _category, message: _message.text, orderId: widget.orderId);
      ref.invalidate(ticketsProvider);
      ref.invalidate(unreadCountsProvider);
      if (!mounted) return;
      AppToast.success(context, context.tr('f.request_sent_we_ll_reply_here'));
      if (id.isEmpty) {
        context.pop();
      } else {
        context.pushReplacement(Paths.ticket(id));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppToast.error(context, ApiException.from(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: Center(
          child: CircleIconButton(
            tooltip: context.tr('f.back'),
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: Text(context.tr('f.new_request')),
      ),
      body: Form(
        key: _form,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, MediaQuery.paddingOf(context).bottom + 24),
          children: [
            Text(context.tr('f.what_do_you_need_help_with'), style: context.text.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (value, label) in _categories)
                  ChoiceChip(
                    label: Text(context.trText(label)),
                    selected: _category == value,
                    onSelected: (_) => setState(() => _category = value),
                  ),
              ],
            ),
            if (widget.orderNumber != null) ...[
              const SizedBox(height: 12),
              Pill(
                context.tr('f.order_4', {'orderNumber': widget.orderNumber}),
                icon: PhosphorIconsFill.package,
                color: p.primary,
              ),
            ],
            const SizedBox(height: 18),
            TextFormField(
              controller: _subject,
              maxLength: 150,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: context.tr('f.subject'), counterText: ''),
              validator: (v) => (v == null || v.trim().length < 3) ? context.tr('val.subjectShort') : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _message,
              minLines: 4,
              maxLines: 8,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: context.tr('f.describe_the_problem'), alignLabelWithHint: true),
              validator: (v) => (v == null || v.trim().isEmpty) ? context.tr('val.tellWhat') : null,
            ),
            const SizedBox(height: 18),
            PrimaryButton(label: context.tr('f.send_request'), loading: _busy, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
