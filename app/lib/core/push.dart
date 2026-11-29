import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'api.dart';

/// Push notifications. Works once google-services.json / GoogleService-Info.plist are added.
/// Without Firebase config the app still runs; notifications then arrive in-app via the socket.
class Push {
  static bool ready = false;
  static final local = FlutterLocalNotificationsPlugin();
  static const channel = AndroidNotificationChannel('coach_default', 'Coach', description: 'Reminders and messages', importance: Importance.high);

  static Future<void> init() async {
    try {
      await local.initialize(settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ));
      await local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(channel);
    } catch (e) {
      debugPrint('local notifications init failed: $e');
    }
    try {
      await Firebase.initializeApp();
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      await m.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);
      FirebaseMessaging.onMessage.listen((msg) {
        final n = msg.notification;
        if (n != null && Platform.isAndroid) show(n.title ?? '', n.body ?? '');
      });
      ready = true;
    } catch (e) {
      debugPrint('Firebase not configured: $e');
    }
  }

  static Future<void> show(String title, String body) async {
    try {
      await local.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000 % 100000,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(channel.id, channel.name, importance: Importance.high, priority: Priority.high),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (_) {}
  }

  static Future<void> register(Api api) async {
    if (!ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await api.post('/me/devices', {'token': token, 'platform': Platform.operatingSystem});
      FirebaseMessaging.instance.onTokenRefresh.listen((t) => api.post('/me/devices', {'token': t, 'platform': Platform.operatingSystem}));
    } catch (e) {
      debugPrint('push register failed: $e');
    }
  }

  static Future<void> unregister(Api api) async {
    if (!ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await api.delete('/me/devices/$token');
    } catch (_) {}
  }
}
