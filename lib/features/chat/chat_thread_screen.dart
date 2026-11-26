import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/network/api_client.dart';
import '../../core/realtime/socket_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/chat.dart';
import '../../data/models/safety.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/safety_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/content_width.dart';
import '../../shared/widgets/net_image.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/engagement_providers.dart';
import '../../state/safety_providers.dart';
import '../safety/report_sheet.dart';
import 'chat_thread_controller.dart';
import '../../core/l10n/strings.dart';

enum ChatKind { inquiry, support }

/// One conversation: a chat with a shop or a support ticket. Realtime over
/// Socket.IO with a 4-second polling fallback (see [ChatThreadController]).
class ChatThreadScreen extends ConsumerStatefulWidget {
  const ChatThreadScreen({super.key, required this.kind, required this.id});

  final ChatKind kind;
  final String id;

  @override
  ConsumerState<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends ConsumerState<ChatThreadScreen> {
  late final ChatThreadController _controller;
  late final ProviderContainer _container;
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    final repo = ref.read(chatRepositoryProvider);
    _controller = ChatThreadController(
      backend: widget.kind == ChatKind.inquiry ? repo.inquiry(widget.id) : repo.ticket(widget.id),
      socket: ref.read(socketServiceProvider),
      myUserId: ref.read(currentUserProvider)?.id,
    )..start();
  }

  @override
  void dispose() {
    _controller.dispose();
    _text.dispose();
    _focus.dispose();
    // Reading marked the thread read: refresh the inbox / badges afterwards.
    final container = _container;
    Future.microtask(() {
      container.invalidate(inboxProvider);
      container.invalidate(ticketsProvider);
      container.invalidate(unreadCountsProvider);
    });
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text;
    if (body.trim().isEmpty) return;
    HapticFeedback.lightImpact();
    try {
      await _controller.send(body);
      _text.clear();
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  Future<void> _closeTicket() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('f.close_this_request')),
        content: Text(context.tr('f.you_can_open_a_new_request')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('f.keep_open'))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(context.tr('f.close_request'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(chatRepositoryProvider).closeTicket(widget.id);
      await _controller.retry();
      if (mounted) AppToast.success(context, context.tr('f.request_closed'));
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  /// Blocks (or unblocks) the shop on the other side of this chat.
  Future<void> _toggleBlock({required String sellerId, required String shopName, required bool blocked}) async {
    final repo = ref.read(safetyRepositoryProvider);
    if (!blocked) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.tr('s.blk.confirm_title', {'shop': shopName})),
          content: Text(context.tr('s.blk.confirm_body')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('f.cancel'))),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: context.palette.danger),
              child: Text(context.tr('s.blk.block')),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    try {
      if (blocked) {
        await repo.unblock(sellerId);
      } else {
        await repo.block(sellerId);
      }
      ref.invalidate(blockedShopsProvider);
      if (mounted) AppToast.success(context, context.tr(blocked ? 's.blk.unblocked_toast' : 's.blk.blocked_toast'));
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    }
  }

