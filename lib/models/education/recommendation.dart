// lib/models/education/recommendation.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Recommendation target type
enum RecommendationTarget {
  /// Recommendation for entire class
  classWide('class'),
  
  /// Recommendation for individual student
  student('student');

  final String value;
  const RecommendationTarget(this.value);

  static RecommendationTarget fromString(String? value) {
    if (value == 'student') return RecommendationTarget.student;
    return RecommendationTarget.classWide;
  }
}

/// Recommendation type
enum RecommendationType {
  /// Remediation for weak skills
  remediation('remediation'),
  
  /// Practice to maintain skills
  practice('practice'),
  
  /// Challenge for advanced learners
  challenge('challenge'),
  
  /// Next logical step in curriculum
  nextStep('next_step'),
  
  /// Review for spaced repetition
  review('review');

  final String value;
  const RecommendationType(this.value);

  static RecommendationType fromString(String? value) {
    switch (value) {
      case 'practice':
        return RecommendationType.practice;
      case 'challenge':
        return RecommendationType.challenge;
      case 'next_step':
        return RecommendationType.nextStep;
      case 'review':
        return RecommendationType.review;
      case 'remediation':
      default:
        return RecommendationType.remediation;
    }
  }

  String get displayName {
    switch (this) {
      case RecommendationType.remediation:
        return 'Catch Up';
      case RecommendationType.practice:
        return 'Practice';
      case RecommendationType.challenge:
        return 'Challenge';
      case RecommendationType.nextStep:
        return 'Next Step';
      case RecommendationType.review:
        return 'Review';
    }
  }
}

/// AI-generated or system-generated recommendation
/// 
/// Stored at: classes/{classId}/recommendations/{recId}
/// 
/// Persisted recommendations with rationale for teacher transparency
class Recommendation {
  final String id;
  final String classId;
  
  /// Target type (class-wide or individual)
  final RecommendationTarget targetType;
  
  /// Target user ID (if student-specific)
  final String? targetUserId;
  
  /// Recommended exercise IDs
  final List<String> exerciseIds;
  
  /// Recommendation type
  final RecommendationType type;
  
  /// Teacher-facing rationale
  final String rationale;
  
  /// Student-facing explanation (age-appropriate)
  final String? studentExplanation;
  
  /// Confidence score (0-1)
  final double confidence;
  
  /// Source of recommendation
  final String createdBy; // 'system' or 'ai'
  
  /// Data snapshot used for this recommendation
  final RecommendationBasis? basis;
  
  final DateTime createdAt;
  
  /// Whether teacher has dismissed this recommendation
  final bool dismissed;
  
  /// Whether this was converted to an assignment
  final bool usedInAssignment;
  final String? assignmentId;

  const Recommendation({
    required this.id,
    required this.classId,
    required this.targetType,
    this.targetUserId,
    required this.exerciseIds,
    required this.type,
    required this.rationale,
    this.studentExplanation,
    this.confidence = 0.8,
    required this.createdBy,
    this.basis,
    required this.createdAt,
    this.dismissed = false,
    this.usedInAssignment = false,
    this.assignmentId,
  });

  factory Recommendation.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return Recommendation.fromMap(data, doc.id);
  }

  factory Recommendation.fromMap(Map<String, dynamic> data, String docId) {
    return Recommendation(
      id: docId,
      classId: data['classId'] as String? ?? '',
      targetType: RecommendationTarget.fromString(data['targetType'] as String?),
      targetUserId: data['targetUserId'] as String?,
      exerciseIds: List<String>.from(data['exerciseIds'] ?? []),
      type: RecommendationType.fromString(data['type'] as String?),
      rationale: data['rationale'] as String? ?? '',
      studentExplanation: data['studentExplanation'] as String?,
      confidence: (data['confidence'] as num?)?.toDouble() ?? 0.8,
      createdBy: data['createdBy'] as String? ?? 'system',
      basis: data['basis'] != null 
          ? RecommendationBasis.fromMap(data['basis'] as Map<String, dynamic>)
          : null,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      dismissed: data['dismissed'] as bool? ?? false,
      usedInAssignment: data['usedInAssignment'] as bool? ?? false,
      assignmentId: data['assignmentId'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'classId': classId,
      'targetType': targetType.value,
      if (targetUserId != null) 'targetUserId': targetUserId,
      'exerciseIds': exerciseIds,
      'type': type.value,
      'rationale': rationale,
      if (studentExplanation != null) 'studentExplanation': studentExplanation,
      'confidence': confidence,
      'createdBy': createdBy,
      if (basis != null) 'basis': basis!.toMap(),
      'createdAt': Timestamp.fromDate(createdAt),
      'dismissed': dismissed,
      'usedInAssignment': usedInAssignment,
      if (assignmentId != null) 'assignmentId': assignmentId,
    };
  }

  bool get isForStudent => targetType == RecommendationTarget.student;
  bool get isForClass => targetType == RecommendationTarget.classWide;
}

/// Data snapshot that recommendation was based on
class RecommendationBasis {
  /// Mastery statistics snapshot
  final Map<String, double> masterySnapshot;
  
  /// Recent submission IDs that influenced this
  final List<String> recentSubmissions;
  
  /// Class settings at time of recommendation
  final Map<String, dynamic> classSettings;

  const RecommendationBasis({
    this.masterySnapshot = const {},
    this.recentSubmissions = const [],
    this.classSettings = const {},
  });

  factory RecommendationBasis.fromMap(Map<String, dynamic> data) {
    final masteryData = data['masterySnapshot'] as Map<String, dynamic>? ?? {};
    
    return RecommendationBasis(
      masterySnapshot: masteryData.map(
        (k, v) => MapEntry(k, (v as num).toDouble()),
      ),
      recentSubmissions: List<String>.from(data['recentSubmissions'] ?? []),
      classSettings: data['classSettings'] as Map<String, dynamic>? ?? {},
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'masterySnapshot': masterySnapshot,
      'recentSubmissions': recentSubmissions,
      'classSettings': classSettings,
    };
  }
}

/// Student's personalized "Recommended for you" item
class StudentRecommendation {
  final String exerciseId;
  final String exerciseTitle;
  final String route;
  final RecommendationType type;
  final String? explanation;
  final int priority; // Lower = higher priority
  final String? fromClassId;
  final String? fromClassName;

  const StudentRecommendation({
    required this.exerciseId,
    required this.exerciseTitle,
    required this.route,
    required this.type,
    this.explanation,
    this.priority = 50,
    this.fromClassId,
    this.fromClassName,
  });
}
