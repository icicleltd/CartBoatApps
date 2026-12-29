import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/order.dart';
import '../../data/repositories/order_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/skeleton.dart';
import '../../state/auth_controller.dart';
import '../../state/order_providers.dart';
import '../orders/order_widgets.dart';

/// Notifications list, loaded page by page as the user scrolls. Unread ones are
/// marked read on the server a moment after they appear (so the unread styling
/// is visible briefly), a single row is marked read when tapped, and "Mark all
/// read" loads the remaining pages first so it really covers everything.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  /// Ids already marked read locally; keeps the UI instant while the request runs.
  final Set<String> _read = {};
  Timer? _autoMark;

  @override
  void dispose() {
    _autoMark?.cancel();
    super.dispose();
  }

  IconData _icon(AppNotification n) {
    final t = '${n.type ?? ''} ${n.title}'.toLowerCase();
    if (t.contains('inquiry') || t.contains('message')) return PhosphorIconsDuotone.chatCircle;
    if (t.contains('order')) return PhosphorIconsDuotone.package;
    if (t.contains('ship') || t.contains('deliver')) return PhosphorIconsDuotone.truck;
    if (t.contains('pay')) return PhosphorIconsDuotone.wallet;
    if (t.contains('stock')) return PhosphorIconsDuotone.warehouse;
    if (t.contains('deal') || t.contains('sale') || t.contains('offer')) return PhosphorIconsDuotone.tag;
    return PhosphorIconsDuotone.bell;
  }

  Future<void> _markRead(List<String> ids) async {
    final fresh = ids.where((id) => id.isNotEmpty && !_read.contains(id)).toList();
    if (fresh.isEmpty) return;
    setState(() => _read.addAll(fresh));
    try {
      await ref.read(orderRepositoryProvider).markNotificationsRead(fresh);
      ref.invalidate(unreadNotificationsProvider);
    } catch (_) {
      // Not worth a toast: it just stays unread and is retried next time.
      if (mounted) setState(() => _read.removeAll(fresh));
    }
  }

  /// Called with each freshly loaded list: schedules the "opened it, so it is read" mark.
  void _scheduleAutoMark(List<AppNotification> items) {
    final unread = [
      for (final n in items)
        if (!n.isRead && !_read.contains(n.id)) n.id,
    ];
    if (unread.isEmpty) return;
    _autoMark?.cancel();
    _autoMark = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) _markRead(unread);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final signedIn = ref.watch(isSignedInProvider);
    final st = ref.watch(notificationsProvider);
    final ctrl = ref.read(notificationsProvider.notifier);
    final items = st.items;
    final anyUnread = items.any((n) => !n.isRead && !_read.contains(n.id));

    ref.listen(notificationsProvider, (_, next) {
      // each freshly loaded page: whatever is on screen and unread gets marked a moment later
      if (next.items.isNotEmpty) _scheduleAutoMark(next.items);
    });

    Widget body() {
      if (st.loading && items.isEmpty) {
        return Shimmer(
          child: ListView.separated(
            padding: const EdgeInsets.all(Gap.page),
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, _) => const Skeleton(height: 76, radius: 20),
          ),
        );
      }
      if (st.error != null && items.isEmpty) {
        return ListView(
          children: [
            const SizedBox(height: 60),
            ErrorState(error: st.error!, onRetry: ctrl.refresh),
          ],
        );
      }
      if (items.isEmpty) {
        return ListView(
          children: [
            const SizedBox(height: 60),
            EmptyState(
              icon: PhosphorIconsDuotone.bellSimple,
              title: context.tr('notif.emptyTitle'),
              message: context.tr('notif.emptyBody'),
            ),
          ],
        );
      }
      final footer = st.hasNext || st.loadMoreError != null;
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 32),
        itemCount: items.length + (footer ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          if (i >= items.length) {
            if (st.loadMoreError != null) {
              return Center(
                child: TextButton.icon(
                  onPressed: ctrl.loadMore,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(context.tr('f.could_not_load_more_tap_to')),
                ),
              );
            }
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))),
            );
          }
          final n = items[i];
          final isRead = n.isRead || _read.contains(n.id);
          return Pressable(
                scale: 0.99,
                onTap: n.inquiryId != null
                    ? () {
                        if (!isRead) _markRead([n.id]);
                        context.push(Paths.chat(n.inquiryId!));
                      }
                    : (isRead ? null : () => _markRead([n.id])),
                semanticLabel: isRead
                    ? '${n.title}. ${n.message}'
                    : '${context.tr('notif.unread')}. ${n.title}. ${n.message}',
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isRead ? p.surface : p.primarySoft,
                    borderRadius: Radii.card,
                    border: Border.all(color: isRead ? p.line : p.primary.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: isRead ? p.surfaceAlt : p.surface,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: AppIcon(_icon(n), color: p.primary, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(n.title, style: context.text.titleSmall)),
                                if (n.createdAt != null)
                                  Text(
                                    context.ago(n.createdAt!),
                                    style: context.text.bodySmall?.copyWith(fontSize: 11),
                                  ),
                              ],
                            ),
                            if (n.message.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(n.message, style: context.text.bodyMedium),
                            ],
                          ],
                        ),
                      ),
                      if (!isRead)
                        Container(
                          margin: const EdgeInsets.only(left: 8, top: 6),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                        ),
                    ],
                  ),
                ),
              )
              .animate()
              .fadeIn(delay: (40 * i.clamp(0, 8)).ms, duration: 300.ms)
              .slideX(begin: 0.06, delay: (40 * i.clamp(0, 8)).ms, curve: Motion.emphasized);
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: Center(
          child: CircleIconButton(
            tooltip: context.tr('a11y.back'),
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: Text(context.tr('notif.title')),
        actions: [
          if (signedIn && anyUnread)
            Pressable(
              minTapTarget: kMinTapTarget,
              semanticLabel: context.tr('notif.markAll'),
              onTap: () async {
                // include the pages the user has not scrolled to yet
                await ctrl.loadAll();
                if (!mounted) return;
                _markRead([for (final n in ref.read(notificationsProvider).items) n.id]);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                child: Center(
                  child: Text(context.tr('notif.markAll'), style: context.text.labelLarge?.copyWith(color: p.primary)),
                ),
              ),
            ),
        ],
      ),
      body: !signedIn
          ? SignInPrompt(
              icon: PhosphorIconsDuotone.bellRinging,
              title: context.tr('notif.guestTitle'),
              message: context.tr('notif.guestBody'),
            )
          : RefreshIndicator(
              color: p.primary,
              onRefresh: () async {
                ref.invalidate(unreadNotificationsProvider);
                await ctrl.refresh();
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.metrics.pixels >= n.metrics.maxScrollExtent - 320) ctrl.loadMore();
                  return false;
                },
                child: body(),
              ),
            ),
    );
  }
}
