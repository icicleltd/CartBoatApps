import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// A push, reduced to what the app acts on.
@immutable
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;
  final Map<String, String> data;

  /// The seller package to open when this is a new-order alert.
  String? get newOrderId => data['type'] == 'order.created' ? data['subOrderId'] : null;

  factory PushMessage.fromRemote(RemoteMessage m) => PushMessage(
    title: m.notification?.title,
    body: m.notification?.body,
    data: {for (final e in m.data.entries) e.key: '${e.value}'},
  );

  String encode() => jsonEncode({'title': title, 'body': body, 'data': data});

  static PushMessage? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return PushMessage(
        title: j['title'] as String?,
        body: j['body'] as String?,
        data: {for (final e in (j['data'] as Map? ?? const {}).entries) '${e.key}': '${e.value}'},
      );
    } catch (_) {
      return null;
    }
  }
}

/// The phone's push service. [FirebasePushPlatform] on Android; [NoPushPlatform]
/// everywhere else (web, tests, a build without google-services.json).
abstract class PushPlatform {
  /// Sets everything up. False when pushes can't work here; then nothing else is called.
  Future<bool> start({required String channelName, required String channelDescription});

  /// Android 13+ asks the person once. True when alerts may show.
  Future<bool> requestPermission();

  Future<String?> token();
  Stream<String> get tokenRefresh;

  /// Arrived while the app is open (the system shows nothing by itself then).
  Stream<PushMessage> get foreground;

  /// The person tapped an alert while the app was running in the background.
  Stream<PushMessage> get opened;

  /// The alert the app was started from, if any.
  Future<PushMessage?> launchMessage();

  /// Shows the alert on the new-order channel: the long sound, heads-up.
  Future<void> ring(PushMessage m);

  /// Makes this phone's token useless, so a signed-out phone stops getting alerts.
  Future<void> forgetToken();

  String get platformName;
}

class NoPushPlatform implements PushPlatform {
  const NoPushPlatform();
  @override
  Future<bool> start({required String channelName, required String channelDescription}) async => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get tokenRefresh => const Stream.empty();
  @override
  Stream<PushMessage> get foreground => const Stream.empty();
  @override
  Stream<PushMessage> get opened => const Stream.empty();
  @override
  Future<PushMessage?> launchMessage() async => null;
  @override
  Future<void> ring(PushMessage m) async {}
  @override
  Future<void> forgetToken() async {}
  @override
  String get platformName => 'none';
}

/// Must match the backend (src/shared/push/push.ts) and res/raw/order_alert.wav.
const orderChannelId = 'new_orders';
const _orderSound = 'order_alert';
const _icon = 'ic_stat_cartboat';
const _brandBlue = Color(0xFF014FD3);

class FirebasePushPlatform implements PushPlatform {
  final _local = FlutterLocalNotificationsPlugin();
  final _tapped = StreamController<PushMessage>.broadcast();
  late final AndroidNotificationChannel _channel;

  @override
  String get platformName => 'android';

  @override
  Future<bool> start({required String channelName, required String channelDescription}) async {
    try {
      // Reads android/app/google-services.json (baked in at build time); throws without it.
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('[Push] Firebase is not set up: $e');
      return false;
    }
    _channel = AndroidNotificationChannel(
      orderChannelId,
      channelName,
      description: channelDescription,
      importance: Importance.max,
      sound: const RawResourceAndroidNotificationSound(_orderSound),
      vibrationPattern: Int64List.fromList([0, 600, 300, 600, 300, 600]),
      enableLights: true,
      ledColor: _brandBlue,
    );
    await _local.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings(_icon)),
      onDidReceiveNotificationResponse: (r) {
        final m = PushMessage.decode(r.payload);
        if (m != null) _tapped.add(m);
      },
    );
    // Pushes that arrive while the app is closed are shown by Android on this channel,
    // so it has to exist before the first one comes.
    await _local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _tapped.add(PushMessage.fromRemote(m)));
    return true;
  }

  @override
  Future<bool> requestPermission() async {
    final s = await FirebaseMessaging.instance.requestPermission();
    return s.authorizationStatus == AuthorizationStatus.authorized ||
        s.authorizationStatus == AuthorizationStatus.provisional;
  }

  // FCM registration tokens: the backend sends with firebase-admin's sendEachForMulticast,
  // which takes these. firebase_messaging 17 marks them deprecated in favour of FID
  // direct-send (register()/onRegistered); switch both sides together if that is wanted.
  @override
  // ignore: deprecated_member_use
  Future<String?> token() => FirebaseMessaging.instance.getToken();

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRefresh => FirebaseMessaging.instance.onTokenRefresh;

  @override
  Stream<PushMessage> get foreground => FirebaseMessaging.onMessage.map(PushMessage.fromRemote);

  @override
  Stream<PushMessage> get opened => _tapped.stream;

  @override
  Future<PushMessage?> launchMessage() async {
    final m = await FirebaseMessaging.instance.getInitialMessage();
    return m == null ? null : PushMessage.fromRemote(m);
  }

  @override
  Future<void> ring(PushMessage m) => _local.show(
    id: (m.newOrderId ?? m.encode()).hashCode & 0x7fffffff,
    title: m.title,
    body: m.body,
    payload: m.encode(),
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _channel.id,
        _channel.name,
        channelDescription: _channel.description,
        importance: Importance.max,
        priority: Priority.max,
        sound: _channel.sound,
        vibrationPattern: _channel.vibrationPattern,
        icon: _icon,
        color: _brandBlue,
        category: AndroidNotificationCategory.message,
        visibility: NotificationVisibility.public,
        ticker: m.title,
      ),
    ),
  );

  @override
  // ignore: deprecated_member_use
  Future<void> forgetToken() => FirebaseMessaging.instance.deleteToken();
}
