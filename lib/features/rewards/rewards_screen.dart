import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/loyalty.dart';
import '../../data/repositories/loyalty_repository.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';
import '../../shared/widgets/skeleton.dart';
import '../../shared/widgets/toast.dart';
import '../../state/auth_controller.dart';
import '../../state/engagement_providers.dart';
import '../../core/l10n/strings.dart';

/// Points balance, referral code, Facebook proof submissions and the ledger.
class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(referralsProvider);
    ref.invalidate(facebookProofsProvider);
    ref.invalidate(loyaltyProvider);
    await ref.read(loyaltyProvider.future);
  }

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
        title: Text(context.tr('f.rewards')),
      ),
      body: !signedIn
          ? EmptyState(
              icon: PhosphorIconsDuotone.handCoins,
              title: context.tr('f.earn_points_on_every_order'),
              message: context.tr('f.sign_in_to_see_your_points'),
              actionLabel: context.tr('f.sign_in'),
              onAction: () => context.push(Paths.login),
            )
          : ref
                .watch(loyaltyProvider)
                .when(
                  skipLoadingOnReload: true,
                  data: (account) => RefreshIndicator(
                    onRefresh: () => _refresh(ref),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, MediaQuery.paddingOf(context).bottom + 28),
                      children: [
                        _BalanceCard(account: account),
                        const SizedBox(height: 16),
                        if (account.settings.referralEnabled) ...[
                          _ReferralCard(account: account),
                          const SizedBox(height: 16),
                        ],
                        if (account.settings.facebookEnabled) ...[
                          _FacebookCard(settings: account.settings),
                          const SizedBox(height: 16),
                        ],
                        _LedgerCard(account: account),
                      ].animate(interval: 50.ms).fadeIn(duration: 320.ms).slideY(begin: 0.05, curve: Motion.emphasized),
                    ),
                  ),
                  loading: () => const Shimmer(
                    child: Padding(
                      padding: EdgeInsets.all(Gap.page),
                      child: Column(
                        children: [
                          Skeleton(height: 150, radius: 24),
                          SizedBox(height: 16),
                          Skeleton(height: 170, radius: 20),
                        ],
                      ),
                    ),
                  ),
                  error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(loyaltyProvider)),
                ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.account});
  final LoyaltyAccount account;

  @override
  Widget build(BuildContext context) {
    final s = account.settings;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: kTealBannerColors),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppIcon(PhosphorIconsFill.lightning, color: BrandColors.seafoam, size: 18),
              const SizedBox(width: 6),
              Text(
                context.tr('f.your_points'),
                style: context.text.labelLarge?.copyWith(color: Colors.white.withValues(alpha: kBannerSecondaryAlpha)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${account.balance}',
            style: context.text.displayMedium?.copyWith(
              color: Colors.white,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            context.tr('f.worth_at_checkout', {'balanceValueBdt': money(account.balanceValueBdt)}),
            style: context.text.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: kBannerSecondaryAlpha)),
          ),
          if (s.loyaltyEnabled) ...[
            const SizedBox(height: 14),
            Text(
              context.tr('f.earn_1_point_for_every_you', {
                'takaPerPoint': money(s.takaPerPoint),
                'pointValueBdt': money(s.pointValueBdt),
                'maxRedeemPercent': s.maxRedeemPercent.toStringAsFixed(0),
              }),
              style: context.text.bodySmall?.copyWith(color: Colors.white.withValues(alpha: kBannerSecondaryAlpha)),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('f.points_arrive_once_your_items_are'),
              style: context.text.bodySmall?.copyWith(color: Colors.white.withValues(alpha: kBannerSecondaryAlpha)),
            ),
          ] else ...[
            const SizedBox(height: 14),
            Text(
              context.tr('f.earning_and_redeeming_points_is_paused'),
              style: context.text.bodySmall?.copyWith(color: Colors.white.withValues(alpha: kBannerSecondaryAlpha)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReferralCard extends ConsumerWidget {
  const _ReferralCard({required this.account});
  final LoyaltyAccount account;

  String _invite(BuildContext context) => context.tr('g.rewards.invite', {'code': account.referralCode});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = account.settings;
    final referrals = ref.watch(referralsProvider);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(PhosphorIconsBold.usersThree, color: p.primary, size: 20),
              const SizedBox(width: 8),
              Text(context.tr('f.refer_a_friend'), style: context.text.titleMedium),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('f.you_get_points_and_your_friend', {
              'referrerBonusPoints': s.referrerBonusPoints,
              'refereeBonusPoints': s.refereeBonusPoints,
            }),
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.primary.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    account.referralCode,
                    style: context.text.headlineSmall?.copyWith(letterSpacing: 3, color: p.primary),
                  ),
                ),
                IconButton(
                  tooltip: context.tr('f.copy_code'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: account.referralCode));
                    AppToast.success(context, context.tr('f.code_copied'));
                  },
                  icon: Icon(Icons.copy_rounded, color: p.primary, size: 20),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SecondaryButton(
            label: context.tr('f.copy_invite_message'),
            height: 46,
            icon: PhosphorIconsBold.paperPlaneTilt,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _invite(context)));
              AppToast.success(context, context.tr('f.invite_copied_paste_it_in_any'));
            },
          ),
          const SizedBox(height: 14),
          referrals.when(
            skipLoadingOnReload: true,
            data: (list) => list.isEmpty
                ? Text(context.tr('f.nobody_has_joined_with_your_code'), style: context.text.bodySmall)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('f.friend_joined', {'length': list.length, 's': list.length == 1 ? '' : 's'}),
                        style: context.text.labelLarge,
                      ),
                      const SizedBox(height: 6),
                      for (final r in list)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(child: Text(r.name, style: context.text.bodyMedium)),
                              Pill(
                                r.rewarded ? context.tr('f.rewarded') : context.tr('f.waiting_for_1st_order'),
                                dense: true,
                                color: r.rewarded ? p.success : p.warning,
                                background: r.rewarded ? p.successSoft : p.warningSoft,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
            loading: () => const Shimmer(child: Skeleton(height: 40, radius: 12)),
            error: (e, _) => InlineError(
              onRetry: () => ref.invalidate(referralsProvider),
              message: context.tr('f.couldn_t_load_referrals'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FacebookCard extends ConsumerWidget {
  const _FacebookCard({required this.settings});
  final ProgramSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final proofs = ref.watch(facebookProofsProvider);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(PhosphorIconsBold.sparkle, color: p.primary, size: 20),
              const SizedBox(width: 8),
              Text(context.tr('f.facebook_rewards'), style: context.text.titleMedium),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('f.like_comment_on_or_share_our', {'facebookPoints': settings.facebookPoints}),
            style: context.text.bodyMedium,
          ),
          if (settings.facebookPageUrl != null) ...[
            const SizedBox(height: 10),
            Pressable(
              semanticLabel: context.tr('f.copy_facebook_page_link'),
              minTapTarget: kMinTapTarget,
              onTap: () {
                Clipboard.setData(ClipboardData(text: settings.facebookPageUrl!));
                AppToast.success(context, context.tr('f.page_link_copied_open_it_in'));
              },
              child: Row(
                children: [
                  Icon(Icons.link_rounded, size: 18, color: p.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      settings.facebookPageUrl!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(color: p.primary),
                    ),
                  ),
                  Icon(Icons.copy_rounded, size: 16, color: p.muted),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          PrimaryButton(
            label: context.tr('f.submit_a_proof'),
            height: 48,
            icon: PhosphorIconsBold.plus,
            onPressed: () => _openSheet(context, ref),
          ),
          const SizedBox(height: 10),
          proofs.when(
            skipLoadingOnReload: true,
            data: (list) => list.isEmpty
                ? const SizedBox.shrink()
                : Column(
                    children: [
                      Divider(color: p.line, height: 20),
                      for (final f in list) _ProofRow(proof: f),
                    ],
                  ),
            loading: () => const SizedBox.shrink(),
            error: (e, _) => InlineError(
              onRetry: () => ref.invalidate(facebookProofsProvider),
              message: context.tr('f.couldn_t_load_your_proofs'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSheet(BuildContext context, WidgetRef ref) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _ProofSheet(),
    );
    if (sent == true) ref.invalidate(facebookProofsProvider);
  }
}

class _ProofRow extends StatelessWidget {
  const _ProofRow({required this.proof});
  final FacebookProof proof;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (label, fg, bg) = switch (proof.status) {
      'approved' => (context.tr('g.rewards.pts', {'n': proof.pointsAwarded}), p.success, p.successSoft),
      'rejected' => (context.tr('g.rewards.rejected'), p.danger, p.dangerSoft),
      _ => (context.tr('g.rewards.in_review'), p.warning, p.warningSoft),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.trValue(proof.kind), style: context.text.titleSmall),
                Text(
                  proof.status == 'rejected' && proof.note != null ? proof.note! : proof.postUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Pill(label, dense: true, color: fg, background: bg),
        ],
      ),
    );
  }
}

class _ProofSheet extends ConsumerStatefulWidget {
  const _ProofSheet();

  @override
  ConsumerState<_ProofSheet> createState() => _ProofSheetState();
}

class _ProofSheetState extends ConsumerState<_ProofSheet> {
  final _url = TextEditingController();
  String _kind = 'share';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  static const _hosts = ['facebook.com', 'fb.com', 'fb.watch', 'fb.me'];

  String? _validate(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !uri.hasScheme || !(uri.scheme == 'https' || uri.scheme == 'http')) {
      return context.tr('val.fbPaste');
    }
    final host = uri.host.toLowerCase();
    if (!_hosts.any((h) => host == h || host.endsWith('.$h'))) {
      return context.tr('val.fbInvalid');
    }
    return null;
  }

  Future<void> _submit() async {
    final problem = _validate(_url.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(loyaltyRepositoryProvider).submitProof(kind: _kind, postUrl: _url.text.trim());
      if (!mounted) return;
      Navigator.of(context).pop(true);
      AppToast.success(context, context.tr('f.thanks_we_ll_review_it_soon'));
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
            Text(context.tr('f.submit_a_facebook_proof'), style: context.text.titleLarge),
            const SizedBox(height: 4),
            Text(context.tr('f.paste_the_link_to_your_like'), style: context.text.bodySmall),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final k in const ['like', 'comment', 'share'])
                  ChoiceChip(
                    label: Text(context.trValue(k)),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: context.tr('f.facebook_link'),
                hintText: context.tr('f.https_facebook_com'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: context.text.bodySmall?.copyWith(color: p.danger)),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: context.tr('f.send_for_review'), loading: _busy, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}

class _LedgerCard extends ConsumerStatefulWidget {
  const _LedgerCard({required this.account});
  final LoyaltyAccount account;

  @override
  ConsumerState<_LedgerCard> createState() => _LedgerCardState();
}

class _LedgerCardState extends ConsumerState<_LedgerCard> {
  final List<LedgerEntry> _more = [];
  int _page = 1;
  bool _loading = false;

  @override
  void didUpdateWidget(covariant _LedgerCard old) {
    super.didUpdateWidget(old);
    if (old.account != widget.account) {
      _more.clear();
      _page = 1;
    }
  }

  List<LedgerEntry> get _all => [...widget.account.ledger, ..._more];

  Future<void> _loadMore() async {
    setState(() => _loading = true);
    try {
      final next = await ref.read(loyaltyRepositoryProvider).me(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _more.addAll(next.ledger.where((e) => !_all.any((x) => x.id == e.id)));
        _page += 1;
      });
    } catch (e) {
      if (mounted) AppToast.error(context, ApiException.from(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final all = _all;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('f.points_history'), style: context.text.titleMedium),
          const SizedBox(height: 8),
          if (all.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(context.tr('f.no_activity_yet_your_first_points'), style: context.text.bodyMedium),
            )
          else
            for (final e in all)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: e.isCredit ? p.successSoft : p.dangerSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        e.isCredit ? Icons.add_rounded : Icons.remove_rounded,
                        size: 18,
                        color: e.isCredit ? p.success : p.danger,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_title(e), style: context.text.titleSmall),
                          Text(
                            [
                              if (e.createdAt != null) shortDate(e.createdAt!),
                              context.tr('rewards.balanceAfter', {'n': e.balanceAfter}),
                            ].join(' · '),
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${e.points > 0 ? '+' : ''}${e.points}',
                      style: context.text.titleMedium?.copyWith(color: e.isCredit ? p.success : p.danger),
                    ),
                  ],
                ),
              ),
          if (all.length < widget.account.total)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SecondaryButton(
                label: _loading ? context.tr('f.loading') : context.tr('f.show_more'),
                height: 46,
                onPressed: _loading ? null : _loadMore,
              ),
            ),
        ],
      ),
    );
  }

  String _title(LedgerEntry e) => switch (e.type) {
    'earn' => context.tr('rewards.earned'),
    'redeem' => context.tr('rewards.redeemed'),
    'bonus' => context.tr('rewards.bonus'),
    'reversal' => context.tr('rewards.reversed'),
    _ => e.note ?? context.tr('rewards.adjustment'),
  };
}
