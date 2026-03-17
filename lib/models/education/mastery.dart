// lib/models/education/mastery.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Mastery record for a skill
/// 
/// Stored at: users/{uid}/mastery/{skillId}
/// 
/// Tracks student mastery level for each skill (global, not per-class)
class MasteryRecord {
  final String skillId;
  
  /// Mastery score (0.0 to 1.0)
  /// - 0.0-0.3: Novice
  /// - 0.3-0.6: Developing
  /// - 0.6-0.8: Proficient
  /// - 0.8-1.0: Mastered
  final double masteryScore;
  
  /// Number of exercises/assessments that contributed to this score
  final int evidenceCount;
  
  /// Recent accuracy trend (positive = improving, negative = declining)
  final double? trend;
  
  /// Last time mastery was updated
  final DateTime lastUpdated;
  
  /// Recent performance data (for trend calculation)
  final List<PerformancePoint> recentPerformance;
  
  /// Streaks and achievements
  final int currentStreak;
  final int bestStreak;
  final DateTime? lastPracticed;

  const MasteryRecord({
    required this.skillId,
    required this.masteryScore,
    this.evidenceCount = 0,
    this.trend,
    required this.lastUpdated,
    this.recentPerformance = const [],
    this.currentStreak = 0,
    this.bestStreak = 0,
    this.lastPracticed,
  });

  factory MasteryRecord.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return MasteryRecord.fromMap(data, doc.id);
  }

  factory MasteryRecord.fromMap(Map<String, dynamic> data, String skillId) {
    final performanceData = data['recentPerformance'] as List<dynamic>? ?? [];
    
    return MasteryRecord(
      skillId: skillId,
      masteryScore: (data['masteryScore'] as num?)?.toDouble() ?? 0.0,
      evidenceCount: data['evidenceCount'] as int? ?? 0,
      trend: (data['trend'] as num?)?.toDouble(),
      lastUpdated: (data['lastUpdated'] as Timestamp?)?.toDate() ?? DateTime.now(),
      recentPerformance: performanceData
          .map((p) => PerformancePoint.fromMap(p as Map<String, dynamic>))
          .toList(),
      currentStreak: data['currentStreak'] as int? ?? 0,
      bestStreak: data['bestStreak'] as int? ?? 0,
      lastPracticed: (data['lastPracticed'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'masteryScore': masteryScore,
      'evidenceCount': evidenceCount,
      if (trend != null) 'trend': trend,
      'lastUpdated': Timestamp.fromDate(lastUpdated),
      'recentPerformance': recentPerformance.map((p) => p.toMap()).toList(),
      'currentStreak': currentStreak,
      'bestStreak': bestStreak,
      if (lastPracticed != null) 'lastPracticed': Timestamp.fromDate(lastPracticed!),
    };
  }

  MasteryRecord copyWith({
    String? skillId,
    double? masteryScore,
    int? evidenceCount,
    double? trend,
    DateTime? lastUpdated,
    List<PerformancePoint>? recentPerformance,
    int? currentStreak,
    int? bestStreak,
    DateTime? lastPracticed,
  }) {
    return MasteryRecord(
      skillId: skillId ?? this.skillId,
      masteryScore: masteryScore ?? this.masteryScore,
      evidenceCount: evidenceCount ?? this.evidenceCount,
      trend: trend ?? this.trend,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      recentPerformance: recentPerformance ?? this.recentPerformance,
      currentStreak: currentStreak ?? this.currentStreak,
      bestStreak: bestStreak ?? this.bestStreak,
      lastPracticed: lastPracticed ?? this.lastPracticed,
    );
  }

  /// Mastery level as a category
  MasteryLevel get level {
    if (masteryScore >= 0.8) return MasteryLevel.mastered;
    if (masteryScore >= 0.6) return MasteryLevel.proficient;
    if (masteryScore >= 0.3) return MasteryLevel.developing;
    return MasteryLevel.novice;
  }

  /// Whether this skill needs practice (below proficient)
  bool get needsPractice => masteryScore < 0.7;

  /// Whether this skill is declining
  bool get isDeclining => (trend ?? 0) < -0.1;
}

/// A single performance data point
class PerformancePoint {
  final DateTime timestamp;
  final double accuracy;
  final String? exerciseId;

  const PerformancePoint({
    required this.timestamp,
    required this.accuracy,
    this.exerciseId,
  });

  factory PerformancePoint.fromMap(Map<String, dynamic> data) {
    return PerformancePoint(
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      accuracy: (data['accuracy'] as num?)?.toDouble() ?? 0.0,
      exerciseId: data['exerciseId'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'timestamp': Timestamp.fromDate(timestamp),
      'accuracy': accuracy,
      if (exerciseId != null) 'exerciseId': exerciseId,
    };
  }
}

/// Mastery level categories
enum MasteryLevel {
  novice(0.0, 0.3, 'Novice'),
  developing(0.3, 0.6, 'Developing'),
  proficient(0.6, 0.8, 'Proficient'),
  mastered(0.8, 1.0, 'Mastered');

  final double min;
  final double max;
  final String displayName;
  
  const MasteryLevel(this.min, this.max, this.displayName);

  /// Color for UI representation
  String get colorHex {
    switch (this) {
      case MasteryLevel.novice:
        return '#F44336'; // Red
      case MasteryLevel.developing:
        return '#FF9800'; // Orange
      case MasteryLevel.proficient:
        return '#2196F3'; // Blue
      case MasteryLevel.mastered:
        return '#4CAF50'; // Green
    }
  }
}

/// Topic mastery summary (aggregated from skill mastery)
class TopicMastery {
  final String topic;
  final double averageMastery;
  final int skillCount;
  final int masteredCount;
  final List<String> weakSkills;
  final List<String> strongSkills;

  const TopicMastery({
    required this.topic,
    required this.averageMastery,
    required this.skillCount,
    required this.masteredCount,
    this.weakSkills = const [],
    this.strongSkills = const [],
  });

  double get completionPercentage => 
      skillCount > 0 ? (masteredCount / skillCount) * 100 : 0;

  MasteryLevel get level {
    if (averageMastery >= 0.8) return MasteryLevel.mastered;
    if (averageMastery >= 0.6) return MasteryLevel.proficient;
    if (averageMastery >= 0.3) return MasteryLevel.developing;
    return MasteryLevel.novice;
  }
}
