// lib/models/learning_progress.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Status of an exercise
enum ExerciseStatus {
  /// Exercise has not been started yet
  notStarted,

  /// User has started but not completed the exercise
  inProgress,

  /// User has successfully completed the exercise
  completed,
}

/// Represents the progress of a single exercise
class ExerciseProgress {
  final String exerciseId;
  final String levelId; // e.g., 'grundschule', 'mittelstufe'
  final ExerciseStatus status;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? lastAttemptAt;
  final int attemptCount;
  final int? bestScore;
  final int? bestAccuracy;
  final Map<String, dynamic>? metadata; // For exercise-specific data

  ExerciseProgress({
    required this.exerciseId,
    required this.levelId,
    this.status = ExerciseStatus.notStarted,
    this.startedAt,
    this.completedAt,
    this.lastAttemptAt,
    this.attemptCount = 0,
    this.bestScore,
    this.bestAccuracy,
    this.metadata,
  });

  /// Whether this exercise is marked as completed
  bool get isCompleted => status == ExerciseStatus.completed;

  /// Whether this exercise has been started but not completed
  bool get isInProgress => status == ExerciseStatus.inProgress;

  /// Whether this exercise has not been started
  bool get isNotStarted => status == ExerciseStatus.notStarted;

  /// Create a copy with updated values
  ExerciseProgress copyWith({
    String? exerciseId,
    String? levelId,
    ExerciseStatus? status,
    DateTime? startedAt,
    DateTime? completedAt,
    DateTime? lastAttemptAt,
    int? attemptCount,
    int? bestScore,
    int? bestAccuracy,
    Map<String, dynamic>? metadata,
  }) {
    return ExerciseProgress(
      exerciseId: exerciseId ?? this.exerciseId,
      levelId: levelId ?? this.levelId,
      status: status ?? this.status,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
      attemptCount: attemptCount ?? this.attemptCount,
      bestScore: bestScore ?? this.bestScore,
      bestAccuracy: bestAccuracy ?? this.bestAccuracy,
      metadata: metadata ?? this.metadata,
    );
  }

  /// Convert to Firestore document
  Map<String, dynamic> toMap() {
    return {
      'exerciseId': exerciseId,
      'levelId': levelId,
      'status': status.name,
      'startedAt': startedAt != null ? Timestamp.fromDate(startedAt!) : null,
      'completedAt':
          completedAt != null ? Timestamp.fromDate(completedAt!) : null,
      'lastAttemptAt':
          lastAttemptAt != null ? Timestamp.fromDate(lastAttemptAt!) : null,
      'attemptCount': attemptCount,
      'bestScore': bestScore,
      'bestAccuracy': bestAccuracy,
      'metadata': metadata,
    };
  }

  /// Create from Firestore document
  factory ExerciseProgress.fromMap(Map<String, dynamic> map) {
    return ExerciseProgress(
      exerciseId: map['exerciseId'] as String,
      levelId: map['levelId'] as String,
      status: ExerciseStatus.values.firstWhere(
        (e) => e.name == map['status'],
        orElse: () => ExerciseStatus.notStarted,
      ),
      startedAt: (map['startedAt'] as Timestamp?)?.toDate(),
      completedAt: (map['completedAt'] as Timestamp?)?.toDate(),
      lastAttemptAt: (map['lastAttemptAt'] as Timestamp?)?.toDate(),
      attemptCount: map['attemptCount'] as int? ?? 0,
      bestScore: map['bestScore'] as int?,
      bestAccuracy: map['bestAccuracy'] as int?,
      metadata: map['metadata'] as Map<String, dynamic>?,
    );
  }
}

/// Represents overall learning progress for a user
class LearningProgress {
  final Map<String, ExerciseProgress> exercises;
  final DateTime? lastActivityAt;
  final int totalExercisesCompleted;
  final int totalExercisesStarted;

  LearningProgress({
    Map<String, ExerciseProgress>? exercises,
    this.lastActivityAt,
    this.totalExercisesCompleted = 0,
    this.totalExercisesStarted = 0,
  }) : exercises = exercises ?? {};

  /// Get progress for a specific exercise
  ExerciseProgress? getExerciseProgress(String exerciseId) {
    return exercises[exerciseId];
  }

  /// Get all completed exercises
  List<ExerciseProgress> get completedExercises {
    return exercises.values.where((e) => e.isCompleted).toList();
  }

  /// Get all in-progress exercises
  List<ExerciseProgress> get inProgressExercises {
    return exercises.values.where((e) => e.isInProgress).toList();
  }