  Future<void> _report(ChatMessage m) => showReportSheet(
    context,
    target: ReportTarget.inquiryMessage,
    targetId: m.id,
    inquiryId: widget.id,
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final blockedShops = ref.watch(blockedShopsProvider).value ?? const <BlockedShop>[];
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _controller.socket.connected]),
      builder: (context, _) {
        final c = _controller;
        final header = c.header;
        final sellerId = widget.kind == ChatKind.inquiry ? header?.sellerId : null;
        final isBlocked = sellerId != null && blockedShops.any((b) => b.sellerId == sellerId);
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
            titleSpacing: 0,
            title: Row(
              children: [
                if (header?.image != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(width: 38, height: 38, child: NetImage(header!.image, decodeWidth: 80)),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        header?.title ??
                            context.tr(widget.kind == ChatKind.inquiry ? 'chat.titleChat' : 'chat.titleSupport'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium,
                      ),
                      Text(
                        c.otherTyping ? context.tr('f.typing') : (header?.subtitle ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(color: c.otherTyping ? p.primary : p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              if (c.live)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Pill(
                    context.tr('f.live'),
                    icon: PhosphorIconsFill.circle,
                    color: p.success,
                    background: p.successSoft,
                    dense: true,
                  ),
                ),
              if (widget.kind == ChatKind.support && header != null && !c.closed)
                PopupMenuButton<String>(
                  onSelected: (_) => _closeTicket(),
                  itemBuilder: (_) => [PopupMenuItem(value: 'close', child: Text(context.tr('f.close_request')))],
                ),
              if (widget.kind == ChatKind.inquiry && header != null && header.sellerId != null)
                PopupMenuButton<String>(
                  tooltip: context.tr('s.blk.menu'),
                  onSelected: (_) =>
                      _toggleBlock(sellerId: header.sellerId!, shopName: header.title, blocked: isBlocked),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'block',
                      child: Text(context.tr(isBlocked ? 's.blk.unblock' : 's.blk.block')),
                    ),
                  ],
                ),
            ],
          ),
          body: ContentWidth(
            child: Column(
              children: [
                Expanded(child: _body(context, c)),
                if (header != null && c.closed)
                  _ClosedBanner()
                else if (header != null)
                  _Composer(
                    controller: _text,
                    focus: _focus,
                    sending: c.sending,
                    onSend: _send,
                    onChanged: c.onComposerChanged,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, ChatThreadController c) {
    if (c.loading) {
      return const Shimmer(
        child: Padding(
          padding: EdgeInsets.all(Gap.page),
          child: Column(
            children: [
              Align(alignment: Alignment.centerLeft, child: Skeleton(height: 54, width: 220, radius: 18)),
              SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: Skeleton(height: 44, width: 180, radius: 18)),
              SizedBox(height: 12),
              Align(alignment: Alignment.centerLeft, child: Skeleton(height: 70, width: 250, radius: 18)),
            ],
          ),
        ),
      );
    }
    if (c.error != null) return ErrorState(error: c.error!, onRetry: c.retry);
    if (c.messages.isEmpty) {
      return EmptyState(
        compact: true,
        icon: PhosphorIconsDuotone.envelopeOpen,
        title: context.tr('f.no_messages_yet'),
        message: context.tr('f.say_hello_below_to_get_the'),
      );
    }
    final msgs = c.messages;
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, 12),
      itemCount: msgs.length,
      itemBuilder: (context, i) {
        final index = msgs.length - 1 - i;
        final m = msgs[index];
        final prev = index > 0 ? msgs[index - 1] : null;
        final newDay = prev == null || !_sameDay(prev.createdAt, m.createdAt);
        return Column(
          children: [
            if (newDay) _DayLabel(m.createdAt),
            _Bubble(
              message: m,
              // only the other party's visible messages can be reported, and only in shop chats
              onReport: (widget.kind == ChatKind.inquiry && !m.mine && !m.removed) ? () => _report(m) : null,
            ),
          ],
        );
      },
    );
  }

  static bool _sameDay(DateTime a, DateTime b) {
    final x = a.toLocal();
    final y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }
}

class _DayLabel extends StatelessWidget {
  const _DayLabel(this.date);
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final d = date.toLocal();
    final label = (d.year == now.year && d.month == now.month && d.day == now.day)
        ? context.tr('g.chat.today')
        : shortDate(date);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(label, style: context.text.labelSmall?.copyWith(color: context.palette.muted)),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, this.onReport});
  final ChatMessage message;

  /// Opens the report sheet (long-press on the bubble or the flag button beside it).
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final mine = message.mine;
    final removed = message.removed;
    final fg = removed ? p.muted : (mine ? p.onPrimary : p.ink);
    final content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * (onReport == null ? 0.78 : 0.68)),
      child: GestureDetector(
        onLongPress: onReport,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: removed ? p.surfaceAlt : (mine ? p.primary : p.surface),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 4),
              bottomRight: Radius.circular(mine ? 4 : 18),
            ),
            border: (mine && !removed) ? null : Border.all(color: p.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!removed)
                for (final url in message.attachments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(width: 200, height: 150, child: NetImage(url, decodeWidth: 400)),
                    ),
                  ),
              if (removed)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    context.tr('s.chat.removed'),
                    style: context.text.bodyMedium?.copyWith(color: fg, fontStyle: FontStyle.italic),
                  ),
                )
              else if (message.body.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(message.body, style: context.text.bodyMedium?.copyWith(color: fg)),
                ),
              const SizedBox(height: 4),
              Text(
                DateFormat('h:mm a').format(message.createdAt.toLocal()),
                style: context.text.labelSmall?.copyWith(color: fg.withValues(alpha: 0.9), fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: onReport == null
          ? content
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: content),
                Pressable(
                  onTap: onReport,
                  semanticLabel: context.tr('s.rep.a11y_message'),
                  minTapTarget: kMinTapTarget,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(Icons.outlined_flag_rounded, size: 18, color: p.muted),
                  ),
                ),
              ],
            ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.sending,
    required this.onSend,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final bool sending;
  final VoidCallback onSend;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: EdgeInsets.fromLTRB(Gap.page - 6, 10, Gap.page - 6, MediaQuery.paddingOf(context).bottom + 10),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              minLines: 1,
              maxLines: 5,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              onChanged: onChanged,
              style: context.text.bodyLarge?.copyWith(color: p.ink),
              decoration: InputDecoration(hintText: context.tr('f.write_a_message'), counterText: ''),
            ),
          ),
          const SizedBox(width: 10),
          Pressable(
            onTap: sending ? null : onSend,
            scale: 0.9,
            semanticLabel: sending ? context.tr('f.sending_message') : context.tr('f.send_message'),
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: sending
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: p.onPrimary),
                    )
                  : AppIcon(PhosphorIconsBold.paperPlaneTilt, color: p.onPrimary, size: 22),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClosedBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(Gap.page, 14, Gap.page, MediaQuery.paddingOf(context).bottom + 14),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Row(
        children: [
          AppIcon(PhosphorIconsFill.lockSimple, size: 16, color: p.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr('f.this_conversation_is_closed'),
              style: context.text.bodyMedium?.copyWith(color: p.muted),
            ),
          ),
        ],
      ),
    );
  }
}
