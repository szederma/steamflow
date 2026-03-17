// lib/services/mastery_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/education/education_models.dart';

/// Service for tracking and updating skill mastery
class MasteryService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Configuration
  static const int maxRecentPerformance = 20;
  static const double learningRate = 0.3; // How much new evidence affects mastery
  static const double decayRate = 0.05; // Daily decay if not practiced

  // ============================================================================
  // MASTERY CRUD OPERATIONS
  // ============================================================================

  /// Get mastery record for a skill
  Future<MasteryRecord?> getMastery(String uid, String skillId) async {
    try {
      final doc = await _db
          .collection('users')
          .doc(uid)
          .collection('mastery')
          .doc(skillId)
          .get();

      if (!doc.exists) return null;
      return MasteryRecord.fromFirestore(doc);
    } catch (e) {
      debugPrint('MasteryService.getMastery: Error - $e');
      return null;
    }
  }

  /// Get all mastery records for a user
  Future<List<MasteryRecord>> getAllMastery(String uid) async {
    try {
      final snapshot = await _db
          .collection('users')
          .doc(uid)
          .collection('mastery')
          .get();

      return snapshot.docs
          .map((doc) => MasteryRecord.fromFirestore(doc))
          .toList();
    } catch (e) {
      debugPrint('MasteryService.getAllMastery: Error - $e');
      return [];
    }
  }

  /// Stream of all mastery records for a user
  Stream<List<MasteryRecord>> watchAllMastery(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('mastery')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => MasteryRecord.fromFirestore(doc))
            .toList());
  }

  /// Get mastery records for specific skills
  Future<Map<String, MasteryRecord>> getMasteryForSkills(
      String uid, List<String> skillIds) async {
    if (skillIds.isEmpty) return {};

    try {
      final result = <String, MasteryRecord>{};

      // Firestore 'in' query limit is 10
      for (int i = 0; i < skillIds.length; i += 10) {
        final batch = skillIds.skip(i).take(10).toList();
        final snapshot = await _db
            .collection('users')
            .doc(uid)
            .collection('mastery')
            .where(FieldPath.documentId, whereIn: batch)
            .get();

        for (final doc in snapshot.docs) {
          result[doc.id] = MasteryRecord.fromFirestore(doc);
        }
      }

      return result;
    } catch (e) {
      debugPrint('MasteryService.getMasteryForSkills: Error - $e');
      return {};
    }
  }

  // ============================================================================
  // MASTERY UPDATE OPERATIONS
  // ============================================================================

  /// Record a performance and update mastery
  Future<MasteryRecord> recordPerformance({
    required String uid,
    required String skillId,
    required double accuracy,
    String? exerciseId,
  }) async {
    try {
      final masteryRef = _db
          .collection('users')
          .doc(uid)
          .collection('mastery')
          .doc(skillId);

      final doc = await masteryRef.get();
      final now = DateTime.now();

      MasteryRecord currentMastery;

      if (doc.exists) {
        currentMastery = MasteryRecord.fromFirestore(doc);
      } else {
        // Create initial mastery record
        currentMastery = MasteryRecord(
          skillId: skillId,
          masteryScore: 0.0,
          evidenceCount: 0,
          lastUpdated: now,
          recentPerformance: [],
          currentStreak: 0,
          bestStreak: 0,
        );
      }

      // Add new performance point
      final newPerformance = PerformancePoint(
        timestamp: now,
        accuracy: accuracy,
        exerciseId: exerciseId,
      );

      final updatedPerformance = [
        ...currentMastery.recentPerformance,
        newPerformance,
      ];

      // Keep only recent performance
      final trimmedPerformance = updatedPerformance.length > maxRecentPerformance
          ? updatedPerformance.sublist(updatedPerformance.length - maxRecentPerformance)
          : updatedPerformance;

      // Calculate new mastery score using exponential moving average
      final newMasteryScore = _calculateMasteryScore(
        currentMastery.masteryScore,
        accuracy,
        currentMastery.evidenceCount,
      );

      // Calculate trend
      final trend = _calculateTrend(trimmedPerformance);

      // Update streak
      final isCorrect = accuracy >= 0.7;
      int newStreak = isCorrect ? currentMastery.currentStreak + 1 : 0;
      int newBestStreak = newStreak > currentMastery.bestStreak
          ? newStreak
          : currentMastery.bestStreak;

      // Create updated mastery record
      final updatedMastery = MasteryRecord(
        skillId: skillId,
        masteryScore: newMasteryScore,
        evidenceCount: currentMastery.evidenceCount + 1,
        trend: trend,
        lastUpdated: now,
        recentPerformance: trimmedPerformance,
        currentStreak: newStreak,
        bestStreak: newBestStreak,
        lastPracticed: now,
      );

      // Save to Firestore
      await masteryRef.set(updatedMastery.toMap());

      debugPrint(
          'MasteryService: Updated mastery for $skillId: ${updatedMastery.masteryScore.toStringAsFixed(2)}');

      return updatedMastery;
    } catch (e) {
      debugPrint('MasteryService.recordPerformance: Error - $e');
      rethrow;
    }
  }

  /// Calculate new mastery score using exponential moving average
  double _calculateMasteryScore(
      double currentScore, double newAccuracy, int evidenceCount) {
    if (evidenceCount == 0) {
      // First evidence - start at the performance level
      return newAccuracy;
    }

    // Use adaptive learning rate based on evidence count
    // More evidence = more stable (lower learning rate)
    final adaptiveLearningRate = learningRate / (1 + evidenceCount * 0.1);

    // Exponential moving average
    final newScore =
        currentScore * (1 - adaptiveLearningRate) + newAccuracy * adaptiveLearningRate;

    // Clamp to [0, 1]
    return newScore.clamp(0.0, 1.0);
  }

  /// Calculate trend from recent performance
  double _calculateTrend(List<PerformancePoint> performance) {
    if (performance.length < 3) return 0.0;

    // Compare recent half to earlier half
    final midpoint = performance.length ~/ 2;
    final recentHalf = performance.sublist(midpoint);
    final earlierHalf = performance.sublist(0, midpoint);

    final recentAvg =
        recentHalf.fold(0.0, (sum, p) => sum + p.accuracy) / recentHalf.length;
    final earlierAvg =
        earlierHalf.fold(0.0, (sum, p) => sum + p.accuracy) / earlierHalf.length;

    return recentAvg - earlierAvg;
  }

  /// Batch update mastery from exercise results
  Future<void> updateMasteryFromExercise({
    required String uid,
    required String exerciseId,
    required List<String> skillIds,
    required double overallAccuracy,
    Map<String, double>? skillAccuracies,
  }) async {
    try {
      for (final skillId in skillIds) {
        final accuracy = skillAccuracies?[skillId] ?? overallAccuracy;
        await recordPerformance(
          uid: uid,
          skillId: skillId,
          accuracy: accuracy,
          exerciseId: exerciseId,
        );
      }
    } catch (e) {
      debugPrint('MasteryService.updateMasteryFromExercise: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // MASTERY ANALYSIS
  // ============================================================================

  /// Get topic mastery summary
  Future<List<TopicMastery>> getTopicMastery(String uid) async {
    try {
      final allMastery = await getAllMastery(uid);

      // Get all skills to map skill -> topic
      final skillsSnapshot = await _db.collection('skills').get();
      final skillToTopic = <String, String>{};

      for (final doc in skillsSnapshot.docs) {
        final topic = doc.data()['topic'] as String?;
        if (topic != null) {
          skillToTopic[doc.id] = topic;
        }
      }

      // Group mastery by topic
      final topicMasteryMap = <String, List<MasteryRecord>>{};

      for (final mastery in allMastery) {
        final topic = skillToTopic[mastery.skillId] ?? 'general';
        topicMasteryMap.putIfAbsent(topic, () => []).add(mastery);
      }

      // Calculate topic summaries
      final topicSummaries = <TopicMastery>[];

      for (final entry in topicMasteryMap.entries) {
        final topic = entry.key;
        final masteryRecords = entry.value;

        final averageMastery = masteryRecords.fold(0.0, (sum, m) => sum + m.masteryScore) /
            masteryRecords.length;

        final masteredCount =
            masteryRecords.where((m) => m.masteryScore >= 0.8).length;

        final weakSkills = masteryRecords
            .where((m) => m.masteryScore < 0.5)
            .map((m) => m.skillId)
            .toList();

        final strongSkills = masteryRecords
            .where((m) => m.masteryScore >= 0.8)
            .map((m) => m.skillId)
            .toList();

        topicSummaries.add(TopicMastery(
          topic: topic,
          averageMastery: averageMastery,
          skillCount: masteryRecords.length,
          masteredCount: masteredCount,
          weakSkills: weakSkills,
          strongSkills: strongSkills,
        ));
      }

      // Sort by average mastery (lowest first - areas needing work)
      topicSummaries.sort((a, b) => a.averageMastery.compareTo(b.averageMastery));

      return topicSummaries;
    } catch (e) {
      debugPrint('MasteryService.getTopicMastery: Error - $e');
      return [];
    }
  }

  /// Get skills that need practice (below threshold)
  Future<List<MasteryRecord>> getSkillsNeedingPractice(
    String uid, {
    double threshold = 0.7,
    int limit = 10,
  }) async {
    try {
      final snapshot = await _db
          .collection('users')
          .doc(uid)
          .collection('mastery')
          .where('masteryScore', isLessThan: threshold)
          .orderBy('masteryScore')
          .limit(limit)
          .get();

      return snapshot.docs
          .map((doc) => MasteryRecord.fromFirestore(doc))
          .toList();
    } catch (e) {
      debugPrint('MasteryService.getSkillsNeedingPractice: Error - $e');
      return [];
    }
  }

  /// Get skills ready for advancement (above threshold)
  Future<List<MasteryRecord>> getMasteredSkills(
    String uid, {
    double threshold = 0.8,
    int limit = 10,
  }) async {
    try {
      final snapshot = await _db
          .collection('users')
          .doc(uid)
          .collection('mastery')
          .where('masteryScore', isGreaterThanOrEqualTo: threshold)
          .orderBy('masteryScore', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs
          .map((doc) => MasteryRecord.fromFirestore(doc))
          .toList();
    } catch (e) {
      debugPrint('MasteryService.getMasteredSkills: Error - $e');
      return [];
    }
  }

  /// Get skills with declining performance
  Future<List<MasteryRecord>> getDecliningSkills(String uid) async {
    try {
      final allMastery = await getAllMastery(uid);

      return allMastery
          .where((m) => (m.trend ?? 0) < -0.1)
          .toList()
        ..sort((a, b) => (a.trend ?? 0).compareTo(b.trend ?? 0));
    } catch (e) {
      debugPrint('MasteryService.getDecliningSkills: Error - $e');
      return [];
    }
  }

  /// Calculate overall mastery statistics
  Future<OverallMasteryStats> getOverallStats(String uid) async {
    try {
      final allMastery = await getAllMastery(uid);

      if (allMastery.isEmpty) {
        return const OverallMasteryStats(
          totalSkills: 0,
          averageMastery: 0,
          masteredCount: 0,
          proficientCount: 0,
          developingCount: 0,
          noviceCount: 0,
          totalPracticeTime: Duration.zero,
          currentStreak: 0,
          bestStreak: 0,
        );
      }

      final averageMastery =
          allMastery.fold(0.0, (sum, m) => sum + m.masteryScore) / allMastery.length;

      int masteredCount = 0;
      int proficientCount = 0;
      int developingCount = 0;
      int noviceCount = 0;
      int maxStreak = 0;
      int maxBestStreak = 0;

      for (final m in allMastery) {
        switch (m.level) {
          case MasteryLevel.mastered:
            masteredCount++;
            break;
          case MasteryLevel.proficient:
            proficientCount++;
            break;
          case MasteryLevel.developing:
            developingCount++;
            break;
          case MasteryLevel.novice:
            noviceCount++;
            break;
        }

        if (m.currentStreak > maxStreak) maxStreak = m.currentStreak;
        if (m.bestStreak > maxBestStreak) maxBestStreak = m.bestStreak;
      }

      return OverallMasteryStats(
        totalSkills: allMastery.length,
        averageMastery: averageMastery,
        masteredCount: masteredCount,
        proficientCount: proficientCount,
        developingCount: developingCount,
        noviceCount: noviceCount,
        totalPracticeTime: Duration.zero, // Would need to track separately
        currentStreak: maxStreak,
        bestStreak: maxBestStreak,
      );
    } catch (e) {
      debugPrint('MasteryService.getOverallStats: Error - $e');
      return const OverallMasteryStats(
        totalSkills: 0,
        averageMastery: 0,
        masteredCount: 0,
        proficientCount: 0,
        developingCount: 0,
        noviceCount: 0,
        totalPracticeTime: Duration.zero,
        currentStreak: 0,
        bestStreak: 0,
      );
    }
  }

  // ============================================================================
  // CLASS-SPECIFIC MASTERY
  // ============================================================================

  /// Get mastery filtered by submissions in a specific class
  Future<List<MasteryRecord>> getClassSpecificMastery(
    String uid,
    String classId,
  ) async {
    // This would require tracking which exercises/skills were practiced
    // in which class context. For now, return all mastery.
    // In a full implementation, you'd filter by exerciseIds from class assignments.
    return getAllMastery(uid);
  }
}

/// Overall mastery statistics
class OverallMasteryStats {
  final int totalSkills;
  final double averageMastery;
  final int masteredCount;
  final int proficientCount;
  final int developingCount;
  final int noviceCount;
  final Duration totalPracticeTime;
  final int currentStreak;
  final int bestStreak;

  const OverallMasteryStats({
    required this.totalSkills,
    required this.averageMastery,
    required this.masteredCount,
    required this.proficientCount,
    required this.developingCount,
    required this.noviceCount,
    required this.totalPracticeTime,
    required this.currentStreak,
    required this.bestStreak,
  });

  double get masteryPercentage => totalSkills > 0 ? averageMastery * 100 : 0;

  MasteryLevel get overallLevel {
    if (averageMastery >= 0.8) return MasteryLevel.mastered;
    if (averageMastery >= 0.6) return MasteryLevel.proficient;
    if (averageMastery >= 0.3) return MasteryLevel.developing;
    return MasteryLevel.novice;
  }
}
