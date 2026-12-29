import 'package:cartboat/core/realtime/socket_service.dart';
import 'package:cartboat/data/models/chat.dart';
import 'package:cartboat/data/models/loyalty.dart';
import 'package:cartboat/data/models/order.dart';
import 'package:cartboat/data/models/review.dart';
import 'package:cartboat/data/repositories/chat_repository.dart';
import 'package:cartboat/features/chat/chat_thread_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory thread that behaves like `GET /inquiry/:id?after=…`.
class _FakeBackend implements ChatBackend {
  @override
  String get myRole => 'customer';

  final List<ChatMessage> server = [];
  final List<String?> afterCalls = [];
  int sent = 0;
  int reads = 0;

  @override
  String get scope => 'inquiry';
  @override
  String get id => 'abc';

  @override
  Future<ThreadSnapshot> load({String? after}) async {
    afterCalls.add(after);
    final msgs = after == null ? [...server] : server.where((m) => m.id.compareTo(after) > 0).toList();
    return ThreadSnapshot(title: 'Test Shop', subtitle: 'Hello', status: 'open', messages: msgs);
  }

  @override
  Future<ChatMessage> send(String body) async {
    sent++;
    final m = ChatMessage(id: 'm${100 + sent}', mine: true, body: body, createdAt: DateTime.now());
    server.add(m);
    return m;
  }

  @override
  Future<void> markRead() async => reads++;
}

ChatMessage _msg(String id, {bool mine = false}) => ChatMessage(
  id: id,
  mine: mine,
  body: 'hi $id',
  createdAt: DateTime.utc(2026, 1, 1, 0, 0, int.parse(id.substring(1))),
);

