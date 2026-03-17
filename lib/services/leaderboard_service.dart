// lib/services/leaderboard_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Leaderboard entry model
class LeaderboardEntry {
  final String odUserId;
  final String displayName;
  final int totalScore;
  final int? grade;
  final DateTime? lastPlayedAt;
  final int rank;

  LeaderboardEntry({
    required this.odUserId,
    required this.displayName,
    required this.totalScore,
    this.grade,
    this.lastPlayedAt,
    required this.rank,
  });

  factory LeaderboardEntry.fromMap(Map<String, dynamic> map, int rank) {
    return LeaderboardEntry(
      odUserId: map['odUserId'] ?? '',
      displayName: map['displayName'] ?? 'Anonymous',
      totalScore: map['totalScore'] ?? 0,
      grade: map['grade'],
      lastPlayedAt: map['lastPlayedAt'] != null
          ? (map['lastPlayedAt'] as Timestamp).toDate()
          : null,
      rank: rank,
    );
  }

  /// Check if this entry belongs to the current user
  bool isCurrentUser(String? currentUid) => odUserId == currentUid;
}

/// Service for accessing leaderboards
class LeaderboardService extends ChangeNotifier {
  static final LeaderboardService _instance = LeaderboardService._internal();
  static LeaderboardService get instance => _instance;
  factory LeaderboardService() => _instance;

  LeaderboardService._internal();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  List<LeaderboardEntry> _globalLeaderboard = [];
  final Map<int, List<LeaderboardEntry>> _gradeLeaderboards = {};
  DateTime? _lastUpdated;
  bool _isLoading = false;

  List<LeaderboardEntry> get globalLeaderboard => _globalLeaderboard;
  Map<int, List<LeaderboardEntry>> get gradeLeaderboards => _gradeLeaderboards;
  DateTime? get lastUpdated => _lastUpdated;
  bool get isLoading => _isLoading;

  /// Get current user's rank on global leaderboard
  int? get currentUserRank {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;

    final entry = _globalLeaderboard.where((e) => e.odUserId == uid).firstOrNull;
    return entry?.rank;
  }

  /// Fetch global leaderboard
  Future<void> fetchGlobalLeaderboard() async {
    _isLoading = true;
    notifyListeners();

    try {
      final doc = await _db.doc('leaderboards/global').get();
      if (doc.exists) {
        final data = doc.data()!;
        final entries = (data['entries'] as List<dynamic>? ?? []);

        _globalLeaderboard = entries
            .asMap()
            .entries
            .map((e) => LeaderboardEntry.fromMap(
                  e.value as Map<String, dynamic>,
                  e.key + 1,
                ))
            .toList();

        _lastUpdated = data['updatedAt'] != null
            ? (data['updatedAt'] as Timestamp).toDate()
            : null;
      }
    } catch (e) {
      debugPrint('Error fetching global leaderboard: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Fetch leaderboard for a specific grade
  Future<void> fetchGradeLeaderboard(int grade) async {
    _isLoading = true;
    notifyListeners();

    try {
      final doc = await _db.doc('leaderboards/grade_$grade').get();
      if (doc.exists) {
        final data = doc.data()!;
        final entries = (data['entries'] as List<dynamic>? ?? []);

        _gradeLeaderboards[grade] = entries
            .asMap()
            .entries
            .map((e) => LeaderboardEntry.fromMap(
                  e.value as Map<String, dynamic>,
                  e.key + 1,
                ))
            .toList();
      }
    } catch (e) {
      debugPrint('Error fetching grade $grade leaderboard: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Get leaderboard for user's grade
  Future<List<LeaderboardEntry>> getMyGradeLeaderboard() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return [];

    final userDoc = await _db.doc('users/$uid').get();
    final grade = userDoc.data()?['grade'];

    if (grade == null) return [];

    await fetchGradeLeaderboard(grade);
    return _gradeLeaderboards[grade] ?? [];
  }

  /// Get top entries for display in widgets
  List<LeaderboardEntry> getTopEntries(int count) {
    return _globalLeaderboard.take(count).toList();
  }

  /// Get entries around current user (e.g., 2 above and 2 below)
  List<LeaderboardEntry> getEntriesAroundUser({int spread = 2}) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return [];

    final userIndex =
        _globalLeaderboard.indexWhere((e) => e.odUserId == uid);
    if (userIndex < 0) return [];

    final start = (userIndex - spread).clamp(0, _globalLeaderboard.length);
    final end =
        (userIndex + spread + 1).clamp(0, _globalLeaderboard.length);

    return _globalLeaderboard.sublist(start, end);
  }
}
