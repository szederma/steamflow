// lib/services/push_notification_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Service for handling push notifications using Firebase Cloud Messaging
/// Requires Blaze plan for full functionality
class PushNotificationService {
  static final PushNotificationService _instance =
      PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  bool _initialized = false;
  String? _fcmToken;

  String? get fcmToken => _fcmToken;
  bool get isInitialized => _initialized;

  /// Initialize push notifications
  Future<void> initialize() async {
    if (_initialized) return;

    try {
      // Request permission (iOS requires explicit permission)
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        debugPrint('Push notifications authorized');

        // Get FCM token
        _fcmToken = await _messaging.getToken();
        debugPrint('FCM Token: $_fcmToken');

        // Save token to Firestore if user is logged in
        await _saveTokenToFirestore();

        // Listen for token refresh
        _messaging.onTokenRefresh.listen((newToken) {
          _fcmToken = newToken;
          _saveTokenToFirestore();
        });

        // Handle foreground messages
        FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

        // Handle background/terminated messages
        FirebaseMessaging.onMessageOpenedApp.listen(_handleBackgroundMessage);

        _initialized = true;
      } else {
        debugPrint('Push notifications denied');
      }
    } catch (e) {
      debugPrint('Error initializing push notifications: $e');
    }
  }

  /// Save FCM token to user's Firestore document
  Future<void> _saveTokenToFirestore() async {
    final user = _auth.currentUser;
    if (user == null || _fcmToken == null) return;

    try {
      await _db.doc('users/${user.uid}').update({
        'fcmToken': _fcmToken,
        'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
      });
      debugPrint('FCM token saved to Firestore');
    } catch (e) {
      debugPrint('Error saving FCM token: $e');
    }
  }

  /// Handle foreground messages
  void _handleForegroundMessage(RemoteMessage message) {
    debugPrint('Foreground message received: ${message.notification?.title}');

    // You can show a local notification or in-app banner here
    // For now, just log it
    final notification = message.notification;
    if (notification != null) {
      debugPrint('Title: ${notification.title}');
      debugPrint('Body: ${notification.body}');
    }

    // Handle data payload
    if (message.data.isNotEmpty) {
      debugPrint('Data: ${message.data}');
      _handleNotificationData(message.data);
    }
  }

  /// Handle background/terminated messages when app is opened from notification
  void _handleBackgroundMessage(RemoteMessage message) {
    debugPrint('App opened from notification: ${message.notification?.title}');

    if (message.data.isNotEmpty) {
      _handleNotificationData(message.data);
    }
  }

  /// Handle notification data payload
  void _handleNotificationData(Map<String, dynamic> data) {
    // Handle different notification types
    final type = data['type'];

    switch (type) {
      case 'weekly_report':
        // Navigate to insights/reports page
        debugPrint('Weekly report notification');
        break;
      case 'achievement':
        // Show achievement dialog
        debugPrint('Achievement notification: ${data['achievementId']}');
        break;
      case 'leaderboard':
        // Navigate to leaderboard
        debugPrint('Leaderboard notification');
        break;
      default:
        debugPrint('Unknown notification type: $type');
    }
  }

  /// Subscribe to a topic (e.g., 'weekly_tips', 'updates')
  Future<void> subscribeToTopic(String topic) async {
    try {
      await _messaging.subscribeToTopic(topic);
      debugPrint('Subscribed to topic: $topic');
    } catch (e) {
      debugPrint('Error subscribing to topic: $e');
    }
  }

  /// Unsubscribe from a topic
  Future<void> unsubscribeFromTopic(String topic) async {
    try {
      await _messaging.unsubscribeFromTopic(topic);
      debugPrint('Unsubscribed from topic: $topic');
    } catch (e) {
      debugPrint('Error unsubscribing from topic: $e');
    }
  }

  /// Check if notifications are enabled
  Future<bool> areNotificationsEnabled() async {
    final settings = await _messaging.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  /// Remove FCM token on logout
  Future<void> clearToken() async {
    final user = _auth.currentUser;
    if (user != null) {
      try {
        await _db.doc('users/${user.uid}').update({
          'fcmToken': FieldValue.delete(),
        });
      } catch (e) {
        debugPrint('Error clearing FCM token: $e');
      }
    }
    _fcmToken = null;
  }
}
