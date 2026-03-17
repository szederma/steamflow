// lib/services/assignment_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/education/education_models.dart';
import 'submission_service.dart';

/// Service for managing assignments
/// 
/// Assignments are stored at: classes/{classId}/assignments/{assignmentId}
class AssignmentService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final SubmissionService _submissionService = SubmissionService();

  // Singleton pattern
  static final AssignmentService _instance = AssignmentService._internal();
  factory AssignmentService() => _instance;
  AssignmentService._internal();
  static AssignmentService get instance => _instance;

  // Collection reference helper
  CollectionReference<Map<String, dynamic>> _assignmentsRef(String classId) {
    return _db
        .collection('classes')
        .doc(classId)
        .collection('assignments');
  }

  // ============================================================================
  // ASSIGNMENT CRUD OPERATIONS
  // ============================================================================

  /// Create a new assignment
  Future<Assignment> createAssignment({
    required String classId,
    required String createdBy,
    required String title,
    String? description,
    required List<String> exerciseIds,
    AssignmentLevel level = AssignmentLevel.mixed,
    DateTime? dueAt,
    DateTime? availableAt,
    AssignmentStatus status = AssignmentStatus.draft,
    bool allowLateSubmissions = true,
    int pointsPerExercise = 10,
    bool showAnswersAfterSubmission = false,
    bool allowRetry = true,
    int? maxAttempts,
    List<String> tags = const [],
  }) async {
    try {
      final now = DateTime.now();
      final maxScore = exerciseIds.length * pointsPerExercise;

      final assignment = Assignment(
        id: '', // Will be set by Firestore
        classId: classId,
        createdBy: createdBy,
        title: title,
        description: description,
        exerciseIds: exerciseIds,
        level: level,
        dueAt: dueAt,
        availableAt: availableAt,
        status: status,
        allowLateSubmissions: allowLateSubmissions,
        pointsPerExercise: pointsPerExercise,
        maxScore: maxScore,
        showAnswersAfterSubmission: showAnswersAfterSubmission,
        allowRetry: allowRetry,
        maxAttempts: maxAttempts,
        tags: tags,
        createdAt: now,
      );

      final docRef = await _assignmentsRef(classId).add(assignment.toMap());

      debugPrint('AssignmentService: Created assignment ${docRef.id} in class $classId');

      return assignment.copyWith(id: docRef.id);
    } catch (e) {
      debugPrint('AssignmentService.createAssignment: Error - $e');
      rethrow;
    }
  }

  /// Get an assignment by ID
  Future<Assignment?> getAssignment(String classId, String assignmentId) async {
    try {
      final doc = await _assignmentsRef(classId).doc(assignmentId).get();
      if (!doc.exists) return null;
      return Assignment.fromFirestore(doc);
    } catch (e) {
      debugPrint('AssignmentService.getAssignment: Error - $e');
      return null;
    }
  }

  /// Watch an assignment in real-time
  Stream<Assignment?> watchAssignment(String classId, String assignmentId) {
    return _assignmentsRef(classId).doc(assignmentId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return Assignment.fromFirestore(doc);
    });
  }

  /// Get all assignments for a class (real-time stream)
  Stream<List<Assignment>> watchClassAssignments(String classId) {
    return _assignmentsRef(classId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Assignment.fromFirestore(doc)).toList());
  }

  /// Get published assignments for a class (student view)
  Stream<List<Assignment>> watchPublishedAssignments(String classId) {
    return _assignmentsRef(classId)
        .where('status', isEqualTo: AssignmentStatus.published.value)
        .snapshots()
        .map((snapshot) {
          final assignments = snapshot.docs
              .map((doc) => Assignment.fromFirestore(doc))
              .toList();
          // Sort by due date, null dates at the end
          assignments.sort((a, b) {
            if (a.dueAt == null && b.dueAt == null) {
              return b.createdAt.compareTo(a.createdAt);
            }
            if (a.dueAt == null) return 1;
            if (b.dueAt == null) return -1;
            return a.dueAt!.compareTo(b.dueAt!);
          });
          return assignments;
        });
  }

  /// Get active (non-archived) assignments for a class
  Stream<List<Assignment>> watchActiveAssignments(String classId) {
    return _assignmentsRef(classId)
        .where('status', whereIn: [
          AssignmentStatus.draft.value,
          AssignmentStatus.published.value,
        ])
        .snapshots()
        .map((snapshot) {
          final assignments = snapshot.docs
              .map((doc) => Assignment.fromFirestore(doc))
              .toList();
          // Sort by due date, null dates at the end
          assignments.sort((a, b) {
            if (a.dueAt == null && b.dueAt == null) {
              return b.createdAt.compareTo(a.createdAt);
            }
            if (a.dueAt == null) return 1;
            if (b.dueAt == null) return -1;
            return a.dueAt!.compareTo(b.dueAt!);
          });
          return assignments;
        });
  }

  /// Update an assignment
  Future<void> updateAssignment(
    String classId,
    String assignmentId,
    Map<String, dynamic> updates,
  ) async {
    try {
      updates['updatedAt'] = FieldValue.serverTimestamp();
      await _assignmentsRef(classId).doc(assignmentId).update(updates);
      debugPrint('AssignmentService: Updated assignment $assignmentId');
    } catch (e) {
      debugPrint('AssignmentService.updateAssignment: Error - $e');
      rethrow;
    }
  }

  /// Update assignment fields
  Future<void> updateAssignmentFields({
    required String classId,
    required String assignmentId,
    String? title,
    String? description,
    List<String>? exerciseIds,
    AssignmentLevel? level,
    DateTime? dueAt,
    bool? allowLateSubmissions,
    bool? allowRetry,
    int? maxAttempts,
    int? pointsPerExercise,
  }) async {
    final updates = <String, dynamic>{};
    
    if (title != null) updates['title'] = title;
    if (description != null) updates['description'] = description;
    if (exerciseIds != null) {
      updates['exerciseIds'] = exerciseIds;
      if (pointsPerExercise != null) {
        updates['maxScore'] = exerciseIds.length * pointsPerExercise;
      }
    }
    if (level != null) updates['level'] = level.value;
    if (dueAt != null) updates['dueAt'] = Timestamp.fromDate(dueAt);
    if (allowLateSubmissions != null) updates['allowLateSubmissions'] = allowLateSubmissions;
    if (allowRetry != null) updates['allowRetry'] = allowRetry;
    if (maxAttempts != null) updates['maxAttempts'] = maxAttempts;
    if (pointsPerExercise != null) updates['pointsPerExercise'] = pointsPerExercise;

    if (updates.isNotEmpty) {
      await updateAssignment(classId, assignmentId, updates);
    }
  }

  /// Publish an assignment
  Future<void> publishAssignment(String classId, String assignmentId) async {
    await updateAssignment(classId, assignmentId, {
      'status': AssignmentStatus.published.value,
    });
    debugPrint('AssignmentService: Published assignment $assignmentId');
  }

  /// Unpublish (back to draft)
  Future<void> unpublishAssignment(String classId, String assignmentId) async {
    await updateAssignment(classId, assignmentId, {
      'status': AssignmentStatus.draft.value,
    });
  }

  /// Archive an assignment
  Future<void> archiveAssignment(String classId, String assignmentId) async {
    await updateAssignment(classId, assignmentId, {
      'status': AssignmentStatus.archived.value,
    });
    debugPrint('AssignmentService: Archived assignment $assignmentId');
  }

  /// Unarchive an assignment
  Future<void> unarchiveAssignment(String classId, String assignmentId) async {
    await updateAssignment(classId, assignmentId, {
      'status': AssignmentStatus.published.value,
    });
  }

  /// Delete an assignment permanently
  Future<void> deleteAssignment(String classId, String assignmentId) async {
    try {
      // Delete all submissions first
      final submissionsSnapshot = await _assignmentsRef(classId)
          .doc(assignmentId)
          .collection('submissions')
          .get();

      final batch = _db.batch();

      for (final doc in submissionsSnapshot.docs) {
        batch.delete(doc.reference);
      }

      batch.delete(_assignmentsRef(classId).doc(assignmentId));

      await batch.commit();

      debugPrint('AssignmentService: Deleted assignment $assignmentId');
    } catch (e) {
      debugPrint('AssignmentService.deleteAssignment: Error - $e');
      rethrow;
    }
  }

  /// Get all submissions for a specific assignment (for teacher gradebook)
  Future<List<Submission>> getSubmissionsForAssignment({
    required String classId,
    required String assignmentId,
  }) async {
    try {
      final snapshot = await _assignmentsRef(classId)
          .doc(assignmentId)
          .collection('submissions')
          .get();
      
      return snapshot.docs
          .map((doc) => Submission.fromFirestore(doc, assignmentId))
          .toList();
    } catch (e) {
      debugPrint('AssignmentService.getSubmissionsForAssignment: Error - $e');
      return [];
    }
  }

  // ============================================================================
  // MULTI-CLASS QUERIES (for student To-Do)
  // ============================================================================

  /// Get "To Do" assignments for a student across all enrolled classes
  Future<List<AssignmentWithSubmission>> getStudentToDo({
    required String studentUid,
    required List<String> classIds,
    int daysAhead = 7,
  }) async {
    if (classIds.isEmpty) return [];

    try {
      final now = DateTime.now();
      final cutoff = now.add(Duration(days: daysAhead));
      final results = <AssignmentWithSubmission>[];

      for (final classId in classIds) {
        // Get published assignments for this class
        final assignmentsSnapshot = await _assignmentsRef(classId)
            .where('status', isEqualTo: AssignmentStatus.published.value)
            .get();

        for (final doc in assignmentsSnapshot.docs) {
          final assignment = Assignment.fromFirestore(doc);

          // Filter by due date (include null due dates as "ongoing")
          // Skip if due date is more than daysAhead away
          if (assignment.dueAt != null && assignment.dueAt!.isAfter(cutoff)) {
            continue;
          }

          // Get submission for this student
          final submission = await _submissionService.getSubmission(
            classId: classId,
            assignmentId: assignment.id,
            studentUid: studentUid,
          );

          // Skip if past due and already submitted
          if (assignment.dueAt != null &&
              assignment.dueAt!.isBefore(now) &&
              (submission?.isSubmitted ?? false)) {
            continue;
          }

          results.add(AssignmentWithSubmission(
            assignment: assignment,
            submission: submission,
          ));
        }
      }

      // Sort by due date (null = end)
      results.sort((a, b) {
        if (a.assignment.dueAt == null && b.assignment.dueAt == null) return 0;
        if (a.assignment.dueAt == null) return 1;
        if (b.assignment.dueAt == null) return -1;
        return a.assignment.dueAt!.compareTo(b.assignment.dueAt!);
      });

      return results;
    } catch (e) {
      debugPrint('AssignmentService.getStudentToDo: Error - $e');
      return [];
    }
  }

  /// Get all assignments (including completed) for a student
  Future<List<AssignmentWithSubmission>> getStudentAllAssignments({
    required String studentUid,
    required List<String> classIds,
  }) async {
    if (classIds.isEmpty) return [];

    try {
      final results = <AssignmentWithSubmission>[];

      for (final classId in classIds) {
        final assignmentsSnapshot = await _assignmentsRef(classId)
            .where('status', isEqualTo: AssignmentStatus.published.value)
            .get();

        for (final doc in assignmentsSnapshot.docs) {
          final assignment = Assignment.fromFirestore(doc);

          final submission = await _submissionService.getSubmission(
            classId: classId,
            assignmentId: assignment.id,
            studentUid: studentUid,
          );

          results.add(AssignmentWithSubmission(
            assignment: assignment,
            submission: submission,
          ));
        }
      }

      // Sort by due date (null = end), then by created date
      results.sort((a, b) {
        if (a.assignment.dueAt == null && b.assignment.dueAt == null) {
          return b.assignment.createdAt.compareTo(a.assignment.createdAt);
        }
        if (a.assignment.dueAt == null) return 1;
        if (b.assignment.dueAt == null) return -1;
        return a.assignment.dueAt!.compareTo(b.assignment.dueAt!);
      });

      return results;
    } catch (e) {
      debugPrint('AssignmentService.getStudentAllAssignments: Error - $e');
      return [];
    }
  }

  // ============================================================================
  // GRADEBOOK / TEACHER STATISTICS
  // ============================================================================

  /// Get gradebook data for a class
  Future<GradebookData> getGradebook({
    required String classId,
    required List<String> studentUids,
  }) async {
    try {
      // Get all published assignments for the class
      final assignmentsSnapshot = await _assignmentsRef(classId)
          .where('status', isEqualTo: AssignmentStatus.published.value)
          .orderBy('createdAt')
          .get();

      final assignments = assignmentsSnapshot.docs
          .map((doc) => Assignment.fromFirestore(doc))
          .toList();

      // Get submissions for each assignment and student
      final submissionsByStudent = <String, Map<String, Submission>>{};

      for (final uid in studentUids) {
        submissionsByStudent[uid] = {};

        for (final assignment in assignments) {
          final submission = await _submissionService.getSubmission(
            classId: classId,
            assignmentId: assignment.id,
            studentUid: uid,
          );
          if (submission != null) {
            submissionsByStudent[uid]![assignment.id] = submission;
          }
        }
      }

      return GradebookData(
        classId: classId,
        assignments: assignments,
        submissionsByStudent: submissionsByStudent,
      );
    } catch (e) {
      debugPrint('AssignmentService.getGradebook: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // LEGACY COMPATIBILITY (for existing code)
  // ============================================================================

  /// Get class assignments using class-scoped path (legacy compatibility)
  Stream<List<Assignment>> getClassAssignments(String classId) {
    return watchClassAssignments(classId);
  }

  /// Get published assignments (legacy compatibility)
  Stream<List<Assignment>> getPublishedAssignments(String classId) {
    return watchPublishedAssignments(classId);
  }
}

// ============================================================================
// HELPER CLASSES
// ============================================================================

/// Gradebook data structure
class GradebookData {
  final String classId;
  final List<Assignment> assignments;
  final Map<String, Map<String, Submission>> submissionsByStudent;

  const GradebookData({
    required this.classId,
    required this.assignments,
    required this.submissionsByStudent,
  });

  /// Get submission for a specific student and assignment
  Submission? getSubmission(String studentUid, String assignmentId) {
    return submissionsByStudent[studentUid]?[assignmentId];
  }

  /// Calculate average score for an assignment
  double getAssignmentAverage(String assignmentId) {
    int total = 0;
    int count = 0;

    for (final studentSubmissions in submissionsByStudent.values) {
      final submission = studentSubmissions[assignmentId];
      if (submission != null && submission.isSubmitted) {
        total += submission.effectiveScore;
        count++;
      }
    }

    return count > 0 ? total / count : 0;
  }

  /// Calculate overall average for a student
  double getStudentAverage(String studentUid) {
    final submissions = submissionsByStudent[studentUid];
    if (submissions == null || submissions.isEmpty) return 0;

    int totalScore = 0;
    int totalMax = 0;

    for (final submission in submissions.values) {
      if (submission.isSubmitted) {
        totalScore += submission.effectiveScore;
        totalMax += submission.maxScore;
      }
    }

    return totalMax > 0 ? (totalScore / totalMax) * 100 : 0;
  }
}

/// Assignment paired with its submission (for student views)
class AssignmentWithSubmission {
  final Assignment assignment;
  final Submission? submission;

  const AssignmentWithSubmission({
    required this.assignment,
    this.submission,
  });

  bool get isNotStarted =>
      submission == null ||
      submission!.status == SubmissionStatus.notStarted;
  bool get isInProgress =>
      submission?.status == SubmissionStatus.inProgress;
  bool get isSubmitted => submission?.isSubmitted ?? false;
  bool get isPastDue => assignment.isPastDue;
  bool get needsAttention => !isSubmitted && isPastDue;
  
  /// Progress as fraction (0.0 to 1.0)
  double get progress {
    if (submission == null) return 0.0;
    if (assignment.exerciseIds.isEmpty) return 0.0;
    return submission!.completedExercises / assignment.exerciseIds.length;
  }
  
  /// Progress text like "2/5"
  String get progressText {
    if (submission == null) return '0/${assignment.exerciseIds.length}';
    return '${submission!.completedExercises}/${assignment.exerciseIds.length}';
  }
}