  /// Get exercises for a specific level
  List<ExerciseProgress> getExercisesForLevel(String levelId) {
    return exercises.values.where((e) => e.levelId == levelId).toList();
  }

  /// Get completed exercises for a specific level
  int getCompletedCountForLevel(String levelId) {
    return exercises.values
        .where((e) => e.levelId == levelId && e.isCompleted)
        .length;
  }

  /// Get in-progress exercises for a specific level
  int getInProgressCountForLevel(String levelId) {
    return exercises.values
        .where((e) => e.levelId == levelId && e.isInProgress)
        .length;
  }

  /// Get the most recent in-progress exercise (to continue)
  ExerciseProgress? get mostRecentInProgress {
    final inProgress = inProgressExercises;
    if (inProgress.isEmpty) return null;

    inProgress.sort((a, b) {
      final aTime = a.lastAttemptAt ?? a.startedAt ?? DateTime(1970);
      final bTime = b.lastAttemptAt ?? b.startedAt ?? DateTime(1970);
      return bTime.compareTo(aTime);
    });

    return inProgress.first;
  }

  /// Get the next uncompleted exercise from a list
  String? getNextUncompletedExercise(List<String> exerciseOrder) {
    for (final exerciseId in exerciseOrder) {
      final progress = exercises[exerciseId];
      if (progress == null || !progress.isCompleted) {
        return exerciseId;
      }
    }
    return null; // All completed
  }
}

/// Static data about available exercises
class ExerciseDefinition {
  final String id;
  final String levelId;
  final String titleKey;
  final String descriptionKey;
  final int order;
  final bool isEnabled;

  const ExerciseDefinition({
    required this.id,
    required this.levelId,
    required this.titleKey,
    required this.descriptionKey,
    required this.order,
    this.isEnabled = true,
  });
}

/// All available exercises in the app
class ExerciseRegistry {
  static const List<ExerciseDefinition> grundschuleExercises = [
    ExerciseDefinition(
      id: 'high_low_tones',
      levelId: 'grundschule',
      titleKey: 'high_low_tones',
      descriptionKey: 'high_low_tones_desc',
      order: 0,
    ),
  ];

  static const List<ExerciseDefinition> mittelstufeExercises = [
    ExerciseDefinition(
      id: 'build_steamflow',
      levelId: 'mittelstufe',
      titleKey: 'build_steamflow_title',
      descriptionKey: 'build_steamflow_full_desc',
      order: 0,
    ),
    ExerciseDefinition(
      id: 'sound-propagation',
      levelId: 'mittelstufe',
      titleKey: 'schallausbreitung_title',
      descriptionKey: 'schallausbreitung_full_desc',
      order: 1,
    ),
    ExerciseDefinition(
      id: 'harmonics',
      levelId: 'mittelstufe',
      titleKey: 'harmonics_title',
      descriptionKey: 'harmonics_full_desc',
      order: 2,
    ),
    ExerciseDefinition(
      id: 'sound-speed',
      levelId: 'mittelstufe',
      titleKey: 'speed_of_sound_title',
      descriptionKey: 'speed_of_sound_full_desc',
      order: 3,
    ),
  ];

  static const List<ExerciseDefinition> oberstufeExercises = [
    ExerciseDefinition(
      id: 'beat',
      levelId: 'oberstufe',
      titleKey: 'beat_title',
      descriptionKey: 'beat_full_desc',
      order: 0,
    ),
  ];

  /// Get all exercises for a level
  static List<ExerciseDefinition> getExercisesForLevel(String levelId) {
    switch (levelId) {
      case 'grundschule':
        return grundschuleExercises;
      case 'mittelstufe':
        return mittelstufeExercises;
      case 'oberstufe':
        return oberstufeExercises;
      default:
        return [];
    }
  }

  /// Get exercise IDs in order for a level
  static List<String> getExerciseOrderForLevel(String levelId) {
    return getExercisesForLevel(levelId).map((e) => e.id).toList();
  }

  /// Get total number of exercises for a level
  static int getTotalExercisesForLevel(String levelId) {
    return getExercisesForLevel(levelId).where((e) => e.isEnabled).length;
  }

  /// Get all enabled levels
  static List<String> get enabledLevels => ['grundschule', 'mittelstufe', 'oberstufe'];

  /// Get all exercises
  static List<ExerciseDefinition> get allExercises => [
        ...grundschuleExercises,
        ...mittelstufeExercises,
        ...oberstufeExercises,
      ];
}
