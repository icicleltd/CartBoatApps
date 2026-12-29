// A shop owner reads the messages customers send: the notification opens the
// chat, the inbox lists the shop's side, and the chat knows which bubbles are mine.
import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/theme/app_theme.dart';
import 'package:cartboat/data/models/order.dart';
import 'package:cartboat/data/repositories/chat_repository.dart';
import 'package:cartboat/data/repositories/order_repository.dart';
import 'package:cartboat/features/notifications/notifications_screen.dart';
import 'package:cartboat/state/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeApi implements ApiClient {
  final gets = <String>[];
  final posts = <String>[];
  Map<String, dynamic> Function(String path, Map<String, dynamic>? query) onGet = (_, _) => const {};

  @override
  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) async {
    gets.add('$path ${query ?? {}}');
    return onGet(path, query);
  }

  @override
  Future<Map<String, dynamic>> post(String path, {Object? body}) async {
    posts.add(path);
    return {
      'data': {
        'message': {'_id': 'm9', 'senderRole': 'seller', 'body': (body as Map)['body'], 'createdAt': '2026-12-01T10:05:00Z'},
      },
    };
  }

  @override
  Future<Map<String, dynamic>> patch(String path, {Object? body}) async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _inquiryNote({bool read = false}) => {
  '_id': 'n1',
  'type': 'inquiry.created',
  'title': 'New Inquiry',
  'message': 'Rahima sent a new inquiry (Cotton Saree)',
  'isRead': read,
  'relatedId': 'inq1',
  'relatedModel': 'Inquiry',
  'data': {'inquiryId': 'inq1', 'customerName': 'Rahima', 'preview': 'Is the red one in stock?'},
  'createdAt': '2026-12-01T10:00:00Z',
};

void main() {
  group('notifications', () {
    test('a message notification knows which chat it opens', () {
      expect(AppNotification.fromJson(_inquiryNote()).inquiryId, 'inq1');
      // older rows with only the data block still work
      expect(
        AppNotification.fromJson({
          '_id': 'n2',
          'type': 'inquiry.customer_replied',
          'title': 'New reply',
          'data': {'inquiryId': 'inq2'},
        }).inquiryId,
        'inq2',
      );
      // an order notification opens no chat
      expect(
        AppNotification.fromJson({
          '_id': 'n3',
          'type': 'order.created',
          'title': 'New order',
          'relatedId': 'o1',
          'relatedModel': 'Order',
        }).inquiryId,
        isNull,
      );
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('tapping a message notification opens the chat (${scale}x text)', (tester) async {
        final api = _FakeApi()
          ..onGet = (path, _) => {
            'data': [_inquiryNote()],
            'pagination': {'total': 1, 'page': 1, 'hasNext': false},
          };
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const NotificationsScreen()),
            GoRoute(
              path: '/messages/:id',
              builder: (_, s) => Scaffold(body: Text('chat ${s.pathParameters['id']}')),
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              isSignedInProvider.overrideWithValue(true),
              orderRepositoryProvider.overrideWithValue(OrderRepository(api)),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
              builder: (context, child) =>
                  MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.textContaining('Rahima sent a new inquiry'), findsOneWidget);
        await tester.tap(find.textContaining('Rahima sent a new inquiry'));
        await tester.pumpAndSettle();
        expect(find.text('chat inq1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('chat from the shop side', () {
    test('the shop inbox asks for the messages customers sent, and counts the shop unread', () async {
      final api = _FakeApi()
        ..onGet = (path, q) => path == '/inquiry/unread-count'
            ? {
                'data': {'asCustomer': 1, 'asSeller': 4, 'total': 5},
              }
            : {
                'data': [
                  {'_id': 'inq1', 'subject': 'Cotton Saree', 'counterpart': 'Rahima', 'unread': 1},
                ],
                'meta': {'unreadThreads': 1},
              };
      final repo = ChatRepository(api);
      final inbox = await repo.inbox(shop: true);
      expect(api.gets.last, contains('box: received'));
      expect(inbox.items.single.counterpart, 'Rahima');
      await repo.inbox();
      expect(api.gets.last, contains('box: sent'));
      expect(await repo.unreadChats(shop: true), 4);
      expect(await repo.unreadChats(), 1);
    });

    test('a thread opened by the shop shows the customer and marks the shop messages as mine', () async {
      final api = _FakeApi()
        ..onGet = (path, q) => {
          'data': {
            '_id': 'inq1',
            'mySide': 'seller',
            'subject': 'Cotton Saree',
            'status': 'open',
            'customerName': 'Rahima',
            'shop': {'_id': 's1', 'name': 'Tangail House', 'slug': 'tangail-house'},
            'messages': [
              {'_id': 'm1', 'senderRole': 'customer', 'body': 'Is the red one in stock?', 'createdAt': '2026-12-01T10:00:00Z'},
              {'_id': 'm2', 'senderRole': 'seller', 'isMine': true, 'body': 'Yes, 3 left', 'createdAt': '2026-12-01T10:02:00Z'},
            ],
          },
        };
      final chat = ChatRepository(api).inquiry('inq1');
      expect(chat.myRole, 'customer'); // until the server says otherwise
      final t = await chat.load();
      expect(t.title, 'Rahima');
      expect(t.sellerId, isNull); // a shop cannot block itself
      expect(t.messages.first.body, 'Is the red one in stock?');
      expect(t.messages.first.mine, isFalse);
      expect(t.messages.last.mine, isTrue);
      expect(chat.myRole, 'seller');
      // live and sent messages have no isMine: the role decides
      final sent = await chat.send('Sending a photo now');
      expect(sent.mine, isTrue);
    });

    test('a customer still sees the shop name and can block it', () async {
      final api = _FakeApi()
        ..onGet = (path, q) => {
          'data': {
            '_id': 'inq1',
            'mySide': 'customer',
            'customerName': 'Rahima',
            'shop': {'_id': 's1', 'name': 'Tangail House'},
            'messages': [
              {'_id': 'm1', 'senderRole': 'customer', 'body': 'Hi', 'createdAt': '2026-12-01T10:00:00Z'},
            ],
          },
        };
      final t = await ChatRepository(api).inquiry('inq1').load();
      expect(t.title, 'Tangail House');
      expect(t.sellerId, 's1');
      expect(t.messages.single.mine, isTrue);
    });
  });
}
