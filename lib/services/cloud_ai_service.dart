// lib/services/cloud_ai_service.dart
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Service for AI chat using secure Cloud Functions
/// This keeps the OpenAI API key secure on the server side
class CloudAIService {
  static final CloudAIService _instance = CloudAIService._internal();
  factory CloudAIService() => _instance;
  CloudAIService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Cloud Function URL - update this after deployment
  // For emulator testing: http://localhost:5001/YOUR_PROJECT/us-central1/aiChat
  // For production: https://us-central1-steamflowapp.cloudfunctions.net/aiChat
  static const String _cloudFunctionUrl =
      'https://us-central1-steamflowapp.cloudfunctions.net/aiChat';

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
    required List<Map<String, String>> messages,
    Map<String, dynamic>? context,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw CloudAIException('Must be logged in to use AI assistant');
    }

    try {
      // Get ID token for authentication
      final idToken = await user.getIdToken();

      final response = await http.post(
        Uri.parse(_cloudFunctionUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({
          'data': {
            'messages': messages,
            'context': context,
          },
        }),
      );

      if (response.statusCode != 200) {
        final errorData = jsonDecode(response.body);
        final errorMessage =
            errorData['error']?['message'] ?? 'AI service error';
        throw CloudAIException(errorMessage);
      }

      final data = jsonDecode(response.body);
      final result = data['result'];
      String content = '';
      if (result is String) {
        content = result;
      } else if (result is Map) {
        content = (result['response'] ?? result['content'] ?? result['text'] ?? '').toString();
      }
      final tokensUsed = result is Map ? (result['tokensUsed'] ?? 0) as int : 0;
      final remainingToday = result is Map ? (result['remainingToday'] ?? 0) as int : 0;

      return CloudAIResponse(
        content: content,
        tokensUsed: tokensUsed,
        remainingToday: remainingToday,
      );
    } catch (e) {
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
