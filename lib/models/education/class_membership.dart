// lib/models/education/class_membership.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'user_role.dart';

/// Class membership model - connects a user to a class
/// 
/// Stored at: classes/{classId}/members/{uid}
/// 
/// Also optionally stored at: users/{uid}/enrollments/{classId}
/// for efficient "My Classes" queries from student perspective
class ClassMembership {
  final String classId;
  final String uid;
  
  /// Role within this specific class (not global user role)
  final ClassRole roleInClass;
  
  /// Membership status
  final MembershipStatus status;
  
  /// Optional nickname for this class (different from global displayName)
  final String? studentHandle;
  
  /// When the user joined this class
  final DateTime joinedAt;
  
  /// Who added this member (teacher uid or null if self-joined)
  final String? addedBy;
  
  /// For invited members: the invite that was claimed
  final String? inviteId;
  
  /// Custom notes from teacher about this student
  final String? teacherNotes;
  
  /// Teacher-entered final grade (optional override)
  final double? finalGrade;

  const ClassMembership({
    required this.classId,
    required this.uid,
    required this.roleInClass,
    required this.status,
    this.studentHandle,
    required this.joinedAt,
    this.addedBy,
    this.inviteId,
    this.teacherNotes,
    this.finalGrade,
  });

  factory ClassMembership.fromFirestore(DocumentSnapshot doc, String classId) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ClassMembership.fromMap(data, classId, doc.id);
  }

  factory ClassMembership.fromMap(Map<String, dynamic> data, String classId, String uid) {
    return ClassMembership(
      classId: classId,
      uid: uid,
      roleInClass: ClassRole.fromString(data['roleInClass'] as String?),
      status: MembershipStatus.fromString(data['status'] as String?),
      studentHandle: data['studentHandle'] as String?,
      joinedAt: (data['joinedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      addedBy: data['addedBy'] as String?,
      inviteId: data['inviteId'] as String?,
      teacherNotes: data['teacherNotes'] as String?,
      finalGrade: (data['finalGrade'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'roleInClass': roleInClass.value,
      'status': status.value,
      if (studentHandle != null) 'studentHandle': studentHandle,
      'joinedAt': Timestamp.fromDate(joinedAt),
      if (addedBy != null) 'addedBy': addedBy,
      if (inviteId != null) 'inviteId': inviteId,
      if (teacherNotes != null) 'teacherNotes': teacherNotes,
      if (finalGrade != null) 'finalGrade': finalGrade,
    };
  }

  ClassMembership copyWith({
    String? classId,
    String? uid,
    ClassRole? roleInClass,
    MembershipStatus? status,
    String? studentHandle,
    DateTime? joinedAt,
    String? addedBy,
    String? inviteId,
    String? teacherNotes,
    double? finalGrade,
  }) {
    return ClassMembership(
      classId: classId ?? this.classId,
      uid: uid ?? this.uid,
      roleInClass: roleInClass ?? this.roleInClass,
      status: status ?? this.status,
      studentHandle: studentHandle ?? this.studentHandle,
      joinedAt: joinedAt ?? this.joinedAt,
      addedBy: addedBy ?? this.addedBy,
      inviteId: inviteId ?? this.inviteId,
      teacherNotes: teacherNotes ?? this.teacherNotes,
      finalGrade: finalGrade ?? this.finalGrade,
    );
  }

  bool get isActive => status == MembershipStatus.active;
  bool get isPending => status == MembershipStatus.pending;
  bool get isInvited => status == MembershipStatus.invited;
}

/// Enrollment record for student's "My Classes" view
/// 
/// Stored at: users/{uid}/enrollments/{classId}
/// This is a reverse index for efficient student-side queries
class ClassEnrollment {
  final String classId;
  final String teacherId;
  final ClassRole roleInClass;
  final MembershipStatus status;
  final DateTime joinedAt;
  
  /// Snapshot of class name (for quick display without fetching class doc)
  final String classNameSnapshot;
  
  /// Snapshot of grade (for filtering)
  final int? gradeSnapshot;
  
  /// Snapshot of subject
  final String? subjectSnapshot;

  const ClassEnrollment({
    required this.classId,
    required this.teacherId,
    required this.roleInClass,
    required this.status,
    required this.joinedAt,
    required this.classNameSnapshot,
    this.gradeSnapshot,
    this.subjectSnapshot,
  });

  factory ClassEnrollment.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ClassEnrollment.fromMap(data, doc.id);
  }

  factory ClassEnrollment.fromMap(Map<String, dynamic> data, String classId) {
    return ClassEnrollment(
      classId: classId,
      teacherId: data['teacherId'] as String? ?? '',
      roleInClass: ClassRole.fromString(data['roleInClass'] as String?),
      status: MembershipStatus.fromString(data['status'] as String?),
      joinedAt: (data['joinedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      classNameSnapshot: data['classNameSnapshot'] as String? ?? '',
      gradeSnapshot: data['gradeSnapshot'] as int?,
      subjectSnapshot: data['subjectSnapshot'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'teacherId': teacherId,
      'roleInClass': roleInClass.value,
      'status': status.value,
      'joinedAt': Timestamp.fromDate(joinedAt),
      'classNameSnapshot': classNameSnapshot,
      if (gradeSnapshot != null) 'gradeSnapshot': gradeSnapshot,
      if (subjectSnapshot != null) 'subjectSnapshot': subjectSnapshot,
    };
  }
}
