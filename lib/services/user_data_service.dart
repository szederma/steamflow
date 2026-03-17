import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Singleton service that caches user profile data and keeps it in sync
class UserDataService extends ChangeNotifier {
  static final UserDataService _instance = UserDataService._internal();
  static UserDataService get instance => _instance;
  factory UserDataService() => _instance;

  UserDataService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Cached user data
  Map<String, dynamic>? _cachedProfile;
  String? _cachedUsername;
  String? _cachedFirstName;
  String? _cachedLastName;
  String? _preferredLevel; // 'grundschule', 'mittelstufe', 'oberstufe'
  int? _grade; // 1-12 (school grade)

  // Stream controllers
  final _profileController =
      StreamController<Map<String, dynamic>?>.broadcast();
  StreamSubscription<DocumentSnapshot>? _profileSubscription;
  StreamSubscription<User?>? _authSubscription;

  /// Stream of user profile data (updates in real-time)
  Stream<Map<String, dynamic>?> get profileStream => _profileController.stream;

  /// Get cached username (instantly available after preload)
  String? get username => _cachedUsername;

  /// Get cached first name
  String? get firstName => _cachedFirstName;

  /// Get cached last name
  String? get lastName => _cachedLastName;

  /// Get cached profile (instantly available after preload)
  Map<String, dynamic>? get profile => _cachedProfile;

  /// Check if user needs password change (teacher-created account not yet activated)
  /// Returns true if needsPasswordChange is true in cached profile
  bool get needsPasswordChange {
    final value = _cachedProfile?['needsPasswordChange'] == true;
    debugPrint('UserDataService.needsPasswordChange getter: $_cachedProfile => $value');
    return value;
  }

  /// Directly update the cached profile to mark account as activated
  /// This is used when we've already confirmed the Firestore update succeeded
  void markAccountActivatedLocally() {
    if (_cachedProfile != null) {
      _cachedProfile!['needsPasswordChange'] = false;
      debugPrint('UserDataService: Locally marked account as activated');
      _profileController.add(_cachedProfile);
      notifyListeners();
    }
  }

  /// Wait for the user profile to be loaded
  /// Returns immediately if profile is already loaded, otherwise waits for up to 5 seconds
  Future<void> waitForProfileLoad() async {
    if (_cachedProfile != null) return;
    
    // Wait for profile stream to emit a non-null value
    try {
      await profileStream
          .where((profile) => profile != null)
          .first
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      // Timeout or other error - profile may not be available
      debugPrint('waitForProfileLoad: Timeout or error waiting for profile: $e');
    }
  }

  /// Wait for the profile to reflect that account is activated (needsPasswordChange: false)
  /// This is used after completing teacher-created account activation
  Future<void> waitForAccountActivated() async {
    // If already activated, return immediately
    if (_cachedProfile != null && _cachedProfile!['needsPasswordChange'] != true) {
      return;
    }
    
    // Wait for profile stream to emit data with needsPasswordChange != true
    try {
      await profileStream
          .where((profile) => profile != null && profile['needsPasswordChange'] != true)
          .first
          .timeout(const Duration(seconds: 10));
      debugPrint('waitForAccountActivated: Account is now activated');
    } catch (e) {
      debugPrint('waitForAccountActivated: Timeout waiting for activation: $e');
      // Force update the local cache as fallback
      if (_cachedProfile != null) {
        _cachedProfile!['needsPasswordChange'] = false;
        notifyListeners();
      }
    }
  }

