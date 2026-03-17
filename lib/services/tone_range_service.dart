// lib/services/tone_range_service.dart
//
// CENTRALIZED DISTANCE-TO-TONE CONVERSION SERVICE
// This is the ONLY file that handles distance-to-tone mapping.
// All other files (TonePlayerWidget, exercises, etc.) should use this service.
//

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/tone_configuration.dart';

/// Singleton service that provides centralized distance-to-tone conversion.
/// 
/// Usage:
/// ```dart
/// final tone = ToneRangeService.instance.mapDistanceToTone(cm, isLeft: true);
/// ```
/// 
/// The service automatically:
/// - Loads configuration from Firestore for logged-in users
/// - Uses default configuration for non-logged-in users
/// - Updates in real-time when configuration changes
/// - Provides cached ranges for fast lookups
class ToneRangeService {
  // Singleton pattern
  static final ToneRangeService _instance = ToneRangeService._internal();
  static ToneRangeService get instance => _instance;
  factory ToneRangeService() => _instance;
  ToneRangeService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Current configuration - always has a value (defaults if not logged in)
  ToneConfiguration _configuration = ToneConfiguration();
  
  // Cached ranges for fast lookups
  List<ToneRange> _leftRanges = [];
  List<ToneRange> _rightRanges = [];

  // Stream for reactive updates across the app
  final _configController = StreamController<ToneConfiguration>.broadcast();
  StreamSubscription<DocumentSnapshot>? _firestoreSubscription;
  StreamSubscription<User?>? _authSubscription;

  bool _initialized = false;

  // ============ PUBLIC GETTERS ============

  /// Stream of configuration changes - listen to this for real-time updates
  Stream<ToneConfiguration> get configurationStream => _configController.stream;

  /// Current configuration (never null - uses defaults if not logged in)
  ToneConfiguration get configuration => _configuration;

  /// Cached left side ranges (H3 → C3)
  List<ToneRange> get leftRanges => _leftRanges;

  /// Cached right side ranges (C4 → H4)
  List<ToneRange> get rightRanges => _rightRanges;

  /// Whether user can save configuration to cloud (logged in AND either verified or anonymous)
  bool get canSaveToCloud {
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

    // Set up initial ranges with defaults
    _updateRanges();

    // Listen to auth state changes
    _authSubscription = _auth.authStateChanges().listen(_onAuthStateChanged);
    
    // Load configuration for current user (or defaults)
    await _loadConfiguration();
    
    _initialized = true;
  }

  /// Called when auth state changes
  Future<void> _onAuthStateChanged(User? user) async {
    // Cancel existing Firestore subscription
    await _firestoreSubscription?.cancel();
    _firestoreSubscription = null;

    if (user == null) {
      // User signed out - reset to defaults
      _configuration = ToneConfiguration();
      _updateRanges();
      _configController.add(_configuration);
    } else {
      // User signed in - load their configuration
      await _loadConfiguration();
    }
  }

  /// Load configuration from Firestore (or use defaults)
  Future<void> _loadConfiguration() async {
    final user = _auth.currentUser;
    
    if (user == null) {
      // Not logged in - use defaults
      _configuration = ToneConfiguration();
      _updateRanges();
      _configController.add(_configuration);
      return;
    }

    try {
      // Set up real-time listener for logged-in user
      _firestoreSubscription = _db
          .collection('users')
          .doc(user.uid)
          .collection('settings')
          .doc('tone_configuration')
          .snapshots()
          .listen(
        (snapshot) {
          if (snapshot.exists && snapshot.data() != null) {
            _configuration = ToneConfiguration.fromFirestore(snapshot.data());
          } else {
            _configuration = ToneConfiguration();
          }
          _updateRanges();
          _configController.add(_configuration);
        },
        onError: (error) {
          // On error, use defaults
          _configuration = ToneConfiguration();
          _updateRanges();
          _configController.add(_configuration);
        },
      );
    } catch (e) {
      // On exception, use defaults
      _configuration = ToneConfiguration();
      _updateRanges();
      _configController.add(_configuration);
    }
  }

