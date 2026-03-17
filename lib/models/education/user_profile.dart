// lib/models/education/user_profile.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'user_role.dart';

/// Extended user profile with education-related fields
/// 
/// Stored at: users/{uid}
/// 
/// This model separates authentication concerns from role/capability concerns:
/// - `role`: Determines what the user can do (personal, teacher, student)
/// - `authProviders`: Records how the user can log in (email, google, username, etc.)
/// - `email`: Optional - students may not have email initially
/// - `username`: For teacher-created student accounts (pseudo-email login)
class UserProfile {
  final String uid;
  final UserRole role;
  final String? email;
  final String? username;
  final String displayName;
  final String? firstName;
  final String? lastName;
  final bool emailVerified;
  final bool isAnonymous;
  
  /// Authentication providers the user has linked
  /// e.g., ['password', 'google.com', 'apple.com']
  final List<String> authProviders;
  
  /// For students: internal login email (e.g., "student123@class.steamflow.app")
  /// Used when teacher creates student account with username/password
  final String? internalLoginEmail;
  
  /// Student-specific profile data
  final StudentProfile? studentProfile;
  
  /// Premium subscription status
  final bool isPremium;
  
  /// User's preferred grade level (1-12)
  final int? grade;
  
  /// User's preferred difficulty level
  final String? preferredLevel;
  
  /// Language preference
  final String? language;
  
  final DateTime createdAt;
  final DateTime? lastActiveAt;
  
  /// For teachers: verification status
  final bool teacherVerified;
  
  /// Whether this is a teacher-created account that needs password change on first login
  final bool needsPasswordChange;
  
  /// The teacher who created this account (if teacher-created)
  final String? createdByTeacherId;
  
  /// The class this student was added to when account was created
  final String? initialClassId;

  const UserProfile({
    required this.uid,
    required this.role,
    this.email,
    this.username,
    required this.displayName,
    this.firstName,
    this.lastName,
    this.emailVerified = false,
    this.isAnonymous = false,
    this.authProviders = const [],
    this.internalLoginEmail,
    this.studentProfile,
    this.isPremium = false,
    this.grade,
    this.preferredLevel,
    this.language,
    required this.createdAt,
    this.lastActiveAt,
    this.teacherVerified = false,
    this.needsPasswordChange = false,
    this.createdByTeacherId,
    this.initialClassId,
  });

