import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/review.dart';
import '../../data/repositories/review_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/net_image.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/engagement_providers.dart';
import 'star_rating.dart';
import '../../core/l10n/strings.dart';

/// "Rate your purchases": delivered packages with items / shops still to rate.
class ReviewPurchasesScreen extends ConsumerWidget {
  const ReviewPurchasesScreen({super.key});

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
        title: Text(context.tr('f.rate_your_purchases')),
      ),
      body: !signedIn
          ? EmptyState(
              icon: PhosphorIconsDuotone.userCircle,
              title: context.tr('f.sign_in_to_review'),
              message: context.tr('f.reviews_come_from_verified_purchases_so'),
              actionLabel: context.tr('f.sign_in'),
              onAction: () => context.push(Paths.login),
            )
          : ref
                .watch(eligibleReviewsProvider)
                .when(
                  skipLoadingOnReload: true,
                  data: (packages) => packages.isEmpty
                      ? EmptyState(
                          icon: PhosphorIconsDuotone.package,
                          title: context.tr('f.nothing_to_review_yet'),
                          message: context.tr('f.delivered_items_you_haven_t_rated'),
                        )
                      : RefreshIndicator(
                          onRefresh: () async => ref.refresh(eligibleReviewsProvider.future),
                          child: ListView.separated(
                            padding: EdgeInsets.fromLTRB(
                              Gap.page,
                              8,
                              Gap.page,
                              MediaQuery.paddingOf(context).bottom + 24,
                            ),
                            itemCount: packages.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 14),
                            itemBuilder: (context, i) => _PackageCard(package: packages[i]),
                          ),
                        ),
                  loading: () => const Shimmer(
                    child: Padding(
                      padding: EdgeInsets.all(Gap.page),
                      child: Column(
                        children: [
                          Skeleton(height: 170, radius: 20),
                          SizedBox(height: 14),
                          Skeleton(height: 170, radius: 20),
                        ],
                      ),
                    ),
                  ),
                  error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(eligibleReviewsProvider)),
                ),
    );
  }
}

class _PackageCard extends ConsumerWidget {
  const _PackageCard({required this.package});
  final EligiblePackage package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(PhosphorIconsFill.storefront, size: 16, color: p.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(package.sellerName, style: context.text.titleSmall)),
              if (package.deliveredAt != null)
                Text(
                  context.tr('f.delivered', {'deliveredAt': shortDate(package.deliveredAt!)}),
                  style: context.text.bodySmall,
                ),
            ],
          ),
          Text(package.subOrderNumber, style: context.text.bodySmall),
          const SizedBox(height: 8),
          for (final item in package.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(width: 52, height: 52, child: NetImage(item.image, decodeWidth: 90)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => showWriteReviewSheet(context, ref, package: package, item: item),
                    child: Text(context.tr('f.review')),
                  ),
                ],
              ),
            ),
          if (!package.sellerRated) ...[
            Divider(color: p.line, height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('f.how_was_s_service', {'sellerName': package.sellerName}),
                    style: context.text.bodyMedium,
                  ),
                ),
                OutlinedButton(
                  onPressed: () => showWriteReviewSheet(context, ref, package: package),
                  child: Text(context.tr('f.rate_shop')),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Bottom sheet for a product review ([item] given) or a shop rating.
/// Photos aren't supported yet: the app has no image upload endpoint.
Future<void> showWriteReviewSheet(
  BuildContext context,
  WidgetRef ref, {
  required EligiblePackage package,
  EligibleItem? item,
}) async {
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _WriteReviewSheet(package: package, item: item),
  );
  if (done == true) ref.invalidate(eligibleReviewsProvider);
}

class _WriteReviewSheet extends ConsumerStatefulWidget {
  const _WriteReviewSheet({required this.package, this.item});
  final EligiblePackage package;
  final EligibleItem? item;

  @override
  ConsumerState<_WriteReviewSheet> createState() => _WriteReviewSheetState();
}

class _WriteReviewSheetState extends ConsumerState<_WriteReviewSheet> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  int _rating = 0;
  bool _busy = false;
  String? _error;

  bool get _isProduct => widget.item != null;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final body = _body.text.trim();
    if (_rating == 0) {
      setState(() => _error = context.tr('val.rate'));
      return;
    }
    if (_isProduct && body.length < 3) {
      setState(() => _error = context.tr('val.reviewShort'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    HapticFeedback.mediumImpact();
    final repo = ref.read(reviewRepositoryProvider);
    try {
      if (_isProduct) {
        await repo.submitReview(
          productId: widget.item!.productId,
          subOrderId: widget.package.subOrderId,
          rating: _rating,
          body: body,
          title: _title.text,
        );
      } else {
        await repo.submitSellerReview(subOrderId: widget.package.subOrderId, rating: _rating, body: body);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
      AppToast.success(context, context.tr('f.thanks_for_your_feedback'));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = ApiException.from(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isProduct
                  ? context.tr('f.review_this_item')
                  : context.tr('f.rate', {'sellerName': widget.package.sellerName}),
              style: context.text.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              _isProduct ? widget.item!.name : context.tr('f.your_feedback_helps_other_shoppers_choose'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 18),
            Center(
              child: StarPicker(value: _rating, onChanged: (v) => setState(() => _rating = v)),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                StarPicker.label(context, _rating),
                style: context.text.labelMedium?.copyWith(color: p.muted),
              ),
            ),
            const SizedBox(height: 18),
            if (_isProduct) ...[
              TextField(
                controller: _title,
                maxLength: 100,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: context.tr('f.headline_optional'), counterText: ''),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _body,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: _isProduct ? context.tr('f.your_review') : context.tr('f.comment_optional'),
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: context.text.bodySmall?.copyWith(color: p.danger)),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: context.tr('f.submit'), loading: _busy, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
