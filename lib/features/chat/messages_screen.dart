import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/chat.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/net_image.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/skeleton.dart';
import '../../state/auth_controller.dart';
import '../../state/engagement_providers.dart';
import '../../core/l10n/strings.dart';

/// Inbox of the customer's conversations with shops.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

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
        title: Text(context.tr('f.messages')),
      ),
      body: !signedIn
          ? EmptyState(
              icon: PhosphorIconsDuotone.envelopeOpen,
              title: context.tr('f.chat_with_shops'),
              message: context.tr('f.sign_in_to_ask_sellers_about'),
              actionLabel: context.tr('f.sign_in'),
              onAction: () => context.push(Paths.login),
            )
          : ref
                .watch(inboxProvider)
                .when(
                  skipLoadingOnReload: true,
                  data: (inbox) => inbox.items.isEmpty
                      ? RefreshIndicator(
                          onRefresh: () async => ref.refresh(inboxProvider.future),
                          child: LayoutBuilder(
                            builder: (context, c) => ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(
                                  height: c.maxHeight,
                                  child: EmptyState(
                                    icon: PhosphorIconsDuotone.envelopeOpen,
                                    title: context.tr('f.no_conversations_yet'),
                                    message: ref.watch(shopInboxProvider)
                                        ? context.tr('f.customer_messages_show_here')
                                        : context.tr('f.open_any_product_and_tap_chat'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () async => ref.refresh(inboxProvider.future),
                          child: ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              Gap.page,
                              8,
                              Gap.page,
                              MediaQuery.paddingOf(context).bottom + 24,
                            ),
                            itemCount: inbox.items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, i) => _ThreadTile(item: inbox.items[i]),
                          ),
                        ),
                  loading: () => const Shimmer(
                    child: Padding(
                      padding: EdgeInsets.all(Gap.page),
                      child: Column(
                        children: [
                          Skeleton(height: 78, radius: 20),
                          SizedBox(height: 10),
                          Skeleton(height: 78, radius: 20),
                          SizedBox(height: 10),
                          Skeleton(height: 78, radius: 20),
                        ],
                      ),
                    ),
                  ),
                  error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(inboxProvider)),
                ),
    );
  }
}

class _ThreadTile extends StatelessWidget {
  const _ThreadTile({required this.item});
  final InquirySummary item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final unread = item.unread > 0;
    return Pressable(
      scale: 0.98,
      onTap: () => context.push(Paths.chat(item.id)),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: unread ? p.primarySoft : p.surface,
          borderRadius: Radii.card,
          border: Border.all(color: unread ? p.primary.withValues(alpha: 0.4) : p.line),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 52,
                height: 52,
                child: item.image != null
                    ? NetImage(item.image, decodeWidth: 100)
                    : ColoredBox(
                        color: p.surfaceAlt,
                        child: Center(child: AppIcon(PhosphorIconsFill.storefront, color: p.primary, size: 24)),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.counterpart,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall?.copyWith(fontWeight: unread ? FontWeight.w800 : null),
                        ),
                      ),
                      if (item.lastMessageAt != null)
                        Text(context.ago(item.lastMessageAt!), style: context.text.bodySmall),
                    ],
                  ),
                  Text(
                    item.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelMedium?.copyWith(color: p.muted),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(color: unread ? p.ink : p.muted),
                        ),
                      ),
                      if (item.status == 'closed') Pill(context.tr('f.closed'), dense: true, color: p.muted),
                      if (unread)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(Radii.pill)),
                          child: Text('${item.unread}', style: context.text.labelSmall?.copyWith(color: p.onPrimary)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
