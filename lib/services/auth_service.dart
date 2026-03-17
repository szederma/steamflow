import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'recording_service.dart';
import 'localization_service.dart';

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
}

/// Exception thrown when trying to register with an email that has an orphaned
/// Firebase Auth account (Firestore data was cleaned up but Auth account remains)
/// The user should be offered to claim this account via password reset
class OrphanedAccountException implements Exception {
  final String email;
  OrphanedAccountException(this.email);
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  LocalizationService get _l10n => LocalizationService.instance;

  // The URL where users are redirected after clicking verification link
  // This should be your web app URL or a deep link for mobile
  static const String _continueUrl = 'https://steamflowapp.firebaseapp.com';

  /// Get ActionCodeSettings for email verification
  /// This configures where users go after clicking the verification link
  ActionCodeSettings? _getActionCodeSettings() {
    // On web, we can use ActionCodeSettings to control the redirect
    // On mobile, we typically don't need this as the email app opens the link
    if (kIsWeb) {
      return ActionCodeSettings(
        url: _continueUrl,
        handleCodeInApp: false, // Open in browser, not app
      );
    }
    return null; // Use default behavior on mobile
  }

  Stream<User?> authState() => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  /// Check if current user is anonymous (temporary account)
  bool get isAnonymous => _auth.currentUser?.isAnonymous ?? false;

  /// Check if user has a linked email (upgraded from anonymous)
  bool get hasEmail => _auth.currentUser?.email != null;

  // ----- STARTUP CHECK -----

  /// Check if current user is an expired unverified account and delete it
  /// Call this on app startup to clean up any accounts that weren't deleted
  /// when the browser was closed or app was killed
  /// 
  /// This does NOT apply to anonymous users - they don't need email verification.
  /// This only applies to:
  /// 1. Regular registered users who haven't verified email within timeout
  /// 2. Anonymous users who upgraded but haven't verified email within timeout
  Future<void> checkAndDeleteExpiredAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;

    // If already verified, nothing to do
    if (user.emailVerified) return;

