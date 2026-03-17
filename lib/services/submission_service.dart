// lib/services/submission_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/education/education_models.dart';

/// Service for managing student submissions
/// 
/// Submissions are stored at: classes/{classId}/assignments/{assignmentId}/submissions/{studentUid}
class SubmissionService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Singleton pattern
  static final SubmissionService _instance = SubmissionService._internal();
  factory SubmissionService() => _instance;
  SubmissionService._internal();
  static SubmissionService get instance => _instance;

  // ============================================================================
  // SUBMISSION CRUD OPERATIONS
  // ============================================================================

  /// Get submission reference
  DocumentReference<Map<String, dynamic>> _submissionRef(
    String classId,
    String assignmentId,
    String studentUid,
  ) {
    return _db
        .collection('classes')
        .doc(classId)
        .collection('assignments')
        .doc(assignmentId)
        .collection('submissions')
        .doc(studentUid);
  }

  /// Get or create a submission for a student
  Future<Submission> getOrCreateSubmission({
    required String classId,
    required String assignmentId,
    required String studentUid,
    required int maxScore,
    required List<String> exerciseIds,
  }) async {
    try {
      final ref = _submissionRef(classId, assignmentId, studentUid);
      final doc = await ref.get();

      if (doc.exists) {
        return Submission.fromFirestore(doc, assignmentId);
      }

      // Initialize exercise progress map
      final exerciseProgress = <String, ExerciseProgress>{};
      for (final exerciseId in exerciseIds) {
        exerciseProgress[exerciseId] = ExerciseProgress(
          exerciseId: exerciseId,
          status: ExerciseProgressStatus.notStarted,
        );
      }

      // Create new submission
      final submission = Submission(
        assignmentId: assignmentId,
        studentUid: studentUid,
        status: SubmissionStatus.notStarted,
        score: 0,
        maxScore: maxScore,
        lastActivityAt: DateTime.now(),
        exerciseProgress: exerciseProgress,
      );

      await ref.set(submission.toMap());
      debugPrint('SubmissionService: Created submission for $studentUid in assignment $assignmentId');

      return submission;
    } catch (e) {
      debugPrint('SubmissionService.getOrCreateSubmission: Error - $e');
      rethrow;
    }
  }

  /// Get a submission
  Future<Submission?> getSubmission({
    required String classId,
    required String assignmentId,
    required String studentUid,
  }) async {
    try {
      final doc = await _submissionRef(classId, assignmentId, studentUid).get();
      if (!doc.exists) return null;
      return Submission.fromFirestore(doc, assignmentId);
    } catch (e) {
      debugPrint('SubmissionService.getSubmission: Error - $e');
      return null;
    }
  }

  /// Watch a submission in real-time
  Stream<Submission?> watchSubmission({
    required String classId,
    required String assignmentId,
    required String studentUid,
  }) {
    return _submissionRef(classId, assignmentId, studentUid)
        .snapshots()
        .map((doc) {
          if (!doc.exists) return null;
          return Submission.fromFirestore(doc, assignmentId);
        });
  }

  /// Get all submissions for an assignment (teacher view)
  Stream<List<Submission>> watchAssignmentSubmissions({
    required String classId,
    required String assignmentId,
  }) {
    return _db
        .collection('classes')
        .doc(classId)
        .collection('assignments')
        .doc(assignmentId)
        .collection('submissions')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Submission.fromFirestore(doc, assignmentId))
            .toList());
  }

  // ============================================================================
  // SUBMISSION LIFECYCLE
  // ============================================================================

  /// Start an assignment (student begins working)
  Future<Submission> startAssignment({
    required String classId,
    required String assignmentId,
    required String studentUid,
    required int maxScore,
    required List<String> exerciseIds,
  }) async {
    try {
      final submission = await getOrCreateSubmission(
        classId: classId,
        assignmentId: assignmentId,
        studentUid: studentUid,
        maxScore: maxScore,
        exerciseIds: exerciseIds,
      );

      if (submission.status != SubmissionStatus.notStarted) {
        // Already started, just return
        return submission;
      }

      final now = DateTime.now();
      final updates = {
        'status': SubmissionStatus.inProgress.value,
        'startedAt': Timestamp.fromDate(now),
        'lastActivityAt': Timestamp.fromDate(now),
        'attempts': FieldValue.increment(1),
      };

      await _submissionRef(classId, assignmentId, studentUid).update(updates);

      debugPrint('SubmissionService: Started assignment $assignmentId for $studentUid');

      return submission.copyWith(
        status: SubmissionStatus.inProgress,
        startedAt: now,
        lastActivityAt: now,
        attempts: submission.attempts + 1,
      );
    } catch (e) {
      debugPrint('SubmissionService.startAssignment: Error - $e');
      rethrow;
    }
  }

  /// Update exercise progress within a submission
  Future<void> updateExerciseProgress({
    required String classId,
    required String assignmentId,
    required String studentUid,
    required String exerciseId,
    required ExerciseProgressStatus status,
    int? score,
    int? maxScore,
    int? timeSpentSec,
    bool incrementAttempts = false,
  }) async {
    try {
      final ref = _submissionRef(classId, assignmentId, studentUid);
      final now = DateTime.now();

      // Build the update for this specific exercise
      final exerciseUpdate = <String, dynamic>{
        'exerciseProgress.$exerciseId.status': status.value,
        'exerciseProgress.$exerciseId.lastAt': Timestamp.fromDate(now),
        'lastActivityAt': Timestamp.fromDate(now),
      };

      if (score != null) {
        exerciseUpdate['exerciseProgress.$exerciseId.score'] = score;
      }
      if (maxScore != null) {
        exerciseUpdate['exerciseProgress.$exerciseId.maxScore'] = maxScore;
      }
      if (timeSpentSec != null) {
        exerciseUpdate['exerciseProgress.$exerciseId.timeSpentSec'] = FieldValue.increment(timeSpentSec);
        exerciseUpdate['timeSpentSec'] = FieldValue.increment(timeSpentSec);
      }
      if (incrementAttempts) {
        exerciseUpdate['exerciseProgress.$exerciseId.attempts'] = FieldValue.increment(1);
      }

      await ref.update(exerciseUpdate);

      // After update, recalculate total score
      await _recalculateSubmissionScore(classId, assignmentId, studentUid);

      debugPrint('SubmissionService: Updated exercise $exerciseId progress in assignment $assignmentId');
    } catch (e) {
      debugPrint('SubmissionService.updateExerciseProgress: Error - $e');
      rethrow;
    }
  }

  /// Recalculate submission score from exercise progress
  Future<void> _recalculateSubmissionScore(
    String classId,
    String assignmentId,
    String studentUid,
  ) async {
    try {
      final submission = await getSubmission(
        classId: classId,
        assignmentId: assignmentId,
        studentUid: studentUid,
      );
      if (submission == null) return;

      int totalScore = 0;
      for (final progress in submission.exerciseProgress.values) {
        totalScore += progress.score;
      }

      await _submissionRef(classId, assignmentId, studentUid).update({
        'score': totalScore,
      });
    } catch (e) {
      debugPrint('SubmissionService._recalculateSubmissionScore: Error - $e');
    }
  }

  /// Check if all exercises are completed and auto-submit if so
  Future<bool> checkAndAutoSubmit({
    required String classId,
    required String assignmentId,
    required String studentUid,
  }) async {
    try {
      final submission = await getSubmission(
        classId: classId,
        assignmentId: assignmentId,
        studentUid: studentUid,
      );
      if (submission == null) return false;

      // Check if all exercises are completed
      final allCompleted = submission.exerciseProgress.values
          .every((p) => p.status == ExerciseProgressStatus.completed);

      if (allCompleted && submission.status == SubmissionStatus.inProgress) {
        await submitAssignment(
          classId: classId,
          assignmentId: assignmentId,
          studentUid: studentUid,
        );
        return true;
      }

      return false;
    } catch (e) {
      debugPrint('SubmissionService.checkAndAutoSubmit: Error - $e');
      return false;
    }
  }

  /// Submit an assignment (student finishes)
  Future<Submission> submitAssignment({
    required String classId,
    required String assignmentId,
    required String studentUid,
    DateTime? dueAt,
  }) async {
    try {
      final now = DateTime.now();
      final isLate = dueAt != null && now.isAfter(dueAt);

      final updates = {
        'status': SubmissionStatus.submitted.value,
        'submittedAt': Timestamp.fromDate(now),
        'lastActivityAt': Timestamp.fromDate(now),
        'isLate': isLate,
      };

      await _submissionRef(classId, assignmentId, studentUid).update(updates);

      debugPrint('SubmissionService: Submitted assignment $assignmentId for $studentUid (late: $isLate)');

      final submission = await getSubmission(
        classId: classId,
        assignmentId: assignmentId,
        studentUid: studentUid,
      );
      return submission!;
    } catch (e) {
      debugPrint('SubmissionService.submitAssignment: Error - $e');
      rethrow;
    }
  }

  /// Grade a submission (teacher action)
  Future<void> gradeSubmission({
    required String classId,
    required String assignmentId,
    required String studentUid,
    required int gradedScore,
    required String gradedBy,
    String? feedback,
  }) async {
    try {
      final now = DateTime.now();
      await _submissionRef(classId, assignmentId, studentUid).update({
        'gradedScore': gradedScore,
        'gradedBy': gradedBy,
        'gradedAt': Timestamp.fromDate(now),
        'feedback': feedback,
        'status': SubmissionStatus.graded.value,
        'lastActivityAt': Timestamp.fromDate(now),
      });

      debugPrint('SubmissionService: Graded submission for $studentUid in $assignmentId');
    } catch (e) {
      debugPrint('SubmissionService.gradeSubmission: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // STUDENT SUBMISSIONS ACROSS CLASSES
  // ============================================================================

  /// Get all submissions for a student in a specific class
  Future<List<Submission>> getStudentClassSubmissions({
    required String classId,
    required String studentUid,
  }) async {
    try {
      // Get all assignments for the class
      final assignmentsSnapshot = await _db
          .collection('classes')
          .doc(classId)
          .collection('assignments')
          .where('status', isEqualTo: AssignmentStatus.published.value)
          .get();

      final submissions = <Submission>[];

      for (final assignmentDoc in assignmentsSnapshot.docs) {
        final submission = await getSubmission(
          classId: classId,
          assignmentId: assignmentDoc.id,
          studentUid: studentUid,
        );
        if (submission != null) {
          submissions.add(submission);
        }
      }

      return submissions;
    } catch (e) {
      debugPrint('SubmissionService.getStudentClassSubmissions: Error - $e');
      return [];
    }
  }

  /// Get submissions for a student across multiple classes
  Future<Map<String, List<Submission>>> getStudentAllSubmissions({
    required String studentUid,
    required List<String> classIds,
  }) async {
    final result = <String, List<Submission>>{};

    for (final classId in classIds) {
      result[classId] = await getStudentClassSubmissions(
        classId: classId,
        studentUid: studentUid,
      );
    }

    return result;
  }
}
