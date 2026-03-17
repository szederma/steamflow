// lib/services/learning_progress_service.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/learning_progress.dart';

/// Singleton service that manages learning progress for the current user.
/// Saves progress to Firestore and provides real-time updates.
class LearningProgressService extends ChangeNotifier {
  static final LearningProgressService _instance =
      LearningProgressService._internal();
  static LearningProgressService get instance => _instance;
  factory LearningProgressService() => _instance;

  LearningProgressService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Cached learning progress
  LearningProgress _progress = LearningProgress();
  bool _isLoading = false;
  bool _initialized = false;

  // Stream subscriptions
  StreamSubscription<QuerySnapshot>? _progressSubscription;
  StreamSubscription<User?>? _authSubscription;

  /// Current learning progress
  LearningProgress get progress => _progress;

  /// Whether service is currently loading data
  bool get isLoading => _isLoading;

  /// Whether service has been initialized
  bool get isInitialized => _initialized;

  /// Initialize the service
  Future<void> initialize() async {
    if (_initialized) return;

    // Listen to auth state changes
    _authSubscription = _auth.authStateChanges().listen(_onAuthStateChanged);

    // Load initial data if user is already signed in
    if (_auth.currentUser != null) {
      await _loadProgress();
    }

    _initialized = true;
  }

  /// Called when auth state changes
  Future<void> _onAuthStateChanged(User? user) async {
    if (user == null) {
      // User signed out - clear cache
      _progress = LearningProgress();
      _progressSubscription?.cancel();
      _progressSubscription = null;
      notifyListeners();
    } else {
      // User signed in - load their progress
      await _loadProgress();
    }
  }

