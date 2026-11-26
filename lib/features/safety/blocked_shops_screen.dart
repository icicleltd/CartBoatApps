import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/router/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/safety.dart';
import '../../data/repositories/safety_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/content_width.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/safety_providers.dart';

/// Account → Blocked shops: the shops that can no longer message the customer,
/// with a way to undo each block.
class BlockedShopsScreen extends ConsumerStatefulWidget {
  const BlockedShopsScreen({super.key});

  @override
  ConsumerState<BlockedShopsScreen> createState() => _BlockedShopsScreenState();
}

class _BlockedShopsScreenState extends ConsumerState<BlockedShopsScreen> {
  final _working = <String>{};

  Future<void> _unblock(BlockedShop shop) async {
    if (_working.contains(shop.sellerId)) return;
    setState(() => _working.add(shop.sellerId));
    try {
      await ref.read(safetyRepositoryProvider).unblock(shop.sellerId);
      ref.invalidate(blockedShopsProvider);
      if (mounted) AppToast.success(context, context.tr('s.blk.unblocked_toast'));
    } catch (e) {
      if (mounted) AppToast.error(context, e);
    } finally {
      if (mounted) setState(() => _working.remove(shop.sellerId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(currentUserProvider) != null;
    final blocked = ref.watch(blockedShopsProvider);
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
        title: Text(context.tr('s.acct.blocked')),
      ),
      body: ContentWidth(
        child: !signedIn
            ? EmptyState(
                icon: PhosphorIconsDuotone.storefront,
                title: context.tr('s.acct.blocked'),
                message: context.tr('s.blk.signin'),
                actionLabel: context.tr('f.sign_in'),
                onAction: () => context.push(Paths.login),
              )
            : blocked.when(
                loading: () => const Shimmer(
                  child: Padding(
                    padding: EdgeInsets.all(Gap.page),
                    child: Column(
                      children: [Skeleton(height: 72, radius: 20), SizedBox(height: 12), Skeleton(height: 72, radius: 20)],
                    ),
                  ),
                ),
                error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(blockedShopsProvider)),
                data: (items) => items.isEmpty
                    ? EmptyState(
                        icon: PhosphorIconsDuotone.storefront,
                        title: context.tr('s.blk.empty_title'),
                        message: context.tr('s.blk.empty_body'),
                      )
                    : RefreshIndicator(
                        onRefresh: () async => ref.refresh(blockedShopsProvider.future),
                        child: ListView.separated(
                          padding: EdgeInsets.fromLTRB(Gap.page, 12, Gap.page, MediaQuery.paddingOf(context).bottom + 24),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, i) => _BlockedTile(
                            shop: items[i],
                            busy: _working.contains(items[i].sellerId),
                            onUnblock: () => _unblock(items[i]),
                          ),
                        ),
                      ),
              ),
      ),
    );
  }
}

class _BlockedTile extends StatelessWidget {
  const _BlockedTile({required this.shop, required this.busy, required this.onUnblock});

  final BlockedShop shop;
  final bool busy;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(14)),
            child: ExcludeSemantics(child: AppIcon(PhosphorIconsDuotone.storefront, color: p.primary, size: 24)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shop.shopName.isEmpty ? context.tr('g.fallback.shop') : shop.shopName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                if (shop.createdAt != null)
                  Text(
                    context.tr('s.blk.since', {'date': shortDate(shop.createdAt!)}),
                    style: context.text.bodySmall?.copyWith(color: p.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 128,
            child: SecondaryButton(
              label: busy ? context.tr('f.loading') : context.tr('s.blk.unblock'),
              height: 48,
              onPressed: busy ? null : onUnblock,
            ),
          ),
        ],
      ),
    );
  }
}
