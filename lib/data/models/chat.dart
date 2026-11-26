import '../../core/l10n/strings.dart';
import '../../core/utils/json.dart';
import 'safety.dart';

/// One bubble in a merchant chat or a support ticket.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.mine,
    required this.body,
    required this.createdAt,
    this.attachments = const [],
    this.senderRole = '',
  });

  final String id;
  final bool mine;
  final String body;
  final DateTime createdAt;
  final List<String> attachments;
  final String senderRole;

  /// Moderation hid this message: the server keeps the row but replaces the text.
  bool get removed => body.trim() == kRemovedMessageBody;

  /// [myRole] is the role the app speaks as (always `customer`). Realtime
  /// payloads carry no `isMine`, so it is derived from the sender role.
  factory ChatMessage.fromJson(Json j, {String myRole = 'customer'}) {
    final role = str(j['senderRole']);
    return ChatMessage(
      id: str(j['_id']),
      mine: j.containsKey('isMine') ? boolOf(j['isMine']) : role == myRole,
      body: str(j['body']),
      createdAt: dateOf(j['createdAt']) ?? DateTime.now(),
      attachments: asJsonList(j['attachments']).map((a) => str(a['url'])).where((u) => u.isNotEmpty).toList(),
      senderRole: role,
    );
  }
}

/// Row of the Messages inbox (`GET /inquiry`).
class InquirySummary {
  const InquirySummary({
    required this.id,
    required this.subject,
    required this.status,
    required this.counterpart,
    required this.preview,
    required this.unread,
    this.type = 'general',
    this.image,
    this.lastMessageAt,
  });

  final String id;
  final String subject;

  /// open | answered | closed
  final String status;
  final String counterpart;
  final String preview;
  final int unread;
  final String type;
  final String? image;
  final DateTime? lastMessageAt;

  factory InquirySummary.fromJson(Json j) {
    final snap = asJson(j['productSnapshot']);
    return InquirySummary(
      id: str(j['_id']),
      subject: str(j['subject'], Strings.active.t('g.fallback.conversation')),
      status: str(j['status'], 'open'),
      counterpart: str(j['counterpart'], Strings.active.t('g.fallback.shop')),
      preview: str(j['lastMessagePreview']),
      unread: intOf(j['unread']),
      type: str(j['type'], 'general'),
      image: usableImageUrl(snap['image']),
      lastMessageAt: dateOf(j['lastMessageAt']),
    );
  }
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.ticketNumber,
    required this.subject,
    required this.category,
    required this.status,
    required this.preview,
    required this.unread,
    this.lastMessageAt,
    this.createdAt,
  });

  final String id;
  final String ticketNumber;
  final String subject;
  final String category;

  /// open | pending | resolved | closed
  final String status;
  final String preview;
  final int unread;
  final DateTime? lastMessageAt;
  final DateTime? createdAt;

  bool get isClosed => status == 'closed';

  factory SupportTicket.fromJson(Json j) => SupportTicket(
    id: str(j['_id']),
    ticketNumber: str(j['ticketNumber']),
    subject: str(j['subject'], Strings.active.t('g.fallback.support_request')),
    category: str(j['category'], 'other'),
    status: str(j['status'], 'open'),
    preview: str(j['lastMessagePreview']),
    unread: intOf(j['unread']),
    lastMessageAt: dateOf(j['lastMessageAt']),
    createdAt: dateOf(j['createdAt']),
  );
}

/// What a thread screen needs to render its header + composer state.
class ThreadSnapshot {
  const ThreadSnapshot({
    required this.title,
    required this.status,
    required this.messages,
    this.subtitle,
    this.image,
    this.sellerId,
  });

  final String title;
  final String? subtitle;
  final String status;
  final String? image;
  final List<ChatMessage> messages;

  /// The shop on the other side of a merchant chat (null for support tickets).
  /// Needed to block the shop.
  final String? sellerId;

  bool get closed => status == 'closed';
}

class UnreadCounts {
  const UnreadCounts({this.chats = 0, this.tickets = 0});
  final int chats;
  final int tickets;
  int get total => chats + tickets;
}
