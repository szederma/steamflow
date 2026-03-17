// lib/services/sound_preset_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/sound_preset.dart';

/// Service for managing custom sound presets
/// Handles saving, loading, updating, and deleting presets
/// Syncs with Firebase for logged-in users, uses local storage otherwise
class SoundPresetService {
  static final SoundPresetService _instance = SoundPresetService._internal();
  static SoundPresetService get instance => _instance;
  factory SoundPresetService() => _instance;
  SoundPresetService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final _uuid = const Uuid();

  // Cache of presets
  List<SoundPreset> _presets = [];
  
  // Stream controller for reactive updates
  final _presetsController = StreamController<List<SoundPreset>>.broadcast();
  StreamSubscription<QuerySnapshot>? _firestoreSubscription;
  StreamSubscription<User?>? _authSubscription;
  
  bool _initialized = false;

  // Local storage key
  static const String _localStorageKey = 'sound_presets';

  // ============ PUBLIC GETTERS ============

  /// Stream of presets - listen for real-time updates
  Stream<List<SoundPreset>> get presetsStream => _presetsController.stream;

  /// Current presets list
  List<SoundPreset> get presets => List.unmodifiable(_presets);

  /// Whether user can sync to cloud (logged in AND either verified or anonymous)
  bool get canSyncToCloud {
    final user = _auth.currentUser;
    if (user == null) return false;
    return user.isAnonymous || user.emailVerified;
  }

  /// Whether the service has been initialized
  bool get isInitialized => _initialized;

  // ============ INITIALIZATION ============

  /// Initialize the service. Call this once at app startup.
  Future<void> initialize() async {
    if (_initialized) return;

    // Listen to auth state changes
    _authSubscription = _auth.authStateChanges().listen(_onAuthStateChanged);

    // Load presets for current user (or from local storage)
    await _loadPresets();

    _initialized = true;
  }

  /// Called when auth state changes
  Future<void> _onAuthStateChanged(User? user) async {
    // Cancel existing Firestore subscription
    await _firestoreSubscription?.cancel();
    _firestoreSubscription = null;

    // Reload presets
    await _loadPresets();
  }

  /// Load presets from Firestore or local storage
  Future<void> _loadPresets() async {
    final user = _auth.currentUser;

    if (user == null || (!user.isAnonymous && !user.emailVerified)) {
      // Not logged in or not verified/anonymous - load from local storage
      await _loadFromLocalStorage();
      return;
    }

    try {
      // Set up real-time listener for logged-in user
      _firestoreSubscription = _db
          .collection('users')
          .doc(user.uid)
          .collection('sound_presets')
          .orderBy('createdAt', descending: true)
          .snapshots()
          .listen(
        (snapshot) {
          _presets = snapshot.docs
              .map((doc) => SoundPreset.fromFirestore(doc.data()))
              .toList();
          _presetsController.add(_presets);
        },
        onError: (error) async {
          // On error, try local storage
          await _loadFromLocalStorage();
        },
      );
    } catch (e) {
      // On exception, use local storage
      await _loadFromLocalStorage();
    }
  }

