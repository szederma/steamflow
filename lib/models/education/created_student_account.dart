// lib/models/education/created_student_account.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Status of a teacher-created student account
enum CreatedAccountStatus {
  /// Account created, not yet activated (password not changed)
  pending('pending'),
  
  /// Account activated (student has changed password)
  activated('activated'),
  
  /// Account deactivated by teacher
  deactivated('deactivated');

  final String value;
  const CreatedAccountStatus(this.value);

  static CreatedAccountStatus fromString(String? value) {
    switch (value) {
      case 'activated':
        return CreatedAccountStatus.activated;
      case 'deactivated':
        return CreatedAccountStatus.deactivated;
      case 'pending':
      default:
        return CreatedAccountStatus.pending;
    }
  }
}

/// Model for teacher-created student accounts
/// 
/// This tracks student accounts that were created by teachers,
/// storing the temporary credentials until the student activates their account.
/// 
/// Stored at: createdStudentAccounts/{accountId}
class CreatedStudentAccount {
  final String id;
  final String classId;
  final String className;
  final String studentUid;
  
  /// Username for login
  final String username;
  
  /// Display name (full name)
  final String displayName;
  
  /// Temporary password (only visible until activated)
  final String? temporaryPassword;
  
  /// Status of the account
  final CreatedAccountStatus status;
  
  /// Teacher who created the account
  final String createdBy;
  
  /// Teacher's display name
  final String? teacherDisplayName;
  
  final DateTime createdAt;
  
  /// When the account was activated (password changed)
  final DateTime? activatedAt;

  const CreatedStudentAccount({
    required this.id,
    required this.classId,
    required this.className,
    required this.studentUid,
    required this.username,
    required this.displayName,
    this.temporaryPassword,
    required this.status,
    required this.createdBy,
    this.teacherDisplayName,
    required this.createdAt,
    this.activatedAt,
  });

  factory CreatedStudentAccount.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return CreatedStudentAccount.fromMap(data, doc.id);
  }

  factory CreatedStudentAccount.fromMap(Map<String, dynamic> data, String docId) {
    return CreatedStudentAccount(
      id: docId,
      classId: data['classId'] as String? ?? '',
      className: data['className'] as String? ?? '',
      studentUid: data['studentUid'] as String? ?? '',
      username: data['username'] as String? ?? '',
      displayName: data['displayName'] as String? ?? '',
      temporaryPassword: data['temporaryPassword'] as String?,
      status: CreatedAccountStatus.fromString(data['status'] as String?),
      createdBy: data['createdBy'] as String? ?? '',
      teacherDisplayName: data['teacherDisplayName'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      activatedAt: (data['activatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'classId': classId,
      'className': className,
      'studentUid': studentUid,
      'username': username,
      'displayName': displayName,
      if (temporaryPassword != null) 'temporaryPassword': temporaryPassword,
      'status': status.value,
      'createdBy': createdBy,
      if (teacherDisplayName != null) 'teacherDisplayName': teacherDisplayName,
      'createdAt': Timestamp.fromDate(createdAt),
      if (activatedAt != null) 'activatedAt': Timestamp.fromDate(activatedAt!),
    };
  }

  bool get isPending => status == CreatedAccountStatus.pending;
  
  bool get isActivated => status == CreatedAccountStatus.activated;
  
  /// Whether credentials should be visible (only when pending)
  bool get showCredentials => isPending && temporaryPassword != null;
  
  CreatedStudentAccount copyWith({
    String? id,
    String? classId,
    String? className,
    String? studentUid,
    String? username,
    String? displayName,
    String? temporaryPassword,
    CreatedAccountStatus? status,
    String? createdBy,
    String? teacherDisplayName,
    DateTime? createdAt,
    DateTime? activatedAt,
  }) {
    return CreatedStudentAccount(
      id: id ?? this.id,
      classId: classId ?? this.classId,
      className: className ?? this.className,
      studentUid: studentUid ?? this.studentUid,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      temporaryPassword: temporaryPassword ?? this.temporaryPassword,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      teacherDisplayName: teacherDisplayName ?? this.teacherDisplayName,
      createdAt: createdAt ?? this.createdAt,
      activatedAt: activatedAt ?? this.activatedAt,
    );
  }
}
