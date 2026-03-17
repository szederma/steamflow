// lib/services/stats_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/education/education_models.dart';

/// Service for computing and caching assignment and student statistics
class StatsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Singleton pattern
  static final StatsService _instance = StatsService._internal();
  factory StatsService() => _instance;
  StatsService._internal();
  static StatsService get instance => _instance;

  // ============================================================================
  // ASSIGNMENT STATISTICS
  // ============================================================================

  /// Compute statistics for an assignment from submissions
  Future<AssignmentStatsCache> computeAssignmentStats({
    required String classId,
    required String assignmentId,
    required int totalStudents,
  }) async {
    try {
      final submissionsSnapshot = await _db
          .collection('classes')
          .doc(classId)
          .collection('assignments')
          .doc(assignmentId)
          .collection('submissions')
          .get();

      int notStartedCount = 0;
      int inProgressCount = 0;
      int submittedCount = 0;
      double totalScore = 0;
      double totalTimeSpent = 0;
      int scoredCount = 0;
      final perExerciseScores = <String, List<double>>{};

      for (final doc in submissionsSnapshot.docs) {
        final submission = Submission.fromFirestore(doc, assignmentId);

        switch (submission.status) {
          case SubmissionStatus.notStarted:
            notStartedCount++;
            break;
          case SubmissionStatus.inProgress:
            inProgressCount++;
            break;
          case SubmissionStatus.submitted:
          case SubmissionStatus.graded:
            submittedCount++;
            totalScore += submission.effectiveScore;
            scoredCount++;
            break;
        }

        totalTimeSpent += submission.timeSpentSec;

        // Collect per-exercise scores
        for (final entry in submission.exerciseProgress.entries) {
          if (entry.value.status == ExerciseProgressStatus.completed) {
            perExerciseScores.putIfAbsent(entry.key, () => []);
            perExerciseScores[entry.key]!.add(entry.value.score.toDouble());
          }
        }
      }

      // Calculate not started from students without submissions
      final submissionsCount = submissionsSnapshot.docs.length;
      notStartedCount += (totalStudents - submissionsCount);

      // Calculate averages
      final avgScore = scoredCount > 0 ? totalScore / scoredCount : 0.0;
      final avgTimeSpent = submissionsCount > 0 
          ? totalTimeSpent / submissionsCount 
          : 0.0;

      // Calculate per-exercise averages
      final perExerciseAvgScore = <String, double>{};
      for (final entry in perExerciseScores.entries) {
        if (entry.value.isNotEmpty) {
          perExerciseAvgScore[entry.key] = 
              entry.value.reduce((a, b) => a + b) / entry.value.length;
        }
      }

      return AssignmentStatsCache(
        totalStudents: totalStudents,
        notStartedCount: notStartedCount,
        inProgressCount: inProgressCount,
        submittedCount: submittedCount,
        avgScore: avgScore,
        avgTimeSpentSec: avgTimeSpent,
        perExerciseAvgScore: perExerciseAvgScore,
        lastUpdated: DateTime.now(),
      );
    } catch (e) {
      debugPrint('StatsService.computeAssignmentStats: Error - $e');
      return const AssignmentStatsCache();
    }
  }

  /// Update cached stats for an assignment
  Future<void> updateAssignmentStatsCache({
    required String classId,
    required String assignmentId,
    required int totalStudents,
  }) async {
    try {
      final stats = await computeAssignmentStats(
        classId: classId,
        assignmentId: assignmentId,
        totalStudents: totalStudents,
      );

      await _db
          .collection('classes')
          .doc(classId)
          .collection('assignments')
          .doc(assignmentId)
          .update({
        'statsCache': stats.toMap(),
      });

      debugPrint('StatsService: Updated stats cache for assignment $assignmentId');
    } catch (e) {
      debugPrint('StatsService.updateAssignmentStatsCache: Error - $e');
    }
  }

  // ============================================================================
  // STUDENT STATISTICS
  // ============================================================================

  /// Calculate student statistics for a class
  Future<StudentClassStats> getStudentClassStats({
    required String classId,
    required String studentUid,
  }) async {
    try {
      final assignmentsSnapshot = await _db
          .collection('classes')
          .doc(classId)
          .collection('assignments')
          .where('status', isEqualTo: AssignmentStatus.published.value)
          .get();

      final assignments = assignmentsSnapshot.docs
          .map((doc) => Assignment.fromFirestore(doc))
          .toList();

      int totalAssignments = assignments.length;
      int completedAssignments = 0;
      int totalScore = 0;
      int totalMaxScore = 0;
      int totalTimeSpentSec = 0;

      for (final assignment in assignments) {
        final submissionDoc = await _db
            .collection('classes')
            .doc(classId)
            .collection('assignments')
            .doc(assignment.id)
            .collection('submissions')
            .doc(studentUid)
            .get();

        if (submissionDoc.exists) {
          final submission = Submission.fromFirestore(submissionDoc, assignment.id);
          if (submission.isSubmitted) {
            completedAssignments++;
            totalScore += submission.effectiveScore;
            totalMaxScore += submission.maxScore;
          }
          totalTimeSpentSec += submission.timeSpentSec;
        }
      }

      return StudentClassStats(
        classId: classId,
        uid: studentUid,
        totalAssignments: totalAssignments,
        completedAssignments: completedAssignments,
        totalScore: totalScore,
        totalMaxScore: totalMaxScore,
        averagePercentage: totalMaxScore > 0 ? (totalScore / totalMaxScore) * 100 : 0,
        totalTimeSpentSec: totalTimeSpentSec,
      );
    } catch (e) {
      debugPrint('StatsService.getStudentClassStats: Error - $e');
      return StudentClassStats(
        classId: classId,
        uid: studentUid,
        totalAssignments: 0,
        completedAssignments: 0,
        totalScore: 0,
        totalMaxScore: 0,
        averagePercentage: 0,
        totalTimeSpentSec: 0,
      );
    }
  }

  /// Calculate overall student statistics across all classes
  Future<StudentOverallStats> getStudentOverallStats({
    required String studentUid,
    required List<String> classIds,
  }) async {
    try {
      int totalAssignments = 0;
      int completedAssignments = 0;
      int totalScore = 0;
      int totalMaxScore = 0;
      int totalTimeSpentSec = 0;
      final perLevelStats = <String, LevelStats>{};

      for (final classId in classIds) {
        final classStats = await getStudentClassStats(
          classId: classId,
          studentUid: studentUid,
        );

        totalAssignments += classStats.totalAssignments;
        completedAssignments += classStats.completedAssignments;
        totalScore += classStats.totalScore;
        totalMaxScore += classStats.totalMaxScore;
        totalTimeSpentSec += classStats.totalTimeSpentSec;

        // Get per-level breakdown for this class
        final levelStats = await _getStudentLevelStatsForClass(
          classId: classId,
          studentUid: studentUid,
        );
        
        for (final entry in levelStats.entries) {
          if (perLevelStats.containsKey(entry.key)) {
            perLevelStats[entry.key] = perLevelStats[entry.key]!.merge(entry.value);
          } else {
            perLevelStats[entry.key] = entry.value;
          }
        }
      }

      return StudentOverallStats(
        uid: studentUid,
        totalAssignments: totalAssignments,
        completedAssignments: completedAssignments,
        totalScore: totalScore,
        totalMaxScore: totalMaxScore,
        averagePercentage: totalMaxScore > 0 ? (totalScore / totalMaxScore) * 100 : 0,
        totalTimeSpentSec: totalTimeSpentSec,
        perLevelStats: perLevelStats,
        lastUpdated: DateTime.now(),
      );
    } catch (e) {
      debugPrint('StatsService.getStudentOverallStats: Error - $e');
      return StudentOverallStats(
        uid: studentUid,
        totalAssignments: 0,
        completedAssignments: 0,
        totalScore: 0,
        totalMaxScore: 0,
        averagePercentage: 0,
        totalTimeSpentSec: 0,
        perLevelStats: const {},
        lastUpdated: DateTime.now(),
      );
    }
  }

  /// Get level-specific stats for a student in a class
  Future<Map<String, LevelStats>> _getStudentLevelStatsForClass({
    required String classId,
    required String studentUid,
  }) async {
    final levelStats = <String, LevelStats>{};

    try {
      final assignmentsSnapshot = await _db
          .collection('classes')
          .doc(classId)
          .collection('assignments')
          .where('status', isEqualTo: AssignmentStatus.published.value)
          .get();

      for (final assignmentDoc in assignmentsSnapshot.docs) {
        final assignment = Assignment.fromFirestore(assignmentDoc);
        final level = assignment.level.value;

        final submissionDoc = await _db
            .collection('classes')
            .doc(classId)
            .collection('assignments')
            .doc(assignment.id)
            .collection('submissions')
            .doc(studentUid)
            .get();

        if (!levelStats.containsKey(level)) {
          levelStats[level] = const LevelStats();
        }

        var currentStats = levelStats[level]!;
        currentStats = currentStats.copyWith(
          totalAssignments: currentStats.totalAssignments + 1,
        );

        if (submissionDoc.exists) {
          final submission = Submission.fromFirestore(submissionDoc, assignment.id);
          if (submission.isSubmitted) {
            currentStats = currentStats.copyWith(
              completedAssignments: currentStats.completedAssignments + 1,
              totalScore: currentStats.totalScore + submission.effectiveScore,
              totalMaxScore: currentStats.totalMaxScore + submission.maxScore,
            );
          }
        }

        levelStats[level] = currentStats;
      }
    } catch (e) {
      debugPrint('StatsService._getStudentLevelStatsForClass: Error - $e');
    }

    return levelStats;
  }

  // ============================================================================
  // CLASS OVERVIEW STATISTICS
  // ============================================================================

  /// Get overview statistics for a class (teacher view)
  Future<ClassOverviewStats> getClassOverviewStats({
    required String classId,
    required int totalStudents,
  }) async {
    try {
      final assignmentsSnapshot = await _db
          .collection('classes')
          .doc(classId)
          .collection('assignments')
          .where('status', isEqualTo: AssignmentStatus.published.value)
          .get();

      int totalAssignments = assignmentsSnapshot.docs.length;
      double totalAvgScore = 0;
      double totalAvgCompletion = 0;
      int activeAssignments = 0;

      for (final assignmentDoc in assignmentsSnapshot.docs) {
        final assignment = Assignment.fromFirestore(assignmentDoc);
        
        // Use cached stats if available, otherwise compute
        final stats = assignment.statsCache ?? await computeAssignmentStats(
          classId: classId,
          assignmentId: assignment.id,
          totalStudents: totalStudents,
        );

        if (stats.totalStudents > 0) {
          totalAvgScore += stats.avgScore;
          totalAvgCompletion += stats.completionRate;
        }

        if (!assignment.isPastDue) {
          activeAssignments++;
        }
      }

      return ClassOverviewStats(
        classId: classId,
        totalStudents: totalStudents,
        totalAssignments: totalAssignments,
        activeAssignments: activeAssignments,
        averageScore: totalAssignments > 0 ? totalAvgScore / totalAssignments : 0,
        averageCompletion: totalAssignments > 0 ? totalAvgCompletion / totalAssignments : 0,
        lastUpdated: DateTime.now(),
      );
    } catch (e) {
      debugPrint('StatsService.getClassOverviewStats: Error - $e');
      return ClassOverviewStats(
        classId: classId,
        totalStudents: totalStudents,
        totalAssignments: 0,
        activeAssignments: 0,
        averageScore: 0,
        averageCompletion: 0,
        lastUpdated: DateTime.now(),
      );
    }
  }
}

