// lib/models/education/class_invite.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Status of a class invite
enum InviteStatus {
  /// Invite is pending (not yet claimed)
  pending('pending'),
  
  /// Invite has been claimed/used
  claimed('claimed'),
  
  /// Invite has expired
  expired('expired'),
  
  /// Invite was cancelled by teacher
  cancelled('cancelled');

  final String value;
  const InviteStatus(this.value);

  static InviteStatus fromString(String? value) {
    switch (value) {
      case 'claimed':
        return InviteStatus.claimed;
      case 'expired':
        return InviteStatus.expired;
      case 'cancelled':
        return InviteStatus.cancelled;
      case 'pending':
      default:
        return InviteStatus.pending;
    }
  }
}

/// Class invite model for email-based invitations
/// 
/// Stored at: classInvites/{inviteId}
/// 
/// Used when teacher invites students by email
class ClassInvite {
  final String id;
  final String classId;
  final String className;
  
  /// Email of the invited person
  final String email;
  
  /// Status of the invite
  final InviteStatus status;
  
  /// Teacher who created the invite
  final String createdBy;
  
  /// When the invite expires (null = never)
  final DateTime? expiresAt;
  
  final DateTime createdAt;
  
  /// When the invite was claimed
  final DateTime? claimedAt;
  
  /// UID of the user who claimed the invite
  final String? claimedBy;

  const ClassInvite({
    required this.id,
    required this.classId,
    required this.className,
    required this.email,
    required this.status,
    required this.createdBy,
    this.expiresAt,
    required this.createdAt,
    this.claimedAt,
    this.claimedBy,
  });

  factory ClassInvite.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ClassInvite.fromMap(data, doc.id);
  }

  factory ClassInvite.fromMap(Map<String, dynamic> data, String docId) {
    return ClassInvite(
      id: docId,
      classId: data['classId'] as String? ?? '',
      className: data['className'] as String? ?? '',
      email: data['email'] as String? ?? '',
      status: InviteStatus.fromString(data['status'] as String?),
      createdBy: data['createdBy'] as String? ?? '',
      expiresAt: (data['expiresAt'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      claimedAt: (data['claimedAt'] as Timestamp?)?.toDate(),
      claimedBy: data['claimedBy'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'classId': classId,
      'className': className,
      'email': email,
      'status': status.value,
      'createdBy': createdBy,
      if (expiresAt != null) 'expiresAt': Timestamp.fromDate(expiresAt!),
      'createdAt': Timestamp.fromDate(createdAt),
      if (claimedAt != null) 'claimedAt': Timestamp.fromDate(claimedAt!),
      if (claimedBy != null) 'claimedBy': claimedBy,
    };
  }

  bool get isExpired {
    if (status == InviteStatus.expired) return true;
    if (expiresAt != null && DateTime.now().isAfter(expiresAt!)) return true;
    return false;
  }

  bool get isPending => status == InviteStatus.pending && !isExpired;

  bool get canBeClaimed => isPending;
}

/// User's pending invites view
/// 
/// When a user logs in, we check if they have pending invites
/// and show a banner/notification
class PendingInvite {
  final String inviteId;
  final String classId;
  final String className;
  final String teacherName;
  final DateTime createdAt;

  const PendingInvite({
    required this.inviteId,
    required this.classId,
    required this.className,
    required this.teacherName,
    required this.createdAt,
  });
}