  /// Load progress from Firestore
  Future<void> _loadProgress() async {
    final user = _auth.currentUser;
    if (user == null) return;

    _isLoading = true;
    notifyListeners();

    try {
      // Cancel previous subscription
      await _progressSubscription?.cancel();

      // Set up real-time listener for progress updates
      _progressSubscription = _db
          .collection('users')
          .doc(user.uid)
          .collection('learning_progress')
          .snapshots()
          .listen((snapshot) {
        final exercises = <String, ExerciseProgress>{};
        int completedCount = 0;
        int startedCount = 0;
        DateTime? lastActivity;

        for (final doc in snapshot.docs) {
          try {
            final progress = ExerciseProgress.fromMap(doc.data());
            exercises[progress.exerciseId] = progress;

            if (progress.isCompleted) {
              completedCount++;
            } else if (progress.isInProgress) {
              startedCount++;
            }

            // Track most recent activity
            final activityTime = progress.lastAttemptAt ?? progress.startedAt;
            if (activityTime != null) {
              if (lastActivity == null || activityTime.isAfter(lastActivity)) {
                lastActivity = activityTime;
              }
            }
          } catch (e) {
            debugPrint('Error parsing exercise progress: $e');
          }
        }

        _progress = LearningProgress(
          exercises: exercises,
          lastActivityAt: lastActivity,
          totalExercisesCompleted: completedCount,
          totalExercisesStarted: startedCount,
        );

        _isLoading = false;
        notifyListeners();
      }, onError: (error) {
        debugPrint('Error loading learning progress: $error');
        _isLoading = false;
        notifyListeners();
      });
    } catch (e) {
      debugPrint('Error setting up progress listener: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Mark an exercise as started (in-progress)
  Future<void> startExercise({
    required String exerciseId,
    required String levelId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final existingProgress = _progress.getExerciseProgress(exerciseId);

    // If already completed, don't change status to in-progress
    if (existingProgress?.isCompleted == true) {
      // Just update last attempt time
      await _updateExercise(
        exerciseId: exerciseId,
        levelId: levelId,
        updates: {
          'lastAttemptAt': FieldValue.serverTimestamp(),
          'attemptCount': FieldValue.increment(1),
        },
      );
      return;
    }

    // If not started yet, set started time
    final isFirstStart = existingProgress == null;

    await _updateExercise(
      exerciseId: exerciseId,
      levelId: levelId,
      updates: {
        'status': ExerciseStatus.inProgress.name,
        'lastAttemptAt': FieldValue.serverTimestamp(),
        'attemptCount': FieldValue.increment(1),
        if (isFirstStart) 'startedAt': FieldValue.serverTimestamp(),
      },
    );
  }

  /// Mark an exercise as completed
  Future<void> completeExercise({
    required String exerciseId,
    required String levelId,
    int? score,
    int? accuracy,
    Map<String, dynamic>? metadata,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final existingProgress = _progress.getExerciseProgress(exerciseId);

    // Determine if we need to update best score/accuracy
    int? newBestScore = score;
    int? newBestAccuracy = accuracy;

    if (existingProgress != null) {
      if (score != null && existingProgress.bestScore != null) {
        newBestScore = score > existingProgress.bestScore! ? score : null;
      }
      if (accuracy != null && existingProgress.bestAccuracy != null) {
        newBestAccuracy =
            accuracy > existingProgress.bestAccuracy! ? accuracy : null;
      }
    }

    final updates = <String, dynamic>{
      'status': ExerciseStatus.completed.name,
      'completedAt': FieldValue.serverTimestamp(),
      'lastAttemptAt': FieldValue.serverTimestamp(),
    };

    if (newBestScore != null) {
      updates['bestScore'] = newBestScore;
    }
    if (newBestAccuracy != null) {
      updates['bestAccuracy'] = newBestAccuracy;
    }
    if (metadata != null) {
      updates['metadata'] = metadata;
    }

    // If not started yet, also set started time
    if (existingProgress == null) {
      updates['startedAt'] = FieldValue.serverTimestamp();
      updates['attemptCount'] = 1;
    }

    await _updateExercise(
      exerciseId: exerciseId,
      levelId: levelId,
      updates: updates,
    );
  }

  /// Record an exercise attempt (for tracking progress without completing)
  Future<void> recordExerciseAttempt({
    required String exerciseId,
    required String levelId,
    required bool isCorrect,
    int? level,
    Map<String, dynamic>? metadata,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;

    // Start the exercise if not already started
    await startExercise(exerciseId: exerciseId, levelId: levelId);

    // Update attempt count and optionally metadata
    final updates = <String, dynamic>{
      'lastAttemptAt': FieldValue.serverTimestamp(),
    };

    if (isCorrect) {
      updates['correctAttempts'] = FieldValue.increment(1);
    }

    if (level != null) {
      updates['currentLevel'] = level;
    }

    if (metadata != null) {
      updates['metadata'] = metadata;
    }

    await _updateExercise(
      exerciseId: exerciseId,
      levelId: levelId,
      updates: updates,
    );
  }

  /// Check if user can save data (either verified email OR anonymous account)
  bool _canSaveData(User? user) {
    if (user == null) return false;
    return user.isAnonymous || user.emailVerified;
  }

  /// Mark an exercise as not completed (reset to in-progress or not-started)
  Future<void> uncompleteExercise({
    required String exerciseId,
    required String levelId,
    bool resetToNotStarted = false,
  }) async {
    final user = _auth.currentUser;
    // Require email verification OR anonymous account to modify learning_progress
    if (!_canSaveData(user)) return;

    if (resetToNotStarted) {
      // Delete the progress document entirely
      try {
        await _db
            .collection('users')
            .doc(user!.uid)
            .collection('learning_progress')
            .doc(exerciseId)
            .delete();
      } catch (e) {
        debugPrint('Error deleting exercise progress: $e');
      }
    } else {
      // Just change status to in-progress
      await _updateExercise(
        exerciseId: exerciseId,
        levelId: levelId,
        updates: {
          'status': ExerciseStatus.inProgress.name,
          'completedAt': FieldValue.delete(),
        },
      );
    }
  }

  /// Update exercise progress in Firestore
  Future<bool> _updateExercise({
    required String exerciseId,
    required String levelId,
    required Map<String, dynamic> updates,
  }) async {
    final user = _auth.currentUser;
    // Require email verification OR anonymous account to write to learning_progress
    if (user == null) {
      debugPrint('LearningProgressService: Cannot save - user is null');
      return false;
    }
    
    if (!_canSaveData(user)) {
      debugPrint('LearningProgressService: Cannot save - user not authorized (anonymous=${user.isAnonymous}, emailVerified=${user.emailVerified})');
      return false;
    }

    try {
      debugPrint('LearningProgressService: Saving exercise $exerciseId for user ${user.uid}...');
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('learning_progress')
          .doc(exerciseId)
          .set({
        'exerciseId': exerciseId,
        'levelId': levelId,
        ...updates,
      }, SetOptions(merge: true));
      debugPrint('LearningProgressService: Save successful!');
      return true;
    } catch (e) {
      debugPrint('LearningProgressService: Save FAILED - $e');
      return false;
    }
  }

  /// Update progress with specific score/accuracy without completing
  Future<void> updateExerciseAttempt({
    required String exerciseId,
    required String levelId,
    int? score,
    int? accuracy,
    Map<String, dynamic>? metadata,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final existingProgress = _progress.getExerciseProgress(exerciseId);

    final updates = <String, dynamic>{
      'lastAttemptAt': FieldValue.serverTimestamp(),
      'attemptCount': FieldValue.increment(1),
    };

    // Update best score if better
    if (score != null) {
      if (existingProgress?.bestScore == null ||
          score > existingProgress!.bestScore!) {
        updates['bestScore'] = score;
      }
    }

    // Update best accuracy if better
    if (accuracy != null) {
      if (existingProgress?.bestAccuracy == null ||
          accuracy > existingProgress!.bestAccuracy!) {
        updates['bestAccuracy'] = accuracy;
      }
    }

    if (metadata != null) {
      updates['metadata'] = metadata;
    }

    await _updateExercise(
      exerciseId: exerciseId,
      levelId: levelId,
      updates: updates,
    );
  }

  // ============================================
  // HELPER METHODS FOR UI
  // ============================================

  /// Get the next recommended exercise to continue
  ExerciseProgress? getExerciseToContinue() {
    return _progress.mostRecentInProgress;
  }

  /// Get the next uncompleted exercise for a level
  String? getNextExerciseForLevel(String levelId) {
    final order = ExerciseRegistry.getExerciseOrderForLevel(levelId);
    return _progress.getNextUncompletedExercise(order);
  }

  /// Get overall progress percentage for a level (0.0 - 1.0)
  double getProgressForLevel(String levelId) {
    final total = ExerciseRegistry.getTotalExercisesForLevel(levelId);
    if (total == 0) return 0.0;

    final completed = _progress.getCompletedCountForLevel(levelId);
    return completed / total;
  }

  /// Get smart recommendation for home page
  /// Prioritizes the user's preferred level
  ExerciseRecommendation? getSmartRecommendation({String? preferredLevel}) {
    // Priority 1: Continue an in-progress exercise (from preferred level if set)
    final inProgress = _progress.mostRecentInProgress;
    if (inProgress != null) {
      // If there's a preferred level, only recommend in-progress from that level
      if (preferredLevel == null || inProgress.levelId == preferredLevel) {
        return ExerciseRecommendation(
          exerciseId: inProgress.exerciseId,
          levelId: inProgress.levelId,
          type: RecommendationType.continueExercise,
          reason: 'continue_exercise_reason',
        );
      }
    }

    // Priority 2: Start next exercise in preferred level first
    final levelsToCheck = preferredLevel != null
        ? [
            preferredLevel,
            ...ExerciseRegistry.enabledLevels.where((l) => l != preferredLevel)
          ]
        : ExerciseRegistry.enabledLevels;

    for (final levelId in levelsToCheck) {
      final nextExercise = getNextExerciseForLevel(levelId);
      if (nextExercise != null) {
        final isFirstExercise = _progress.getExercisesForLevel(levelId).isEmpty;
        return ExerciseRecommendation(
          exerciseId: nextExercise,
          levelId: levelId,
          type: isFirstExercise
              ? RecommendationType.startLevel
              : RecommendationType.nextExercise,
          reason:
              isFirstExercise ? 'start_level_reason' : 'next_exercise_reason',
        );
      }
    }

    // All exercises completed!
    return null;
  }

  /// Get summary stats
  LearningStats getStats() {
    int totalExercises = 0;
    for (final level in ExerciseRegistry.enabledLevels) {
      totalExercises += ExerciseRegistry.getTotalExercisesForLevel(level);
    }

    return LearningStats(
      totalExercises: totalExercises,
      completedExercises: _progress.totalExercisesCompleted,
      inProgressExercises: _progress.inProgressExercises.length,
      lastActivityAt: _progress.lastActivityAt,
    );
  }

  /// Dispose resources
  @override
  void dispose() {
    _progressSubscription?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }

  /// Manually refresh progress
  Future<void> refresh() async {
    await _loadProgress();
  }
}

/// Type of recommendation
enum RecommendationType {
  continueExercise,
  nextExercise,
  startLevel,
  reviewExercise,
}

/// A recommendation for what exercise to do next
class ExerciseRecommendation {
  final String exerciseId;
  final String levelId;
  final RecommendationType type;
  final String reason;

  const ExerciseRecommendation({
    required this.exerciseId,
    required this.levelId,
    required this.type,
    required this.reason,
  });
}

/// Summary statistics for learning progress
class LearningStats {
  final int totalExercises;
  final int completedExercises;
  final int inProgressExercises;
  final DateTime? lastActivityAt;

  const LearningStats({
    required this.totalExercises,
    required this.completedExercises,
    required this.inProgressExercises,
    this.lastActivityAt,
  });

  /// Progress as percentage (0-100)
  int get progressPercentage {
    if (totalExercises == 0) return 0;
    return ((completedExercises / totalExercises) * 100).round();
  }

  /// Progress as fraction (0.0-1.0)
  double get progressFraction {
    if (totalExercises == 0) return 0.0;
    return completedExercises / totalExercises;
  }
}