  /// Force refresh the cached profile from Firestore
  Future<void> refreshProfile() async {
    final user = _auth.currentUser;
    if (user == null) return;
    
    try {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists) {
        _cachedProfile = doc.data();
        _cachedUsername = _cachedProfile?['username'] as String?;
        _cachedFirstName = _cachedProfile?['firstName'] as String?;
        _cachedLastName = _cachedProfile?['lastName'] as String?;
        _preferredLevel = _cachedProfile?['preferredLevel'] as String?;
        _grade = _cachedProfile?['grade'] as int?;
        _profileController.add(_cachedProfile);
        notifyListeners();
        debugPrint('UserDataService.refreshProfile: Cache refreshed');
      }
    } catch (e) {
      debugPrint('UserDataService.refreshProfile: Error - $e');
    }
  }

  /// Get preferred learning level
  String? get preferredLevel => _preferredLevel;

  /// Get user's school grade (1-12, or 0 for "not in school")
  int? get grade => _grade;

  /// Check if user has selected a preferred level
  /// Returns true if user has a level set OR is "not in school" (all levels)
  bool get hasPreferredLevel =>
      (_preferredLevel != null && _preferredLevel!.isNotEmpty) ||
      isNotInSchool ||
      isTeacher;

  /// Check if user has selected a grade (including "not in school" = 0)
  bool get hasGrade => _grade != null && _grade! >= 0 && _grade! <= 12;

  /// Check if user selected "Not in school" option (grade = 0)
  bool get isNotInSchool => _grade == 0;

  /// Check if current user is a teacher (teachers see all levels)
  bool get isTeacher => _cachedProfile?['role'] == 'teacher';

  /// Get the level category for a grade
  /// 1-4: Grundschule, 5-10: Mittelstufe, 11-12: Oberstufe
  /// 0 (not in school): null (means show all levels)
  static String? getLevelForGrade(int grade) {
    if (grade == 0) return null; // Not in school - show all levels
    if (grade <= 4) return 'grundschule';
    if (grade <= 10) return 'mittelstufe';
    return 'oberstufe';
  }

  /// Get grade range description for a level
  static String getGradeRangeForLevel(String level) {
    switch (level) {
      case 'grundschule':
        return '1-4';
      case 'mittelstufe':
        return '5-10';
      case 'oberstufe':
        return '11-12';
      default:
        return '';
    }
  }

  /// Get display name with fallback (prefers first name for friendly greeting)
  String getDisplayName() {
    // First preference: first name for friendly greeting
    if (_cachedFirstName != null && _cachedFirstName!.isNotEmpty) {
      return _cachedFirstName!;
    }
    // Second preference: username
    if (_cachedUsername != null && _cachedUsername!.isNotEmpty) {
      return _cachedUsername!;
    }
    // Fallback
    final user = _auth.currentUser;
    return user?.displayName ?? user?.email?.split('@').first ?? 'Guest';
  }

  /// Get full name (first + last)
  String getFullName() {
    final first = _cachedFirstName ?? '';
    final last = _cachedLastName ?? '';
    final full = '$first $last'.trim();
    if (full.isNotEmpty) return full;
    return getDisplayName();
  }

  /// Fetch any user's profile by uid (for looking up other users like teachers)
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (doc.exists) {
        return doc.data();
      }
      return null;
    } catch (e) {
      debugPrint('UserDataService.getUserProfile: Error fetching user $uid - $e');
      return null;
    }
  }

  /// Check if user can save data (either verified email OR anonymous account)
  bool _canSaveData(User? user) {
    if (user == null) return false;
    return user.isAnonymous || user.emailVerified;
  }

  /// Set preferred learning level and save to Firebase
  Future<void> setPreferredLevel(String level) async {
    final user = _auth.currentUser;
    // Require email verification OR anonymous account to update profile settings
    if (!_canSaveData(user)) return;

    try {
      await _db.collection('users').doc(user!.uid).set({
        'preferredLevel': level,
        'preferredLevelUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _preferredLevel = level;
      notifyListeners();
    } catch (e) {
      debugPrint('Error setting preferred level: $e');
    }
  }

  /// Set user's school grade (0-12) and save to Firebase
  /// Grade 0 = "Not in school" (shows all levels)
  /// Also automatically sets the preferred level based on grade
  Future<void> setGrade(int grade) async {
    final user = _auth.currentUser;
    // Require email verification OR anonymous account to update profile settings
    if (!_canSaveData(user)) return;

    if (grade < 0 || grade > 12) return;

    final level = getLevelForGrade(grade); // Returns null for grade 0

    try {
      await _db.collection('users').doc(user!.uid).set({
        'grade': grade,
        'preferredLevel': level,
        'gradeUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _grade = grade;
      _preferredLevel = level;
      notifyListeners();
    } catch (e) {
      debugPrint('Error setting grade: $e');
    }
  }

  /// Update arbitrary profile fields in Firestore
  Future<void> updateProfile(Map<String, dynamic> updates) async {
    final user = _auth.currentUser;
    if (!_canSaveData(user)) return;

    try {
      updates['updatedAt'] = FieldValue.serverTimestamp();
      await _db.collection('users').doc(user!.uid).set(
        updates,
        SetOptions(merge: true),
      );
      
      // Update local cache
      _cachedProfile = {...?_cachedProfile, ...updates};
      notifyListeners();
    } catch (e) {
      debugPrint('Error updating profile: $e');
      rethrow;
    }
  }

  /// Initialize and preload user data
  Future<void> initialize() async {
    // Listen to auth state changes
    _authSubscription = _auth.authStateChanges().listen(_onAuthStateChanged);

    // Load initial data if user is already signed in
    await _loadUserData();
  }

  /// Called when auth state changes
  Future<void> _onAuthStateChanged(User? user) async {
    if (user == null) {
      // User signed out - clear cache
      _cachedProfile = null;
      _cachedUsername = null;
      _cachedFirstName = null;
      _cachedLastName = null;
      _preferredLevel = null;
      _grade = null;
      _profileController.add(null);
      _profileSubscription?.cancel();
      _profileSubscription = null;
      notifyListeners();
    } else {
      // User signed in - load their data
      await _loadUserData();
    }
  }

  /// Load user data from Firestore
  Future<void> _loadUserData() async {
    final user = _auth.currentUser;
    if (user == null) {
      _cachedProfile = null;
      _cachedUsername = null;
      _preferredLevel = null;
      _grade = null;
      _profileController.add(null);
      return;
    }

    try {
      // Cancel previous subscription if any
      await _profileSubscription?.cancel();

      // Set up real-time listener for profile updates
      _profileSubscription =
          _db.collection('users').doc(user.uid).snapshots().listen((snapshot) {
        if (snapshot.exists) {
          _cachedProfile = snapshot.data();
          _cachedUsername = _cachedProfile?['username'] as String?;
          _cachedFirstName = _cachedProfile?['firstName'] as String?;
          _cachedLastName = _cachedProfile?['lastName'] as String?;
          _preferredLevel = _cachedProfile?['preferredLevel'] as String?;
          _grade = _cachedProfile?['grade'] as int?;
        } else {
          _cachedProfile = null;
          _cachedUsername = null;
          _cachedFirstName = null;
          _cachedLastName = null;
          _preferredLevel = null;
          _grade = null;
        }
        _profileController.add(_cachedProfile);
        notifyListeners();
      }, onError: (error) {
        // Fallback to user email if Firestore fails
        _cachedProfile = null;
        _cachedUsername = user.email ?? user.displayName;
        _cachedFirstName = null;
        _cachedLastName = null;
        _preferredLevel = null;
        _grade = null;
        _profileController.add(null);
        notifyListeners();
      });
    } catch (e) {
      // Fallback to user email if loading fails
      _cachedProfile = null;
      _cachedUsername = user.email ?? user.displayName;
      _preferredLevel = null;
      _profileController.add(null);
      notifyListeners();
    }
  }

  /// Manually refresh user data (useful after updates)
  Future<void> refresh() async {
    await _loadUserData();
  }

  /// Dispose resources
  @override
  void dispose() {
    _profileSubscription?.cancel();
    _authSubscription?.cancel();
    _profileController.close();
    super.dispose();
  }
}
