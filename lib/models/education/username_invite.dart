// lib/models/education/username_invite.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Status of a username-based invite
enum UsernameInviteStatus {
  /// Invite is pending (not yet accepted/declined)
  pending('pending'),
  
  /// Invite has been accepted
  accepted('accepted'),
  
  /// Invite has been declined by the user
  declined('declined'),
  
  /// Invite was cancelled by teacher
  cancelled('cancelled');

  final String value;
  const UsernameInviteStatus(this.value);

  static UsernameInviteStatus fromString(String? value) {
    switch (value) {
      case 'accepted':
        return UsernameInviteStatus.accepted;
      case 'declined':
        return UsernameInviteStatus.declined;
      case 'cancelled':
        return UsernameInviteStatus.cancelled;
      case 'pending':
      default:
        return UsernameInviteStatus.pending;
    }
  }
}

/// Username-based invite model for inviting existing users to a class
/// 
/// Stored at: usernameInvites/{inviteId}
/// 
/// Used when teacher invites students who already have an account by their username
class UsernameInvite {
  final String id;
  final String classId;
  final String className;
  
  /// UID of the invited user
  final String invitedUserId;
  
  /// Username of the invited user (for display)
  final String invitedUsername;
  
  /// Display name of the invited user (for display)
  final String? invitedUserDisplayName;
  
  /// Status of the invite
  final UsernameInviteStatus status;
  
  /// Teacher who created the invite
  final String createdBy;
  
  /// Teacher's display name (for display to student)
  final String? teacherDisplayName;
  
  final DateTime createdAt;
  
  /// When the invite was responded to
  final DateTime? respondedAt;

  const UsernameInvite({
    required this.id,
    required this.classId,
    required this.className,
    required this.invitedUserId,
    required this.invitedUsername,
    this.invitedUserDisplayName,
    required this.status,
    required this.createdBy,
    this.teacherDisplayName,
    required this.createdAt,
    this.respondedAt,
  });

  factory UsernameInvite.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return UsernameInvite.fromMap(data, doc.id);
  }

  factory UsernameInvite.fromMap(Map<String, dynamic> data, String docId) {
    return UsernameInvite(
      id: docId,
      classId: data['classId'] as String? ?? '',
      className: data['className'] as String? ?? '',
      invitedUserId: data['invitedUserId'] as String? ?? '',
      invitedUsername: data['invitedUsername'] as String? ?? '',
      invitedUserDisplayName: data['invitedUserDisplayName'] as String?,
      status: UsernameInviteStatus.fromString(data['status'] as String?),
      createdBy: data['createdBy'] as String? ?? '',
      teacherDisplayName: data['teacherDisplayName'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      respondedAt: (data['respondedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'classId': classId,
      'className': className,
      'invitedUserId': invitedUserId,
      'invitedUsername': invitedUsername,
      if (invitedUserDisplayName != null) 'invitedUserDisplayName': invitedUserDisplayName,
      'status': status.value,
      'createdBy': createdBy,
      if (teacherDisplayName != null) 'teacherDisplayName': teacherDisplayName,
      'createdAt': Timestamp.fromDate(createdAt),
      if (respondedAt != null) 'respondedAt': Timestamp.fromDate(respondedAt!),
    };
  }

  bool get isPending => status == UsernameInviteStatus.pending;
  
  bool get canRespond => status == UsernameInviteStatus.pending;
  
  UsernameInvite copyWith({
    String? id,
    String? classId,
    String? className,
    String? invitedUserId,
    String? invitedUsername,
    String? invitedUserDisplayName,
    UsernameInviteStatus? status,
    String? createdBy,
    String? teacherDisplayName,
    DateTime? createdAt,
    DateTime? respondedAt,
  }) {
    return UsernameInvite(
      id: id ?? this.id,
      classId: classId ?? this.classId,
      className: className ?? this.className,
      invitedUserId: invitedUserId ?? this.invitedUserId,
      invitedUsername: invitedUsername ?? this.invitedUsername,
      invitedUserDisplayName: invitedUserDisplayName ?? this.invitedUserDisplayName,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      teacherDisplayName: teacherDisplayName ?? this.teacherDisplayName,
      createdAt: createdAt ?? this.createdAt,
      respondedAt: respondedAt ?? this.respondedAt,
    );
  }
}
