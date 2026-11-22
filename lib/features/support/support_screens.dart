import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/chat.dart';
import '../../data/repositories/chat_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/engagement_providers.dart';

({String label, Color fg, Color bg}) _statusStyle(BuildContext context, String status) {
  final p = context.palette;
  return switch (status) {
    'resolved' => (label: 'Resolved', fg: p.success, bg: p.successSoft),
    'closed' => (label: 'Closed', fg: p.muted, bg: p.surfaceAlt),
    'pending' => (label: 'Replied', fg: p.primary, bg: p.primarySoft),
    _ => (label: 'Open', fg: p.warning, bg: p.warningSoft),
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
            tooltip: 'Back',
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: const Text('Help & support'),
      ),
      body: !signedIn
          ? EmptyState(
              icon: PhosphorIconsDuotone.headphones,
              title: 'We\'re here to help',
              message: 'Sign in to contact CartBoat support about an order, payment or your account.',
              actionLabel: 'Sign in',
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
                                    title: 'No requests yet',
                                    message:
                                        'Need a hand with an order, payment or your account? Start a conversation.',
                                    actionLabel: 'New request',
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
                label: 'New request',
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
              [ticket.ticketNumber, titleCase(ticket.category)].where((e) => e.isNotEmpty).join(' · '),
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
                  Text(relativeTime(ticket.lastMessageAt!), style: context.text.bodySmall),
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
      if (widget.orderNumber != null) _subject.text = 'Help with order ${widget.orderNumber}';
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
      AppToast.success(context, 'Request sent. We\'ll reply here.');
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
            tooltip: 'Back',
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: const Text('New request'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, MediaQuery.paddingOf(context).bottom + 24),
          children: [
            Text('What do you need help with?', style: context.text.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (value, label) in _categories)
                  ChoiceChip(
                    label: Text(label),
                    selected: _category == value,
                    onSelected: (_) => setState(() => _category = value),
                  ),
              ],
            ),
            if (widget.orderNumber != null) ...[
              const SizedBox(height: 12),
              Pill('Order ${widget.orderNumber}', icon: PhosphorIconsFill.package, color: p.primary),
            ],
            const SizedBox(height: 18),
            TextFormField(
              controller: _subject,
              maxLength: 150,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Subject', counterText: ''),
              validator: (v) => (v == null || v.trim().length < 3) ? 'Give it a short title' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _message,
              minLines: 4,
              maxLines: 8,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Describe the problem', alignLabelWithHint: true),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Tell us what happened' : null,
            ),
            const SizedBox(height: 18),
            PrimaryButton(label: 'Send request', loading: _busy, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
