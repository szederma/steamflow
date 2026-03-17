// lib/services/game_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/game_progress.dart';

class GameService {
  static final GameService instance = GameService._();
  GameService._();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Called when user returns from a game so the games list can refresh leaderboard and progress.
  VoidCallback? _onReturnToGamesPage;
  void registerOnReturnToGamesPage(VoidCallback? cb) {
    _onReturnToGamesPage = cb;
  }
  void notifyReturnToGamesPage() {
    _onReturnToGamesPage?.call();
  }

  /// Check if user can save data - allow any authenticated user
  bool _canSaveData(User? user) {
    // Allow any authenticated user to save game sessions
    // This ensures scores always appear on the leaderboard
    return user != null;
  }

  // Save a completed game session
  Future<bool> saveGameSession(GameSession session) async {
    final user = _auth.currentUser;
    if (user == null) {
      debugPrint('GameService: Cannot save - user is null');
      return false;
    }
    
    if (!_canSaveData(user)) {
      debugPrint('GameService: Cannot save - user not authorized (anonymous=${user.isAnonymous}, emailVerified=${user.emailVerified})');
      return false;
    }

    try {
      debugPrint('GameService: Saving game session ${session.id} for user ${user.uid} (anonymous=${user.isAnonymous})...');
      final displayName = user.displayName?.trim().isNotEmpty == true
          ? user.displayName!
          : (user.email ?? 'Player');
      final data = session.toJson();
      data['userId'] = user.uid;
      data['displayName'] = displayName;
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('game_sessions')
          .doc(session.id)
          .set(data);

      // Update overall progress
      await _updateGameProgress(session);
      debugPrint('GameService: Save successful!');
      return true;
    } catch (e) {
      debugPrint('GameService: Save FAILED - $e');
      rethrow;
    }
  }

  // Update game progress statistics
  Future<void> _updateGameProgress(GameSession session) async {
    final user = _auth.currentUser;
    if (user == null || !_canSaveData(user)) {
      debugPrint('GameService: Cannot update progress - user null or not authorized');
      return;
    }

    final progressRef = _firestore
        .collection('users')
        .doc(user.uid)
        .collection('game_progress')
        .doc('overall');

    await _firestore.runTransaction((transaction) async {
      final doc = await transaction.get(progressRef);

      GameProgress progress;
      if (doc.exists) {
        progress = GameProgress.fromJson(doc.data()!);
      } else {
        progress = GameProgress(
          userId: user.uid,
          statsPerGame: {},
          lastPlayedAt: DateTime.now(),
        );
      }

      // Get or create stats for this game type
      final gameKey = session.gameType.name;
      final currentStats = progress.statsPerGame[gameKey] ??
          GameStats(
            gamesPlayed: 0,
            highScore: 0,
            highestLevel: 0,
            averageAccuracy: 0,
            totalScore: 0,
          );

      // Calculate new average accuracy
      final newGamesPlayed = currentStats.gamesPlayed + 1;
      final newTotalScore = currentStats.totalScore + session.score;
      final newAverageAccuracy =
          ((currentStats.averageAccuracy * currentStats.gamesPlayed) +
                  session.accuracy) /
              newGamesPlayed;

      // Update stats
      final newStats = currentStats.copyWith(
        gamesPlayed: newGamesPlayed,
        highScore: session.score > currentStats.highScore
            ? session.score
            : currentStats.highScore,
        highestLevel: session.level > currentStats.highestLevel
            ? session.level
            : currentStats.highestLevel,
        averageAccuracy: newAverageAccuracy,
        totalScore: newTotalScore,
      );

      // Update progress
      final updatedStatsMap =
          Map<String, GameStats>.from(progress.statsPerGame);
      updatedStatsMap[gameKey] = newStats;

      final updatedProgress = GameProgress(
        userId: user.uid,
        statsPerGame: updatedStatsMap,
        lastPlayedAt: DateTime.now(),
      );

      transaction.set(progressRef, updatedProgress.toJson());
    });
  }

  // Get game progress
  Future<GameProgress?> getGameProgress() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final doc = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('game_progress')
          .doc('overall')
          .get();

      if (!doc.exists) return null;
      return GameProgress.fromJson(doc.data()!);
    } catch (e) {
      print('Error getting game progress: $e');
      return null;
    }
  }

  // Get recent game sessions
  Future<List<GameSession>> getRecentSessions({int limit = 10}) async {
    final user = _auth.currentUser;
    if (user == null) return [];

    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('game_sessions')
          .orderBy('completedAt', descending: true)
          .limit(limit)
          .get();

      return snapshot.docs
          .map((doc) => GameSession.fromJson(doc.data()))
          .toList();
    } catch (e) {
      print('Error getting recent sessions: $e');
      return [];
    }
  }

  // Get leaderboard (top scores for a game type) from Firebase.
  // Requires Firestore collection group index on game_sessions: gameType (ASC), score (DESC).
  Future<List<GameSession>> getLeaderboard(GameType gameType,
      {int limit = 10}) async {
    try {
      final snapshot = await _firestore
          .collectionGroup('game_sessions')
          .where('gameType', isEqualTo: gameType.name)
          .orderBy('score', descending: true)
          .limit(limit)
          .get();

      final sessions = <GameSession>[];
      for (final doc in snapshot.docs) {
        try {
          sessions.add(GameSession.fromJson(doc.data()));
        } catch (e) {
          debugPrint('GameService: Skipping invalid leaderboard doc ${doc.id}: $e');
        }
      }
      return sessions;
    } on FirebaseException catch (e) {
      debugPrint('GameService: Leaderboard Firebase error (${e.code}): ${e.message}');
      if (e.message != null && e.message!.contains('index')) {
        debugPrint('GameService: Deploy Firestore indexes: firebase deploy --only firestore:indexes');
      }
      return [];
    } catch (e, st) {
      debugPrint('GameService: Error getting leaderboard: $e');
      debugPrint('GameService: $st');
      return [];
    }
  }
}
