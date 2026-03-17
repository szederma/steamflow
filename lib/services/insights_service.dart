// lib/services/insights_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

/// Recommendation from AI insights
class LearningRecommendation {
  final String type; // 'start', 'practice', 'challenge', etc.
  final String message;
  final String? route;

  LearningRecommendation({
    required this.type,
    required this.message,
    this.route,
  });

  factory LearningRecommendation.fromMap(Map<String, dynamic> map) {
    return LearningRecommendation(
      type: map['type'] ?? '',
      message: map['message'] ?? '',
      route: map['route'],
    );
  }
}

/// Achievement earned by user
class Achievement {
  final String id;
  final String name;
  final String description;
  final DateTime? earnedAt;

  Achievement({
    required this.id,
    required this.name,
    required this.description,
    this.earnedAt,
  });

  factory Achievement.fromMap(Map<String, dynamic> map) {
    return Achievement(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      description: map['description'] ?? '',
      earnedAt: map['earnedAt'] != null
          ? (map['earnedAt'] as Timestamp).toDate()
          : null,
    );
  }
}

/// User's learning insights summary
class LearningInsights {
  final DateTime generatedAt;
  final int totalExercises;
  final int completedExercises;
  final int completionRate;
  final int gamesPlayed;
  final double averageAccuracy;
  final List<LearningRecommendation> recommendations;
  final List<Achievement> achievements;

  LearningInsights({
    required this.generatedAt,
    required this.totalExercises,
    required this.completedExercises,
    required this.completionRate,
    required this.gamesPlayed,
    required this.averageAccuracy,
    required this.recommendations,
    required this.achievements,
  });

  factory LearningInsights.fromMap(Map<String, dynamic> map) {
    final summary = map['summary'] as Map<String, dynamic>? ?? {};
    final recs = (map['recommendations'] as List<dynamic>? ?? [])
        .map((r) => LearningRecommendation.fromMap(r as Map<String, dynamic>))
        .toList();
    final achs = (map['achievements'] as List<dynamic>? ?? [])
        .map((a) => Achievement.fromMap(a as Map<String, dynamic>))
        .toList();

    return LearningInsights(
      generatedAt: map['generatedAt'] != null
          ? (map['generatedAt'] as Timestamp).toDate()
          : DateTime.now(),
      totalExercises: summary['totalExercises'] ?? 0,
      completedExercises: summary['completedExercises'] ?? 0,
      completionRate: summary['completionRate'] ?? 0,
      gamesPlayed: summary['gamesPlayed'] ?? 0,
      averageAccuracy: (summary['averageAccuracy'] ?? 0).toDouble(),
      recommendations: recs,
      achievements: achs,
    );
  }
}

/// Service for fetching and generating learning insights
class InsightsService extends ChangeNotifier {
  static final InsightsService _instance = InsightsService._internal();
  static InsightsService get instance => _instance;
  factory InsightsService() => _instance;

  InsightsService._internal();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  LearningInsights? _cachedInsights;
  bool _isLoading = false;
  String? _error;

  LearningInsights? get insights => _cachedInsights;
  bool get isLoading => _isLoading;
  bool get hasInsights => _cachedInsights != null;
  String? get error => _error;

  // Cloud Function URL
  static const String _generateInsightsUrl =
      'https://us-central1-steamflowapp.cloudfunctions.net/generateLearningInsights';

  /// Fetch cached insights from Firestore
  Future<LearningInsights?> fetchInsights() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final doc = await _db.doc('users/${user.uid}/insights/latest').get();
      if (doc.exists) {
        _cachedInsights = LearningInsights.fromMap(doc.data()!);
      }
    } catch (e) {
      debugPrint('Error fetching insights: $e');
      _error = 'Failed to load insights';
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    return _cachedInsights;
  }

  /// Generate fresh insights using Cloud Function
  Future<LearningInsights?> generateInsights() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final idToken = await user.getIdToken();

      final response = await http.post(
        Uri.parse(_generateInsightsUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({'data': {}}),
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to generate insights');
      }

      final data = jsonDecode(response.body);
      final result = data['result'];

      _cachedInsights = LearningInsights.fromMap(result);
    } catch (e) {
      debugPrint('Error generating insights: $e');
      _error = 'Failed to generate insights';
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    return _cachedInsights;
  }

  /// Check if insights are stale (older than 1 day)
  bool get areInsightsStale {
    if (_cachedInsights == null) return true;
    final age = DateTime.now().difference(_cachedInsights!.generatedAt);
    return age.inHours > 24;
  }

  /// Get primary recommendation (most important)
  LearningRecommendation? get primaryRecommendation {
    if (_cachedInsights == null ||
        _cachedInsights!.recommendations.isEmpty) {
      return null;
    }
    return _cachedInsights!.recommendations.first;
  }

  /// Clear cached insights (e.g., on logout)
  void clearCache() {
    _cachedInsights = null;
    _error = null;
    notifyListeners();
  }
}
