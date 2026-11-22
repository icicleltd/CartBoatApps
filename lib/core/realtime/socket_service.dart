import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../state/auth_controller.dart';
import '../config/env.dart';
import '../network/session_events.dart';
import '../storage/token_store.dart';
import '../utils/json.dart';

/// A server-pushed event (`inquiry:message`, `support:message`, …).
class SocketEvent {
  const SocketEvent(this.name, this.data);
  final String name;
  final Json data;
}

/// Realtime connection to the backend's Socket.IO server.
///
/// The API is also deployed serverless, where WebSockets don't exist. In that
/// case the socket simply never connects ([connected] stays false) and every
/// screen falls back to polling the REST endpoints — see `ChatThreadController`.
class SocketService {
  SocketService();

  /// Names the server pushes that the app cares about.
  static const _serverEvents = [
    'inquiry:message',
    'inquiry:read',
    'inquiry:status',
    'inquiry:typing',
    'support:message',
    'support:read',
    'support:status',
    'support:typing',
    'presence:update',
  ];

  io.Socket? _socket;
  String? _token;
  final connected = ValueNotifier<bool>(false);
  final _events = StreamController<SocketEvent>.broadcast();
  final _rooms = <String>{};

  Stream<SocketEvent> get events => _events.stream;

  /// `https://host/api/v1` → `https://host` (the Socket.IO endpoint lives at the API origin).
  static String get origin {
    final u = Uri.parse(Env.apiBaseUrl);
    return '${u.scheme}://${u.host}${u.hasPort ? ':${u.port}' : ''}';
  }

  void connect(String token) {
    if (_socket != null && _token == token) return;
    _teardown();
    _token = token;
    final socket = io.io(
      origin,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setAuth({'token': token})
          .disableAutoConnect()
          .setReconnectionAttempts(8)
          .setReconnectionDelay(2000)
          .setReconnectionDelayMax(15000)
          .build(),
    );
    socket.onConnect((_) {
      connected.value = true;
      // Rooms are lost on reconnect: join the ones screens still care about.
      for (final room in _rooms) {
        _emitJoin(room);
      }
    });
    socket.onDisconnect((_) => connected.value = false);
    socket.onConnectError((_) => connected.value = false);
    socket.onError((_) => connected.value = false);
    for (final name in _serverEvents) {
      socket.on(name, (data) => _events.add(SocketEvent(name, asJson(data))));
    }
    _socket = socket;
    socket.connect();
  }

  /// After the app returns to the foreground (or the network changes) the
  /// socket may have given up. Rebuild it with the freshest token.
  void reconnectIfNeeded(String token) {
    if (_token == null || connected.value) return;
    _teardown();
    _token = null;
    connect(token);
  }

  void disconnect() {
    _teardown();
    _token = null;
    _rooms.clear();
  }

  void _teardown() {
    final s = _socket;
    _socket = null;
    connected.value = false;
    if (s != null) {
      s.clearListeners();
      s.dispose();
    }
  }

  void _emitJoin(String room) {
    final i = room.indexOf(':');
    if (i < 0) return;
    _socket?.emitWithAck('${room.substring(0, i)}:join', {'id': room.substring(i + 1)}, ack: (_) {});
  }

  /// Joins `inquiry:<id>` / `support:<id>` (only participants are admitted).
  void join(String scope, String id) {
    final room = '$scope:$id';
    _rooms.add(room);
    if (connected.value) _emitJoin(room);
  }

  void leave(String scope, String id) {
    final room = '$scope:$id';
    if (_rooms.remove(room) && connected.value) {
      _socket?.emit('$scope:leave', {'id': id});
    }
  }

  void typing(String scope, String id, bool isTyping) {
    if (!connected.value) return;
    _socket?.emit('typing', {'scope': scope, 'id': id, 'isTyping': isTyping});
  }

  void dispose() {
    _teardown();
    _events.close();
    connected.dispose();
  }
}

/// One socket per signed-in user: connects on login, drops on logout.
final socketServiceProvider = Provider<SocketService>((ref) {
  final service = SocketService();
  ref.onDispose(service.dispose);

  void sync(user) {
    final token = ref.read(tokenStoreProvider).cached;
    if (user == null || token == null || token.isEmpty) {
      service.disconnect();
    } else {
      service.connect(token);
    }
  }

  ref.listen(currentUserProvider, (_, next) => sync(next), fireImmediately: true);

  // REST just rotated the access token: reconnect so the socket doesn't keep
  // (and later fail on) the expired one. `connect` ignores an unchanged token.
  ref.listen(tokenRefreshedProvider, (_, _) => sync(ref.read(currentUserProvider)));

  // The client gives up after a few failed attempts: retry when the app resumes.
  final observer = _ResumeObserver(() {
    final token = ref.read(tokenStoreProvider).cached;
    if (token != null && token.isNotEmpty) service.reconnectIfNeeded(token);
  });
  WidgetsBinding.instance.addObserver(observer);
  ref.onDispose(() => WidgetsBinding.instance.removeObserver(observer));
  return service;
});

class _ResumeObserver with WidgetsBindingObserver {
  _ResumeObserver(this.onResume);
  final VoidCallback onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResume();
  }
}

/// While the socket is down (serverless API, bad network) lists refresh slowly
/// by themselves. Paused while the app is in the background. Autodisposed
/// providers only keep this timer alive while something is listening.
void pollWhileSocketDown(Ref ref, {Duration every = const Duration(seconds: 45)}) {
  final socket = ref.watch(socketServiceProvider);
  final timer = Timer.periodic(every, (_) {
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    if (!socket.connected.value) ref.invalidateSelf();
  });
  ref.onDispose(timer.cancel);
}

/// Pushed events that change what lists show (new message, status change, read
/// receipt). Typing and presence are deliberately excluded so an open thread
/// doesn't make the inbox and badges refetch on every keystroke.
final socketEventsProvider = StreamProvider<SocketEvent>((ref) {
  return ref
      .watch(socketServiceProvider)
      .events
      .where((e) => e.name.endsWith(':message') || e.name.endsWith(':status') || e.name.endsWith(':read'));
});
