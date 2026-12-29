import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/realtime/socket_service.dart';
import '../data/models/chat.dart';
import '../data/models/loyalty.dart';
import '../data/models/review.dart';
import '../data/repositories/chat_repository.dart';
import '../data/repositories/loyalty_repository.dart';
import '../data/repositories/review_repository.dart';
import 'auth_controller.dart';
import 'shopping_mode.dart';

// ── Rewards ───────────────────────────────────────────────────────────────────

/// Public reward rules. Cached for the session; failures fall back to "off".
final programSettingsProvider = FutureProvider<ProgramSettings>(
  (ref) => ref.watch(loyaltyRepositoryProvider).settings(),
);

/// Balance + first ledger page for the signed-in user.
final loyaltyProvider = FutureProvider.autoDispose<LoyaltyAccount>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(loyaltyRepositoryProvider).me();
});

final referralsProvider = FutureProvider.autoDispose<List<ReferralEntry>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(loyaltyRepositoryProvider).referrals();
});

final facebookProofsProvider = FutureProvider.autoDispose<List<FacebookProof>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(loyaltyRepositoryProvider).proofs();
});

// ── Reviews ───────────────────────────────────────────────────────────────────

final eligibleReviewsProvider = FutureProvider.autoDispose<List<EligiblePackage>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(reviewRepositoryProvider).eligible();
});

// ── Messages & support (refresh themselves whenever the socket pushes) ───────

/// A shop owner (not browsing as a shopper) reads the messages customers sent to
/// the shop; everyone else reads the ones they sent to shops.
final shopInboxProvider = Provider.autoDispose<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user != null && user.isMerchant && !ref.watch(shoppingModeProvider);
});

final inboxProvider = FutureProvider.autoDispose<({List<InquirySummary> items, int unreadThreads})>((ref) {
  final shop = ref.watch(shopInboxProvider);
  ref.watch(socketEventsProvider);
  pollWhileSocketDown(ref);
  return ref.watch(chatRepositoryProvider).inbox(shop: shop);
});

final ticketsProvider = FutureProvider.autoDispose<({List<SupportTicket> items, int unreadTickets})>((ref) {
  ref.watch(currentUserProvider);
  ref.watch(socketEventsProvider);
  pollWhileSocketDown(ref);
  return ref.watch(chatRepositoryProvider).tickets();
});

/// Unread badge numbers for the account menu. Quietly 0 for guests / failures.
final unreadCountsProvider = FutureProvider.autoDispose<UnreadCounts>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const UnreadCounts();
  ref.watch(socketEventsProvider);
  pollWhileSocketDown(ref);
  final repo = ref.watch(chatRepositoryProvider);
  try {
    final chats = await repo.unreadChats(shop: ref.watch(shopInboxProvider));
    final tickets = (await repo.tickets(limit: 1)).unreadTickets;
    return UnreadCounts(chats: chats, tickets: tickets);
  } catch (_) {
    return const UnreadCounts();
  }
});
