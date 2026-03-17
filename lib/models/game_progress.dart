// lib/models/game_progress.dart
import 'package:cloud_firestore/cloud_firestore.dart';

enum GameType {
  followPattern,
  distanceChallenge,
  speedTest,
}

class GameSession {
  final String id;
  final String userId;
  final GameType gameType;
  final int score;
  final int accuracy; // percentage 0-100
  final int level;
  final DateTime completedAt;
  final Map<String, dynamic> details; // game-specific data
  /// Display name for leaderboard (set when saving from current user).
  final String? displayName;

  GameSession({
    required this.id,
    required this.userId,
    required this.gameType,
    required this.score,
    required this.accuracy,
    required this.level,
    required this.completedAt,
    required this.details,
    this.displayName,
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'userId': userId,
      'gameType': gameType.name,
      'score': score,
      'accuracy': accuracy,
      'level': level,
      'completedAt': Timestamp.fromDate(completedAt),
      'details': details,
    };
    if (displayName != null) map['displayName'] = displayName;
    return map;
  }

  factory GameSession.fromJson(Map<String, dynamic> json) {
    // Firestore may return numbers as int or double; normalize to int
    int toInt(dynamic v) {
      if (v == null) return 0;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return 0;
    }
    final detailsRaw = json['details'];
    final details = detailsRaw is Map<String, dynamic>
        ? detailsRaw
        : (detailsRaw is Map ? Map<String, dynamic>.from(detailsRaw) : <String, dynamic>{});
    return GameSession(
      id: json['id'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      gameType: GameType.values.firstWhere(
        (e) => e.name == json['gameType'],
        orElse: () => GameType.followPattern,
      ),
      score: toInt(json['score']),
      accuracy: toInt(json['accuracy']),
      level: toInt(json['level']).clamp(1, 999),
      completedAt: json['completedAt'] != null && json['completedAt'] is Timestamp
          ? (json['completedAt'] as Timestamp).toDate()
          : DateTime.now(),
      details: details,
      displayName: json['displayName'] as String?,
    );
  }
}

class GameProgress {
  final String userId;
  final Map<String, GameStats> statsPerGame; // gameType -> stats
  final DateTime lastPlayedAt;

  GameProgress({
    required this.userId,
    required this.statsPerGame,
    required this.lastPlayedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'statsPerGame':
          statsPerGame.map((key, value) => MapEntry(key, value.toJson())),
      'lastPlayedAt': Timestamp.fromDate(lastPlayedAt),
    };
  }

  factory GameProgress.fromJson(Map<String, dynamic> json) {
    final statsMap = (json['statsPerGame'] as Map<String, dynamic>?) ?? {};
    return GameProgress(
      userId: json['userId'] as String,
      statsPerGame: statsMap.map(
        (key, value) =>
            MapEntry(key, GameStats.fromJson(value as Map<String, dynamic>)),
      ),
      lastPlayedAt: (json['lastPlayedAt'] as Timestamp).toDate(),
    );
  }
}

class GameStats {
  final int gamesPlayed;
  final int highScore;
  final int highestLevel;
  final double averageAccuracy;
  final int totalScore;

  GameStats({
    required this.gamesPlayed,
    required this.highScore,
    required this.highestLevel,
    required this.averageAccuracy,
    required this.totalScore,
  });

  Map<String, dynamic> toJson() {
    return {
      'gamesPlayed': gamesPlayed,
      'highScore': highScore,
      'highestLevel': highestLevel,
      'averageAccuracy': averageAccuracy,
      'totalScore': totalScore,
    };
  }

  factory GameStats.fromJson(Map<String, dynamic> json) {
    return GameStats(
      gamesPlayed: json['gamesPlayed'] as int,
      highScore: json['highScore'] as int,
      highestLevel: json['highestLevel'] as int,
      averageAccuracy: (json['averageAccuracy'] as num).toDouble(),
      totalScore: json['totalScore'] as int,
    );
  }

  GameStats copyWith({
    int? gamesPlayed,
    int? highScore,
    int? highestLevel,
    double? averageAccuracy,
    int? totalScore,
  }) {
    return GameStats(
      gamesPlayed: gamesPlayed ?? this.gamesPlayed,
      highScore: highScore ?? this.highScore,
      highestLevel: highestLevel ?? this.highestLevel,
      averageAccuracy: averageAccuracy ?? this.averageAccuracy,
      totalScore: totalScore ?? this.totalScore,
    );
  }
}
