// lib/models/education/assignment.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Assignment status
enum AssignmentStatus {
  /// Assignment is in draft mode (not visible to students)
  draft('draft'),
  
  /// Assignment is published and visible to students
  published('published'),
  
  /// Assignment is archived
  archived('archived');

  final String value;
  const AssignmentStatus(this.value);

  static AssignmentStatus fromString(String? value) {
    switch (value) {
      case 'draft':
        return AssignmentStatus.draft;
      case 'archived':
        return AssignmentStatus.archived;
      case 'published':
      default:
        return AssignmentStatus.published;
    }
  }
}

/// Assignment visibility scope
enum AssignmentVisibility {
  classOnly('classOnly');

  final String value;
  const AssignmentVisibility(this.value);

  static AssignmentVisibility fromString(String? value) {
    switch (value) {
      case 'classOnly':
      default:
        return AssignmentVisibility.classOnly;
    }
  }
}

/// Education level for assignments
enum AssignmentLevel {
  grundschule('grundschule'),
  mittelstufe('mittelstufe'),
  oberstufe('oberstufe'),
  mixed('mixed');

  final String value;
  const AssignmentLevel(this.value);

  static AssignmentLevel fromString(String? value) {
    switch (value) {
      case 'grundschule':
        return AssignmentLevel.grundschule;
      case 'mittelstufe':
        return AssignmentLevel.mittelstufe;
      case 'oberstufe':
        return AssignmentLevel.oberstufe;
      case 'mixed':
      default:
        return AssignmentLevel.mixed;
    }
  }
}

/// Cached statistics for an assignment (denormalized for performance)
class AssignmentStatsCache {
  final int totalStudents;
  final int notStartedCount;
  final int inProgressCount;
  final int submittedCount;
  final double avgScore;
  final double avgTimeSpentSec;
  final Map<String, double> perExerciseAvgScore;
  final DateTime? lastUpdated;

  const AssignmentStatsCache({
    this.totalStudents = 0,
    this.notStartedCount = 0,
    this.inProgressCount = 0,
    this.submittedCount = 0,
    this.avgScore = 0,
    this.avgTimeSpentSec = 0,
    this.perExerciseAvgScore = const {},
    this.lastUpdated,
  });

