// lib/services/analytics_service.dart
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

/// Service for tracking user analytics with Firebase Analytics
/// Free tier has limits, Blaze plan provides unlimited events
class AnalyticsService {
  static final AnalyticsService _instance = AnalyticsService._internal();
  factory AnalyticsService() => _instance;
  AnalyticsService._internal();

  final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;

  FirebaseAnalyticsObserver get observer =>
      FirebaseAnalyticsObserver(analytics: _analytics);

  /// Log a custom event
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async {
    try {
      await _analytics.logEvent(
        name: name,
        parameters: parameters,
      );
    } catch (e) {
      debugPrint('Analytics error: $e');
    }
  }

  /// Set user properties for segmentation
  Future<void> setUserProperty({
    required String name,
    required String? value,
  }) async {
    try {
      await _analytics.setUserProperty(
        name: name,
        value: value,
      );
    } catch (e) {
      debugPrint('Analytics error: $e');
    }
  }

  /// Set user ID for cross-device tracking
  Future<void> setUserId(String? userId) async {
    try {
      await _analytics.setUserId(id: userId);
    } catch (e) {
      debugPrint('Analytics error: $e');
    }
  }

  // ============================================================================
  // STEAMFLOW-SPECIFIC EVENTS
  // ============================================================================

  /// Log when user connects to STEAMflow device
  Future<void> logDeviceConnected({String? deviceName}) async {
    await logEvent(
      name: 'device_connected',
      parameters: {
        if (deviceName != null) 'device_name': deviceName,
        'timestamp': DateTime.now().toIso8601String(),
      },
    );
  }

  /// Log when user disconnects from device
  Future<void> logDeviceDisconnected({int? sessionDurationSeconds}) async {
    await logEvent(
      name: 'device_disconnected',
      parameters: {
        if (sessionDurationSeconds != null)
          'session_duration_seconds': sessionDurationSeconds,
      },
    );
  }

  /// Log when user plays a game
  Future<void> logGamePlayed({
    required String gameType,
    required int score,
    required int level,
    required double accuracy,
    int? durationSeconds,
  }) async {
    await logEvent(
      name: 'game_played',
      parameters: {
        'game_type': gameType,
        'score': score,
        'level': level,
        'accuracy': accuracy,
        if (durationSeconds != null) 'duration_seconds': durationSeconds,
      },
    );
  }

  /// Log when user completes an exercise
  Future<void> logExerciseCompleted({
    required String exerciseId,
    required String levelId,
    int? score,
    double? accuracy,
  }) async {
    await logEvent(
      name: 'exercise_completed',
      parameters: {
        'exercise_id': exerciseId,
        'level_id': levelId,
        if (score != null) 'score': score,
        if (accuracy != null) 'accuracy': accuracy,
      },
    );
  }

  /// Log when user starts learning a new topic
  Future<void> logLearningStarted({
    required String exerciseId,
    required String levelId,
  }) async {
    await logEvent(
      name: 'learning_started',
      parameters: {
        'exercise_id': exerciseId,
        'level_id': levelId,
      },
    );
  }

  /// Log when user creates a recording
  Future<void> logRecordingCreated({
    required int durationMs,
    String? leftInstrument,
    String? rightInstrument,
  }) async {
    await logEvent(
      name: 'recording_created',
      parameters: {
        'duration_ms': durationMs,
        if (leftInstrument != null) 'left_instrument': leftInstrument,
        if (rightInstrument != null) 'right_instrument': rightInstrument,
      },
    );
  }

  /// Log when user changes instrument
  Future<void> logInstrumentChanged({
    required String side, // 'left' or 'right'
    required String instrumentName,
  }) async {
    await logEvent(
      name: 'instrument_changed',
      parameters: {
        'side': side,
        'instrument_name': instrumentName,
      },
    );
  }

  /// Log AI assistant interaction
  Future<void> logAIInteraction({
    required String action, // 'question_asked', 'suggestion_followed', etc.
    String? topic,
  }) async {
    await logEvent(
      name: 'ai_interaction',
      parameters: {
        'action': action,
        if (topic != null) 'topic': topic,
      },
    );
  }

  /// Log when user creates a custom sound preset
  Future<void> logPresetCreated({
    required String presetName,
    int? harmonicsCount,
  }) async {
    await logEvent(
      name: 'preset_created',
      parameters: {
        'preset_name': presetName,
        if (harmonicsCount != null) 'harmonics_count': harmonicsCount,
      },
    );
  }

  /// Log achievement earned
  Future<void> logAchievementEarned({
    required String achievementId,
    required String achievementName,
  }) async {
    await logEvent(
      name: 'achievement_earned',
      parameters: {
        'achievement_id': achievementId,
        'achievement_name': achievementName,
      },
    );
  }

  /// Set user's grade level for segmentation
  Future<void> setGradeLevel(int? grade) async {
    await setUserProperty(
      name: 'grade_level',
      value: grade?.toString(),
    );
  }

  /// Set user's preferred learning level
  Future<void> setPreferredLevel(String? level) async {
    await setUserProperty(
      name: 'preferred_level',
      value: level,
    );
  }

  /// Set user's preferred language
  Future<void> setLanguage(String? languageCode) async {
    await setUserProperty(
      name: 'app_language',
      value: languageCode,
    );
  }

  /// Set whether user is premium
  Future<void> setIsPremium(bool isPremium) async {
    await setUserProperty(
      name: 'is_premium',
      value: isPremium.toString(),
    );
  }
}