  /// Update cached ranges from current configuration
  void _updateRanges() {
    _leftRanges = _configuration.calculateRanges(isLeft: true);
    _rightRanges = _configuration.calculateRanges(isLeft: false);
  }

  // ============ MAIN CONVERSION METHOD ============

  /// Map a distance (in cm) to a tone name.
  /// 
  /// This is the MAIN method used throughout the app for distance-to-tone conversion.
  /// 
  /// Parameters:
  /// - [cm]: Distance from sensor in centimeters
  /// - [isLeft]: true for left sensor (H3→C3), false for right sensor (C4→H4)
  /// 
  /// Returns: Tone name (e.g., "C3", "D4") or null if out of range
  /// 
  /// Example:
  /// ```dart
  /// final tone = ToneRangeService.instance.mapDistanceToTone(15.5, isLeft: true);
  /// // Returns "A3" (or whatever tone is configured at that distance)
  /// ```
  String? mapDistanceToTone(double cm, {required bool isLeft}) {
    final ranges = isLeft ? _leftRanges : _rightRanges;
    for (final range in ranges) {
      if (range.contains(cm)) {
        return range.tone;
      }
    }
    return null;
  }

  /// Get the range for a specific tone
  ToneRange? getRangeForTone(String tone, {required bool isLeft}) {
    final ranges = isLeft ? _leftRanges : _rightRanges;
    try {
      return ranges.firstWhere((r) => r.tone == tone);
    } catch (e) {
      return null;
    }
  }

  /// Get total range length for a side (in cm)
  double getTotalRange({required bool isLeft}) {
    return _configuration.getTotalRange(isLeft: isLeft);
  }

  // ============ CONFIGURATION UPDATES ============

  /// Update configuration locally (and save to Firestore if logged in)
  /// 
  /// For non-logged-in users, changes are applied locally only (lost on app restart).
  /// For logged-in users, changes are saved to Firestore and persist.
  Future<bool> updateConfiguration(ToneConfiguration config) async {
    // Update locally immediately for responsiveness
    _configuration = config;
    _updateRanges();
    _configController.add(_configuration);

    // Save to Firestore if logged in
    if (canSaveToCloud) {
      return _saveToFirestore(config);
    }
    return true; // Local update successful
  }

  /// Set width for a single tone
  Future<bool> setToneWidth(String tone, double width) async {
    final newConfig = _configuration.setWidth(tone, width);
    return updateConfiguration(newConfig);
  }

  /// Set all tones to the same width
  Future<bool> setAllToneWidths(double width) async {
    final newConfig = _configuration.setAllWidths(width);
    return updateConfiguration(newConfig);
  }

  /// Reset to default configuration
  Future<bool> resetToDefault() async {
    final newConfig = ToneConfiguration();
    return updateConfiguration(newConfig);
  }

  /// Copy one tone's width to all tones
  Future<bool> copyToneToAll(String sourceTone) async {
    final newConfig = _configuration.copyToAll(sourceTone);
    return updateConfiguration(newConfig);
  }

  /// Save configuration to Firestore
  Future<bool> _saveToFirestore(ToneConfiguration config) async {
    final user = _auth.currentUser;
    if (user == null) {
      debugPrint('ToneRangeService: Cannot save - user is null');
      return false;
    }
    
    if (!user.isAnonymous && !user.emailVerified) {
      debugPrint('ToneRangeService: Cannot save - user not authorized');
      return false;
    }

    try {
      debugPrint('ToneRangeService: Saving to Firestore for user ${user.uid} (anonymous=${user.isAnonymous})...');
      await _db
          .collection('users')
          .doc(user.uid)
          .collection('settings')
          .doc('tone_configuration')
          .set(config.toFirestore());
      debugPrint('ToneRangeService: Save successful!');
      return true;
    } catch (e) {
      debugPrint('ToneRangeService: Save FAILED - $e');
      return false;
    }
  }

  /// Manually refresh configuration from Firestore
  Future<void> refresh() async {
    await _loadConfiguration();
  }

  // ============ CLEANUP ============

  /// Dispose resources (call when app is closing)
  void dispose() {
    _firestoreSubscription?.cancel();
    _authSubscription?.cancel();
    _configController.close();
  }
}
