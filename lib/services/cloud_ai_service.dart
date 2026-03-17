// lib/services/cloud_ai_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

/// Service for AI chat using secure Cloud Functions
/// This keeps the OpenAI API key secure on the server side
class CloudAIService {
  static final CloudAIService _instance = CloudAIService._internal();
  factory CloudAIService() => _instance;
  CloudAIService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: 'us-central1');

  /// Check remaining AI requests for today
  Future<int> getRemainingRequests() async {
    final user = _auth.currentUser;
    if (user == null) return 0;

    final today = DateTime.now().toIso8601String().split('T')[0];
    final usageDoc =
        await _db.doc('users/${user.uid}/ai_usage/$today').get();

    if (!usageDoc.exists) return 50; // Default free tier limit

    final data = usageDoc.data();
    final count = data?['count'] ?? 0;
    final isPremium = (await _db.doc('users/${user.uid}').get())
            .data()?['isPremium'] ??
        false;

    final limit = isPremium ? 500 : 50;
    return (limit - count).clamp(0, limit) as int;
  }

  /// Send a chat message through the secure Cloud Function
  /// Returns the AI response and remaining requests
  Future<CloudAIResponse> chat({
    required List<Map<String, dynamic>> messages,
    Map<String, dynamic>? context,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw CloudAIException('Must be logged in to use AI assistant');
    }

    try {
      final callable = _functions.httpsCallable('aiChat');
      final res = await callable.call({
        'messages': messages,
        'context': context,
      });

      final result = res.data;
      String content = '';
      int tokensUsed = 0;
      int remainingToday = 0;

      if (result is String) {
        content = result;
      } else if (result is Map) {
        content =
            (result['response'] ?? result['content'] ?? result['text'] ?? '')
                .toString();
        tokensUsed = (result['tokensUsed'] ?? 0) is int
            ? (result['tokensUsed'] ?? 0) as int
            : int.tryParse((result['tokensUsed'] ?? '0').toString()) ?? 0;
        remainingToday = (result['remainingToday'] ?? 0) is int
            ? (result['remainingToday'] ?? 0) as int
            : int.tryParse((result['remainingToday'] ?? '0').toString()) ?? 0;
      }

      return CloudAIResponse(
        content: content,
        tokensUsed: tokensUsed,
        remainingToday: remainingToday,
      );
    } catch (e) {
      if (e is FirebaseFunctionsException) {
        throw CloudAIException(e.message ?? 'AI service error');
      }
      if (e is CloudAIException) rethrow;
      debugPrint('CloudAI error: $e');
      throw CloudAIException('Failed to connect to AI service');
    }
  }
}

/// Response from Cloud AI service
class CloudAIResponse {
  final String content;
  final int tokensUsed;
  final int remainingToday;

  CloudAIResponse({
    required this.content,
    required this.tokensUsed,
    required this.remainingToday,
  });
}

/// Exception for Cloud AI errors
class CloudAIException implements Exception {
  final String message;
  CloudAIException(this.message);

  @override
  String toString() => message;
}
