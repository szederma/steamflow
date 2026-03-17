// lib/models/ai_modify_conversation.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Type of AI modify conversation (animation step vs whole exercise).
enum AiModifyConversationType {
  animation,
  exercise,
}

/// A single message in an AI modify conversation.
class AiModifyMessage {
  const AiModifyMessage({required this.role, required this.content});
  final String role; // 'user' | 'assistant'
  final String content;

  Map<String, dynamic> toMap() => {'role': role, 'content': content};

  factory AiModifyMessage.fromMap(Map<String, dynamic> map) {
    final role = map['role'];
    final content = map['content'];
    return AiModifyMessage(
      role: role is String ? role : (role?.toString() ?? 'user'),
      content: content is String ? content : (content?.toString() ?? ''),
    );
  }
}

/// Conversation history for "Modify current animation" or "Modify exercise with AI".
/// Stored per user in Firestore.
class AiModifyConversation {
  const AiModifyConversation({
    required this.id,
    required this.userId,
    required this.type,
    required this.exerciseId,
    this.stepId,
    this.title,
    required this.messages,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;
  final AiModifyConversationType type;
  final String exerciseId;
  final String? stepId;
  final String? title;
  final List<AiModifyMessage> messages;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'type': type.name,
      'exerciseId': exerciseId,
      'stepId': stepId,
      'title': title,
      'messages': messages.map((m) => m.toMap()).toList(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  static DateTime _parseDate(dynamic v) {
    if (v == null) return DateTime.now();
    if (v is Timestamp) return v.toDate();
    if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
    return DateTime.now();
  }

  factory AiModifyConversation.fromMap(Map<String, dynamic> map) {
    final rawMessages = map['messages'];
    final messagesList = rawMessages is List ? rawMessages : <dynamic>[];
    final parsed = <AiModifyMessage>[];
    for (final e in messagesList) {
      try {
        if (e == null) continue;
        final m = e is Map ? Map<String, dynamic>.from(e) : null;
        if (m == null || m.isEmpty) continue;
        parsed.add(AiModifyMessage.fromMap(m));
      } catch (_) {
        // Skip malformed entry but keep the rest
      }
    }
    return AiModifyConversation(
      id: (map['id'] as String?) ?? '',
      userId: (map['userId'] as String?) ?? '',
      type: AiModifyConversationType.values.firstWhere(
        (e) => e.name == map['type'],
        orElse: () => AiModifyConversationType.exercise,
      ),
      exerciseId: (map['exerciseId'] as String?) ?? '',
      stepId: map['stepId'] as String?,
      title: map['title'] as String?,
      messages: parsed,
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  AiModifyConversation copyWith({
    String? id,
    String? userId,
    AiModifyConversationType? type,
    String? exerciseId,
    String? stepId,
    String? title,
    List<AiModifyMessage>? messages,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AiModifyConversation(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      type: type ?? this.type,
      exerciseId: exerciseId ?? this.exerciseId,
      stepId: stepId ?? this.stepId,
      title: title ?? this.title,
      messages: messages ?? this.messages,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
