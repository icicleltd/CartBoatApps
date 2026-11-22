import 'package:flutter/material.dart';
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
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import 'star_rating.dart';

/// Rating summary + review list for a product page.
class ReviewsSection extends ConsumerStatefulWidget {
  const ReviewsSection({super.key, required this.productId});
  final String productId;

  @override
  ConsumerState<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends ConsumerState<ReviewsSection> {
  ReviewSort _sort = ReviewSort.recent;
  final List<Review> _reviews = [];
  ReviewSummary _summary = const ReviewSummary();
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasNext = false;
  int _page = 1;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ReviewsSection old) {
    super.didUpdateWidget(old);
    if (old.productId != widget.productId) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(reviewRepositoryProvider).forProduct(widget.productId, sort: _sort);
      if (!mounted) return;
      setState(() {
        _reviews
          ..clear()
          ..addAll(page.reviews);
        _summary = page.summary;
        _hasNext = page.hasNext;
        _page = page.page;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await ref.read(reviewRepositoryProvider).forProduct(widget.productId, page: _page + 1, sort: _sort);
      if (!mounted) return;
      setState(() {
        _reviews.addAll(page.reviews.where((r) => !_reviews.any((x) => x.id == r.id)));
        _hasNext = page.hasNext;
        _page = page.page;
      });
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _toggleHelpful(Review r) async {
    if (ref.read(currentUserProvider) == null) {
      context.push(Paths.login);
      return;
    }
    try {
      final (helpful, count) = await ref.read(reviewRepositoryProvider).toggleHelpful(r.id);
      if (!mounted) return;
      setState(() {
        final i = _reviews.indexWhere((x) => x.id == r.id);
        if (i >= 0) _reviews[i] = _reviews[i].copyWith(helpfulCount: count, iVoted: helpful);
      });
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    }
  }

  void _write() {
    if (ref.read(currentUserProvider) == null) {
      context.push(Paths.login);
      return;
    }
    context.push(Paths.reviewPurchases);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Ratings & reviews', style: t.titleLarge)),
            TextButton.icon(
              onPressed: _write,
              icon: const AppIcon(PhosphorIconsBold.notePencil, size: 16),
              label: const Text('Write a review'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Shimmer(child: Skeleton(height: 120, radius: 20))
        else if (_error != null)
          ErrorState(error: _error!, onRetry: _load, compact: true)
        else if (_summary.count == 0)
          const EmptyState(
            compact: true,
            icon: PhosphorIconsDuotone.sparkle,
            title: 'No reviews yet',
            message: 'Bought this? Rate it from My orders once it is delivered.',
          )
        else ...[
          _SummaryCard(summary: _summary),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final s in ReviewSort.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s.label),
                      selected: _sort == s,
                      onSelected: (_) {
                        if (_sort == s) return;
                        setState(() => _sort = s);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final r in _reviews) _ReviewCard(review: r, onHelpful: () => _toggleHelpful(r)),
          if (_hasNext)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SecondaryButton(
                label: _loadingMore ? 'Loading…' : 'Show more reviews',
                height: 48,
                onPressed: _loadingMore ? null : _more,
              ),
            ),
        ],
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});
  final ReviewSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(summary.avg.toStringAsFixed(1), style: context.text.displaySmall),
              StarRow(summary.avg, size: 16),
              const SizedBox(height: 4),
              Text(
                '${compactCount(summary.count)} review${summary.count == 1 ? '' : 's'}',
                style: context.text.bodySmall,
              ),
            ],
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              children: [
                for (var s = 5; s >= 1; s--)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2.5),
                    child: Row(
                      children: [
                        SizedBox(width: 14, child: Text('$s', style: context.text.labelSmall)),
                        Icon(Icons.star_rounded, size: 12, color: p.warning),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              minHeight: 6,
                              value: summary.count == 0 ? 0 : summary.countFor(s) / summary.count,
                              backgroundColor: p.line,
                              color: p.warning,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 26,
                          child: Text(
                            '${summary.countFor(s)}',
                            textAlign: TextAlign.end,
                            style: context.text.labelSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review, required this.onHelpful});
  final Review review;
  final VoidCallback onHelpful;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = review;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: Radii.card,
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StarRow(r.rating.toDouble(), size: 16),
              const Spacer(),
              if (r.createdAt != null) Text(relativeTime(r.createdAt!), style: context.text.bodySmall),
            ],
          ),
          if (r.title != null) ...[const SizedBox(height: 8), Text(r.title!, style: context.text.titleSmall)],
          const SizedBox(height: 6),
          Text(r.body, style: context.text.bodyMedium),
          if (r.images.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: r.images.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(width: 64, height: 64, child: NetImage(r.images[i], decodeWidth: 120)),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              AppIcon(PhosphorIconsFill.sealCheck, size: 14, color: p.success),
              const SizedBox(width: 5),
              Expanded(child: Text('${r.reviewerName} · Verified purchase', style: context.text.bodySmall)),
              Pressable(
                onTap: onHelpful,
                semanticLabel: 'Mark this review helpful',
                selected: r.iVoted,
                minTapTarget: kMinTapTarget,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: r.iVoted ? p.primarySoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: r.iVoted ? p.primary : p.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.thumb_up_alt_outlined, size: 14, color: r.iVoted ? p.primary : p.muted),
                      const SizedBox(width: 5),
                      Text(
                        r.helpfulCount > 0 ? 'Helpful · ${r.helpfulCount}' : 'Helpful',
                        style: context.text.labelSmall?.copyWith(color: r.iVoted ? p.primary : p.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (r.sellerReply != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppIcon(PhosphorIconsFill.storefront, size: 14, color: p.primary),
                      const SizedBox(width: 6),
                      Text('Reply from the seller', style: context.text.labelMedium?.copyWith(color: p.primary)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(r.sellerReply!.body, style: context.text.bodyMedium),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