  factory AssignmentStatsCache.fromMap(Map<String, dynamic>? data) {
    if (data == null) return const AssignmentStatsCache();
    return AssignmentStatsCache(
      totalStudents: data['totalStudents'] as int? ?? 0,
      notStartedCount: data['notStartedCount'] as int? ?? 0,
      inProgressCount: data['inProgressCount'] as int? ?? 0,
      submittedCount: data['submittedCount'] as int? ?? 0,
      avgScore: (data['avgScore'] as num?)?.toDouble() ?? 0,
      avgTimeSpentSec: (data['avgTimeSpentSec'] as num?)?.toDouble() ?? 0,
      perExerciseAvgScore: (data['perExerciseAvgScore'] as Map<String, dynamic>?)
          ?.map((k, v) => MapEntry(k, (v as num).toDouble())) ?? {},
      lastUpdated: (data['lastUpdated'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'totalStudents': totalStudents,
      'notStartedCount': notStartedCount,
      'inProgressCount': inProgressCount,
      'submittedCount': submittedCount,
      'avgScore': avgScore,
      'avgTimeSpentSec': avgTimeSpentSec,
      'perExerciseAvgScore': perExerciseAvgScore,
      if (lastUpdated != null) 'lastUpdated': Timestamp.fromDate(lastUpdated!),
    };
  }

  double get completionRate => 
      totalStudents > 0 ? (submittedCount / totalStudents) * 100 : 0;
}

/// Assignment model for class work
/// 
/// Stored at: classes/{classId}/assignments/{assignmentId}
/// 
/// Assignments link exercises to classes with optional due dates
class Assignment {
  final String id;
  final String classId;
  
  /// Teacher who created the assignment
  final String createdBy;
  
  /// Assignment title
  final String title;
  
  /// Optional description/instructions
  final String? description;
  
  /// List of exercise IDs included in this assignment
  final List<String> exerciseIds;
  
  /// Education level (derived from exercises or explicit)
  final AssignmentLevel level;
  
  /// Optional due date
  final DateTime? dueAt;
  
  /// When the assignment becomes visible (null = immediately)
  final DateTime? availableAt;
  
  final AssignmentStatus status;
  
  /// Whether late submissions are allowed
  final bool allowLateSubmissions;
  
  /// Visibility scope (future-proof)
  final AssignmentVisibility visibility;
  
  /// Points per exercise (for grading)
  final int pointsPerExercise;
  
  /// Maximum score possible
  final int maxScore;
  
  /// Whether students can see correct answers after submission
  final bool showAnswersAfterSubmission;
  
  /// Whether students can retry exercises
  final bool allowRetry;
  
  /// Maximum number of attempts (null = unlimited)
  final int? maxAttempts;
  
  /// Optional tags for organization
  final List<String> tags;
  
  final DateTime createdAt;
  final DateTime? updatedAt;
  
  /// Denormalized counts for quick display
  final int submissionCount;
  final int completedCount;
  
  /// Cached statistics for performance
  final AssignmentStatsCache? statsCache;

  const Assignment({
    required this.id,
    required this.classId,
    required this.createdBy,
    required this.title,
    this.description,
    required this.exerciseIds,
    this.level = AssignmentLevel.mixed,
    this.dueAt,
    this.availableAt,
    required this.status,
    this.allowLateSubmissions = true,
    this.visibility = AssignmentVisibility.classOnly,
    this.pointsPerExercise = 10,
    this.maxScore = 100,
    this.showAnswersAfterSubmission = false,
    this.allowRetry = true,
    this.maxAttempts,
    this.tags = const [],
    required this.createdAt,
    this.updatedAt,
    this.submissionCount = 0,
    this.completedCount = 0,
    this.statsCache,
  });

  factory Assignment.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return Assignment.fromMap(data, doc.id);
  }

  factory Assignment.fromMap(Map<String, dynamic> data, String docId) {
    final exerciseIds = List<String>.from(data['exerciseIds'] ?? []);
    final pointsPerExercise = data['pointsPerExercise'] as int? ?? 10;
    
    return Assignment(
      id: docId,
      classId: data['classId'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
      title: data['title'] as String? ?? '',
      description: data['description'] as String?,
      exerciseIds: exerciseIds,
      level: AssignmentLevel.fromString(data['level'] as String?),
      dueAt: (data['dueAt'] as Timestamp?)?.toDate(),
      availableAt: (data['availableAt'] as Timestamp?)?.toDate(),
      status: AssignmentStatus.fromString(data['status'] as String?),
      allowLateSubmissions: data['allowLateSubmissions'] as bool? ?? true,
      visibility: AssignmentVisibility.fromString(data['visibility'] as String?),
      pointsPerExercise: pointsPerExercise,
      maxScore: data['maxScore'] as int? ?? (exerciseIds.length * pointsPerExercise),
      showAnswersAfterSubmission: data['showAnswersAfterSubmission'] as bool? ?? false,
      allowRetry: data['allowRetry'] as bool? ?? true,
      maxAttempts: data['maxAttempts'] as int?,
      tags: List<String>.from(data['tags'] ?? []),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
      submissionCount: data['submissionCount'] as int? ?? 0,
      completedCount: data['completedCount'] as int? ?? 0,
      statsCache: AssignmentStatsCache.fromMap(data['statsCache'] as Map<String, dynamic>?),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'classId': classId,
      'createdBy': createdBy,
      'title': title,
      if (description != null) 'description': description,
      'exerciseIds': exerciseIds,
      'level': level.value,
      if (dueAt != null) 'dueAt': Timestamp.fromDate(dueAt!),
      if (availableAt != null) 'availableAt': Timestamp.fromDate(availableAt!),
      'status': status.value,
      'allowLateSubmissions': allowLateSubmissions,
      'visibility': visibility.value,
      'pointsPerExercise': pointsPerExercise,
      'maxScore': maxScore,
      'showAnswersAfterSubmission': showAnswersAfterSubmission,
      'allowRetry': allowRetry,
      if (maxAttempts != null) 'maxAttempts': maxAttempts,
      'tags': tags,
      'createdAt': Timestamp.fromDate(createdAt),
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
      'submissionCount': submissionCount,
      'completedCount': completedCount,
      if (statsCache != null) 'statsCache': statsCache!.toMap(),
    };
  }

  Assignment copyWith({
    String? id,
    String? classId,
    String? createdBy,
    String? title,
    String? description,
    List<String>? exerciseIds,
    AssignmentLevel? level,
    DateTime? dueAt,
    DateTime? availableAt,
    AssignmentStatus? status,
    bool? allowLateSubmissions,
    AssignmentVisibility? visibility,
    int? pointsPerExercise,
    int? maxScore,
    bool? showAnswersAfterSubmission,
    bool? allowRetry,
    int? maxAttempts,
    List<String>? tags,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? submissionCount,
    int? completedCount,
    AssignmentStatsCache? statsCache,
  }) {
    return Assignment(
      id: id ?? this.id,
      classId: classId ?? this.classId,
      createdBy: createdBy ?? this.createdBy,
      title: title ?? this.title,
      description: description ?? this.description,
      exerciseIds: exerciseIds ?? this.exerciseIds,
      level: level ?? this.level,
      dueAt: dueAt ?? this.dueAt,
      availableAt: availableAt ?? this.availableAt,
      status: status ?? this.status,
      allowLateSubmissions: allowLateSubmissions ?? this.allowLateSubmissions,
      visibility: visibility ?? this.visibility,
      pointsPerExercise: pointsPerExercise ?? this.pointsPerExercise,
      maxScore: maxScore ?? this.maxScore,
      showAnswersAfterSubmission: showAnswersAfterSubmission ?? this.showAnswersAfterSubmission,
      allowRetry: allowRetry ?? this.allowRetry,
      maxAttempts: maxAttempts ?? this.maxAttempts,
      tags: tags ?? this.tags,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      submissionCount: submissionCount ?? this.submissionCount,
      completedCount: completedCount ?? this.completedCount,
      statsCache: statsCache ?? this.statsCache,
    );
  }

  bool get isPublished => status == AssignmentStatus.published;
  bool get isDraft => status == AssignmentStatus.draft;
  bool get isArchived => status == AssignmentStatus.archived;

  bool get isAvailable {
    if (!isPublished) return false;
    if (availableAt != null && DateTime.now().isBefore(availableAt!)) return false;
    return true;
  }

  bool get isPastDue {
    if (dueAt == null) return false;
    return DateTime.now().isAfter(dueAt!);
  }

  int get exerciseCount => exerciseIds.length;

  /// Time remaining until due date
  Duration? get timeRemaining {
    if (dueAt == null) return null;
    final remaining = dueAt!.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }
}
