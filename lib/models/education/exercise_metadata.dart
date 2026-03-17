// lib/models/education/exercise_metadata.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Exercise metadata for recommendations and filtering
/// 
/// Stored at: exercises/{exerciseId}
/// 
/// This metadata enables the deterministic recommendation engine
class ExerciseMetadata {
  final String id;
  
  /// Primary topic (e.g., "frequency", "amplitude", "harmonics")
  final String topic;
  
  /// Secondary topics (for multi-concept exercises)
  final List<String> topics;
  
  /// Minimum grade level (1-12)
  final int gradeMin;
  
  /// Maximum grade level (1-12)
  final int gradeMax;
  
  /// Difficulty level (1-5)
  final int difficulty;
  
  /// Prerequisites (skill IDs that should be mastered first)
  final List<String> prerequisites;
  
  /// Estimated completion time in minutes
  final int estimatedMinutes;
  
  /// Exercise type
  final String type;
  
  /// Display title
  final String title;
  
  /// Brief description
  final String? description;
  
  /// Tags for filtering
  final List<String> tags;
  
  /// Whether exercise is active
  final bool active;
  
  /// Order within topic (for sequential exercises)
  final int order;
  
  /// Path in the app (e.g., "/learn/elementary/tone_recognition")
  final String route;
  
  /// Skill IDs that this exercise teaches/tests
  final List<String> skillIds;

  const ExerciseMetadata({
    required this.id,
    required this.topic,
    this.topics = const [],
    required this.gradeMin,
    required this.gradeMax,
    required this.difficulty,
    this.prerequisites = const [],
    this.estimatedMinutes = 5,
    required this.type,
    required this.title,
    this.description,
    this.tags = const [],
    this.active = true,
    this.order = 0,
    required this.route,
    this.skillIds = const [],
  });

  factory ExerciseMetadata.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ExerciseMetadata.fromMap(data, doc.id);
  }

  factory ExerciseMetadata.fromMap(Map<String, dynamic> data, String docId) {
    return ExerciseMetadata(
      id: docId,
      topic: data['topic'] as String? ?? 'general',
      topics: List<String>.from(data['topics'] ?? []),
      gradeMin: data['gradeMin'] as int? ?? 1,
      gradeMax: data['gradeMax'] as int? ?? 12,
      difficulty: data['difficulty'] as int? ?? 3,
      prerequisites: List<String>.from(data['prerequisites'] ?? []),
      estimatedMinutes: data['estimatedMinutes'] as int? ?? 5,
      type: data['type'] as String? ?? 'interactive',
      title: data['title'] as String? ?? '',
      description: data['description'] as String?,
      tags: List<String>.from(data['tags'] ?? []),
      active: data['active'] as bool? ?? true,
      order: data['order'] as int? ?? 0,
      route: data['route'] as String? ?? '',
      skillIds: List<String>.from(data['skillIds'] ?? []),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'topic': topic,
      'topics': topics,
      'gradeMin': gradeMin,
      'gradeMax': gradeMax,
      'difficulty': difficulty,
      'prerequisites': prerequisites,
      'estimatedMinutes': estimatedMinutes,
      'type': type,
      'title': title,
      if (description != null) 'description': description,
      'tags': tags,
      'active': active,
      'order': order,
      'route': route,
      'skillIds': skillIds,
    };
  }

  /// Check if exercise is appropriate for a grade level
  bool isAppropriateForGrade(int grade) {
    return grade >= gradeMin && grade <= gradeMax;
  }

  /// All topics including primary
  List<String> get allTopics {
    final all = <String>{topic, ...topics};
    return all.toList();
  }
}

/// Skill definition for mastery tracking
/// 
/// Stored at: skills/{skillId}
class Skill {
  final String id;
  final String name;
  final String? description;
  final String topic;
  final List<String> prerequisiteSkills;
  final int difficultyLevel;

  const Skill({
    required this.id,
    required this.name,
    this.description,
    required this.topic,
    this.prerequisiteSkills = const [],
    this.difficultyLevel = 1,
  });

  factory Skill.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return Skill(
      id: doc.id,
      name: data['name'] as String? ?? '',
      description: data['description'] as String?,
      topic: data['topic'] as String? ?? '',
      prerequisiteSkills: List<String>.from(data['prerequisiteSkills'] ?? []),
      difficultyLevel: data['difficultyLevel'] as int? ?? 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      if (description != null) 'description': description,
      'topic': topic,
      'prerequisiteSkills': prerequisiteSkills,
      'difficultyLevel': difficultyLevel,
    };
  }
}
