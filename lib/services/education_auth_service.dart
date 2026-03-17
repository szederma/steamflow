// lib/services/education_auth_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/education/education_models.dart';
import 'class_service.dart';

/// Extension of AuthService for education-specific authentication
/// 
/// Handles:
/// - Role-based registration (personal, teacher, student)
/// - Teacher-created student accounts (pseudo-email)
/// - Account linking (add email to username-only account)
class EducationAuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  // Domain for pseudo-email accounts (teacher-created students)
  // Using steamflow.hu domain for student accounts created by teachers
  static const String pseudoEmailDomain = 'studentemail.steamflow.hu';

  /// Convert a username to the pseudo-email format for authentication
  static String usernameToEmail(String username) {
    final normalized = username.trim().toLowerCase();
    return '$normalized@$pseudoEmailDomain';
  }

  /// Check if an email is a pseudo-email (student account)
  static bool isPseudoEmail(String email) {
    return email.toLowerCase().endsWith('@$pseudoEmailDomain');
  }

  // ============================================================================
  // ROLE-BASED REGISTRATION
  // ============================================================================

  /// Register a new user with a specific role
  Future<User?> registerWithRole({
    required String email,
    required String password,
    required String username,
    required UserRole role,
    String? firstName,
    String? lastName,
    String? grade, // Grade as string (e.g. "Grade 5")
    String? language,
    String? schoolName, // For teachers
  }) async {
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final emailHash = _hashEmail(normalizedEmail);

      // Create Firebase Auth user
      final cred = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        throw Exception('Failed to create user');
      }

      // Reserve email
      await _db.doc('emails/$emailHash').set({
        'ownerUid': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Reserve username
      await _db.doc('usernames/$username').set({
        'ownerUid': user.uid,
        'email': normalizedEmail,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Parse grade number from string like "Grade 5"
      int? gradeNumber;
      if (grade != null) {
        final match = RegExp(r'\d+').firstMatch(grade);
        if (match != null) {
          gradeNumber = int.tryParse(match.group(0)!);
        }
      }

      // Determine preferred level based on grade
      String? preferredLevel;
      if (gradeNumber != null && gradeNumber >= 1 && gradeNumber <= 12) {
        if (gradeNumber <= 4) {
          preferredLevel = 'grundschule';
        } else if (gradeNumber <= 10) {
          preferredLevel = 'mittelstufe';
        } else {
          preferredLevel = 'oberstufe';
        }
      }

      // Create user profile with role
      final displayName = firstName != null && lastName != null
          ? '$firstName $lastName'.trim()
          : username;

      await _db.doc('users/${user.uid}').set({
        'uid': user.uid,
        'email': normalizedEmail,
        'username': username,
        'role': role.value,
        'firstName': firstName ?? '',
        'lastName': lastName ?? '',
        'displayName': displayName,
        'emailVerified': false,
        'isAnonymous': false,
        'authProviders': ['password'],
        'grade': grade,
        'gradeNumber': gradeNumber,
        'preferredLevel': preferredLevel,
        'language': language,
        if (schoolName != null) 'schoolName': schoolName,
        'createdAt': FieldValue.serverTimestamp(),
        if (role == UserRole.teacher) 'teacherVerified': false,
        if (role == UserRole.student) 'studentProfile': StudentProfile().toMap(),
      });

      // Send verification email (don't fail registration if this fails)
      try {
        await user.sendEmailVerification();
        debugPrint('EducationAuthService: Verification email sent to $normalizedEmail');
      } catch (emailError) {
        debugPrint('EducationAuthService: Warning - Could not send verification email: $emailError');
        // Continue with registration even if email fails
      }

      // Update display name in Firebase Auth
      await user.updateDisplayName(displayName);

      debugPrint('EducationAuthService: Created ${role.value} account ${user.uid}');
      return user;
    } catch (e) {
      debugPrint('EducationAuthService.registerWithRole: Error - $e');
      // Clean up on failure
      if (_auth.currentUser != null) {
        try {
          await _auth.currentUser!.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Get current user's role
  Future<UserRole?> getCurrentUserRole() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final doc = await _db.doc('users/${user.uid}').get();
      if (!doc.exists) return null;
      
      final roleStr = doc.data()?['role'] as String?;
      return UserRole.fromString(roleStr);
    } catch (e) {
      debugPrint('EducationAuthService.getCurrentUserRole: Error - $e');
      return null;
    }
  }

  /// Get current user's full profile
  Future<UserProfile?> getCurrentUserProfile() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final doc = await _db.doc('users/${user.uid}').get();
      if (!doc.exists) return null;
      
      return UserProfile.fromFirestore(doc);
    } catch (e) {
      debugPrint('EducationAuthService.getCurrentUserProfile: Error - $e');
      return null;
    }
  }

  /// Stream of current user's profile
  Stream<UserProfile?> watchCurrentUserProfile() {
    final user = _auth.currentUser;
    if (user == null) return Stream.value(null);

    return _db
        .doc('users/${user.uid}')
        .snapshots()
        .map((doc) => doc.exists ? UserProfile.fromFirestore(doc) : null);
  }

  // ============================================================================
  // TEACHER-CREATED STUDENT ACCOUNTS (PSEUDO-EMAIL)
  // ============================================================================

  /// Generate pseudo-email for teacher-created student account
  /// Format: {username}@studentemail.steamflow.hu
  String generatePseudoEmail(String username) {
    return usernameToEmail(username);
  }

  /// Sign in with username (converts to pseudo-email internally)
  /// Used for teacher-created student accounts
  Future<User?> signInWithUsername({
    required String username,
    required String password,
  }) async {
    try {
      // Convert username to pseudo-email
      final pseudoEmail = usernameToEmail(username);
      
      debugPrint('EducationAuthService.signInWithUsername: Signing in $username...');
      
      final cred = await _auth.signInWithEmailAndPassword(
        email: pseudoEmail,
        password: password,
      );

      return cred.user;
    } on FirebaseAuthException catch (e) {
      debugPrint('EducationAuthService.signInWithUsername: Error - ${e.code}');
      rethrow;
    }
  }

  /// Check if a username login exists
  Future<bool> usernameLoginExists(String username) async {
    try {
      final pseudoEmail = generatePseudoEmail(username);
      final methods = await _auth.fetchSignInMethodsForEmail(pseudoEmail);
      return methods.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  // ============================================================================
  // CLASS CODE VALIDATION (CONVENIENCE WRAPPER)
  // ============================================================================

  /// Validate a class code and return class info
  /// Returns map with 'valid', 'classId', 'className', 'teacherName', 'message'
  Future<Map<String, dynamic>> validateClassCode(String code) async {
    try {
      final codeDoc = await _db.collection('classCodes').doc(code.toUpperCase()).get();
      if (!codeDoc.exists) {
        return {'valid': false, 'message': 'Invalid class code'};
      }

      final classId = codeDoc.data()?['classId'] as String?;
      if (classId == null) {
        return {'valid': false, 'message': 'Invalid class code'};
      }

      final classDoc = await _db.collection('classes').doc(classId).get();
      if (!classDoc.exists) {
        return {'valid': false, 'message': 'Class not found'};
      }

      final classData = classDoc.data()!;
      
      // Check if code is active
      if (classData['classCodeActive'] != true) {
        return {'valid': false, 'message': 'Class code is no longer active'};
      }

      // Get teacher name
      String? teacherName;
      final teacherId = classData['teacherId'] as String?;
      if (teacherId != null) {
        final teacherDoc = await _db.collection('users').doc(teacherId).get();
        teacherName = teacherDoc.data()?['displayName'] as String?;
      }

      return {
        'valid': true,
        'classId': classId,
        'className': classData['name'] ?? 'Unknown Class',
        'teacherName': teacherName ?? 'Unknown Teacher',
        'grade': classData['grade'],
        'subject': classData['subject'],
      };
    } catch (e) {
      debugPrint('EducationAuthService.validateClassCode: Error - $e');
      return {'valid': false, 'message': 'Could not validate code'};
    }
  }

  /// Join a class by class code (convenience wrapper for ClassService)
  /// Should be called after account creation
  Future<void> joinClassByCode(String code) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('Not signed in');
    }

    try {
      // Validate code first
      final result = await validateClassCode(code);
      if (result['valid'] != true) {
        throw Exception(result['message'] ?? 'Invalid class code');
      }

      final classId = result['classId'] as String;
      final classDoc = await _db.collection('classes').doc(classId).get();
      final classData = classDoc.data()!;
      
      // Check if already a member
      final existingMember = await _db
          .collection('classes')
          .doc(classId)
          .collection('members')
          .doc(user.uid)
          .get();
      
      if (existingMember.exists) {
        final status = existingMember.data()?['status'];
        if (status != 'removed') {
          throw Exception('Already a member of this class');
        }
      }

      // Determine status based on class settings
      final requiresApproval = classData['requiresApproval'] as bool? ?? false;
      final status = requiresApproval ? 'pending' : 'active';

      // Use batch for atomic operation
      final batch = _db.batch();

      // Add membership to class
      batch.set(
        _db.collection('classes').doc(classId).collection('members').doc(user.uid),
        {
          'roleInClass': 'student',
          'status': status,
          'joinedAt': FieldValue.serverTimestamp(),
        },
      );

      // Add enrollment to user
      batch.set(
        _db.collection('users').doc(user.uid).collection('enrollments').doc(classId),
        {
          'classId': classId,
          'teacherId': classData['teacherId'],
          'roleInClass': 'student',
          'status': status,
          'joinedAt': FieldValue.serverTimestamp(),
          'classNameSnapshot': classData['name'],
          'gradeSnapshot': classData['grade'],
          'subjectSnapshot': classData['subject'],
        },
      );

      // Increment student count if active
      if (status == 'active') {
        batch.update(_db.collection('classes').doc(classId), {
          'studentCount': FieldValue.increment(1),
        });
      }

      await batch.commit();

      debugPrint('EducationAuthService: User ${user.uid} joined class $classId');
    } catch (e) {
      debugPrint('EducationAuthService.joinClassByCode: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // ACCOUNT LINKING (ADD EMAIL TO USERNAME ACCOUNT)
  // ============================================================================

  /// Add a real email to a teacher-created student account
  /// This allows the student to later login with their own email
  Future<void> linkEmailToAccount({
    required String email,
    required String password,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('Not signed in');
    }

    final normalizedEmail = email.trim().toLowerCase();

    // Check if user has a pseudo-email (teacher-created account)
    final currentEmail = user.email ?? '';
    if (!isPseudoEmail(currentEmail)) {
      throw Exception('Account already has a real email');
    }

    try {
      // Create credential for the new email
      final credential = EmailAuthProvider.credential(
        email: normalizedEmail,
        password: password,
      );

      // Link the new email to the account
      await user.linkWithCredential(credential);

      // Update the primary email
      await user.verifyBeforeUpdateEmail(normalizedEmail);

      // Update Firestore profile
      await _db.doc('users/${user.uid}').update({
        'email': normalizedEmail,
        'internalLoginEmail': currentEmail, // Keep pseudo-email for reference
        'authProviders': FieldValue.arrayUnion(['password']),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Reserve the new email
      final emailHash = _hashEmail(normalizedEmail);
      await _db.doc('emails/$emailHash').set({
        'ownerUid': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });

      debugPrint('EducationAuthService: Linked email $normalizedEmail to account ${user.uid}');
    } catch (e) {
      debugPrint('EducationAuthService.linkEmailToAccount: Error - $e');
      rethrow;
    }
  }

  /// Check if current user can add an email (has pseudo-email only)
  bool get canAddEmail {
    final user = _auth.currentUser;
    if (user == null) return false;
    
    final email = user.email ?? '';
    return isPseudoEmail(email);
  }

  // ============================================================================
  // ROLE CHANGES
  // ============================================================================

  /// Update user's role (admin action or self-upgrade)
  Future<void> updateRole(String uid, UserRole newRole) async {
    try {
      await _db.doc('users/$uid').update({
        'role': newRole.value,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      debugPrint('EducationAuthService: Updated role for $uid to ${newRole.value}');
    } catch (e) {
      debugPrint('EducationAuthService.updateRole: Error - $e');
      rethrow;
    }
  }

  /// Upgrade from student to personal (when they add email)
  Future<void> upgradeStudentToPersonal() async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('Not signed in');

    // Only allow if they have a real email now
    final email = user.email ?? '';
    if (isPseudoEmail(email)) {
      throw Exception('Add a real email first');
    }

    await updateRole(user.uid, UserRole.personal);
  }

  // ============================================================================
  // HELPER METHODS
  // ============================================================================

  String _hashEmail(String email) {
    return email
        .replaceAll('@', '_at_')
        .replaceAll('.', '_dot_')
        .replaceAll('+', '_plus_');
  }

  // ============================================================================
  // TEACHER-CREATED STUDENT ACCOUNTS (COMPLETE FLOW)
  // ============================================================================

  /// Create a complete student account (teacher action)
  /// 
  /// Uses a Cloud Function to create the account without affecting
  /// the teacher's current session.
  /// 
  /// This creates:
  /// 1. Firebase Auth user with pseudo-email (username@steamflow.hu)
  /// 2. User profile in Firestore
  /// 3. Reserved username
  /// 4. Class membership
  /// 
  /// Returns map with: uid, username, temporaryPassword, displayName
  Future<Map<String, String>> createTeacherStudentAccount({
    required String username,
    required String firstName,
    required String lastName,
    required String classId,
    required String teacherId,
    String? teacherDisplayName,
    String? temporaryPassword,
  }) async {
    try {
      final normalizedUsername = username.toLowerCase().trim();

      debugPrint('EducationAuthService.createTeacherStudentAccount: Creating account for $normalizedUsername via Cloud Function');

      // Call Cloud Function to create the student account
      // This keeps the teacher logged in
      final callable = _functions.httpsCallable('createStudentAccount');
      final result = await callable.call({
        'username': normalizedUsername,
        'firstName': firstName,
        'lastName': lastName,
        'classId': classId,
        'temporaryPassword': temporaryPassword,
      });

      final data = result.data as Map<String, dynamic>;

      if (data['success'] != true) {
        throw Exception(data['error'] ?? 'Failed to create student account');
      }

      debugPrint('EducationAuthService.createTeacherStudentAccount: Created student ${data['uid']}');

      return {
        'uid': data['uid'] as String,
        'username': data['username'] as String,
        'temporaryPassword': data['temporaryPassword'] as String,
        'displayName': data['displayName'] as String,
        'pseudoEmail': data['pseudoEmail'] as String,
      };
    } on FirebaseFunctionsException catch (e) {
      debugPrint('EducationAuthService.createTeacherStudentAccount: Function error - ${e.code}: ${e.message}');
      
      // Map function errors to user-friendly messages
      if (e.code == 'already-exists') {
        throw Exception('Username already taken');
      } else if (e.code == 'not-found') {
        throw Exception('Class not found');
      } else if (e.code == 'permission-denied') {
        throw Exception('Only the class teacher can create student accounts');
      } else {
        throw Exception(e.message ?? 'Failed to create student account');
      }
    } catch (e) {
      debugPrint('EducationAuthService.createTeacherStudentAccount: Error - $e');
      rethrow;
    }
  }

  /// Change password for a teacher-created account (first login)
  /// Also clears the needsPasswordChange flag and activates the class membership
  Future<void> changePasswordOnFirstLogin({
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('Not signed in');
    }

    try {
      // Update password in Firebase Auth
      await user.updatePassword(newPassword);

      // Clear the needsPasswordChange flag in Firestore
      await _db.doc('users/${user.uid}').update({
        'needsPasswordChange': false,
        'passwordChangedAt': FieldValue.serverTimestamp(),
      });

      // Activate the student account and class membership
      final classService = ClassService();
      await classService.activateCreatedStudentAccount(user.uid);

      debugPrint('EducationAuthService: Password changed and account activated for ${user.uid}');
    } catch (e) {
      debugPrint('EducationAuthService.changePasswordOnFirstLogin: Error - $e');
      rethrow;
    }
  }

  /// Check if current user needs to change password
  Future<bool> needsPasswordChange() async {
    final user = _auth.currentUser;
    if (user == null) return false;

    try {
      final doc = await _db.doc('users/${user.uid}').get();
      return doc.data()?['needsPasswordChange'] as bool? ?? false;
    } catch (e) {
      return false;
    }
  }

  /// Generate a temporary password for teacher-created accounts
  static String generateTemporaryPassword({int length = 8}) {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final random = DateTime.now().millisecondsSinceEpoch;
    final buffer = StringBuffer();
    
    for (int i = 0; i < length; i++) {
      final index = (random * (i + 1) * 7) % chars.length;
      buffer.write(chars[index.abs()]);
    }
    
    return buffer.toString();
  }

  /// Validate username format (for teacher-created accounts)
  static bool isValidUsername(String username) {
    // 3-20 characters, alphanumeric and underscore only
    final regex = RegExp(r'^[a-zA-Z0-9_]{3,20}$');
    return regex.hasMatch(username);
  }

  /// Get user profile by ID
  Future<UserProfile?> getUserProfile(String uid) async {
    try {
      final doc = await _db.doc('users/$uid').get();
      if (!doc.exists) return null;
      return UserProfile.fromFirestore(doc);
    } catch (e) {
      debugPrint('EducationAuthService.getUserProfile: Error - $e');
      return null;
    }
  }

  /// Get multiple user profiles
  Future<Map<String, UserProfile>> getUserProfiles(List<String> uids) async {
    if (uids.isEmpty) return {};

    try {
      final result = <String, UserProfile>{};

      // Firestore 'in' query limit is 10
      for (int i = 0; i < uids.length; i += 10) {
        final batch = uids.skip(i).take(10).toList();
        final snapshot = await _db
            .collection('users')
            .where(FieldPath.documentId, whereIn: batch)
            .get();

        for (final doc in snapshot.docs) {
          result[doc.id] = UserProfile.fromFirestore(doc);
        }
      }

      return result;
    } catch (e) {
      debugPrint('EducationAuthService.getUserProfiles: Error - $e');
      return {};
    }
  }
}
