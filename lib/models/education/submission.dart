// lib/models/education/submission.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Submission status
enum SubmissionStatus {
  /// Student hasn't started
  notStarted('not_started'),
  
  /// Student has started but not submitted
  inProgress('in_progress'),
  
  /// Student has submitted
  submitted('submitted'),
  
  /// Teacher has graded (optional manual grading)
  graded('graded');

  final String value;
  const SubmissionStatus(this.value);

  static SubmissionStatus fromString(String? value) {
    switch (value) {
      case 'in_progress':
        return SubmissionStatus.inProgress;
      case 'submitted':
        return SubmissionStatus.submitted;
      case 'graded':
        return SubmissionStatus.graded;
      case 'not_started':
      default:
        return SubmissionStatus.notStarted;
    }
  }
}

/// Exercise progress status within a submission
enum ExerciseProgressStatus {
  notStarted('not_started'),
  inProgress('in_progress'),
  completed('completed');

  final String value;
  const ExerciseProgressStatus(this.value);

  static ExerciseProgressStatus fromString(String? value) {
    switch (value) {
      case 'in_progress':
        return ExerciseProgressStatus.inProgress;
      case 'completed':
        return ExerciseProgressStatus.completed;
      case 'not_started':
      default:
        return ExerciseProgressStatus.notStarted;
    }
  }
}

/// Progress for a single exercise within an assignment submission
class ExerciseProgress {
  final String exerciseId;
  final ExerciseProgressStatus status;
  final int score;
  final int maxScore;
  final int attempts;
  final int timeSpentSec;
  final DateTime? lastAt;

  const ExerciseProgress({
    required this.exerciseId,
    this.status = ExerciseProgressStatus.notStarted,
    this.score = 0,
    this.maxScore = 10,
    this.attempts = 0,
    this.timeSpentSec = 0,
    this.lastAt,
  });