  factory UserProfile.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return UserProfile.fromMap(data, doc.id);
  }

  factory UserProfile.fromMap(Map<String, dynamic> data, String docId) {
    return UserProfile(
      uid: docId,
      role: UserRole.fromString(data['role'] as String?),
      email: data['email'] as String?,
      username: data['username'] as String?,
      displayName: data['displayName'] as String? ?? 'User',
      firstName: data['firstName'] as String?,
      lastName: data['lastName'] as String?,
      emailVerified: data['emailVerified'] as bool? ?? false,
      isAnonymous: data['isAnonymous'] as bool? ?? false,
      authProviders: List<String>.from(data['authProviders'] ?? []),
      internalLoginEmail: data['internalLoginEmail'] as String?,
      studentProfile: data['studentProfile'] != null
          ? StudentProfile.fromMap(data['studentProfile'] as Map<String, dynamic>)
          : null,
      isPremium: data['isPremium'] as bool? ?? false,
      grade: data['grade'] as int?,
      preferredLevel: data['preferredLevel'] as String?,
      language: data['language'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      lastActiveAt: (data['lastActiveAt'] as Timestamp?)?.toDate(),
      teacherVerified: data['teacherVerified'] as bool? ?? false,
      needsPasswordChange: data['needsPasswordChange'] as bool? ?? false,
      createdByTeacherId: data['createdByTeacherId'] as String?,
      initialClassId: data['initialClassId'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'role': role.value,
      if (email != null) 'email': email,
      if (username != null) 'username': username,
      'displayName': displayName,
      if (firstName != null) 'firstName': firstName,
      if (lastName != null) 'lastName': lastName,
      'emailVerified': emailVerified,
      'isAnonymous': isAnonymous,
      'authProviders': authProviders,
      if (internalLoginEmail != null) 'internalLoginEmail': internalLoginEmail,
      if (studentProfile != null) 'studentProfile': studentProfile!.toMap(),
      'isPremium': isPremium,
      if (grade != null) 'grade': grade,
      if (preferredLevel != null) 'preferredLevel': preferredLevel,
      if (language != null) 'language': language,
      'createdAt': Timestamp.fromDate(createdAt),
      if (lastActiveAt != null) 'lastActiveAt': Timestamp.fromDate(lastActiveAt!),
      'teacherVerified': teacherVerified,
      'needsPasswordChange': needsPasswordChange,
      if (createdByTeacherId != null) 'createdByTeacherId': createdByTeacherId,
      if (initialClassId != null) 'initialClassId': initialClassId,
    };
  }

  UserProfile copyWith({
    String? uid,
    UserRole? role,
    String? email,
    String? username,
    String? displayName,
    String? firstName,
    String? lastName,
    bool? emailVerified,
    bool? isAnonymous,
    List<String>? authProviders,
    String? internalLoginEmail,
    StudentProfile? studentProfile,
    bool? isPremium,
    int? grade,
    String? preferredLevel,
    String? language,
    DateTime? createdAt,
    DateTime? lastActiveAt,
    bool? teacherVerified,
    bool? needsPasswordChange,
    String? createdByTeacherId,
    String? initialClassId,
  }) {
    return UserProfile(
      uid: uid ?? this.uid,
      role: role ?? this.role,
      email: email ?? this.email,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      emailVerified: emailVerified ?? this.emailVerified,
      isAnonymous: isAnonymous ?? this.isAnonymous,
      authProviders: authProviders ?? this.authProviders,
      internalLoginEmail: internalLoginEmail ?? this.internalLoginEmail,
      studentProfile: studentProfile ?? this.studentProfile,
      isPremium: isPremium ?? this.isPremium,
      grade: grade ?? this.grade,
      preferredLevel: preferredLevel ?? this.preferredLevel,
      language: language ?? this.language,
      createdAt: createdAt ?? this.createdAt,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
      teacherVerified: teacherVerified ?? this.teacherVerified,
      needsPasswordChange: needsPasswordChange ?? this.needsPasswordChange,
      createdByTeacherId: createdByTeacherId ?? this.createdByTeacherId,
      initialClassId: initialClassId ?? this.initialClassId,
    );
  }

  /// Check if user can add email to their account
  bool get canAddEmail => email == null && internalLoginEmail != null;

  /// Check if this is a teacher-created student account
  bool get isTeacherCreatedAccount => internalLoginEmail != null && email == null;

  /// Full name or display name
  String get fullName {
    if (firstName != null && lastName != null) {
      return '$firstName $lastName'.trim();
    }
    return displayName;
  }
}

/// Student-specific profile data
class StudentProfile {
  /// Age group for content filtering
  final String? ageGroup;
  
  /// Parent/guardian email for notifications (optional)
  final String? parentEmail;
  
  /// Whether parental consent has been given
  final bool parentalConsent;
  
  /// Birth year (for age-appropriate content)
  final int? birthYear;

  const StudentProfile({
    this.ageGroup,
    this.parentEmail,
    this.parentalConsent = false,
    this.birthYear,
  });

  factory StudentProfile.fromMap(Map<String, dynamic> data) {
    return StudentProfile(
      ageGroup: data['ageGroup'] as String?,
      parentEmail: data['parentEmail'] as String?,
      parentalConsent: data['parentalConsent'] as bool? ?? false,
      birthYear: data['birthYear'] as int?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (ageGroup != null) 'ageGroup': ageGroup,
      if (parentEmail != null) 'parentEmail': parentEmail,
      'parentalConsent': parentalConsent,
      if (birthYear != null) 'birthYear': birthYear,
    };
  }
}
