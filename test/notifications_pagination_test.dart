import 'dart:convert';
import 'dart:typed_data';

import 'package:cartboat/core/network/api_client.dart';
import 'package:cartboat/core/storage/prefs.dart';
import 'package:cartboat/data/models/user.dart';
import 'package:cartboat/state/auth_controller.dart';
import 'package:cartboat/state/order_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Serves /notifications in pages of 2 and records the query it was asked for.
class _PagedAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> queries = [];
  bool failNextPage = false;

  static const total = 5;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    queries.add(Map.of(options.queryParameters));
    final page = int.parse('${options.queryParameters['page']}');
    final limit = int.parse('${options.queryParameters['limit']}');
    if (failNextPage && page == 2) {
      failNextPage = false;
      return ResponseBody.fromString(jsonEncode({'success': false, 'message': 'boom'}), 500, headers: _json);
    }
    // the server caps the page size; mimic a smaller one so we can see hasNext drive paging
    final size = limit < 2 ? limit : 2;
    final start = (page - 1) * size;
    final items = [
      for (var i = start; i < start + size && i < total; i++)
        {'_id': 'n$i', 'title': 'Title $i', 'message': 'Body $i', 'isRead': false, 'createdAt': '2026-11-22T03:00:00Z'},
    ];
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'data': items,
        'pagination': {'total': total, 'page': page, 'limit': size, 'hasNext': start + size < total},
      }),
      200,
      headers: _json,
    );
  }

  static const _json = {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  };

  @override
  void close({bool force = false}) {}
}

Future<ProviderContainer> _container(_PagedAdapter adapter) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      httpClientAdapterProvider.overrideWithValue(adapter),
      prefsProvider.overrideWithValue(prefs),
      currentUserProvider.overrideWithValue(const AppUser(id: 'u1', name: 'Rahim')),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

/// Waits for the first page to arrive (polling, so a loaded CPU can't make this flaky).
Future<void> _settle(ProviderContainer c) async {
  for (var i = 0; i < 500; i++) {
    final st = c.read(notificationsProvider);
    if (!st.loading && (st.items.isNotEmpty || st.error != null)) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('notifications never finished their first load');
}

void main() {
  test('first page is requested with page and limit, then load more appends and stops at the end', () async {
    final adapter = _PagedAdapter();
    final c = await _container(adapter);
    c.listen(notificationsProvider, (_, _) {});
    await _settle(c);

    var st = c.read(notificationsProvider);
    expect(adapter.queries.first, {'page': 1, 'limit': NotificationsController.pageSize});
    expect(st.items.map((n) => n.id), ['n0', 'n1']);
    expect(st.hasNext, isTrue);

    await c.read(notificationsProvider.notifier).loadMore();
    st = c.read(notificationsProvider);
    expect(adapter.queries.last['page'], 2);
    expect(st.items.map((n) => n.id), ['n0', 'n1', 'n2', 'n3']);

    await c.read(notificationsProvider.notifier).loadMore();
    st = c.read(notificationsProvider);
    expect(st.items.length, 5);
    expect(st.hasNext, isFalse);

    final calls = adapter.queries.length;
    await c.read(notificationsProvider.notifier).loadMore();
    expect(adapter.queries.length, calls, reason: 'no request after the last page');
  });

  test('loadAll pulls every remaining page (used by "Mark all read")', () async {
    final adapter = _PagedAdapter();
    final c = await _container(adapter);
    c.listen(notificationsProvider, (_, _) {});
    await _settle(c);
    await c.read(notificationsProvider.notifier).loadAll();
    expect(c.read(notificationsProvider).items.map((n) => n.id), ['n0', 'n1', 'n2', 'n3', 'n4']);
  });

  test('a failed next page keeps what is loaded and can be retried', () async {
    final adapter = _PagedAdapter();
    final c = await _container(adapter);
    c.listen(notificationsProvider, (_, _) {});
    await _settle(c);

    adapter.failNextPage = true;
    await c.read(notificationsProvider.notifier).loadMore();
    var st = c.read(notificationsProvider);
    expect(st.items.length, 2);
    expect(st.loadMoreError, isNotNull);

    await c.read(notificationsProvider.notifier).loadMore();
    st = c.read(notificationsProvider);
    expect(st.items.length, 4);
    expect(st.loadMoreError, isNull);
  });
}