  factory ExerciseProgress.fromMap(Map<String, dynamic> data) {
    return ExerciseProgress(
      exerciseId: data['exerciseId'] as String? ?? '',
      status: ExerciseProgressStatus.fromString(data['status'] as String?),
      score: data['score'] as int? ?? 0,
      maxScore: data['maxScore'] as int? ?? 10,
      attempts: data['attempts'] as int? ?? 0,
      timeSpentSec: data['timeSpentSec'] as int? ?? 0,
      lastAt: (data['lastAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'exerciseId': exerciseId,
      'status': status.value,
      'score': score,
      'maxScore': maxScore,
      'attempts': attempts,
      'timeSpentSec': timeSpentSec,
      if (lastAt != null) 'lastAt': Timestamp.fromDate(lastAt!),
    };
  }

  ExerciseProgress copyWith({
    String? exerciseId,
    ExerciseProgressStatus? status,
    int? score,
    int? maxScore,
    int? attempts,
    int? timeSpentSec,
    DateTime? lastAt,
  }) {
    return ExerciseProgress(
      exerciseId: exerciseId ?? this.exerciseId,
      status: status ?? this.status,
      score: score ?? this.score,
      maxScore: maxScore ?? this.maxScore,
      attempts: attempts ?? this.attempts,
      timeSpentSec: timeSpentSec ?? this.timeSpentSec,
      lastAt: lastAt ?? this.lastAt,
    );
  }

  bool get isCompleted => status == ExerciseProgressStatus.completed;
  double get percentage => maxScore > 0 ? (score / maxScore) * 100 : 0;
}

/// Student submission for an assignment
/// 
/// Stored at: classes/{classId}/assignments/{assignmentId}/submissions/{studentUid}
/// 
/// Tracks student progress and scores for each assignment
class Submission {
  final String assignmentId;
  final String studentUid;
  final SubmissionStatus status;
  
  /// Auto-calculated score from exercise results
  final int score;
  
  /// Maximum possible score
  final int maxScore;
  
  /// Number of attempts (for retry-enabled assignments)
  final int attempts;
  
  /// Total time spent in seconds
  final int timeSpentSec;
  
  /// Percentage score (0-100)
  double get percentage => maxScore > 0 ? (score / maxScore) * 100 : 0;
  
  /// When the student started
  final DateTime? startedAt;
  
  /// When the student submitted
  final DateTime? submittedAt;
  
  /// Last activity time
  final DateTime lastActivityAt;
  
  /// Teacher's grade override (null = use auto score)
  final int? gradedScore;
  
  /// Teacher's feedback
  final String? feedback;
  
  /// When teacher graded
  final DateTime? gradedAt;
  
  /// Who graded (teacher uid)
  final String? gradedBy;
  
  /// Progress for each exercise (keyed by exerciseId)
  final Map<String, ExerciseProgress> exerciseProgress;
  
  /// Legacy: Detailed breakdown by exercise (for compatibility)
  final Map<String, ExerciseResult> exerciseResults;
  
  /// Late submission flag
  final bool isLate;
  
  /// Event count for telemetry
  final int eventsCount;
  
  /// Version for future migrations
  final int version;

  const Submission({
    required this.assignmentId,
    required this.studentUid,
    required this.status,
    this.score = 0,
    this.maxScore = 100,
    this.attempts = 0,
    this.timeSpentSec = 0,
    this.startedAt,
    this.submittedAt,
    required this.lastActivityAt,
    this.gradedScore,
    this.feedback,
    this.gradedAt,
    this.gradedBy,
    this.exerciseProgress = const {},
    this.exerciseResults = const {},
    this.isLate = false,
    this.eventsCount = 0,
    this.version = 1,
  });

  factory Submission.fromFirestore(DocumentSnapshot doc, String assignmentId) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return Submission.fromMap(data, assignmentId, doc.id);
  }

  factory Submission.fromMap(Map<String, dynamic> data, String assignmentId, String studentUid) {
    // Parse exercise progress
    final progressData = data['exerciseProgress'] as Map<String, dynamic>? ?? {};
    final exerciseProgress = progressData.map(
      (key, value) => MapEntry(key, ExerciseProgress.fromMap(value as Map<String, dynamic>)),
    );
    
    // Parse legacy exercise results
    final resultsData = data['exerciseResults'] as Map<String, dynamic>? ?? {};
    final exerciseResults = resultsData.map(
      (key, value) => MapEntry(key, ExerciseResult.fromMap(value as Map<String, dynamic>)),
    );

    return Submission(
      assignmentId: assignmentId,
      studentUid: studentUid,
      status: SubmissionStatus.fromString(data['status'] as String?),
      score: data['score'] as int? ?? 0,
      maxScore: data['maxScore'] as int? ?? 100,
      attempts: data['attempts'] as int? ?? 0,
      timeSpentSec: data['timeSpentSec'] as int? ?? 0,
      startedAt: (data['startedAt'] as Timestamp?)?.toDate(),
      submittedAt: (data['submittedAt'] as Timestamp?)?.toDate(),
      lastActivityAt: (data['lastActivityAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      gradedScore: data['gradedScore'] as int?,
      feedback: data['feedback'] as String?,
      gradedAt: (data['gradedAt'] as Timestamp?)?.toDate(),
      gradedBy: data['gradedBy'] as String?,
      exerciseProgress: exerciseProgress,
      exerciseResults: exerciseResults,
      isLate: data['isLate'] as bool? ?? false,
      eventsCount: data['eventsCount'] as int? ?? 0,
      version: data['version'] as int? ?? 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'studentUid': studentUid,
      'status': status.value,
      'score': score,
      'maxScore': maxScore,
      'attempts': attempts,
      'timeSpentSec': timeSpentSec,
      if (startedAt != null) 'startedAt': Timestamp.fromDate(startedAt!),
      if (submittedAt != null) 'submittedAt': Timestamp.fromDate(submittedAt!),
      'lastActivityAt': Timestamp.fromDate(lastActivityAt),
      if (gradedScore != null) 'gradedScore': gradedScore,
      if (feedback != null) 'feedback': feedback,
      if (gradedAt != null) 'gradedAt': Timestamp.fromDate(gradedAt!),
      if (gradedBy != null) 'gradedBy': gradedBy,
      'exerciseProgress': exerciseProgress.map((k, v) => MapEntry(k, v.toMap())),
      'exerciseResults': exerciseResults.map((k, v) => MapEntry(k, v.toMap())),
      'isLate': isLate,
      'eventsCount': eventsCount,
      'version': version,
    };
  }

  Submission copyWith({
    String? assignmentId,
    String? studentUid,
    SubmissionStatus? status,
    int? score,
    int? maxScore,
    int? attempts,
    int? timeSpentSec,
    DateTime? startedAt,
    DateTime? submittedAt,
    DateTime? lastActivityAt,
    int? gradedScore,
    String? feedback,
    DateTime? gradedAt,
    String? gradedBy,
    Map<String, ExerciseProgress>? exerciseProgress,
    Map<String, ExerciseResult>? exerciseResults,
    bool? isLate,
    int? eventsCount,
    int? version,
  }) {
    return Submission(
      assignmentId: assignmentId ?? this.assignmentId,
      studentUid: studentUid ?? this.studentUid,
      status: status ?? this.status,
      score: score ?? this.score,
      maxScore: maxScore ?? this.maxScore,
      attempts: attempts ?? this.attempts,
      timeSpentSec: timeSpentSec ?? this.timeSpentSec,
      startedAt: startedAt ?? this.startedAt,
      submittedAt: submittedAt ?? this.submittedAt,
      lastActivityAt: lastActivityAt ?? this.lastActivityAt,
      gradedScore: gradedScore ?? this.gradedScore,
      feedback: feedback ?? this.feedback,
      gradedAt: gradedAt ?? this.gradedAt,
      gradedBy: gradedBy ?? this.gradedBy,
      exerciseProgress: exerciseProgress ?? this.exerciseProgress,
      exerciseResults: exerciseResults ?? this.exerciseResults,
      isLate: isLate ?? this.isLate,
      eventsCount: eventsCount ?? this.eventsCount,
      version: version ?? this.version,
    );
  }

  /// Effective score (graded override or auto score)
  int get effectiveScore => gradedScore ?? score;

  bool get isSubmitted => status == SubmissionStatus.submitted || status == SubmissionStatus.graded;
  bool get isGraded => status == SubmissionStatus.graded;
  bool get hasStarted => status != SubmissionStatus.notStarted;

  /// Number of exercises completed (from exerciseProgress)
  int get completedExercises => exerciseProgress.values
      .where((p) => p.status == ExerciseProgressStatus.completed).length;

  /// Total number of exercises
  int get totalExercises => exerciseProgress.length;

  /// Completion percentage
  double get completionPercentage => 
      totalExercises > 0 ? (completedExercises / totalExercises) * 100 : 0;
  
  /// Total time spent as Duration
  Duration get totalTimeSpent => Duration(seconds: timeSpentSec);
}

/// Result for a single exercise within an assignment (legacy compatibility)
class ExerciseResult {
  final String exerciseId;
  final bool completed;
  final int score;
  final int maxScore;
  final int attempts;
  final Duration? timeSpent;
  final DateTime? completedAt;
  
  /// Detailed answers (optional, for review)
  final List<dynamic>? answers;

  const ExerciseResult({
    required this.exerciseId,
    this.completed = false,
    this.score = 0,
    this.maxScore = 10,
    this.attempts = 0,
    this.timeSpent,
    this.completedAt,
    this.answers,
  });

  factory ExerciseResult.fromMap(Map<String, dynamic> data) {
    return ExerciseResult(
      exerciseId: data['exerciseId'] as String? ?? '',
      completed: data['completed'] as bool? ?? false,
      score: data['score'] as int? ?? 0,
      maxScore: data['maxScore'] as int? ?? 10,
      attempts: data['attempts'] as int? ?? 0,
      timeSpent: data['timeSpentMs'] != null 
          ? Duration(milliseconds: data['timeSpentMs'] as int)
          : null,
      completedAt: (data['completedAt'] as Timestamp?)?.toDate(),
      answers: data['answers'] as List<dynamic>?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'exerciseId': exerciseId,
      'completed': completed,
      'score': score,
      'maxScore': maxScore,
      'attempts': attempts,
      if (timeSpent != null) 'timeSpentMs': timeSpent!.inMilliseconds,
      if (completedAt != null) 'completedAt': Timestamp.fromDate(completedAt!),
      if (answers != null) 'answers': answers,
    };
  }

  ExerciseResult copyWith({
    String? exerciseId,
    bool? completed,
    int? score,
    int? maxScore,
    int? attempts,
    Duration? timeSpent,
    DateTime? completedAt,
    List<dynamic>? answers,
  }) {
    return ExerciseResult(
      exerciseId: exerciseId ?? this.exerciseId,
      completed: completed ?? this.completed,
      score: score ?? this.score,
      maxScore: maxScore ?? this.maxScore,
      attempts: attempts ?? this.attempts,
      timeSpent: timeSpent ?? this.timeSpent,
      completedAt: completedAt ?? this.completedAt,
      answers: answers ?? this.answers,
    );
  }

  double get percentage => maxScore > 0 ? (score / maxScore) * 100 : 0;
}
