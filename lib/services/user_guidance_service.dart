// lib/services/user_guidance_service.dart
// Service to track first-time user guidance and tooltips

import 'package:shared_preferences/shared_preferences.dart';

/// Service that tracks which guidance tips and tooltips users have seen
/// to provide contextual help without being annoying
class UserGuidanceService {
  static final UserGuidanceService instance = UserGuidanceService._();
  UserGuidanceService._();

  static const String _seenTipsKey = 'seen_tips';
  static const String _seenTooltipsKey = 'seen_tooltips';
  static const String _firstVisitKey = 'first_visit_';
  static const String _actionCountKey = 'action_count_';

  SharedPreferences? _prefs;

  Future<void> initialize() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  /// Check if user should see a specific tip
  Future<bool> shouldShowTip(String tipId) async {
    await initialize();
    final seenTips = _prefs!.getStringList(_seenTipsKey) ?? [];
    return !seenTips.contains(tipId);
  }

  /// Mark a tip as seen
  Future<void> markTipSeen(String tipId) async {
    await initialize();
    final seenTips = _prefs!.getStringList(_seenTipsKey) ?? [];
    if (!seenTips.contains(tipId)) {
      seenTips.add(tipId);
      await _prefs!.setStringList(_seenTipsKey, seenTips);
    }
  }

  /// Check if this is the user's first visit to a page
  Future<bool> isFirstVisit(String pageId) async {
    await initialize();
    final key = '$_firstVisitKey$pageId';
    final hasVisited = _prefs!.getBool(key) ?? false;
    if (!hasVisited) {
      await _prefs!.setBool(key, true);
      return true;
    }
    return false;
  }

  /// Track action count (for showing tips after N uses)
  Future<int> incrementActionCount(String actionId) async {
    await initialize();
    final key = '$_actionCountKey$actionId';
    final count = (_prefs!.getInt(key) ?? 0) + 1;
    await _prefs!.setInt(key, count);
    return count;
  }

  /// Get action count
  Future<int> getActionCount(String actionId) async {
    await initialize();
    return _prefs!.getInt('$_actionCountKey$actionId') ?? 0;
  }

  /// Reset all guidance (for testing)
  Future<void> resetAll() async {
    await initialize();
    await _prefs!.remove(_seenTipsKey);
    await _prefs!.remove(_seenTooltipsKey);
    
    // Remove all first visit flags
    final keys = _prefs!.getKeys();
    for (final key in keys) {
      if (key.startsWith(_firstVisitKey) || key.startsWith(_actionCountKey)) {
        await _prefs!.remove(key);
      }
    }
  }

  /// Get contextual tip based on user state
  ContextualTipData? getContextualTip({
    required String page,
    required bool isDeviceConnected,
    required bool isLoggedIn,
    required int playCount,
    required int recordingCount,
  }) {
    // Priority 1: Device connection
    if (!isDeviceConnected && page != 'settings') {
      return ContextualTipData(
        id: 'connect_device',
        message: 'Connect your STEAMflow device to start playing!',
        icon: TipIcon.bluetooth,
        actionText: 'Connect Now',
        priority: 1,
      );
    }

    // Priority 2: First time on page
    if (page == 'play' && playCount == 0) {
      return ContextualTipData(
        id: 'first_play',
        message: 'Move your hands near the sensors to make music! '
            'The closer you are, the higher the pitch.',
        icon: TipIcon.hand,
        priority: 2,
      );
    }

    // Priority 3: After some plays, suggest recording
    if (page == 'play' && playCount >= 5 && recordingCount == 0) {
      return ContextualTipData(
        id: 'suggest_recording',
        message: 'Like what you\'re playing? Try recording it!',
        icon: TipIcon.record,
        actionText: 'Start Recording',
        priority: 3,
      );
    }

    // Priority 4: Suggest login on learn page
    if (page == 'learn' && !isLoggedIn) {
      return ContextualTipData(
        id: 'login_for_progress',
        message: 'Sign in to save your learning progress across devices!',
        icon: TipIcon.account,
        actionText: 'Sign In',
        priority: 4,
      );
    }

    return null;
  }
}

/// Data class for contextual tips
class ContextualTipData {
  final String id;
  final String message;
  final TipIcon icon;
  final String? actionText;
  final int priority;

  const ContextualTipData({
    required this.id,
    required this.message,
    required this.icon,
    this.actionText,
    required this.priority,
  });
}

enum TipIcon {
  bluetooth,
  hand,
  record,
  account,
  lightbulb,
  star,
}

/// Predefined tips for different pages
class PageTips {
  // Home page tips
  static const homeTips = [
    TipDefinition(
      id: 'home_welcome',
      page: 'home',
      message: 'Welcome to STEAMflow! Start by connecting your device.',
      showOnFirstVisit: true,
    ),
  ];

  // Play page tips
  static const playTips = [
    TipDefinition(
      id: 'play_intro',
      page: 'play',
      message: 'Move your hands to play music! Left hand controls one sensor, right hand the other.',
      showOnFirstVisit: true,
    ),
    TipDefinition(
      id: 'play_distance',
      page: 'play',
      message: 'The closer your hand to the sensor, the higher the pitch!',
      showAfterActions: 3,
    ),
    TipDefinition(
      id: 'play_instruments',
      page: 'play',
      message: 'Tap the settings icon to change instruments.',
      showAfterActions: 10,
    ),
  ];

  // Learn page tips
  static const learnTips = [
    TipDefinition(
      id: 'learn_intro',
      page: 'learn',
      message: 'Follow the learning path step by step. Complete each lesson before moving to the next!',
      showOnFirstVisit: true,
    ),
  ];

  // Settings page tips
  static const settingsTips = [
    TipDefinition(
      id: 'settings_tone_config',
      page: 'settings',
      message: 'Customize your tone ranges in "Configure Tones" to match your playing style.',
      showAfterActions: 5,
    ),
  ];
}

/// Definition of a tip
class TipDefinition {
  final String id;
  final String page;
  final String message;
  final bool showOnFirstVisit;
  final int? showAfterActions;
  final bool requiresConnection;

  const TipDefinition({
    required this.id,
    required this.page,
    required this.message,
    this.showOnFirstVisit = false,
    this.showAfterActions,
    this.requiresConnection = false,
  });
}
