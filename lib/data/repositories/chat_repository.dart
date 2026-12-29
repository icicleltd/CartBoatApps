import '../../core/l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/json.dart';
import '../models/chat.dart';

/// A thread the live screen can talk to: a merchant inquiry or a support
/// ticket. Both share the same shape (`?after=` polling, text reply).
abstract class ChatBackend {
  /// Socket room family: `inquiry` or `support`.
  String get scope;
  String get id;

  /// The sender role this person writes as in the thread (`customer` or `seller`),
  /// used to tell own messages from the other side's in live updates.
  String get myRole => 'customer';

  /// Loads the thread (reading it marks it read on the server). With [after]
  /// only newer messages come back, which keeps polling cheap.
  Future<ThreadSnapshot> load({String? after});

  Future<ChatMessage> send(String body);

  /// Resets the unread counter without refetching the whole thread.
  Future<void> markRead();
}

class ChatRepository {
  ChatRepository(this._api);
  final ApiClient _api;

  // ── Merchant chat (inquiry) ────────────────────────────────────────────────

  /// The inbox. [shop] = messages customers sent to my shop; otherwise the ones I
  /// sent to shops. Page size is capped at 50 by the API.
  Future<({List<InquirySummary> items, int unreadThreads})> inbox({int limit = 50, bool shop = false}) async {
    final res = await _api.get('/inquiry', query: {'limit': limit, 'box': shop ? 'received' : 'sent'});
    return (
      items: asJsonList(res['data']).map(InquirySummary.fromJson).toList(),
      unreadThreads: intOf(asJson(res['meta'])['unreadThreads']),
    );
  }

  Future<int> unreadChats({bool shop = false}) async {
    final res = await _api.get('/inquiry/unread-count');
    return intOf(asJson(res['data'])[shop ? 'asSeller' : 'asCustomer']);
  }

  /// Opens a chat about a product. Returns the new inquiry id.
  Future<String> startProductChat({required String offerId, required String message}) async {
    final res = await _api.post(
      '/inquiry',
      body: {
        'type': 'product',
        'offerId': offerId,
        'message': {'body': message.trim(), 'attachments': const <Object>[]},
      },
    );
    return str(asJson(res['data'])['_id']);
  }

  /// Opens a chat about an order package (the buyer must own it).
  Future<String> startOrderChat({required String subOrderId, required String message}) async {
    final res = await _api.post(
      '/inquiry',
      body: {
        'type': 'order',
        'subOrderId': subOrderId,
        'message': {'body': message.trim(), 'attachments': const <Object>[]},
      },
    );
    return str(asJson(res['data'])['_id']);
  }

  ChatBackend inquiry(String id) => _InquiryBackend(_api, id);

  // ── Support tickets ────────────────────────────────────────────────────────

  Future<({List<SupportTicket> items, int unreadTickets})> tickets({int limit = 50}) async {
    final res = await _api.get('/support/tickets/my', query: {'limit': limit});
    return (
      items: asJsonList(res['data']).map(SupportTicket.fromJson).toList(),
      unreadTickets: intOf(asJson(res['meta'])['unreadTickets']),
    );
  }

  Future<String> createTicket({
    required String subject,
    required String category,
    required String message,
    String? orderId,
  }) async {
    final res = await _api.post(
      '/support/tickets',
      body: {
        'subject': subject.trim(),
        'category': category,
        if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
        'message': {'body': message.trim(), 'attachments': const <Object>[]},
      },
    );
    return str(asJson(res['data'])['_id']);
  }

  Future<void> closeTicket(String id) async {
    await _api.patch('/support/tickets/$id/close');
  }

  ChatBackend ticket(String id) => _TicketBackend(_api, id);
}

class _InquiryBackend implements ChatBackend {
  _InquiryBackend(this._api, this.id);
  final ApiClient _api;

  @override
  final String id;
  @override
  String get scope => 'inquiry';

  /// The server says which side I am on (a shop owner reading a customer's message
  /// is the `seller`); known after the first load.
  @override
  String myRole = 'customer';

  @override
  Future<ThreadSnapshot> load({String? after}) async {
    final res = await _api.get('/inquiry/$id', query: {'after': after});
    final d = asJson(res['data']);
    final shop = asJson(d['shop']);
    final snap = asJson(d['productSnapshot']);
    final side = strOrNull(d['mySide']);
    if (side != null) myRole = side;
    final asShop = myRole == 'seller';
    return ThreadSnapshot(
      // the shop sees the customer's name; the customer sees the shop's
      title: asShop
          ? str(d['customerName'], Strings.active.t('g.fallback.customer'))
          : str(shop['name'], Strings.active.t('g.fallback.shop')),
      subtitle: strOrNull(d['subject']),
      status: str(d['status'], 'open'),
      image: usableImageUrl(snap['image']),
      // a shop cannot block itself
      sellerId: asShop ? null : strOrNull(pick(shop, ['_id', 'id', 'sellerId'])) ?? strOrNull(d['sellerId']),
      messages: asJsonList(d['messages']).map((m) => ChatMessage.fromJson(m, myRole: myRole)).toList(),
    );
  }

  @override
  Future<ChatMessage> send(String body) async {
    final res = await _api.post('/inquiry/$id/reply', body: {'body': body.trim(), 'attachments': const <Object>[]});
    return ChatMessage.fromJson(asJson(asJson(res['data'])['message']), myRole: myRole);
  }

  // Reading a thread marks it read, so an empty incremental load is enough.
  @override
  Future<void> markRead() async {
    await _api.get('/inquiry/$id', query: {'after': DateTime.now().toUtc().toIso8601String()});
  }
}

class _TicketBackend implements ChatBackend {
  _TicketBackend(this._api, this.id);
  final ApiClient _api;

  @override
  String get myRole => 'customer';

  @override
  final String id;
  @override
  String get scope => 'support';

  @override
  Future<ThreadSnapshot> load({String? after}) async {
    final res = await _api.get('/support/tickets/$id', query: {'after': after});
    final d = asJson(res['data']);
    final t = asJson(d['ticket']);
    return ThreadSnapshot(
      title: str(t['subject'], Strings.active.t('g.fallback.support')),
      subtitle: str(t['ticketNumber']).isEmpty ? null : Strings.active.t('g.ticket', {'n': t['ticketNumber']}),
      status: str(t['status'], 'open'),
      messages: asJsonList(d['messages']).map((m) => ChatMessage.fromJson(m)).toList(),
    );
  }

  @override
  Future<ChatMessage> send(String body) async {
    final res = await _api.post(
      '/support/tickets/$id/messages',
      body: {'body': body.trim(), 'attachments': const <Object>[]},
    );
    return ChatMessage.fromJson(asJson(asJson(res['data'])['message']));
  }

  @override
  Future<void> markRead() async {
    await _api.patch('/support/tickets/$id/read');
  }
}

final chatRepositoryProvider = Provider((ref) => ChatRepository(ref.watch(apiClientProvider)));
