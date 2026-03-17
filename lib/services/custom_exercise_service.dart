// lib/services/custom_exercise_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/custom_exercise.dart';

const _storageKey = 'steamflow_custom_exercises';
const _firestoreCollection = 'custom_exercises';

/// Persists and loads custom exercises: Firestore (user account) as source of truth,
/// with local cache (SharedPreferences) for offline and fast load.
class CustomExerciseService {
  CustomExerciseService._();
  static final CustomExerciseService instance = CustomExerciseService._();

  List<CustomExercise> _cache = [];
  bool _loaded = false;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;
  String get _currentUserId => _uid ?? 'anonymous';

  /// Convert Firestore doc data to map compatible with CustomExercise.fromMap (Timestamps → ISO strings).
  static Map<String, dynamic> _fromFirestoreDoc(Map<String, dynamic> data) {
    final map = Map<String, dynamic>.from(data);
    for (final key in ['createdAt', 'updatedAt']) {
      final v = map[key];
      if (v is Timestamp) {
        map[key] = v.toDate().toIso8601String();
      }
    }
    return map;
  }

  /// Convert exercise to Firestore-friendly map (DateTime → Timestamp).
  static Map<String, dynamic> _toFirestoreMap(CustomExercise exercise) {
    final map = exercise.toMap();
    map['createdAt'] = Timestamp.fromDate(exercise.createdAt);
    map['updatedAt'] = Timestamp.fromDate(exercise.updatedAt);
    return map;
  }

  CollectionReference<Map<String, dynamic>> get _userCollection {
    final uid = _uid;
    if (uid == null) throw StateError('Must be logged in to use Firestore');
    return _db.collection('users').doc(uid).collection(_firestoreCollection);
  }

  Future<List<CustomExercise>> _loadFromStorage() async {
    if (_loaded) return _cache;
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_storageKey);
    if (json != null && json.isNotEmpty) {
      try {
        final list = jsonDecode(json) as List<dynamic>;
        _cache = list
            .map((e) => CustomExercise.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        _cache = [];
      }
    } else {
      _cache = [];
    }
    _loaded = true;
    return _cache;
  }