void main() {
  group('models parse the backend payloads', () {
    test('program settings + loyalty account', () {
      final a = LoyaltyAccount.fromJson({
        'balance': 120,
        'balanceValueBdt': 120,
        'referralCode': 'K7M2QX9P',
        'rates': {
          'loyalty': {'enabled': true, 'pointsPerBdt': 0.01, 'pointValueBdt': 1, 'maxRedeemPercent': 50},
          'referral': {'enabled': true, 'referrerBonusPoints': 50, 'refereeBonusPoints': 50},
          'facebook': {'enabled': true, 'pointsPerApprovedProof': 20, 'pageUrl': null},
        },
        'ledger': [
          {'_id': 'l1', 'type': 'earn', 'points': 20, 'balanceAfter': 120, 'createdAt': '2026-11-22T03:14:51.094Z'},
          {'_id': 'l2', 'type': 'redeem', 'points': -10, 'balanceAfter': 100},
        ],
        'total': 2,
      });
      expect(a.balance, 120);
      expect(a.settings.takaPerPoint, 100);
      expect(a.settings.facebookPoints, 20);
      expect(a.ledger.first.isCredit, isTrue);
      expect(a.ledger.last.isCredit, isFalse);
    });

    test('coupon check keeps invalid answers as data', () {
      final c = CouponCheck.fromJson({'valid': false, 'discountAmount': 0, 'message': 'Coupon expired'});
      expect(c.valid, isFalse);
      expect(c.message, 'Coupon expired');
    });

    test('reviews + summary + seller reply', () {
      final r = Review.fromJson({
        '_id': 'r1',
        'reviewerName': 'Ka***',
        'rating': 4,
        'body': 'Nice',
        'images': ['blob:abc', 'https://x.test/a.jpg'],
        'helpfulCount': 3,
        'sellerReply': {'body': 'Thanks!', 'at': '2026-11-22T00:00:00Z'},
      });
      expect(r.images, ['https://x.test/a.jpg']);
      expect(r.sellerReply?.body, 'Thanks!');
      final s = ReviewSummary.fromJson({
        'avg': 4.5,
        'count': 2,
        'distribution': {'1': 0, '2': 0, '3': 0, '4': 1, '5': 1},
      });
      expect(s.countFor(5), 1);
      expect(s.avg, 4.5);
    });

    test('eligible packages', () {
      final p = EligiblePackage.fromJson({
        'subOrderId': 's1',
        'subOrderNumber': 'ORD-1-1',
        'seller': {'_id': 'x', 'name': 'Test Shop', 'rated': false},
        'items': [
          {'productId': 'p1', 'variantId': 'v1', 'name': 'Phone', 'image': null},
        ],
      });
      expect(p.sellerName, 'Test Shop');
      expect(p.sellerRated, isFalse);
      expect(p.items.single.productId, 'p1');
    });

    test('chat messages: REST has isMine, socket payload derives it from the role', () {
      expect(
        ChatMessage.fromJson({
          '_id': 'a',
          'isMine': true,
          'senderRole': 'seller',
          'body': 'x',
          'createdAt': '2026-01-01T00:00:00Z',
        }).mine,
        isTrue,
      );
      expect(
        ChatMessage.fromJson({
          '_id': 'b',
          'senderRole': 'customer',
          'body': 'x',
          'createdAt': '2026-01-01T00:00:00Z',
        }).mine,
        isTrue,
      );
      expect(
        ChatMessage.fromJson({
          '_id': 'c',
          'senderRole': 'seller',
          'body': 'x',
          'createdAt': '2026-01-01T00:00:00Z',
        }).mine,
        isFalse,
      );
    });

    test('inbox + ticket summaries', () {
      final i = InquirySummary.fromJson({
        '_id': 'i1',
        'subject': 'Question',
        'status': 'answered',
        'counterpart': 'Test Shop',
        'lastMessagePreview': 'Yes',
        'unread': 2,
        'productSnapshot': {'image': 'https://x.test/p.jpg'},
      });
      expect(i.unread, 2);
      expect(i.image, 'https://x.test/p.jpg');
      final t = SupportTicket.fromJson({
        '_id': 't1',
        'ticketNumber': 'SUP-1',
        'subject': 'Help',
        'status': 'pending',
        'unread': 1,
      });
      expect(t.unread, 1);
      expect(t.isClosed, isFalse);
    });

    test('order detail flattens sub-order items and exposes packages', () {
      final o = Order.fromJson({
        'paymentMethod': 'cash_on_delivery',
        'shippingAddress': {'name': 'A', 'phone': '017', 'address': 'H1', 'city': 'Dhaka'},
        'subOrders': [
          {
            '_id': 'so1',
            'subOrderNumber': 'ORD-1-1',
            'status': 'pending',
            'seller': {'name': 'Test Shop'},
            'items': [
              {'name': 'Phone', 'quantity': 1, 'sellingPrice': 500},
            ],
          },
        ],
      });
      expect(o.lines.single.name, 'Phone');
      expect(o.packages.single.id, 'so1');
      expect(o.packages.single.sellerName, 'Test Shop');
    });
  });

  group('ChatThreadController', () {
    test('polls with ?after=<last id> while the socket is disconnected and de-duplicates', () async {
      final backend = _FakeBackend()..server.addAll([_msg('m1'), _msg('m2')]);
      final socket = SocketService(); // never connected → polling mode
      final c = ChatThreadController(
        backend: backend,
        socket: socket,
        myUserId: 'u1',
        pollInterval: const Duration(milliseconds: 40),
      );
      await c.start();
      expect(c.loading, isFalse);
      expect(c.messages.map((m) => m.id), ['m1', 'm2']);
      expect(c.live, isFalse);

      backend.server.add(_msg('m3'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(c.messages.map((m) => m.id), ['m1', 'm2', 'm3']);
      // incremental fetches ask only for what's newer than the last message
      expect(backend.afterCalls.first, isNull);
      expect(backend.afterCalls.skip(1), everyElement(anyOf('m2', 'm3')));

      // sending returns the stored message; a later poll must not duplicate it
      await c.send('hello');
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(c.messages.where((m) => m.body == 'hello').length, 1);

      c.dispose();
      socket.dispose();
    });

    test('stops polling after dispose', () async {
      final backend = _FakeBackend()..server.add(_msg('m1'));
      final socket = SocketService();
      final c = ChatThreadController(
        backend: backend,
        socket: socket,
        myUserId: null,
        pollInterval: const Duration(milliseconds: 30),
      );
      await c.start();
      c.dispose();
      final calls = backend.afterCalls.length;
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(backend.afterCalls.length, calls);
      socket.dispose();
    });
  });
}
