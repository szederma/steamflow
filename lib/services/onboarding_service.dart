// lib/services/onboarding_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Onboarding completion:
/// - **Account (logged-in, non-anonymous)**: Stored on the user profile in Firestore.
///   Same account never sees onboarding again on any device.
/// - **Guest (anonymous or no user)**: Stored on device only (SharedPreferences).
class OnboardingService {
  static const _keyGuestOnboarding = 'has_seen_onboarding_guest';
  static const _firestoreFieldOnboardingCompletedAt = 'onboardingCompletedAt';
  static const _firestoreFieldOnboardingCompleted = 'onboardingCompleted';

  static SharedPreferences? _prefs;

  /// Cache for profile-based onboarding (logged-in non-anonymous).
  /// Set when we read from Firestore so hasSeenOnboardingSync() can use it.
  static bool? _profileOnboardingCompleted;
  static String? _profileOnboardingUid;

  static bool _isGuest(User? user) {
    return user == null || user.isAnonymous;
  }

  /// Initialize (call at app startup). Loads profile onboarding from Firestore for current account.
  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (_isGuest(user)) return; // guest uses prefs only, no need to load profile

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = doc.data();
      final completed = data?[_firestoreFieldOnboardingCompletedAt] != null ||
          data?[_firestoreFieldOnboardingCompleted] == true;
      _profileOnboardingUid = user.uid;
      _profileOnboardingCompleted = completed;
      debugPrint(
          'OnboardingService.init: profile uid=${user.uid}, completed=$completed');
    } catch (e) {
      debugPrint('OnboardingService.init: Firestore read failed: $e');
      _profileOnboardingUid = user.uid;
      _profileOnboardingCompleted = false;
    }
  }

  /// Has the current account/profile completed onboarding?
  /// - **Account**: reads from Firestore (profile only). Device prefs are ignored.
  /// - **Guest**: reads from device prefs only.
  static Future<bool> hasSeenOnboarding() async {
    final user = FirebaseAuth.instance.currentUser;

    if (_isGuest(user)) {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      final result = prefs.getBool(_keyGuestOnboarding) ?? false;
      debugPrint('OnboardingService.hasSeenOnboarding: guest, result=$result');
      return result;
    }

    // Account: only profile (Firestore), never device
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .get();
      final data = doc.data();
      final completed = data?[_firestoreFieldOnboardingCompletedAt] != null ||
          data?[_firestoreFieldOnboardingCompleted] == true;
      _profileOnboardingUid = user.uid;
      _profileOnboardingCompleted = completed;
      debugPrint(
          'OnboardingService.hasSeenOnboarding: profile uid=${user.uid}, result=$completed');
      return completed;
    } catch (e) {
      debugPrint('OnboardingService.hasSeenOnboarding: Firestore failed: $e');
      _profileOnboardingUid = user!.uid;
      _profileOnboardingCompleted = false;
      return false;
    }
  }

  /// Sync check for router. Uses cached profile value for accounts, prefs for guest.
  /// For logged-in users: when profile is not yet cached, we assume true (has seen onboarding)
  /// so that returning users never get sent to onboarding by the router. First-time flow
  /// (e.g. after register, guest, or first-time student) is driven by explicit async checks
  /// that load Firestore and then navigate.
  static bool hasSeenOnboardingSync() {
    final user = FirebaseAuth.instance.currentUser;

    if (_isGuest(user)) {
      final result = _prefs?.getBool(_keyGuestOnboarding) ?? false;
      debugPrint('OnboardingService.hasSeenOnboardingSync: guest, result=$result');
      return result;
    }

    final uid = user!.uid;
    if (_profileOnboardingUid == uid && _profileOnboardingCompleted != null) {
      debugPrint(
          'OnboardingService.hasSeenOnboardingSync: profile cached, result=$_profileOnboardingCompleted');
      return _profileOnboardingCompleted!;
    }
    // Profile not cached (e.g. just logged in, router ran before Firestore load).
    // Assume true so we never send returning users to onboarding; first-time students
    // are handled by auth_page/onboarding_check after async hasSeenOnboarding().
    debugPrint(
        'OnboardingService.hasSeenOnboardingSync: profile not cached for $uid, assume true (skip onboarding)');
    return true;
  }

  /// Mark onboarding as completed.
  /// - **Account**: writes to Firestore (profile) and updates cache. Device is not used for the flag.
  /// - **Guest**: writes to device prefs only.
  static Future<void> markOnboardingCompleted() async {
    final user = FirebaseAuth.instance.currentUser;

    if (_isGuest(user)) {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.setBool(_keyGuestOnboarding, true);
      debugPrint('OnboardingService.markOnboardingCompleted: guest (device)');
      return;
    }

    final uid = user!.uid;
    _profileOnboardingUid = uid;
    _profileOnboardingCompleted = true;

    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set(
            {
              _firestoreFieldOnboardingCompletedAt: FieldValue.serverTimestamp(),
              _firestoreFieldOnboardingCompleted: true,
            },
            SetOptions(merge: true),
          );
      debugPrint(
          'OnboardingService.markOnboardingCompleted: profile updated uid=$uid');
    } catch (e) {
      debugPrint(
          'OnboardingService.markOnboardingCompleted: Firestore write failed: $e');
      rethrow;
    }
  }

  /// Reset onboarding for current user (testing / "show again"). Clears profile flag and cache; guest = device only.
  static Future<void> resetOnboarding() async {
    final user = FirebaseAuth.instance.currentUser;
    if (_isGuest(user)) {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.remove(_keyGuestOnboarding);
      debugPrint('OnboardingService.resetOnboarding: guest');
      return;
    }
    _profileOnboardingUid = user!.uid;
    _profileOnboardingCompleted = false;
    // Optionally remove from Firestore; for safety we only clear local cache here
    debugPrint('OnboardingService.resetOnboarding: profile cache cleared');
  }
}
