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
            tooltip: 'Back',
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: const Text('Rate your purchases'),
      ),
      body: !signedIn
          ? EmptyState(
              icon: PhosphorIconsDuotone.userCircle,
              title: 'Sign in to review',
              message: 'Reviews come from verified purchases, so we need to know who you are.',
              actionLabel: 'Sign in',
              onAction: () => context.push(Paths.login),
            )
          : ref
                .watch(eligibleReviewsProvider)
                .when(
                  skipLoadingOnReload: true,
                  data: (packages) => packages.isEmpty
                      ? const EmptyState(
                          icon: PhosphorIconsDuotone.package,
                          title: 'Nothing to review yet',
                          message: 'Delivered items you haven\'t rated will show up here.',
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
                Text('Delivered ${shortDate(package.deliveredAt!)}', style: context.text.bodySmall),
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
                    child: const Text('Review'),
                  ),
                ],
              ),
            ),
          if (!package.sellerRated) ...[
            Divider(color: p.line, height: 20),
            Row(
              children: [
                Expanded(child: Text('How was ${package.sellerName}\'s service?', style: context.text.bodyMedium)),
                OutlinedButton(
                  onPressed: () => showWriteReviewSheet(context, ref, package: package),
                  child: const Text('Rate shop'),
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
      setState(() => _error = 'Pick a star rating first');
      return;
    }
    if (_isProduct && body.length < 3) {
      setState(() => _error = 'Write at least a few words about it');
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
      AppToast.success(context, 'Thanks for your feedback!');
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
            Text(_isProduct ? 'Review this item' : 'Rate ${widget.package.sellerName}', style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(
              _isProduct ? widget.item!.name : 'Your feedback helps other shoppers choose shops they can trust.',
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
              child: Text(StarPicker.labels[_rating], style: context.text.labelMedium?.copyWith(color: p.muted)),
            ),
            const SizedBox(height: 18),
            if (_isProduct) ...[
              TextField(
                controller: _title,
                maxLength: 100,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Headline (optional)', counterText: ''),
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
                labelText: _isProduct ? 'Your review' : 'Comment (optional)',
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: context.text.bodySmall?.copyWith(color: p.danger)),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: 'Submit', loading: _busy, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
