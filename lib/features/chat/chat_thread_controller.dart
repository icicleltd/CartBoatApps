import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/realtime/socket_service.dart';
import '../../core/utils/json.dart';
import '../../data/models/chat.dart';
import '../../data/repositories/chat_repository.dart';

/// Drives one open conversation (merchant chat or support ticket).
///
/// * Live path: Socket.IO pushes `<scope>:message` and we merge it in.
/// * Fallback path: while the socket is NOT connected (offline, or a serverless
///   backend with no WebSockets) we poll `GET …?after=<last message id>` every
///   [pollInterval]. Polling pauses the moment the socket connects, and a
///   catch-up fetch runs on (re)connect so nothing is missed.
class ChatThreadController extends ChangeNotifier {
  ChatThreadController({
    required this.backend,
    required this.socket,
    required this.myUserId,
    this.pollInterval = const Duration(seconds: 4),
  });

  final ChatBackend backend;
  final SocketService socket;
  final String? myUserId;
  final Duration pollInterval;

  ThreadSnapshot? header;
  final List<ChatMessage> messages = [];
  Object? error;
  bool loading = true;
  bool sending = false;
  bool otherTyping = false;

  Timer? _poll;
  Timer? _typingClear;
  Timer? _typingIdle;
  DateTime? _lastTypingSent;
  StreamSubscription<SocketEvent>? _sub;
  bool _fetching = false;
  bool _disposed = false;

  bool get live => socket.connected.value;
  bool get closed => header?.closed ?? false;

  String get _idKey => backend.scope == 'inquiry' ? 'inquiryId' : 'ticketId';

  String? get _lastId => messages.isEmpty ? null : messages.last.id;

  Future<void> start() async {
    _sub = socket.events.listen(_onEvent);
    socket.connected.addListener(_onConnectionChanged);
    socket.join(backend.scope, backend.id);
    await _initialLoad();
    // Left the screen while loading: dispose() already ran, so don't start a timer nobody will cancel.
    if (_disposed) return;
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) {
      if (!socket.connected.value) _refresh();
    });
  }

  Future<void> _initialLoad() async {
    loading = true;
    error = null;
    _notify();
    try {
      final snap = await backend.load();
      header = snap;
      messages
        ..clear()
        ..addAll(snap.messages);
      _sort();
    } catch (e) {
      error = e;
    }
    loading = false;
    _notify();
  }

  Future<void> retry() => _initialLoad();

  Future<void> _refresh() async {
    if (_fetching || _disposed || loading || error != null) return;
    _fetching = true;
    try {
      final snap = await backend.load(after: _lastId);
      header = ThreadSnapshot(
        title: snap.title,
        subtitle: snap.subtitle,
        status: snap.status,
        image: snap.image ?? header?.image,
        sellerId: snap.sellerId ?? header?.sellerId,
        messages: const [],
      );
      _merge(snap.messages);
    } catch (_) {
      // Transient (offline, 5xx): the next tick tries again; keep what we have.
    } finally {
      _fetching = false;
    }
  }

  void _onConnectionChanged() {
    if (_disposed) return;
    if (socket.connected.value) {
      socket.join(backend.scope, backend.id); // catch up on anything missed
      _refresh();
    }
    _notify(); // the "Live" dot
  }

  void _onEvent(SocketEvent e) {
    if (_disposed) return;
    final data = e.data;
    switch (e.name) {
      case 'inquiry:message' || 'support:message':
        if (!e.name.startsWith(backend.scope) || str(data[_idKey]) != backend.id) return;
        final msg = ChatMessage.fromJson(asJson(data['message']), myRole: backend.myRole);
        final isNew = _merge([msg]);
        final status = strOrNull(data['status']);
        if (status != null) _setStatus(status);
        if (isNew && !msg.mine) {
          otherTyping = false;
          unawaited(backend.markRead().catchError((_) {}));
        }
      case 'inquiry:status' || 'support:status':
        if (!e.name.startsWith(backend.scope) || str(data[_idKey]) != backend.id) return;
        final status = strOrNull(data['status']);
        if (status != null) _setStatus(status);
      case 'inquiry:typing' || 'support:typing':
        if (!e.name.startsWith(backend.scope) || str(data['id']) != backend.id) return;
        if (myUserId != null && str(data['userId']) == myUserId) return;
        otherTyping = boolOf(data['isTyping']);
        _typingClear?.cancel();
        if (otherTyping) {
          // Safety net in case the "stopped typing" event is lost.
          _typingClear = Timer(const Duration(seconds: 5), () {
            otherTyping = false;
            _notify();
          });
        }
        _notify();
    }
  }

  void _setStatus(String status) {
    final h = header;
    if (h == null) return;
    header = ThreadSnapshot(
      title: h.title,
      subtitle: h.subtitle,
      status: status,
      image: h.image,
      sellerId: h.sellerId,
      messages: const [],
    );
    _notify();
  }

  /// Adds unseen messages. Returns true if anything was new.
  bool _merge(List<ChatMessage> incoming) {
    var added = false;
    for (final m in incoming) {
      if (messages.any((x) => x.id == m.id)) continue;
      messages.add(m);
      added = true;
    }
    if (added) {
      _sort();
      _notify();
    }
    return added;
  }

  void _sort() => messages.sort((a, b) {
    final c = a.createdAt.compareTo(b.createdAt);
    return c != 0 ? c : a.id.compareTo(b.id);
  });

  /// Throws the API error so the screen can toast it.
  Future<void> send(String text) async {
    final body = text.trim();
    if (body.isEmpty || sending) return;
    sending = true;
    _notify();
    try {
      final m = await backend.send(body);
      _merge([m]); // the socket echo of this message is de-duplicated by id
      _stopTyping();
    } finally {
      sending = false;
      _notify();
    }
  }

  /// Call on every composer edit; throttles the typing indicator.
  void onComposerChanged(String text) {
    if (text.trim().isEmpty) {
      _stopTyping();
      return;
    }
    final now = DateTime.now();
    if (_lastTypingSent == null || now.difference(_lastTypingSent!) > const Duration(milliseconds: 2500)) {
      _lastTypingSent = now;
      socket.typing(backend.scope, backend.id, true);
    }
    _typingIdle?.cancel();
    _typingIdle = Timer(const Duration(seconds: 3), _stopTyping);
  }

  void _stopTyping() {
    _typingIdle?.cancel();
    if (_lastTypingSent != null) {
      _lastTypingSent = null;
      socket.typing(backend.scope, backend.id, false);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _typingClear?.cancel();
    _typingIdle?.cancel();
    _stopTyping();
    _sub?.cancel();
    socket.connected.removeListener(_onConnectionChanged);
    socket.leave(backend.scope, backend.id);
    super.dispose();
  }
}
