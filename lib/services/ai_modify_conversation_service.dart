// lib/services/ai_modify_conversation_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';
import '../models/ai_modify_conversation.dart';

/// Saves and lists AI modify conversations (animation and exercise) to the user's account (Firestore).
/// All chat history is stored under users/{uid}/ai_modify_conversations so it syncs across devices.
/// - Animation: one history per (exerciseId, stepId) so each step has its own chat.
/// - Exercise: one history per exerciseId for the main "Modify exercise" chat.
/// Load with getLatestForAnimation / getLatestForExercise and pass full messages to the AI.
class AiModifyConversationService {
  static final AiModifyConversationService _instance =
      AiModifyConversationService._internal();
  static AiModifyConversationService get instance => _instance;
  factory AiModifyConversationService() => _instance;

  AiModifyConversationService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final _uuid = const Uuid();

  static const String _collection = 'ai_modify_conversations';

  /// In-memory cache so the same page can reopen animation chat instantly with last messages.
  static final Map<String, _CachedAnimationChat> _animationChatCache = {};
  static String _animCacheKey(String exerciseId, String? stepId) =>
      '${exerciseId}_${stepId ?? ""}';

  /// Get cached messages + conversationId for this step (instant load when reopening on same page).
  static _CachedAnimationChat? getCachedAnimationChat(String exerciseId, String? stepId) =>
      _animationChatCache[_animCacheKey(exerciseId, stepId)];

  /// Update cache when dialog closes so next open is instant.
  static void setCachedAnimationChat(
    String exerciseId,
    String? stepId,
    List<AiModifyMessage> messages,
    String? conversationId,
  ) {
    _animationChatCache[_animCacheKey(exerciseId, stepId)] = _CachedAnimationChat(
      messages: List<AiModifyMessage>.from(messages),
      conversationId: conversationId,
    );
  }

  String? get _uid => _auth.currentUser?.uid;

  /// Create a new conversation (e.g. when user sends first message).
  Future<AiModifyConversation> create({
    required AiModifyConversationType type,
    required String exerciseId,
    String? stepId,
    String? title,
    required List<AiModifyMessage> messages,
  }) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('Must be logged in to save conversation');
    }
    final id = _uuid.v4();
    final now = DateTime.now();
    final c = AiModifyConversation(
      id: id,
      userId: uid,
      type: type,
      exerciseId: exerciseId,
      stepId: stepId,
      title: title,
      messages: messages,
      createdAt: now,
      updatedAt: now,
    );
    final data = c.toMap();
    data.remove('id');
    await _db.collection('users').doc(uid).collection(_collection).doc(id).set({
      ...data,
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
    });
    return c;
  }

  /// Update an existing conversation (append messages and/or title).
  Future<void> update({
    required String id,
    List<AiModifyMessage>? messages,
    String? title,
  }) async {
    final uid = _uid;
    if (uid == null) return;
    final ref = _db.collection('users').doc(uid).collection(_collection).doc(id);
    final updates = <String, dynamic>{
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    };
    if (messages != null) {
      updates['messages'] = messages.map((m) => m.toMap()).toList();
    }
    if (title != null) updates['title'] = title;
    await ref.update(updates);
  }

  /// List conversations for the current user, most recent first.
  Future<List<AiModifyConversation>> list() async {
    final uid = _uid;
    if (uid == null) return [];
    final snapshot = await _db
        .collection('users')
        .doc(uid)
        .collection(_collection)
        .orderBy('updatedAt', descending: true)
        .get();
    return snapshot.docs.map((doc) {
      final raw = doc.data();
      final data = Map<String, dynamic>.from(raw);
      data['id'] = doc.id;
      return AiModifyConversation.fromMap(data);
    }).toList();
  }

  /// Get the most recent conversation for this animation step (to resume history).
  /// Tries a direct Firestore query first, then falls back to list()+filter.
  Future<AiModifyConversation?> getLatestForAnimation(
    String exerciseId,
    String? stepId,
  ) async {
    final uid = _uid;
    if (uid == null) return null;
    final stepKey = stepId == null || stepId.isEmpty ? null : stepId;

    if (stepKey != null && stepKey.isNotEmpty) {
      try {
        final snapshot = await _db
            .collection('users')
            .doc(uid)
            .collection(_collection)
            .where('type', isEqualTo: 'animation')
            .where('exerciseId', isEqualTo: exerciseId)
            .where('stepId', isEqualTo: stepKey)
            .limit(1)
            .get();
        if (snapshot.docs.isNotEmpty) {
          final doc = snapshot.docs.first;
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] = doc.id;
          return AiModifyConversation.fromMap(data);
        }
      } catch (_) {
        // Fall through to list() fallback
      }
    }

    final all = await list();
    for (final c in all) {
      if (c.type != AiModifyConversationType.animation || c.exerciseId != exerciseId) continue;
      final cStep = c.stepId == null || (c.stepId != null && c.stepId!.isEmpty) ? null : c.stepId;
      if (stepKey == null && cStep == null) return c;
      if (stepKey != null && cStep == stepKey) return c;
    }
    return null;
  }

  /// Get the most recent conversation for this exercise (to resume history).
  Future<AiModifyConversation?> getLatestForExercise(String exerciseId) async {
    final all = await list();
    for (final c in all) {
      if (c.type == AiModifyConversationType.exercise &&
          c.exerciseId == exerciseId) {
        return c;
      }
    }
    return null;
  }

  /// Get a single conversation by id. Returns null if not found or user not logged in.
  Future<AiModifyConversation?> get(String id) async {
    final uid = _uid;
    if (uid == null) return null;
    final doc = await _db
        .collection('users')
        .doc(uid)
        .collection(_collection)
        .doc(id)
        .get();
    if (!doc.exists || doc.data() == null) return null;
    final raw = doc.data()!;
    final data = Map<String, dynamic>.from(raw);
    data['id'] = doc.id;
    return AiModifyConversation.fromMap(data);
  }

  /// Delete a conversation.
  Future<void> delete(String id) async {
    final uid = _uid;
    if (uid == null) return;
    await _db
        .collection('users')
        .doc(uid)
        .collection(_collection)
        .doc(id)
        .delete();
  }
}

class _CachedAnimationChat {
  final List<AiModifyMessage> messages;
  final String? conversationId;
  _CachedAnimationChat({required this.messages, this.conversationId});
}