    try {
      final userDoc = await _db.doc('users/${user.uid}').get();
      if (!userDoc.exists) return;

      final userData = userDoc.data();
      
      // IMPORTANT: Anonymous users don't need email verification
      // Only check expiration for non-anonymous users
      final isAnonymous = userData?['isAnonymous'] == true;
      if (isAnonymous) {
        debugPrint('Skipping expired check - user is anonymous (no verification needed)');
        return;
      }
      
      final isVerified = userData?['emailVerified'] == true;
      if (isVerified) return; // Already verified

      final createdAt = userData?['createdAt'] as Timestamp?;
      final expiresAt = userData?['verificationExpiresAt'] as Timestamp?;

      bool isExpired = false;

      // Check explicit expiration time first
      if (expiresAt != null && DateTime.now().isAfter(expiresAt.toDate())) {
        isExpired = true;
      }
      // Fallback to createdAt + timeout
      else if (createdAt != null) {
        final elapsed = DateTime.now().difference(createdAt.toDate()).inSeconds;
        if (elapsed > verificationTimeoutSeconds) {
          isExpired = true;
        }
      }

      if (isExpired) {
        debugPrint('Found expired unverified account on startup - deleting');
        await deleteUnverifiedAccount();
      }
    } catch (e) {
      debugPrint('Error checking expired account on startup: $e');
    }
  }

  // ----- AVAILABILITY CHECKS -----

  // Timeout for unverified accounts (10 minutes = 600 seconds)
  static const int verificationTimeoutSeconds = 600;

  /// Check if an email is available (not already registered)
  /// Uses emails collection for O(1) lookup
  /// Also checks if the email belongs to an expired unverified account
  Future<bool> isEmailAvailable(String email) async {
    try {
      final normalizedEmail = email.trim().toLowerCase();
      // Hash email to use as document ID (simple hash for lookup)
      final emailHash = _hashEmail(normalizedEmail);

      // Check if email exists in emails collection
      final doc = await _db.doc('emails/$emailHash').get();

      if (!doc.exists) {
        return true; // Email not registered
      }

      // Email exists - check if it belongs to an expired unverified account
      final ownerUid = doc.data()?['ownerUid'] as String?;
      if (ownerUid != null) {
        final userDoc = await _db.doc('users/$ownerUid').get();
        if (userDoc.exists) {
          final userData = userDoc.data();
          final isVerified = userData?['emailVerified'] == true;
          final createdAt = userData?['createdAt'] as Timestamp?;
          final expiresAt = userData?['verificationExpiresAt'] as Timestamp?;

          // If unverified and expired, clean up the old account data
          // Check both createdAt + timeout AND explicit expiresAt field
          if (!isVerified) {
            bool isExpired = false;

            // Check explicit expiration time first
            if (expiresAt != null &&
                DateTime.now().isAfter(expiresAt.toDate())) {
              isExpired = true;
            }
            // Fallback to createdAt + timeout
            else if (createdAt != null) {
              final elapsed =
                  DateTime.now().difference(createdAt.toDate()).inSeconds;
              if (elapsed > verificationTimeoutSeconds) {
                isExpired = true;
              }
            }

            if (isExpired) {
              // Account is expired - clean it up
              await _cleanupExpiredAccount(
                  ownerUid, normalizedEmail, emailHash);
              return true; // Email is now available
            }
          }
        }
      }

      return false; // Email is taken
    } catch (e) {
      // If error, return false to be safe - don't allow potentially taken emails
      debugPrint('Email availability check error: $e');
      return false;
    }
  }

  /// Clean up an expired unverified account's data
  Future<void> _cleanupExpiredAccount(
      String uid, String email, String emailHash) async {
    try {
      debugPrint('Cleaning up expired unverified account: $uid');

      // Get username before deleting
      String? username;
      try {
        final userDoc = await _db.doc('users/$uid').get();
        username = userDoc.data()?['username'] as String?;
      } catch (_) {}

      // Delete all subcollections
      final subcollections = [
        'recordings',
        'game_sessions',
        'game_progress',
        'settings',
        'learning_progress',
        'ai_data',
      ];

      for (final subcollection in subcollections) {
        try {
          final snapshot =
              await _db.collection('users/$uid/$subcollection').get();
          for (var doc in snapshot.docs) {
            await doc.reference.delete();
          }
        } catch (_) {}
      }

      // Delete user document
      try {
        await _db.doc('users/$uid').delete();
      } catch (_) {}

      // Delete username reservation
      if (username != null && username.isNotEmpty) {
        try {
          await _db.doc('usernames/$username').delete();
        } catch (_) {}
      }

      // Delete email reservation
      try {
        await _db.doc('emails/$emailHash').delete();
      } catch (_) {}

      debugPrint('Cleaned up expired account: $uid');
    } catch (e) {
      debugPrint('Error cleaning up expired account: $e');
    }
  }

  /// Simple hash function for email to create document ID
  String _hashEmail(String email) {
    // Use a simple base64-like encoding that's Firestore-safe
    // Replace special characters that aren't allowed in Firestore document IDs
    return email
        .replaceAll('@', '_at_')
        .replaceAll('.', '_dot_')
        .replaceAll('+', '_plus_');
  }

  /// Check if a username is available
  /// Also checks if the username belongs to an expired unverified account
  Future<bool> isUsernameAvailable(String username) async {
    try {
      final sanitized = username.toLowerCase().trim();
      final doc = await _db.doc('usernames/$sanitized').get();

      if (!doc.exists) {
        return true; // Username not taken
      }

      // Username exists - check if it belongs to an expired unverified account
      final ownerUid = doc.data()?['ownerUid'] as String?;
      final email = doc.data()?['email'] as String?;

      if (ownerUid != null) {
        final userDoc = await _db.doc('users/$ownerUid').get();
        if (userDoc.exists) {
          final userData = userDoc.data();
          final isVerified = userData?['emailVerified'] == true;
          final createdAt = userData?['createdAt'] as Timestamp?;
          final expiresAt = userData?['verificationExpiresAt'] as Timestamp?;

          // If unverified and expired, clean up the old account data
          if (!isVerified) {
            bool isExpired = false;

            // Check explicit expiration time first
            if (expiresAt != null &&
                DateTime.now().isAfter(expiresAt.toDate())) {
              isExpired = true;
            }
            // Fallback to createdAt + timeout
            else if (createdAt != null) {
              final elapsed =
                  DateTime.now().difference(createdAt.toDate()).inSeconds;
              if (elapsed > verificationTimeoutSeconds) {
                isExpired = true;
              }
            }

            if (isExpired) {
              // Account is expired - clean it up
              final emailHash =
                  email != null ? _hashEmail(email.trim().toLowerCase()) : null;
              await _cleanupExpiredAccount(
                  ownerUid, email ?? '', emailHash ?? '');
              return true; // Username is now available
            }
          }
        }
      }

      return false; // Username is taken
    } catch (e) {
      // If error, return false to be safe - don't allow potentially taken usernames
      debugPrint('Username availability check error: $e');
      return false;
    }
  }

  // ----- LOGIN / REGISTER / RESET -----

  /// Check if an email has an orphaned Firebase Auth account
  /// (Firestore data was cleaned up but Auth account remains)
  Future<bool> isOrphanedAuthAccount(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    final emailHash = _hashEmail(normalizedEmail);

    // Check if email reservation exists in Firestore
    final doc = await _db.doc('emails/$emailHash').get();

    // If no Firestore record, it might be orphaned
    // Try to check using fetchSignInMethodsForEmail
    if (!doc.exists) {
      try {
        final methods = await _auth.fetchSignInMethodsForEmail(normalizedEmail);
        // If there are sign-in methods but no Firestore record, it's orphaned
        return methods.isNotEmpty;
      } catch (e) {
        debugPrint('Error checking sign-in methods: $e');
        return false;
      }
    }
    return false;
  }

  /// Send password reset to claim an orphaned account
  /// This allows the real email owner to take over an abandoned unverified account
  Future<void> claimOrphanedAccount(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthError(e));
    }
  }

  Future<void> register({
    required String email,
    required String password,
    required String username, // sanitized lower-case in UI
    String? firstName,
    String? lastName,
    int? grade, // School grade 1-12
  }) async {
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final emailHash = _hashEmail(normalizedEmail);

      final cred = await _auth.createUserWithEmailAndPassword(
          email: email, password: password);
      final uid = cred.user?.uid;
      if (uid == null) throw AuthException(_l10n.tr('auth_could_not_create'));

      // Send verification email
      debugPrint('AuthService.register: Sending verification email to $email...');
      try {
        final actionCodeSettings = _getActionCodeSettings();
        await cred.user?.sendEmailVerification(actionCodeSettings);
        debugPrint('AuthService.register: Verification email sent successfully');
      } catch (e) {
        debugPrint('AuthService.register: WARNING - Failed to send verification email: $e');
        // Don't throw - account is created, user can resend later
      }

      // Reserve email (must not exist)
      await _db.doc('emails/$emailHash').set({
        'ownerUid': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Reserve username (must not exist)
      await _db.doc('usernames/$username').set({
        'ownerUid': uid,
        'email': normalizedEmail,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Determine preferred level based on grade
      String? preferredLevel;
      if (grade != null && grade >= 1 && grade <= 12) {
        if (grade <= 4) {
          preferredLevel = 'grundschule';
        } else if (grade <= 10) {
          preferredLevel = 'mittelstufe';
        } else {
          preferredLevel = 'oberstufe';
        }
      }

      // Create /users/{uid} profile with full name and grade
      await _db.doc('users/$uid').set({
        'uid': uid,
        'email': normalizedEmail,
        'username': username,
        'firstName': firstName ?? '',
        'lastName': lastName ?? '',
        'displayName': firstName != null && lastName != null
            ? '$firstName $lastName'.trim()
            : username,
        'emailVerified': false,
        'grade': grade,
        'preferredLevel': preferredLevel,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Update Firebase Auth display name
      if (firstName != null || lastName != null) {
        await cred.user?.updateDisplayName('$firstName $lastName'.trim());
      }
    } on FirebaseAuthException catch (e) {
      // Check if this is an orphaned account case
      if (e.code == 'email-already-in-use') {
        final isOrphaned = await isOrphanedAuthAccount(email);
        if (isOrphaned) {
          // This email has an orphaned Auth account - let user claim it
          throw OrphanedAccountException(email);
        }
      }

      if (_auth.currentUser != null) {
        try {
          await _auth.currentUser!.delete();
        } catch (_) {}
      }
      throw AuthException(_mapAuthError(e));
    } on FirebaseException catch (e) {
      if (_auth.currentUser != null) {
        try {
          await _auth.currentUser!.delete();
        } catch (_) {}
      }
      final msg = (e.code == 'already-exists' || e.code == 'permission-denied')
          ? _l10n.tr('auth_username_taken')
          : _l10n.tr('auth_registration_failed_username');
      throw AuthException(msg);
    } catch (_) {
      if (_auth.currentUser != null) {
        try {
          await _auth.currentUser!.delete();
        } catch (_) {}
      }
      throw AuthException(_l10n.tr('auth_registration_failed'));
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    try {
      debugPrint('AuthService.signIn: Signing in user...');
      final credential = await _auth.signInWithEmailAndPassword(email: email, password: password);
      // Force token refresh on sign-in to ensure email_verified claim is current
      // This is especially important on mobile where tokens don't auto-refresh
      if (credential.user != null) {
        debugPrint('AuthService.signIn: User signed in, emailVerified=${credential.user!.emailVerified}');
        debugPrint('AuthService.signIn: Forcing token refresh...');
        await credential.user!.getIdToken(true);
        debugPrint('AuthService.signIn: Token refreshed successfully');
      }
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthError(e));
    }
  }

  // ----- ANONYMOUS / TEMPORARY ACCOUNT -----

  /// Sign in anonymously (temporary account)
  /// User data is saved to Firestore, can be upgraded to full account later
  Future<User?> signInAnonymously() async {
    try {
      debugPrint('AuthService.signInAnonymously: Creating anonymous account...');
      final credential = await _auth.signInAnonymously();
      final user = credential.user;
      
      if (user != null) {
        debugPrint('AuthService.signInAnonymously: Anonymous user created with uid=${user.uid}');
        
        // Create a minimal user profile for anonymous users
        // Include lastActiveAt so inactive accounts can be cleaned up
        await _db.doc('users/${user.uid}').set({
          'uid': user.uid,
          'isAnonymous': true,
          'displayName': _l10n.tr('guest_user'),
          'createdAt': FieldValue.serverTimestamp(),
          'lastActiveAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        
        debugPrint('AuthService.signInAnonymously: Anonymous profile created');
      }
      
      return user;
    } on FirebaseAuthException catch (e) {
      debugPrint('AuthService.signInAnonymously: Failed - ${e.code}');
      throw AuthException(_mapAuthError(e));
    }
  }
  
  /// Update lastActiveAt timestamp for anonymous users
  /// Call this periodically to prevent inactive account cleanup
  Future<void> updateLastActive() async {
    final user = _auth.currentUser;
    if (user == null || !user.isAnonymous) return;
    
    try {
      await _db.doc('users/${user.uid}').update({
        'lastActiveAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      // Non-critical, just log
      debugPrint('AuthService.updateLastActive: Failed - $e');
    }
  }

  /// Link anonymous account to email/password (upgrade to full account)
  /// This preserves all the user's data while adding email authentication
  Future<void> linkAnonymousAccount({
    required String email,
    required String password,
    required String username,
    String? firstName,
    String? lastName,
    int? grade,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw AuthException(_l10n.tr('auth_not_signed_in'));
    if (!user.isAnonymous) throw AuthException(_l10n.tr('auth_not_anonymous'));
    
    final uid = user.uid;
    debugPrint('AuthService.linkAnonymousAccount: Starting for uid=$uid');
    
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final emailHash = _hashEmail(normalizedEmail);
      
      // IMPORTANT: Check username availability BEFORE linking
      // Otherwise we might link but then fail on username reservation
      debugPrint('AuthService.linkAnonymousAccount: Checking username availability for "$username"...');
      final usernameDoc = await _db.doc('usernames/$username').get();
      if (usernameDoc.exists) {
        debugPrint('AuthService.linkAnonymousAccount: Username "$username" already taken!');
        throw AuthException(_l10n.tr('auth_username_taken'));
      }
      debugPrint('AuthService.linkAnonymousAccount: Username available');
      
      // Also check email availability before linking
      debugPrint('AuthService.linkAnonymousAccount: Checking email availability for "$normalizedEmail"...');
      final emailDoc = await _db.doc('emails/$emailHash').get();
      if (emailDoc.exists) {
        debugPrint('AuthService.linkAnonymousAccount: Email already in use!');
        throw AuthException(_l10n.tr('auth_email_in_use'));
      }
      debugPrint('AuthService.linkAnonymousAccount: Email available');
      
      // Create credential for linking
      final credential = EmailAuthProvider.credential(
        email: normalizedEmail,
        password: password,
      );
      
      // Link the anonymous account to email/password
      debugPrint('AuthService.linkAnonymousAccount: Linking credential to anonymous account...');
      await user.linkWithCredential(credential);
      debugPrint('AuthService.linkAnonymousAccount: Credential linked successfully');
      
      // Send verification email
      debugPrint('AuthService.linkAnonymousAccount: Sending verification email to $normalizedEmail...');
      try {
        final actionCodeSettings = _getActionCodeSettings();
        await user.sendEmailVerification(actionCodeSettings);
        debugPrint('AuthService.linkAnonymousAccount: Verification email sent successfully');
      } catch (e) {
        debugPrint('AuthService.linkAnonymousAccount: WARNING - Failed to send verification email: $e');
        // Don't throw - account is linked, user can resend later
      }
      
      // Reserve email
      debugPrint('AuthService.linkAnonymousAccount: Reserving email...');
      await _db.doc('emails/$emailHash').set({
        'ownerUid': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      debugPrint('AuthService.linkAnonymousAccount: Email reserved');
      
      // Reserve username
      debugPrint('AuthService.linkAnonymousAccount: Reserving username...');
      await _db.doc('usernames/$username').set({
        'ownerUid': uid,
        'email': normalizedEmail,
        'createdAt': FieldValue.serverTimestamp(),
      });
      debugPrint('AuthService.linkAnonymousAccount: Username reserved');
      
      // Determine preferred level based on grade
      String? preferredLevel;
      if (grade != null && grade >= 1 && grade <= 12) {
        if (grade <= 4) {
          preferredLevel = 'grundschule';
        } else if (grade <= 10) {
          preferredLevel = 'mittelstufe';
        } else {
          preferredLevel = 'oberstufe';
        }
      }
      
      debugPrint('AuthService.linkAnonymousAccount: Updating user profile...');
      debugPrint('AuthService.linkAnonymousAccount: firstName=$firstName, lastName=$lastName, grade=$grade, preferredLevel=$preferredLevel');
      
      // Update user profile (upgrade from anonymous)
      // Also reset verification expiration timestamp so they get full time to verify
      await _db.doc('users/$uid').set({
        'email': normalizedEmail,
        'username': username,
        'firstName': firstName ?? '',
        'lastName': lastName ?? '',
        'displayName': firstName != null && lastName != null
            ? '$firstName $lastName'.trim()
            : username,
        'isAnonymous': false,  // No longer anonymous
        'emailVerified': false,
        'grade': grade,
        'preferredLevel': preferredLevel,
        'upgradedFromAnonymousAt': FieldValue.serverTimestamp(),
        // Reset verification expiration - give them full time from now
        'verificationExpiresAt': Timestamp.fromDate(
          DateTime.now().add(Duration(seconds: verificationTimeoutSeconds)),
        ),
      }, SetOptions(merge: true));
      debugPrint('AuthService.linkAnonymousAccount: User profile updated');
      
      // Update Firebase Auth display name
      if (firstName != null || lastName != null) {
        debugPrint('AuthService.linkAnonymousAccount: Updating display name...');
        await user.updateDisplayName('$firstName $lastName'.trim());
      }
      
      debugPrint('AuthService.linkAnonymousAccount: Account linked successfully - ALL DONE');
    } on FirebaseAuthException catch (e) {
      debugPrint('AuthService.linkAnonymousAccount: FirebaseAuthException - ${e.code}: ${e.message}');
      if (e.code == 'email-already-in-use') {
        throw AuthException(_l10n.tr('auth_email_in_use'));
      }
      throw AuthException(_mapAuthError(e));
    } on FirebaseException catch (e) {
      debugPrint('AuthService.linkAnonymousAccount: FirebaseException - ${e.code}: ${e.message}');
      final msg = (e.code == 'already-exists' || e.code == 'permission-denied')
          ? _l10n.tr('auth_username_taken')
          : _l10n.tr('auth_registration_failed_username');
      throw AuthException(msg);
    } on AuthException {
      rethrow;
    } catch (e, stackTrace) {
      debugPrint('AuthService.linkAnonymousAccount: Unknown error - $e');
      debugPrint('AuthService.linkAnonymousAccount: Stack trace - $stackTrace');
      throw AuthException(_l10n.tr('auth_registration_failed'));
    }
  }

  /// Delete anonymous account and all its data
  /// No re-authentication needed since it's anonymous
  Future<void> deleteAnonymousAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    if (!user.isAnonymous) {
      throw AuthException('Cannot delete non-anonymous account this way');
    }
    
    final uid = user.uid;
    debugPrint('AuthService.deleteAnonymousAccount: Deleting anonymous account $uid...');
    
    // Delete all subcollections
    final subcollections = [
      'recordings',
      'game_sessions',
      'game_progress',
      'settings',
      'learning_progress',
      'ai_data',
    ];

    for (final subcollection in subcollections) {
      try {
        final snapshot = await _db.collection('users/$uid/$subcollection').get();
        for (var doc in snapshot.docs) {
          await doc.reference.delete();
        }
      } catch (e) {
        debugPrint('Failed to delete $subcollection: $e');
      }
    }

    // Delete user document
    try {
      await _db.doc('users/$uid').delete();
    } catch (e) {
      debugPrint('Failed to delete user document: $e');
    }

    // Clear local recordings
    try {
      await RecordingService.instance.clearLocalRecordings();
    } catch (e) {
      debugPrint('Failed to clear local recordings: $e');
    }

    // Delete the auth account
    try {
      await user.delete();
      debugPrint('AuthService.deleteAnonymousAccount: Account deleted');
    } catch (e) {
      debugPrint('Failed to delete auth account: $e');
      rethrow;
    }
  }

  Future<void> signOut() async {
    final user = _auth.currentUser;
    
    // If user is anonymous, delete their account and all data
    if (user != null && user.isAnonymous) {
      debugPrint('AuthService.signOut: Anonymous user detected, deleting account and data...');
      try {
        await deleteAnonymousAccount();
        debugPrint('AuthService.signOut: Anonymous account deleted successfully');
        return; // deleteAnonymousAccount already signs out the user
      } catch (e) {
        debugPrint('AuthService.signOut: Failed to delete anonymous account: $e');
        // Fall through to regular sign out if deletion fails
      }
    }
    
    // Clear local recordings before signing out
    await RecordingService.instance.clearLocalRecordings();
    await _auth.signOut();
  }

  Future<void> sendResetPasswordEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } catch (_) {/* privacy */}
  }

  // ----- EMAIL VERIFICATION -----

  /// Check if current user's email is verified
  /// Anonymous users are considered "verified" since they have no email
  bool get isEmailVerified {
    final user = _auth.currentUser;
    if (user == null) return false;
    // Anonymous users have no email to verify, treat as verified
    return user.isAnonymous || user.emailVerified;
  }

  /// Resend verification email
  /// Not applicable for anonymous users
  Future<void> resendVerificationEmail() async {
    final user = _auth.currentUser;
    debugPrint('AuthService.resendVerificationEmail: Starting...');
    debugPrint('AuthService.resendVerificationEmail: user=${user?.uid}, email=${user?.email}, isAnonymous=${user?.isAnonymous}, emailVerified=${user?.emailVerified}');
    
    if (user == null) {
      debugPrint('AuthService.resendVerificationEmail: ERROR - No user signed in');
      throw AuthException(_l10n.tr('auth_not_signed_in'));
    }
    if (user.isAnonymous) {
      debugPrint('AuthService.resendVerificationEmail: User is anonymous, skipping');
      return; // Anonymous users have no email
    }
    if (user.emailVerified) {
      debugPrint('AuthService.resendVerificationEmail: Email already verified, skipping');
      return; // Already verified
    }

    try {
      debugPrint('AuthService.resendVerificationEmail: Calling sendEmailVerification()...');
      final actionCodeSettings = _getActionCodeSettings();
      await user.sendEmailVerification(actionCodeSettings);
      debugPrint('AuthService.resendVerificationEmail: Email sent successfully to ${user.email}');
    } on FirebaseAuthException catch (e) {
      debugPrint('AuthService.resendVerificationEmail: FirebaseAuthException - ${e.code}: ${e.message}');
      throw AuthException(_mapAuthError(e));
    } catch (e) {
      debugPrint('AuthService.resendVerificationEmail: Unknown error - $e');
      throw AuthException(_l10n.tr('error_sending_email'));
    }
  }

  /// Refresh user to check verification status
  Future<bool> checkEmailVerified() async {
    final user = _auth.currentUser;
    if (user == null) {
      debugPrint('AuthService.checkEmailVerified: No user logged in');
      return false;
    }

    debugPrint('AuthService.checkEmailVerified: Reloading user...');
    await user.reload();
    final refreshedUser = _auth.currentUser;

    debugPrint('AuthService.checkEmailVerified: emailVerified=${refreshedUser?.emailVerified}');

    if (refreshedUser?.emailVerified == true) {
      // IMPORTANT: Force token refresh to update the email_verified claim
      // This is required for Firestore security rules to recognize the verification
      // On mobile, the ID token doesn't auto-refresh like it does on web
      debugPrint('AuthService.checkEmailVerified: Forcing token refresh...');
      await refreshedUser!.getIdToken(true);
      debugPrint('AuthService.checkEmailVerified: Token refreshed successfully');
      
      // Update Firestore profile
      await _db.doc('users/${refreshedUser.uid}').update({
        'emailVerified': true,
        'emailVerifiedAt': FieldValue.serverTimestamp(),
      });
      debugPrint('AuthService.checkEmailVerified: Firestore updated');
      return true;
    }
    return false;
  }
  
  /// Force refresh the ID token - useful when emailVerified state might have changed
  /// Call this if Firebase operations are failing with permission denied
  Future<void> forceTokenRefresh() async {
    final user = _auth.currentUser;
    if (user == null) {
      debugPrint('AuthService.forceTokenRefresh: No user logged in');
      return;
    }
    
    debugPrint('AuthService.forceTokenRefresh: Refreshing token for user ${user.uid}...');
    debugPrint('AuthService.forceTokenRefresh: Current emailVerified=${user.emailVerified}');
    
    await user.reload();
    final refreshedUser = _auth.currentUser;
    await refreshedUser?.getIdToken(true);
    
    debugPrint('AuthService.forceTokenRefresh: Token refreshed. emailVerified=${refreshedUser?.emailVerified}');
  }

  // ----- PROFILE -----

  Future<Map<String, dynamic>?> getProfile() async {
    final u = _auth.currentUser;
    if (u == null) return null;
    final snap = await _db.doc('users/${u.uid}').get();
    return snap.exists ? (snap.data() ?? {}) : null;
  }

  // ----- ACCOUNT MANAGEMENT -----

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final u = _auth.currentUser;
    if (u == null || u.email == null) {
      throw AuthException(_l10n.tr('auth_not_signed_in'));
    }
    try {
      final cred = EmailAuthProvider.credential(
          email: u.email!, password: currentPassword);
      await u.reauthenticateWithCredential(cred);
      await u.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthError(e));
    }
  }

  Future<void> changeName({
    required String firstName,
    required String lastName,
  }) async {
    final u = _auth.currentUser;
    if (u == null) throw AuthException(_l10n.tr('auth_not_signed_in'));

    try {
      final displayName = '$firstName $lastName'.trim();

      // Update Firestore profile
      await _db.doc('users/${u.uid}').set({
        'firstName': firstName,
        'lastName': lastName,
        'displayName': displayName,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Update Firebase Auth display name
      await u.updateDisplayName(displayName);
    } on FirebaseException catch (_) {
      throw AuthException(_l10n.tr('failed_update_name'));
    }
  }

  Future<void> changeUsername(String newUsername) async {
    final u = _auth.currentUser;
    if (u == null) throw AuthException(_l10n.tr('auth_not_signed_in'));

    final profileRef = _db.doc('users/${u.uid}');
    final oldProfile = await profileRef.get();
    final oldUsername = (oldProfile.data() ?? {})['username'] as String?;

    final batch = _db.batch();
    batch.set(_db.doc('usernames/$newUsername'), {
      'ownerUid': u.uid,
      'email': u.email ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    }); // merge: false
    batch.set(
        profileRef,
        {
          'username': newUsername,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true));
    if (oldUsername != null && oldUsername.isNotEmpty) {
      batch.delete(_db.doc('usernames/$oldUsername'));
    }

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      final msg = (e.code == 'already-exists' || e.code == 'permission-denied')
          ? _l10n.tr('auth_username_taken')
          : _l10n.tr('auth_could_not_change_username');
      throw AuthException(msg);
    }
  }

  Future<void> deleteAccount({required String currentPassword}) async {
    final u = _auth.currentUser;
    if (u == null || u.email == null) throw AuthException('Not signed in.');

    // re-auth
    try {
      final cred = EmailAuthProvider.credential(
          email: u.email!, password: currentPassword);
      await u.reauthenticateWithCredential(cred);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthError(e));
    }

    String? username;
    try {
      final snap = await _db.doc('users/${u.uid}').get();
      username = (snap.data() ?? {})['username'] as String?;
    } catch (_) {}

    try {
      // Delete all subcollections first
      // Delete recordings
      final recordingsSnapshot =
          await _db.collection('users/${u.uid}/recordings').get();
      final recordingsBatch = _db.batch();
      for (var doc in recordingsSnapshot.docs) {
        recordingsBatch.delete(doc.reference);
      }
      await recordingsBatch.commit();

      // Delete game sessions
      final sessionsSnapshot =
          await _db.collection('users/${u.uid}/game_sessions').get();
      final sessionsBatch = _db.batch();
      for (var doc in sessionsSnapshot.docs) {
        sessionsBatch.delete(doc.reference);
      }
      await sessionsBatch.commit();

      // Delete game progress
      final progressSnapshot =
          await _db.collection('users/${u.uid}/game_progress').get();
      final progressBatch = _db.batch();
      for (var doc in progressSnapshot.docs) {
        progressBatch.delete(doc.reference);
      }
      await progressBatch.commit();

      // Delete settings
      final settingsSnapshot =
          await _db.collection('users/${u.uid}/settings').get();
      final settingsBatch = _db.batch();
      for (var doc in settingsSnapshot.docs) {
        settingsBatch.delete(doc.reference);
      }
      await settingsBatch.commit();

      // Delete learning progress
      final learningSnapshot =
          await _db.collection('users/${u.uid}/learning_progress').get();
      final learningBatch = _db.batch();
      for (var doc in learningSnapshot.docs) {
        learningBatch.delete(doc.reference);
      }
      await learningBatch.commit();

      // Delete AI data
      final aiDataSnapshot =
          await _db.collection('users/${u.uid}/ai_data').get();
      final aiDataBatch = _db.batch();
      for (var doc in aiDataSnapshot.docs) {
        aiDataBatch.delete(doc.reference);
      }
      await aiDataBatch.commit();

      // Clear local recordings
      await RecordingService.instance.clearLocalRecordings();

      // Delete main documents (including email reservation)
      final batch = _db.batch();
      batch.delete(_db.doc('users/${u.uid}'));
      if (username != null && username.isNotEmpty) {
        batch.delete(_db.doc('usernames/$username'));
      }
      // Delete email reservation
      if (u.email != null) {
        final emailHash = _hashEmail(u.email!.trim().toLowerCase());
        batch.delete(_db.doc('emails/$emailHash'));
      }
      await batch.commit();

      // Finally delete the auth account
      await u.delete();
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapAuthError(e));
    } on FirebaseException catch (_) {
      throw AuthException(_l10n.tr('auth_could_not_delete'));
    }
  }

  /// Delete an unverified account (no re-authentication required)
  /// Used when verification timer expires
  Future<void> deleteUnverifiedAccount() async {
    final u = _auth.currentUser;
    if (u == null) return;

    // Safety check: only delete if email is NOT verified
    if (u.emailVerified) {
      throw AuthException('Cannot delete verified account this way');
    }

    final uid = u.uid;
    String? username;
    String? email = u.email;

    try {
      final snap = await _db.doc('users/$uid').get();
      username = (snap.data() ?? {})['username'] as String?;
    } catch (e) {
      debugPrint('Failed to get username for deletion: $e');
    }

    // Delete ALL subcollections - continue even if some fail
    final subcollections = [
      'recordings',
      'game_sessions',
      'game_progress',
      'settings',
      'learning_progress',
      'ai_data',
    ];

    for (final subcollection in subcollections) {
      try {
        final snapshot =
            await _db.collection('users/$uid/$subcollection').get();
        for (var doc in snapshot.docs) {
          try {
            await doc.reference.delete();
            debugPrint('Deleted $subcollection/${doc.id}');
          } catch (e) {
            debugPrint('Failed to delete $subcollection/${doc.id}: $e');
          }
        }
      } catch (e) {
        debugPrint('Failed to query $subcollection: $e');
      }
    }

    // Clear local recordings
    try {
      await RecordingService.instance.clearLocalRecordings();
    } catch (e) {
      debugPrint('Failed to clear local recordings: $e');
    }

    // Delete user document
    try {
      await _db.doc('users/$uid').delete();
      debugPrint('Deleted user document');
    } catch (e) {
      debugPrint('Failed to delete user document: $e');
    }

    // Delete username reservation
    if (username != null && username.isNotEmpty) {
      try {
        await _db.doc('usernames/$username').delete();
        debugPrint('Deleted username reservation: $username');
      } catch (e) {
        debugPrint('Failed to delete username reservation: $e');
      }
    }

    // Delete email reservation
    if (email != null) {
      try {
        final emailHash = _hashEmail(email.trim().toLowerCase());
        await _db.doc('emails/$emailHash').delete();
        debugPrint('Deleted email reservation');
      } catch (e) {
        debugPrint('Failed to delete email reservation: $e');
      }
    }

    // Delete the auth account - this is the most important step
    try {
      await u.delete();
      debugPrint('Deleted Firebase Auth account');
    } catch (e) {
      debugPrint('Failed to delete auth account: $e');
      rethrow; // This is critical, so rethrow
    }
  }

  String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
      case 'missing-email':
        return _l10n.tr('auth_invalid_email');
      case 'missing-password':
      case 'weak-password':
        return _l10n.tr('auth_weak_password');
      case 'email-already-in-use':
        return _l10n.tr('auth_email_in_use');
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return _l10n.tr('auth_incorrect_credentials');
      case 'requires-recent-login':
        return _l10n.tr('auth_requires_reauth');
      case 'too-many-requests':
        return _l10n.tr('auth_too_many_requests');
      default:
        return '${_l10n.tr("auth_error")}: ${e.code}';
    }
  }
}
