// lib/models/education/user_role.dart
/// User roles in the STEAMflow educational system
/// 
/// IMPORTANT: This is separate from authentication method!
/// A user can have any role and use any auth method (email/password, OAuth, username+password).
/// 
/// Role determines capabilities, not how the user logs in.
library;

/// Account types (roles) in the system
enum UserRole {
  /// Standard user - full access to personal learning features
  /// Can join classes using a class code
  personal('personal'),
  
  /// Teacher - can create and manage classes, assign work, view student progress
  /// Also has all personal user capabilities
  teacher('teacher'),
  
  /// Student - may have limited features, belongs to classes
  /// Can be created by teacher with username/password login
  student('student');

  final String value;
  const UserRole(this.value);

  static UserRole fromString(String? value) {
    switch (value) {
      case 'teacher':
        return UserRole.teacher;
      case 'student':
        return UserRole.student;
      case 'personal':
      default:
        return UserRole.personal;
    }
  }

  /// Check if this role can create classes
  bool get canCreateClasses => this == teacher;

  /// Check if this role can create student accounts
  bool get canCreateStudentAccounts => this == teacher;

  /// Check if this role can join classes
  bool get canJoinClasses => true; // All roles can join classes

  /// Check if this role has teacher dashboard access
  bool get hasTeacherDashboard => this == teacher;

  /// Display name for UI
  String get displayName {
    switch (this) {
      case UserRole.personal:
        return 'Personal';
      case UserRole.teacher:
        return 'Teacher';
      case UserRole.student:
        return 'Student';
    }
  }

  /// Icon name for UI
  String get iconName {
    switch (this) {
      case UserRole.personal:
        return 'person';
      case UserRole.teacher:
        return 'school';
      case UserRole.student:
        return 'face';
    }
  }
}

/// Role within a specific class (different from global user role)
enum ClassRole {
  /// Regular student in the class
  student('student'),
  
  /// Co-teacher with limited management capabilities
  coTeacher('co_teacher');

  final String value;
  const ClassRole(this.value);

  static ClassRole fromString(String? value) {
    if (value == 'co_teacher') return ClassRole.coTeacher;
    return ClassRole.student;
  }
}

/// Membership status in a class
enum MembershipStatus {
  /// Active member
  active('active'),
  
  /// Invited but not yet joined
  invited('invited'),
  
  /// Removed from class
  removed('removed'),
  
  /// Pending approval (if class requires teacher approval)
  pending('pending'),
  
  /// Account created by teacher, waiting for student to activate (change password)
  pendingActivation('pending_activation');

  final String value;
  const MembershipStatus(this.value);

  static MembershipStatus fromString(String? value) {
    switch (value) {
      case 'invited':
        return MembershipStatus.invited;
      case 'removed':
        return MembershipStatus.removed;
      case 'pending':
        return MembershipStatus.pending;
      case 'pending_activation':
        return MembershipStatus.pendingActivation;
      case 'active':
      default:
        return MembershipStatus.active;
    }
  }
}