// ============================================================================
// STATISTICS DATA CLASSES
// ============================================================================

/// Student statistics for a class (extended)
class StudentClassStats {
  final String classId;
  final String uid;
  final int totalAssignments;
  final int completedAssignments;
  final int totalScore;
  final int totalMaxScore;
  final double averagePercentage;
  final int totalTimeSpentSec;

  const StudentClassStats({
    required this.classId,
    required this.uid,
    required this.totalAssignments,
    required this.completedAssignments,
    required this.totalScore,
    required this.totalMaxScore,
    required this.averagePercentage,
    this.totalTimeSpentSec = 0,
  });

  double get completionRate =>
      totalAssignments > 0 ? (completedAssignments / totalAssignments) * 100 : 0;
  
  Duration get totalTimeSpent => Duration(seconds: totalTimeSpentSec);
}

/// Overall student statistics across all classes
class StudentOverallStats {
  final String uid;
  final int totalAssignments;
  final int completedAssignments;
  final int totalScore;
  final int totalMaxScore;
  final double averagePercentage;
  final int totalTimeSpentSec;
  final Map<String, LevelStats> perLevelStats;
  final DateTime lastUpdated;

  const StudentOverallStats({
    required this.uid,
    required this.totalAssignments,
    required this.completedAssignments,
    required this.totalScore,
    required this.totalMaxScore,
    required this.averagePercentage,
    required this.totalTimeSpentSec,
    required this.perLevelStats,
    required this.lastUpdated,
  });

