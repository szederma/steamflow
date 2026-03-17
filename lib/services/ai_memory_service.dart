// lib/services/ai_memory_service.dart
// Stores and retrieves AI personalization data with Firebase sync
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Represents a stored conversation summary
class ConversationMemory {
  final String topic;
  final String summary;
  final DateTime timestamp;
  final List<String> keyPoints;

  ConversationMemory({
    required this.topic,
    required this.summary,
    required this.timestamp,
    this.keyPoints = const [],
  });

  Map<String, dynamic> toMap() => {
        'topic': topic,
        'summary': summary,
        'timestamp': Timestamp.fromDate(timestamp),
        'keyPoints': keyPoints,
      };

  factory ConversationMemory.fromMap(Map<String, dynamic> map) {
    return ConversationMemory(
      topic: map['topic'] as String? ?? '',
      summary: map['summary'] as String? ?? '',
      timestamp: (map['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      keyPoints: List<String>.from(map['keyPoints'] ?? []),
    );
  }
}

/// User preferences remembered by Dóri
class UserPreferences {
  String? preferredName;
  String? learningStyle; // 'visual', 'auditory', 'hands-on'
  String? favoriteInstrument;
  List<String> interests;
  int? preferredDifficulty; // 1-5
  bool? prefersDetailedExplanations; // null = not set by user yet
  bool? likesEmojis; // null = not set by user yet

  UserPreferences({
    this.preferredName,
    this.learningStyle,
    this.favoriteInstrument,
    this.interests = const [],
    this.preferredDifficulty,
    this.prefersDetailedExplanations, // No default - only set if user says they like it
    this.likesEmojis, // No default - only set if user says they like it
  });

  Map<String, dynamic> toMap() => {
        'preferredName': preferredName,
        'learningStyle': learningStyle,
        'favoriteInstrument': favoriteInstrument,
        'interests': interests,
        'preferredDifficulty': preferredDifficulty,
        'prefersDetailedExplanations': prefersDetailedExplanations,
        'likesEmojis': likesEmojis,
      };

  factory UserPreferences.fromMap(Map<String, dynamic> map) {
    return UserPreferences(
      preferredName: map['preferredName'] as String?,
      learningStyle: map['learningStyle'] as String?,
      favoriteInstrument: map['favoriteInstrument'] as String?,
      interests: List<String>.from(map['interests'] ?? []),
      preferredDifficulty: map['preferredDifficulty'] as int?,
      // Only set if explicitly stored - null means user hasn't expressed preference
      prefersDetailedExplanations: map['prefersDetailedExplanations'] as bool?,
      likesEmojis: map['likesEmojis'] as bool?,
    );
  }
}

/// Proactive tip shown to user
class ProactiveTip {
  final String id;
  final String message;
  final String trigger; // 'first_visit', 'inactivity', 'time_based'
  final String? pageRoute;
  final int? inactivitySeconds;

  const ProactiveTip({
    required this.id,
    required this.message,
    required this.trigger,
    this.pageRoute,
    this.inactivitySeconds,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'message': message,
        'trigger': trigger,
        'pageRoute': pageRoute,
        'inactivitySeconds': inactivitySeconds,
      };

  factory ProactiveTip.fromMap(Map<String, dynamic> map) {
    return ProactiveTip(
      id: map['id'] as String? ?? '',
      message: map['message'] as String? ?? '',
      trigger: map['trigger'] as String? ?? 'first_visit',
      pageRoute: map['pageRoute'] as String?,
      inactivitySeconds: map['inactivitySeconds'] as int?,
    );
  }
}

/// Learning insight generated from exercise performance
class LearningInsight {
  final String exerciseId;
  final String
      insightType; // 'struggling', 'mastered', 'improving', 'needs_practice'
  final String message;
  final DateTime generatedAt;
  final int? accuracy;
  final int? attemptCount;

  LearningInsight({
    required this.exerciseId,
    required this.insightType,
    required this.message,
    required this.generatedAt,
    this.accuracy,
    this.attemptCount,
  });

  Map<String, dynamic> toMap() => {
        'exerciseId': exerciseId,
        'insightType': insightType,
        'message': message,
        'generatedAt': Timestamp.fromDate(generatedAt),
        'accuracy': accuracy,
        'attemptCount': attemptCount,
      };

  factory LearningInsight.fromMap(Map<String, dynamic> map) {
    return LearningInsight(
      exerciseId: map['exerciseId'] as String? ?? '',
      insightType: map['insightType'] as String? ?? '',
      message: map['message'] as String? ?? '',
      generatedAt:
          (map['generatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      accuracy: map['accuracy'] as int?,
      attemptCount: map['attemptCount'] as int?,
    );
  }
}

/// AI Memory Service - Stores and retrieves personalization data
class AIMemoryService extends ChangeNotifier {
  static final AIMemoryService _instance = AIMemoryService._internal();
  static AIMemoryService get instance => _instance;
  factory AIMemoryService() => _instance;
  AIMemoryService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Cached data
  UserPreferences _preferences = UserPreferences();
  List<ConversationMemory> _memories = [];
  List<LearningInsight> _insights = [];
  int _currentStreak = 0;
  int _longestStreak = 0;
  DateTime? _lastActivityDate;
  Set<String> _shownTips = {};
  Set<String> _dismissedTips = {};

  // Getters
  UserPreferences get preferences => _preferences;
  List<ConversationMemory> get memories => List.unmodifiable(_memories);
  List<LearningInsight> get insights => List.unmodifiable(_insights);
  int get currentStreak => _currentStreak;
  int get longestStreak => _longestStreak;
  DateTime? get lastActivityDate => _lastActivityDate;

  // Predefined proactive tips
  static const List<ProactiveTip> _allTips = [
    ProactiveTip(
      id: 'home_first_visit',
      message:
          'Üdvözöllek a STEAMflow-ban! 🎵 Koppints rám, ha segítségre van szükséged!',
      trigger: 'first_visit',
      pageRoute: '/home',
    ),
    ProactiveTip(
      id: 'exercises_first_visit',
      message: 'Itt találod a gyakorlatokat! Kezdd a könnyebbekkel! 📚',
      trigger: 'first_visit',
      pageRoute: '/exercises',
    ),
    ProactiveTip(
      id: 'instrument_first_visit',
      message: 'Csatlakoztasd a hangszered a beállításokban! 🎸',
      trigger: 'first_visit',
      pageRoute: '/instrument',
    ),
    ProactiveTip(
      id: 'home_inactivity',
      message: 'Unatkozol? Próbálj ki egy új gyakorlatot! 🎯',
      trigger: 'inactivity',
      pageRoute: '/home',
      inactivitySeconds: 30,
    ),
    ProactiveTip(
      id: 'exercises_inactivity',
      message: 'Segíthetek kiválasztani a megfelelő gyakorlatot! 🤔',
      trigger: 'inactivity',
      pageRoute: '/exercises',
      inactivitySeconds: 20,
    ),
    ProactiveTip(
      id: 'settings_inactivity',
      message: 'Ha elakadtál, kérdezz bátran! 💬',
      trigger: 'inactivity',
      pageRoute: '/settings',
      inactivitySeconds: 15,
    ),
  ];

  // Stream subscriptions
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot>? _memorySubscription;

  bool _initialized = false;

  /// Initialize the service
  Future<void> initialize() async {
    if (_initialized) return;

    // Load local tips shown data
    await _loadLocalData();

    // Listen to auth state changes
    _authSubscription = _auth.authStateChanges().listen(_onAuthStateChanged);

    // Load data if user is signed in
    if (_auth.currentUser != null) {
      await _loadUserMemory();
    }

    _initialized = true;
    notifyListeners();
  }

  Future<void> _onAuthStateChanged(User? user) async {
    if (user == null) {
      _preferences = UserPreferences();
      _memories = [];
      _insights = [];
      _currentStreak = 0;
      _memorySubscription?.cancel();
      notifyListeners();
    } else {
      await _loadUserMemory();

      // Record activity on login
      await recordActivity();
    }
  }

  Future<void> _loadLocalData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final shownTipsJson = prefs.getStringList('shown_tips') ?? [];
      _shownTips = shownTipsJson.toSet();
      final dismissedTipsJson = prefs.getStringList('dismissed_tips') ?? [];
      _dismissedTips = dismissedTipsJson.toSet();
    } catch (e) {
      debugPrint('Error loading local AI memory data: $e');
    }
  }

  Future<void> _saveLocalData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('shown_tips', _shownTips.toList());
      await prefs.setStringList('dismissed_tips', _dismissedTips.toList());
    } catch (e) {
      debugPrint('Error saving local AI memory data: $e');
    }
  }

  Future<void> _loadUserMemory() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      await _memorySubscription?.cancel();

      final docRef = _db
          .collection('users')
          .doc(user.uid)
          .collection('ai_data')
          .doc('memory');

      // First, do an immediate fetch to load data right away
      final initialSnapshot = await docRef.get();
      if (initialSnapshot.exists) {
        _loadDataFromSnapshot(initialSnapshot.data()!);
      }

      // Then set up the listener for future updates
      _memorySubscription = docRef.snapshots().listen((snapshot) {
        if (snapshot.exists) {
          _loadDataFromSnapshot(snapshot.data()!);
          notifyListeners();
        } else {
          // First time - create initial data
          _saveMemory();
        }
      }, onError: (e) {
        debugPrint('Error loading AI memory: $e');
      });
    } catch (e) {
      debugPrint('Error setting up AI memory listener: $e');
    }
  }

  /// Load data from Firestore document data
  void _loadDataFromSnapshot(Map<String, dynamic> data) {
    // Load preferences
    if (data['preferences'] != null) {
      _preferences = UserPreferences.fromMap(
        Map<String, dynamic>.from(data['preferences']),
      );
    }

    // Load conversation memories
    if (data['memories'] != null) {
      _memories = (data['memories'] as List)
          .map((m) => ConversationMemory.fromMap(Map<String, dynamic>.from(m)))
          .toList();
    }

    // Load learning insights
    if (data['insights'] != null) {
      _insights = (data['insights'] as List)
          .map((i) => LearningInsight.fromMap(Map<String, dynamic>.from(i)))
          .toList();
    }

    // Load streak data
    _currentStreak = data['currentStreak'] as int? ?? 0;
    _longestStreak = data['longestStreak'] as int? ?? 0;
    _lastActivityDate = (data['lastActivityDate'] as Timestamp?)?.toDate();
  }

  /// Save memory to Firestore
  Future<bool> _saveMemory() async {
    final user = _auth.currentUser;
    // Require email verification to write to ai_data
    if (user == null) {
      debugPrint('AIMemoryService: Cannot save - user is null');
      return false;
    }
    
    if (!user.emailVerified) {
      debugPrint('AIMemoryService: Cannot save - email not verified (emailVerified=${user.emailVerified})');
      return false;
    }

    try {
      debugPrint('AIMemoryService: Saving to Firestore for user ${user.uid}...');
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('ai_data')
          .doc('memory')
          .set({
        'preferences': _preferences.toMap(),
        'memories': _memories.map((m) => m.toMap()).toList(),
        'insights': _insights.map((i) => i.toMap()).toList(),
        'currentStreak': _currentStreak,
        'longestStreak': _longestStreak,
        'lastActivityDate': _lastActivityDate != null
            ? Timestamp.fromDate(_lastActivityDate!)
            : null,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      debugPrint('AIMemoryService: Save successful!');
      return true;
    } catch (e) {
      debugPrint('AIMemoryService: Save FAILED - $e');
      return false;
    }
  }

  /// Update user preferences
  Future<void> updatePreferences({
    String? preferredName,
    String? learningStyle,
    String? favoriteInstrument,
    List<String>? interests,
    int? preferredDifficulty,
    bool? prefersDetailedExplanations,
    bool? likesEmojis,
  }) async {
    if (preferredName != null) _preferences.preferredName = preferredName;
    if (learningStyle != null) _preferences.learningStyle = learningStyle;
    if (favoriteInstrument != null) {
      _preferences.favoriteInstrument = favoriteInstrument;
    }
    if (interests != null) _preferences.interests = interests;
    if (preferredDifficulty != null) {
      _preferences.preferredDifficulty = preferredDifficulty;
    }
    if (prefersDetailedExplanations != null) {
      _preferences.prefersDetailedExplanations = prefersDetailedExplanations;
    }
    if (likesEmojis != null) _preferences.likesEmojis = likesEmojis;

    await _saveMemory();
    notifyListeners();
  }

  /// Add or update a conversation memory (prevents duplicates)
  Future<void> addMemory({
    required String topic,
    required String summary,
    List<String>? keyPoints,
  }) async {
    // Check if we already have a memory with the same topic
    final existingIndex = _memories.indexWhere(
      (m) => m.topic.toLowerCase() == topic.toLowerCase(),
    );

    if (existingIndex != -1) {
      // Update existing memory instead of adding duplicate
      _memories[existingIndex] = ConversationMemory(
        topic: topic,
        summary: summary,
        timestamp: DateTime.now(),
        keyPoints: keyPoints ?? [],
      );
    } else {
      // Add new memory
      _memories.add(ConversationMemory(
        topic: topic,
        summary: summary,
        timestamp: DateTime.now(),
        keyPoints: keyPoints ?? [],
      ));
    }

    // Keep only last 20 memories
    if (_memories.length > 20) {
      _memories = _memories.sublist(_memories.length - 20);
    }

    await _saveMemory();
    notifyListeners();
  }

  /// Remove/forget a memory by topic
  Future<void> removeMemory(String topic) async {
    _memories.removeWhere(
      (m) => m.topic.toLowerCase() == topic.toLowerCase(),
    );
    await _saveMemory();
    notifyListeners();
  }

  /// Clear a specific preference (forget it)
  Future<void> clearPreference(String key) async {
    switch (key.toLowerCase()) {
      case 'name':
        _preferences.preferredName = null;
        break;
      case 'instrument':
        _preferences.favoriteInstrument = null;
        break;
      case 'learning_style':
      case 'skill_level':
        _preferences.learningStyle = null;
        break;
      case 'interests':
        _preferences.interests = [];
        break;
      case 'difficulty':
        _preferences.preferredDifficulty = null;
        break;
    }
    await _saveMemory();
    notifyListeners();
  }

  /// Add a learning insight
  Future<void> addLearningInsight({
    required String exerciseId,
    required String insightType,
    required String message,
    int? accuracy,
    int? attemptCount,
  }) async {
    // Remove old insights for the same exercise
    _insights.removeWhere((i) => i.exerciseId == exerciseId);

    _insights.add(LearningInsight(
      exerciseId: exerciseId,
      insightType: insightType,
      message: message,
      generatedAt: DateTime.now(),
      accuracy: accuracy,
      attemptCount: attemptCount,
    ));

    // Keep only last 10 insights
    if (_insights.length > 10) {
      _insights = _insights.sublist(_insights.length - 10);
    }

    await _saveMemory();
    notifyListeners();
  }

  /// Get insight for a specific exercise
  LearningInsight? getInsightForExercise(String exerciseId) {
    try {
      return _insights.firstWhere((i) => i.exerciseId == exerciseId);
    } catch (e) {
      return null;
    }
  }

  /// Get insights by type
  List<LearningInsight> getInsightsByType(String type) {
    return _insights.where((i) => i.insightType == type).toList();
  }

  /// Record user activity (for streak tracking)
  Future<void> recordActivity() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (_lastActivityDate != null) {
      final lastDate = DateTime(
        _lastActivityDate!.year,
        _lastActivityDate!.month,
        _lastActivityDate!.day,
      );

      final difference = today.difference(lastDate).inDays;

      if (difference == 1) {
        // Consecutive day - increase streak
        _currentStreak++;
        if (_currentStreak > _longestStreak) {
          _longestStreak = _currentStreak;
        }
      } else if (difference > 1) {
        // Streak broken
        _currentStreak = 1;
      }
      // If difference == 0, same day, don't change streak
    } else {
      // First activity
      _currentStreak = 1;
      _longestStreak = 1;
    }

    _lastActivityDate = now;
    await _saveMemory();
    notifyListeners();
  }

  /// Check if a tip has been shown
  bool hasTipBeenShown(String tipId) => _shownTips.contains(tipId);

  /// Check if a tip has been dismissed (user chose not to see again)
  bool isTipDismissed(String tipId) => _dismissedTips.contains(tipId);

  /// Mark a tip as shown
  Future<void> markTipAsShown(String tipId) async {
    _shownTips.add(tipId);
    await _saveLocalData();
  }

  /// Dismiss a tip permanently
  Future<void> dismissTip(String tipId) async {
    _dismissedTips.add(tipId);
    await _saveLocalData();
  }

  /// Reset dismissed tips (for testing or user preference)
  Future<void> resetDismissedTips() async {
    _dismissedTips.clear();
    await _saveLocalData();
  }

  /// Get tips for a specific page
  List<ProactiveTip> getTipsForPage(String pageRoute,
      {bool isFirstVisit = false}) {
    return _allTips.where((tip) {
      // Match page route
      if (tip.pageRoute != null && tip.pageRoute != pageRoute) {
        return false;
      }
      // Skip already dismissed tips
      if (isTipDismissed(tip.id)) {
        return false;
      }
      // Skip first_visit tips if already shown and not first visit
      if (tip.trigger == 'first_visit' &&
          hasTipBeenShown(tip.id) &&
          !isFirstVisit) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Dispose resources
  @override
  void dispose() {
    _authSubscription?.cancel();
    _memorySubscription?.cancel();
    super.dispose();
  }
}