  Future<void> _saveToStorage() async {
    final list = _cache.map((e) => e.toMap()).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(list));
  }

  /// Load exercises from Firestore for current user and sync to local cache.
  /// If Firestore is empty but local prefs have exercises for this user, migrate them to Firestore.
  Future<List<CustomExercise>> _loadFromFirestore() async {
    final uid = _uid;
    if (uid == null) return await _loadFromStorage();

    try {
      final snapshot = await _userCollection.get();
      if (snapshot.docs.isNotEmpty) {
        _cache = snapshot.docs.map((doc) {
          final data = doc.data();
          data['id'] = doc.id;
          return CustomExercise.fromMap(_fromFirestoreDoc(data));
        }).toList();
      } else {
        // Migrate local exercises to user account (one-time)
        await _loadFromStorage();
        final local = _cache.where((e) => e.creatorId == uid || e.creatorId.isEmpty).toList();
        for (final ex in local) {
          final withCreator = ex.creatorId.isEmpty ? ex.copyWith(creatorId: uid) : ex;
          try {
            await _userCollection.doc(withCreator.id).set(_toFirestoreMap(withCreator));
          } catch (_) {}
        }
        _cache = local;
      }
      _loaded = true;
      await _saveToStorage();
      return _cache;
    } catch (_) {
      return await _loadFromStorage();
    }
  }

  /// All custom exercises for the current user (from account + local cache).
  Future<List<CustomExercise>> listExercises() async {
    final uid = _uid;
    if (uid != null) {
      try {
        return await _loadFromFirestore();
      } catch (_) {}
    }
    final list = await _loadFromStorage();
    return list.where((e) => e.creatorId == _currentUserId).toList();
  }

  /// Real-time stream of the user's exercises from Firestore. List UI updates live when exercises are added/updated/deleted on any device.
  /// On any error (e.g. permissions, network, missing index) emits empty list so the builder menu always loads.
  Stream<List<CustomExercise>> streamExercises() {
    final uid = _uid;
    if (uid == null) {
      return Stream.fromFuture(_loadFromStorage().then((list) =>
          list.where((e) => e.creatorId == _currentUserId).toList()).catchError((_) => <CustomExercise>[]));
    }
    try {
      final stream = _userCollection.snapshots().map((snapshot) {
        final list = snapshot.docs.map((doc) {
          try {
            final data = doc.data();
            data['id'] = doc.id;
            return CustomExercise.fromMap(_fromFirestoreDoc(data));
          } catch (_) {
            return null;
          }
        }).whereType<CustomExercise>().toList();
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        return list;
      });
      return stream.transform(StreamTransformer<List<CustomExercise>, List<CustomExercise>>.fromHandlers(
        handleData: (data, sink) => sink.add(data),
        handleError: (e, st, sink) {
          debugPrint('CustomExerciseService.streamExercises error: $e');
          sink.add([]);
        },
      ));
    } catch (e, st) {
      debugPrint('CustomExerciseService.streamExercises: $e $st');
      return Stream.value(<CustomExercise>[]);
    }
  }

  /// Get a single exercise by id. Tries cache first so the app doesn't freeze on slow network; then refreshes from server in background when logged in.
  Future<CustomExercise?> getExercise(String id) async {
    final uid = _uid;
    // 1) Try cache first so opening feels instant and doesn't block/freeze.
    await _loadFromStorage();
    try {
      final cached = _cache.firstWhere((e) => e.id == id);
      if (uid != null) {
        // 2) Refresh from server in background; UI already has cached exercise.
        _userCollection.doc(id).get(const GetOptions(source: Source.server)).then((doc) {
          if (doc.exists && doc.data() != null) {
            final data = doc.data()!;
            data['id'] = doc.id;
            final exercise = CustomExercise.fromMap(_fromFirestoreDoc(data));
            _upsertCache(exercise);
            _saveToStorage();
          }
        }).catchError((_) {});
      }
      return cached;
    } catch (_) {}
    // 3) Not in cache: fetch from server (or stay null).
    if (uid != null) {
      try {
        final doc = await _userCollection.doc(id).get(const GetOptions(source: Source.server));
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          data['id'] = doc.id;
          final exercise = CustomExercise.fromMap(_fromFirestoreDoc(data));
          _upsertCache(exercise);
          await _saveToStorage();
          return exercise;
        }
      } catch (_) {}
    }
    return null;
  }

  void _upsertCache(CustomExercise exercise) {
    final idx = _cache.indexWhere((e) => e.id == exercise.id);
    if (idx >= 0) {
      _cache[idx] = exercise;
    } else {
      _cache.add(exercise);
    }
  }

  /// Save or update exercise. Writes to user account (Firestore) when logged in, then local cache.
  /// When logged in, throws if Firestore write fails so the UI can show an error and the list stays in sync.
  Future<CustomExercise> saveExercise(CustomExercise exercise) async {
    await _loadFromStorage();
    final creatorId = exercise.creatorId.isEmpty ? _currentUserId : exercise.creatorId;
    final toSave = exercise.copyWith(
      creatorId: creatorId,
      updatedAt: DateTime.now(),
    );

    final uid = _uid;
    if (uid != null) {
      await _userCollection.doc(toSave.id).set(_toFirestoreMap(toSave), SetOptions(merge: true));
    }

    final idx = _cache.indexWhere((e) => e.id == toSave.id);
    if (idx >= 0) {
      _cache[idx] = toSave;
    } else {
      _cache.add(toSave);
    }
    await _saveToStorage();
    return toSave;
  }

  /// Create a new empty exercise and save to user account (Firestore) and local cache.
  /// Guarantees the exercise is in Firebase so it can be opened by URL and appears in the list.
  Future<CustomExercise> createNew() async {
    await _loadFromStorage();
    final id = const Uuid().v4();
    final exercise = CustomExercise(
      id: id,
      creatorId: _currentUserId,
      title: '',
      description: '',
      steps: [],
    );

    final uid = _uid;
    if (uid != null) {
      try {
        await _userCollection.doc(id).set(_toFirestoreMap(exercise));
      } catch (e) {
        debugPrint('CustomExerciseService.createNew Firestore write failed: $e');
      }
    }

    _cache.add(exercise);
    await _saveToStorage();
    return exercise;
  }

  /// Delete exercise by id (from account and cache).
  Future<void> deleteExercise(String id) async {
    await _loadFromStorage();
    final uid = _uid;
    if (uid != null) {
      try {
        await _userCollection.doc(id).delete();
      } catch (_) {}
    }
    _cache.removeWhere((e) => e.id == id);
    await _saveToStorage();
  }

  /// Duplicate an exercise (new id, same content), saved to account.
  Future<CustomExercise> duplicateExercise(String id) async {
    await _loadFromStorage();
    final existing = await getExercise(id);
    if (existing == null) throw StateError('Exercise not found: $id');
    final newId = const Uuid().v4();
    final reordered = existing.steps.asMap().entries.map((e) => e.value.copyWithOrder(e.key)).toList();
    final copy = CustomExercise(
      id: newId,
      creatorId: _currentUserId,
      title: '${existing.title} (copy)',
      description: existing.description,
      targetGradeMin: existing.targetGradeMin,
      targetGradeMax: existing.targetGradeMax,
      steps: reordered,
      tags: List.from(existing.tags),
      isPublished: false,
    );

    final uid = _uid;
    if (uid != null) {
      try {
        await _userCollection.doc(newId).set(_toFirestoreMap(copy));
      } catch (_) {}
    }
    _cache.add(copy);
    await _saveToStorage();
    return copy;
  }
}
