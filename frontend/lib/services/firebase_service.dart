import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'dart:developer' as developer;

import 'package:hirelens/services/network_client.dart';
import 'package:hirelens/widgets/notification_overlay.dart';

/// Firebase Cloud Messaging service for HireLens
class FirebaseService {
  static final FirebaseService _instance = FirebaseService._internal();

  factory FirebaseService() {
    return _instance;
  }

  FirebaseService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final NetworkClient _client = NetworkClient();
  String? _fcmToken;
  BuildContext? _appContext;

  /// Set app context for showing notifications
  void setAppContext(BuildContext context) {
    _appContext = context;
    print('[FIREBASE] App context set for notifications');
  }

  /// Get stored FCM token
  String? get fcmToken => _fcmToken;

  /// Initialize Firebase and request permissions
  Future<void> initialize() async {
    try {
      print('[FIREBASE] Initializing Firebase Cloud Messaging...');

      // Request notification permissions
      NotificationSettings settings = await _messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      print('[FIREBASE] Permission status: ${settings.authorizationStatus}');

      // Get FCM token
      _fcmToken = await _messaging.getToken();
      print('[FIREBASE] FCM Token obtained: $_fcmToken');

      // Handle foreground messages
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

      // Handle background message (must be a top-level function)
      FirebaseMessaging.onBackgroundMessage(_handleBackgroundMessage);

      // Handle notification tap when app is terminated
      FirebaseMessaging.instance
          .getInitialMessage()
          .then(_handleInitialMessage);

      // Handle notification tap when app is in background
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        print('[FIREBASE] Notification tapped: ${message.messageId}');
        _handleNotificationTap(message);
      });

      print('[FIREBASE] Firebase Cloud Messaging initialized successfully');
    } catch (e) {
      print('[FIREBASE] Error initializing Firebase: $e');
      rethrow;
    }
  }

  /// Register FCM token with backend
  Future<bool> registerTokenWithBackend(String userId) async {
    try {
      if (_fcmToken == null) {
        print('[FIREBASE] No FCM token available to register');
        return false;
      }

      print('[FIREBASE] Registering FCM token with backend for user: $userId');

      final response = await _client.post(
        '/users/$userId/fcm-token',
        {
          'fcm_token': _fcmToken!,
        },
      );

      print('[FIREBASE] ✓ FCM token registered successfully');
      print('[FIREBASE] Response: $response');
      return true;
    } catch (e) {
      print('[FIREBASE] ✗ Error registering token: $e');
      return false;
    }
  }

  /// Handle incoming foreground messages
  void _handleForegroundMessage(RemoteMessage message) {
    print('[FIREBASE] Foreground message received');
    print('[FIREBASE] Title: ${message.notification?.title}');
    print('[FIREBASE] Body: ${message.notification?.body}');
    print('[FIREBASE] Data: ${message.data}');

    // Parse notification data
    final title = message.notification?.title ?? 'HireLens';
    final body = message.notification?.body ?? 'You have a new notification';
    final data = message.data;

    // Show in-app notification UI
    _showInAppNotification(title, body, data);
  }

  /// Handle background messages
  static Future<void> _handleBackgroundMessage(RemoteMessage? message) async {
    if (message == null) return;

    print('[FIREBASE] Background message received');
    print('[FIREBASE] Title: ${message.notification?.title}');
    print('[FIREBASE] Body: ${message.notification?.body}');
    print('[FIREBASE] Data: ${message.data}');

    // Here you can:
    // - Save to local database
    // - Log analytics
    // - Update app state
    // - Sound, vibration, etc.
  }

  /// Handle initial message (when app is opened from terminated state)
  Future<void> _handleInitialMessage(RemoteMessage? message) async {
    if (message == null) return;

    print('[FIREBASE] Initial message received (app was terminated)');
    _handleNotificationTap(message);
  }

  /// Handle notification tap
  void _handleNotificationTap(RemoteMessage message) {
    print('[FIREBASE] Notification tapped');
    final data = message.data;

    // Navigate based on notification type
    if (data['type'] == 'job_match') {
      print('[FIREBASE] Navigating to job: ${data['job_id']}');
      // TODO: Navigate to job details
      // Navigator.of(context).pushNamed('/jobs/${data['job_id']}');
    } else if (data['type'] == 'interview_notification') {
      print('[FIREBASE] Navigating to interview: ${data['interview_id']}');
      // TODO: Navigate to interview
      // Navigator.of(context).pushNamed('/interviews/${data['interview_id']}');
    }
  }

  /// Show in-app notification UI
  void _showInAppNotification(
    String title,
    String body,
    Map<String, dynamic> data,
  ) {
    if (_appContext == null) {
      print('[NOTIFICATION_UI] No app context available - cannot show notification');
      return;
    }

    // Extract match score if job_match type
    double? matchScore;
    if (data['type'] == 'job_match') {
      try {
        matchScore = double.parse(data['match_score'].toString());
      } catch (e) {
        print('[NOTIFICATION_UI] Could not parse match_score: ${data['match_score']}');
      }
    }

    // Show notification overlay with popup
    if (matchScore != null) {
      print('[NOTIFICATION_UI] Showing job match notification - Score: $matchScore%');
      showJobMatchNotification(
        _appContext!,
        jobTitle: data['job_id'] != null ? title.replaceFirst('🎯 Job Match: ', '') : 'Unknown Job',
        matchScore: matchScore,
      );
    } else {
      print('[NOTIFICATION_UI] Show: $title - $body');
      showInAppNotification(
        _appContext!,
        title: title,
        body: body,
      );
    }
  }

  /// Listen to FCM token refresh
  void listenToTokenRefresh(Function(String) onTokenRefresh) {
    _messaging.onTokenRefresh.listen((newToken) {
      print('[FIREBASE] Token refreshed: $newToken');
      _fcmToken = newToken;
      onTokenRefresh(newToken);
    });
  }
}

/// Handle background messages (must be a top-level function)
Future<void> firebaseMessageHandler(RemoteMessage message) async {
  print('[FIREBASE] Handling background message: ${message.messageId}');
}