  double get completionRate =>
      totalAssignments > 0 ? (completedAssignments / totalAssignments) * 100 : 0;
  
  Duration get totalTimeSpent => Duration(seconds: totalTimeSpentSec);
}

/// Statistics for a specific education level
class LevelStats {
  final int totalAssignments;
  final int completedAssignments;
  final int totalScore;
  final int totalMaxScore;

  const LevelStats({
    this.totalAssignments = 0,
    this.completedAssignments = 0,
    this.totalScore = 0,
    this.totalMaxScore = 0,
  });

  LevelStats copyWith({
    int? totalAssignments,
    int? completedAssignments,
    int? totalScore,
    int? totalMaxScore,
  }) {
    return LevelStats(
      totalAssignments: totalAssignments ?? this.totalAssignments,
      completedAssignments: completedAssignments ?? this.completedAssignments,
      totalScore: totalScore ?? this.totalScore,
      totalMaxScore: totalMaxScore ?? this.totalMaxScore,
    );
  }

  LevelStats merge(LevelStats other) {
    return LevelStats(
      totalAssignments: totalAssignments + other.totalAssignments,
      completedAssignments: completedAssignments + other.completedAssignments,
      totalScore: totalScore + other.totalScore,
      totalMaxScore: totalMaxScore + other.totalMaxScore,
    );
  }

  double get averagePercentage =>
      totalMaxScore > 0 ? (totalScore / totalMaxScore) * 100 : 0;
  
  double get completionRate =>
      totalAssignments > 0 ? (completedAssignments / totalAssignments) * 100 : 0;
}

/// Overview statistics for a class
class ClassOverviewStats {
  final String classId;
  final int totalStudents;
  final int totalAssignments;
  final int activeAssignments;
  final double averageScore;
  final double averageCompletion;
  final DateTime lastUpdated;

  const ClassOverviewStats({
    required this.classId,
    required this.totalStudents,
    required this.totalAssignments,
    required this.activeAssignments,
    required this.averageScore,
    required this.averageCompletion,
    required this.lastUpdated,
  });
}
