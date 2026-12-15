import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hirelens/services/network_client.dart';

class FirebaseService {
  static final FirebaseService _instance = FirebaseService._internal();
  factory FirebaseService() => _instance;
  FirebaseService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final NetworkClient _client = NetworkClient();
  final _notifications = FlutterLocalNotificationsPlugin();
  static const _channel = AndroidNotificationChannel(
    'hirelens_alerts',
    'HireLens alerts',
    description: 'Job matches and interview updates',
    importance: Importance.high,
  );

  String? _fcmToken;
  String? get fcmToken => _fcmToken;

  Future<void> initialize() async {
    await _notifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: _handleLocalTap,
    );
    await _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    await _messaging.requestPermission(alert: true, badge: true, sound: true);
    // Only the local notification should present a foreground alert on iOS.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: false,
      sound: false,
    );
    FirebaseMessaging.onMessage.listen(_showForegroundNotification);
    // Firebase displays notification payloads automatically in the background.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _handleNotificationTap(message.data);
    });

    final launch = await _notifications.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true &&
        launch?.notificationResponse != null) {
      _handleLocalTap(launch!.notificationResponse!);
    }
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _handleNotificationTap(initial.data);
    _fcmToken = await _messaging.getToken();
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'HireLens';
    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        'You have a new notification';
    try {
      await _notifications.show(
        (message.messageId ?? message).hashCode & 0x7fffffff,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBanner: true,
            presentList: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    } catch (error) {
      debugPrint('[FIREBASE] Failed to display notification: $error');
    }
  }

  void _handleLocalTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) {
      _handleNotificationTap(jsonDecode(payload) as Map<String, dynamic>);
    }
  }

  void _handleNotificationTap(Map<String, dynamic> data) {
    debugPrint('[FIREBASE] Notification opened: ${data['type']}');
  }

  /// Register FCM token with backend
  Future<bool> registerTokenWithBackend(String userId) async {
    try {
      if (_fcmToken == null) {
        debugPrint('[FIREBASE] No FCM token available to register');
        return false;
      }

      debugPrint(
          '[FIREBASE] Registering FCM token with backend for user: $userId');

      await _client.post(
        '/users/$userId/fcm-token',
        {
          'fcm_token': _fcmToken!,
        },
      );

      debugPrint('[FIREBASE] ✓ FCM token registered successfully');
      return true;
    } catch (e) {
      debugPrint('[FIREBASE] ✗ Error registering token: $e');
      return false;
    }
  }

  /// Listen to FCM token refresh
  void listenToTokenRefresh(Function(String) onTokenRefresh) {
    _messaging.onTokenRefresh.listen((newToken) {
      _fcmToken = newToken;
      onTokenRefresh(newToken);
    });
  }
}