  /// Load presets from local storage
  Future<void> _loadFromLocalStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_localStorageKey);
      if (jsonString != null) {
        final List<dynamic> jsonList = jsonDecode(jsonString);
        _presets = jsonList
            .map((e) => SoundPreset.fromJson(e as Map<String, dynamic>))
            .toList();
      } else {
        _presets = [];
      }
      _presetsController.add(_presets);
    } catch (e) {
      _presets = [];
      _presetsController.add(_presets);
    }
  }

  /// Save presets to local storage
  Future<void> _saveToLocalStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = _presets.map((p) => p.toJson()).toList();
      await prefs.setString(_localStorageKey, jsonEncode(jsonList));
    } catch (e) {
      // Ignore local storage errors
    }
  }

  // ============ CRUD OPERATIONS ============

  /// Create a new preset
  Future<SoundPreset> createPreset({
    required String name,
    required List<double> harmonicLevels,
    PresetEffectOptions effects = const PresetEffectOptions(),
    String? description,
    String? iconName,
    String? colorHex,
  }) async {
    final user = _auth.currentUser;
    final id = _uuid.v4();

    final preset = SoundPreset(
      id: id,
      name: name,
      harmonicLevels: harmonicLevels,
      effects: effects,
      userId: user?.uid,
      description: description,
      iconName: iconName,
      colorHex: colorHex,
    );

    if (canSyncToCloud && user != null) {
      // Save to Firestore
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('sound_presets')
          .doc(id)
          .set(preset.toFirestoreCreate());
    } else {
      // Save locally
      _presets.insert(0, preset);
      _presetsController.add(_presets);
      await _saveToLocalStorage();
    }

    return preset;
  }

  /// Update an existing preset
  Future<void> updatePreset(SoundPreset preset) async {
    final user = _auth.currentUser;
    final updatedPreset = preset.copyWith(updatedAt: DateTime.now());

    if (canSyncToCloud && user != null) {
      // Update in Firestore
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('sound_presets')
          .doc(preset.id)
          .update(updatedPreset.toFirestoreUpdate());
    } else {
      // Update locally
      final index = _presets.indexWhere((p) => p.id == preset.id);
      if (index >= 0) {
        _presets[index] = updatedPreset;
        _presetsController.add(_presets);
        await _saveToLocalStorage();
      }
    }
  }

  /// Rename a preset
  Future<void> renamePreset(String presetId, String newName) async {
    final preset = _presets.firstWhere(
      (p) => p.id == presetId,
      orElse: () => throw Exception('Preset not found'),
    );
    await updatePreset(preset.copyWith(name: newName));
  }

  /// Delete a preset
  Future<void> deletePreset(String presetId) async {
    final user = _auth.currentUser;

    if (canSyncToCloud && user != null) {
      // Delete from Firestore
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('sound_presets')
          .doc(presetId)
          .delete();
    } else {
      // Delete locally
      _presets.removeWhere((p) => p.id == presetId);
      _presetsController.add(_presets);
      await _saveToLocalStorage();
    }
  }

  /// Get a preset by ID
  SoundPreset? getPreset(String presetId) {
    try {
      return _presets.firstWhere((p) => p.id == presetId);
    } catch (e) {
      return null;
    }
  }

  /// Check if an ID represents a custom preset
  bool isCustomPreset(String instrumentId) {
    // Custom presets use UUID format or start with 'preset_'
    return instrumentId.startsWith('preset_') ||
        _presets.any((p) => p.id == instrumentId);
  }

  /// Sync local presets to cloud when user logs in
  Future<void> syncLocalPresetsToCloud() async {
    if (!canSyncToCloud) return;

    final user = _auth.currentUser;
    if (user == null) return;

    try {
      // Load local presets
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_localStorageKey);
      if (jsonString == null) return;

      final List<dynamic> jsonList = jsonDecode(jsonString);
      final localPresets = jsonList
          .map((e) => SoundPreset.fromJson(e as Map<String, dynamic>))
          .toList();

      // Upload each preset to Firestore
      final batch = _db.batch();
      for (final preset in localPresets) {
        final updatedPreset = preset.copyWith(userId: user.uid);
        final docRef = _db
            .collection('users')
            .doc(user.uid)
            .collection('sound_presets')
            .doc(preset.id);
        batch.set(docRef, updatedPreset.toFirestore());
      }
      await batch.commit();

      // Clear local storage after successful sync
      await prefs.remove(_localStorageKey);
    } catch (e) {
      // Silently fail - presets will remain in local storage
    }
  }

  /// Dispose the service
  void dispose() {
    _firestoreSubscription?.cancel();
    _authSubscription?.cancel();
    _presetsController.close();
  }
}
