// lib/services/recommendation_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/education/education_models.dart';
import 'mastery_service.dart';

/// Service for generating exercise recommendations
/// 
/// This implements a two-phase recommendation system:
/// 1. Deterministic baseline: Uses rules and mastery data
/// 2. AI augmentation (optional): Re-ranks and explains recommendations
class RecommendationService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final MasteryService _masteryService = MasteryService();

  // Configuration
  static const double remediationThreshold = 0.7; // Below this = needs remediation
  static const double masteredThreshold = 0.8; // Above this = mastered
  static const int defaultRecommendationCount = 5;

  // Mix ratios for recommendations
  static const double remediationRatio = 0.6;
  static const double newContentRatio = 0.3;
  static const double challengeRatio = 0.1;

  // ============================================================================
  // EXERCISE METADATA
  // ============================================================================

  /// Get all exercises matching criteria
  Future<List<ExerciseMetadata>> getExercises({
    int? gradeMin,
    int? gradeMax,
    String? topic,
    int? maxDifficulty,
    int? minDifficulty,
    bool? activeOnly,
  }) async {
    try {
      Query<Map<String, dynamic>> query = _db.collection('exercises');

      if (activeOnly == true) {
        query = query.where('active', isEqualTo: true);
      }

      final snapshot = await query.get();

      return snapshot.docs
          .map((doc) => ExerciseMetadata.fromFirestore(doc))
          .where((e) {
        // Filter by grade range
        if (gradeMin != null && e.gradeMax < gradeMin) return false;
        if (gradeMax != null && e.gradeMin > gradeMax) return false;

        // Filter by topic
        if (topic != null && e.topic != topic && !e.topics.contains(topic)) {
          return false;
        }

        // Filter by difficulty
        if (maxDifficulty != null && e.difficulty > maxDifficulty) return false;
        if (minDifficulty != null && e.difficulty < minDifficulty) return false;

        return true;
      }).toList();
    } catch (e) {
      debugPrint('RecommendationService.getExercises: Error - $e');
      return [];
    }
  }

  /// Get exercises appropriate for a class
  Future<List<ExerciseMetadata>> getExercisesForClass(ClassModel classModel) async {
    final (gradeMin, gradeMax) = classModel.gradeBand.gradeRange;

    // Adjust difficulty based on class preference
    int? maxDifficulty;
    int? minDifficulty;

    switch (classModel.difficultyPreference) {
      case DifficultyPreference.easy:
        maxDifficulty = 3;
        break;
      case DifficultyPreference.challenge:
        minDifficulty = 3;
        break;
      case DifficultyPreference.normal:
        break;
    }

    return getExercises(
      gradeMin: gradeMin,
      gradeMax: gradeMax,
      maxDifficulty: maxDifficulty,
      minDifficulty: minDifficulty,
      activeOnly: true,
    );
  }

  // ============================================================================
  // DETERMINISTIC RECOMMENDATION ENGINE
  // ============================================================================

  /// Generate recommendations for a student (deterministic baseline)
  Future<List<StudentRecommendation>> generateStudentRecommendations({
    required String uid,
    required int grade,
    int count = defaultRecommendationCount,
    List<String>? classIds,
    List<String>? excludeExerciseIds,
  }) async {
    try {
      // Get student's mastery data
      final allMastery = await _masteryService.getAllMastery(uid);
      final masteryMap = {for (final m in allMastery) m.skillId: m};

      // Get available exercises for this grade
      final gradeBand = GradeBand.fromGrade(grade);
      final (gradeMin, gradeMax) = gradeBand.gradeRange;

      final exercises = await getExercises(
        gradeMin: gradeMin,
        gradeMax: gradeMax,
        activeOnly: true,
      );

      // Filter out excluded exercises
      final candidates = excludeExerciseIds != null
          ? exercises.where((e) => !excludeExerciseIds.contains(e.id)).toList()
          : exercises;

      // Categorize exercises
      final remediationCandidates = <_ScoredExercise>[];
      final newCandidates = <_ScoredExercise>[];
      final challengeCandidates = <_ScoredExercise>[];

      for (final exercise in candidates) {
        // Calculate mastery for this exercise's skills
        final skillMasteries = exercise.skillIds
            .map((s) => masteryMap[s]?.masteryScore ?? 0.0)
            .toList();

        final avgMastery = skillMasteries.isEmpty
            ? 0.0
            : skillMasteries.reduce((a, b) => a + b) / skillMasteries.length;

        // Check prerequisites
        final prerequisitesMet = exercise.prerequisites.isEmpty ||
            exercise.prerequisites.every((p) =>
                (masteryMap[p]?.masteryScore ?? 0.0) >= remediationThreshold);

        if (!prerequisitesMet) continue; // Skip if prerequisites not met

        // Score based on mastery gap and difficulty
        final score = _calculateExerciseScore(
          mastery: avgMastery,
          difficulty: exercise.difficulty,
          grade: grade,
          exerciseGradeMin: exercise.gradeMin,
          exerciseGradeMax: exercise.gradeMax,
        );

        final scored = _ScoredExercise(exercise: exercise, score: score);

        // Categorize
        if (avgMastery < remediationThreshold && avgMastery > 0) {
          remediationCandidates.add(scored);
        } else if (avgMastery == 0 || avgMastery < masteredThreshold) {
          newCandidates.add(scored);
        } else if (exercise.difficulty > 3) {
          challengeCandidates.add(scored);
        }
      }

      // Sort each category by score (higher = better fit)
      remediationCandidates.sort((a, b) => b.score.compareTo(a.score));
      newCandidates.sort((a, b) => b.score.compareTo(a.score));
      challengeCandidates.sort((a, b) => b.score.compareTo(a.score));

      // Build recommendation list with mixed ratios
      final recommendations = <StudentRecommendation>[];
      int priority = 0;

      // Add remediation exercises
      final remediationCount = (count * remediationRatio).ceil();
      for (final scored in remediationCandidates.take(remediationCount)) {
        recommendations.add(_createRecommendation(
          scored.exercise,
          RecommendationType.remediation,
          priority++,
        ));
      }

      // Add new content exercises
      final newCount = (count * newContentRatio).ceil();
      for (final scored in newCandidates.take(newCount)) {
        recommendations.add(_createRecommendation(
          scored.exercise,
          RecommendationType.nextStep,
          priority++,
        ));
      }

      // Add challenge exercises
      final challengeCount = (count * challengeRatio).ceil();
      for (final scored in challengeCandidates.take(challengeCount)) {
        recommendations.add(_createRecommendation(
          scored.exercise,
          RecommendationType.challenge,
          priority++,
        ));
      }

      return recommendations.take(count).toList();
    } catch (e) {
      debugPrint(
          'RecommendationService.generateStudentRecommendations: Error - $e');
      return [];
    }
  }

  /// Calculate score for an exercise (higher = better fit for student)
  double _calculateExerciseScore({
    required double mastery,
    required int difficulty,
    required int grade,
    required int exerciseGradeMin,
    required int exerciseGradeMax,
  }) {
    double score = 0;

    // Mastery gap bonus (bigger gap = higher priority for remediation)
    final masteryGap = remediationThreshold - mastery;
    if (masteryGap > 0) {
      score += masteryGap * 2;
    }

    // Grade match bonus
    if (grade >= exerciseGradeMin && grade <= exerciseGradeMax) {
      score += 1.0;
    }

    // Difficulty match bonus (prefer appropriate difficulty)
    final idealDifficulty = mastery < 0.5 ? 2 : (mastery < 0.8 ? 3 : 4);
    final difficultyDelta = (difficulty - idealDifficulty).abs();
    score += (5 - difficultyDelta) * 0.2;

    return score;
  }

  StudentRecommendation _createRecommendation(
    ExerciseMetadata exercise,
    RecommendationType type,
    int priority,
  ) {
    String explanation;
    switch (type) {
      case RecommendationType.remediation:
        explanation = 'Practice this to strengthen your skills';
        break;
      case RecommendationType.nextStep:
        explanation = 'Ready to learn something new!';
        break;
      case RecommendationType.challenge:
        explanation = 'Challenge yourself with this advanced exercise';
        break;
      case RecommendationType.practice:
        explanation = 'Keep practicing to maintain your skills';
        break;
      case RecommendationType.review:
        explanation = 'Review this topic to keep it fresh';
        break;
    }

    return StudentRecommendation(
      exerciseId: exercise.id,
      exerciseTitle: exercise.title,
      route: exercise.route,
      type: type,
      explanation: explanation,
      priority: priority,
    );
  }

  // ============================================================================
  // CLASS-LEVEL RECOMMENDATIONS
  // ============================================================================

  /// Generate recommendations for a class (teacher view)
  Future<Recommendation> generateClassRecommendation({
    required ClassModel classModel,
    required List<String> studentUids,
    int exerciseCount = 5,
  }) async {
    try {
      // Aggregate mastery across all students
      final aggregateMastery = <String, List<double>>{};

      for (final uid in studentUids) {
        final mastery = await _masteryService.getAllMastery(uid);
        for (final m in mastery) {
          aggregateMastery.putIfAbsent(m.skillId, () => []).add(m.masteryScore);
        }
      }

      // Calculate class average for each skill
      final classAverageMastery = <String, double>{};
      for (final entry in aggregateMastery.entries) {
        classAverageMastery[entry.key] =
            entry.value.reduce((a, b) => a + b) / entry.value.length;
      }

      // Find skills needing remediation
      final weakSkills = classAverageMastery.entries
          .where((e) => e.value < remediationThreshold)
          .map((e) => e.key)
          .toList();

      // Get exercises for class
      final exercises = await getExercisesForClass(classModel);

      // Find exercises that address weak skills
      final recommendedExercises = exercises
          .where((e) => e.skillIds.any((s) => weakSkills.contains(s)))
          .take(exerciseCount)
          .toList();

      // Generate rationale
      final rationale = weakSkills.isNotEmpty
          ? 'Based on class performance, students need practice with: ${weakSkills.take(3).join(", ")}'
          : 'Class is performing well. Consider introducing new challenges.';

      // Create recommendation
      final recommendation = Recommendation(
        id: '', // Will be set by Firestore
        classId: classModel.id,
        targetType: RecommendationTarget.classWide,
        exerciseIds: recommendedExercises.map((e) => e.id).toList(),
        type: weakSkills.isNotEmpty
            ? RecommendationType.remediation
            : RecommendationType.nextStep,
        rationale: rationale,
        confidence: 0.8,
        createdBy: 'system',
        basis: RecommendationBasis(
          masterySnapshot: classAverageMastery,
          classSettings: {
            'gradeBand': classModel.gradeBand.displayName,
            'difficulty': classModel.difficultyPreference.value,
          },
        ),
        createdAt: DateTime.now(),
      );

      // Save to Firestore
      final docRef = await _db
          .collection('classes')
          .doc(classModel.id)
          .collection('recommendations')
          .add(recommendation.toMap());

      debugPrint(
          'RecommendationService: Created class recommendation ${docRef.id}');

      return Recommendation(
        id: docRef.id,
        classId: recommendation.classId,
        targetType: recommendation.targetType,
        exerciseIds: recommendation.exerciseIds,
        type: recommendation.type,
        rationale: recommendation.rationale,
        confidence: recommendation.confidence,
        createdBy: recommendation.createdBy,
        basis: recommendation.basis,
        createdAt: recommendation.createdAt,
      );
    } catch (e) {
      debugPrint(
          'RecommendationService.generateClassRecommendation: Error - $e');
      rethrow;
    }
  }

  /// Generate recommendation for individual student in class context
  Future<Recommendation> generateStudentClassRecommendation({
    required ClassModel classModel,
    required String studentUid,
    int exerciseCount = 3,
  }) async {
    try {
      // Get student's mastery
      final mastery = await _masteryService.getAllMastery(studentUid);
      final masteryMap = {for (final m in mastery) m.skillId: m.masteryScore};

      // Find skills needing practice
      final weakSkills = mastery
          .where((m) => m.masteryScore < remediationThreshold)
          .map((m) => m.skillId)
          .toList();

      // Get exercises for class
      final exercises = await getExercisesForClass(classModel);

      // Find personalized exercises
      List<ExerciseMetadata> recommendedExercises;
      RecommendationType type;
      String rationale;

      if (weakSkills.isNotEmpty) {
        recommendedExercises = exercises
            .where((e) => e.skillIds.any((s) => weakSkills.contains(s)))
            .take(exerciseCount)
            .toList();
        type = RecommendationType.remediation;
        rationale =
            'Focus on strengthening these areas: ${weakSkills.take(3).join(", ")}';
      } else {
        // Student is doing well - suggest challenges
        recommendedExercises = exercises
            .where((e) => e.difficulty >= 4)
            .take(exerciseCount)
            .toList();
        type = RecommendationType.challenge;
        rationale =
            'Great progress! Try these challenging exercises to push further.';
      }

      final recommendation = Recommendation(
        id: '',
        classId: classModel.id,
        targetType: RecommendationTarget.student,
        targetUserId: studentUid,
        exerciseIds: recommendedExercises.map((e) => e.id).toList(),
        type: type,
        rationale: rationale,
        studentExplanation: type == RecommendationType.remediation
            ? 'These exercises will help you improve!'
            : 'You\'re doing great! Ready for a challenge?',
        confidence: 0.8,
        createdBy: 'system',
        basis: RecommendationBasis(
          masterySnapshot: masteryMap,
        ),
        createdAt: DateTime.now(),
      );

      // Save to Firestore
      final docRef = await _db
          .collection('classes')
          .doc(classModel.id)
          .collection('recommendations')
          .add(recommendation.toMap());

      return Recommendation(
        id: docRef.id,
        classId: recommendation.classId,
        targetType: recommendation.targetType,
        targetUserId: recommendation.targetUserId,
        exerciseIds: recommendation.exerciseIds,
        type: recommendation.type,
        rationale: recommendation.rationale,
        studentExplanation: recommendation.studentExplanation,
        confidence: recommendation.confidence,
        createdBy: recommendation.createdBy,
        basis: recommendation.basis,
        createdAt: recommendation.createdAt,
      );
    } catch (e) {
      debugPrint(
          'RecommendationService.generateStudentClassRecommendation: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // RECOMMENDATION MANAGEMENT
  // ============================================================================

  /// Get recommendations for a class
  Stream<List<Recommendation>> getClassRecommendations(String classId) {
    return _db
        .collection('classes')
        .doc(classId)
        .collection('recommendations')
        .where('dismissed', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Recommendation.fromFirestore(doc)).toList());
  }

  /// Get recommendations for a specific student
  Stream<List<Recommendation>> getStudentRecommendations(
      String classId, String uid) {
    return _db
        .collection('classes')
        .doc(classId)
        .collection('recommendations')
        .where('targetUserId', isEqualTo: uid)
        .where('dismissed', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .limit(10)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map((doc) => Recommendation.fromFirestore(doc)).toList());
  }

  /// Dismiss a recommendation
  Future<void> dismissRecommendation(String classId, String recommendationId) async {
    try {
      await _db
          .collection('classes')
          .doc(classId)
          .collection('recommendations')
          .doc(recommendationId)
          .update({'dismissed': true});
    } catch (e) {
      debugPrint('RecommendationService.dismissRecommendation: Error - $e');
      rethrow;
    }
  }

  /// Convert recommendation to assignment
  Future<void> markUsedInAssignment(
    String classId,
    String recommendationId,
    String assignmentId,
  ) async {
    try {
      await _db
          .collection('classes')
          .doc(classId)
          .collection('recommendations')
          .doc(recommendationId)
          .update({
        'usedInAssignment': true,
        'assignmentId': assignmentId,
      });
    } catch (e) {
      debugPrint('RecommendationService.markUsedInAssignment: Error - $e');
      rethrow;
    }
  }
}

/// Internal class for scoring exercises
class _ScoredExercise {
  final ExerciseMetadata exercise;
  final double score;

  _ScoredExercise({required this.exercise, required this.score});
}
