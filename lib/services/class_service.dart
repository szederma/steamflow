// lib/services/class_service.dart
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import '../models/education/education_models.dart';

/// Service for managing classes, memberships, and class codes
class ClassService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Collection references
  CollectionReference<Map<String, dynamic>> get _classesRef =>
      _db.collection('classes');
  CollectionReference<Map<String, dynamic>> get _classCodesRef =>
      _db.collection('classCodes');
  CollectionReference<Map<String, dynamic>> get _invitesRef =>
      _db.collection('classInvites');
  CollectionReference<Map<String, dynamic>> get _usernameInvitesRef =>
      _db.collection('usernameInvites');
  CollectionReference<Map<String, dynamic>> get _createdAccountsRef =>
      _db.collection('createdStudentAccounts');

  // ============================================================================
  // CLASS CRUD OPERATIONS
  // ============================================================================

  /// Create a new class
  Future<ClassModel> createClass({
    required String teacherId,
    required String name,
    int? grade,
    GradeBand? gradeBand,
    String? subject,
    String? description,
    String? schoolName,
    String? academicYear,
    DifficultyPreference difficultyPreference = DifficultyPreference.normal,
    PacePreference pacePreference = PacePreference.normal,
    bool requiresApproval = false,
    bool allowSelfLeave = true,
  }) async {
    try {
      debugPrint(
          'ClassService.createClass: Creating class "$name" for teacher $teacherId');

      // Generate unique class code
      final classCode = await _generateUniqueClassCode();
      debugPrint('ClassService.createClass: Generated code $classCode');

      // Determine grade band
      final effectiveGradeBand = gradeBand ??
          (grade != null ? GradeBand.fromGrade(grade) : GradeBand.g35);

      // Create a new document reference (so we know the ID before writing)
      final docRef = _classesRef.doc();

      final classData = ClassModel(
        id: docRef.id,
        teacherId: teacherId,
        name: name,
        grade: grade,
        gradeBand: effectiveGradeBand,
        subject: subject,
        classCode: classCode,
        classCodeActive: true,
        difficultyPreference: difficultyPreference,
        pacePreference: pacePreference,
        requiresApproval: requiresApproval,
        allowSelfLeave: allowSelfLeave,
        description: description,
        schoolName: schoolName,
        academicYear: academicYear,
        createdAt: DateTime.now(),
        studentCount: 0,
      );

      // Use batch write for atomicity
      final batch = _db.batch();

      // Create class document
      batch.set(docRef, classData.toMap());

      // Reserve the class code
      batch.set(_classCodesRef.doc(classCode), {
        'classId': docRef.id,
        'teacherId': teacherId,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Commit the batch
      await batch.commit();

      debugPrint(
          'ClassService.createClass: Successfully created class ${docRef.id} with code $classCode');

      return classData;
    } catch (e) {
      debugPrint('ClassService.createClass: Error - $e');
      rethrow;
    }
  }

  /// Generate a unique class code (6 characters, alphanumeric)
  Future<String> _generateUniqueClassCode() async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // Omit confusing chars
    final random = Random.secure();

    for (int attempt = 0; attempt < 10; attempt++) {
      final code =
          List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();

      // Check if code exists
      final existing = await _classCodesRef.doc(code).get();
      if (!existing.exists) {
        return code;
      }
    }

    throw Exception('Failed to generate unique class code after 10 attempts');
  }

  /// Get a class by ID
  Future<ClassModel?> getClass(String classId) async {
    try {
      debugPrint('ClassService.getClass: Fetching class $classId');
      final doc = await _classesRef.doc(classId).get();
      if (!doc.exists) {
        debugPrint('ClassService.getClass: Class $classId does not exist');
        return null;
      }
      final classModel = ClassModel.fromFirestore(doc);
      debugPrint('ClassService.getClass: Got class "${classModel.name}"');
      return classModel;
    } catch (e) {
      debugPrint('ClassService.getClass: Error - $e');
      rethrow; // Rethrow to let caller handle
    }
  }

  /// Get all classes for a teacher (non-archived only)
  /// Uses client-side filtering to avoid composite index requirement
  Stream<List<ClassModel>> getTeacherClasses(String teacherId) {
    debugPrint('ClassService.getTeacherClasses: Fetching classes for teacher $teacherId');
    return _classesRef
        .where('teacherId', isEqualTo: teacherId)
        .snapshots()
        .map((snapshot) {
          debugPrint('ClassService.getTeacherClasses: Received snapshot with ${snapshot.docs.length} documents');
          final allClasses = snapshot.docs
              .map((doc) {
                debugPrint('ClassService.getTeacherClasses: Processing doc ${doc.id}');
                return ClassModel.fromFirestore(doc);
              })
              .toList();
          // Sort by createdAt descending on client side
          allClasses.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          // Filter out archived classes on client side
          final activeClasses = allClasses.where((c) => !c.archived).toList();
          debugPrint('ClassService.getTeacherClasses: Got ${allClasses.length} total, ${activeClasses.length} active classes');
          return activeClasses;
        });
  }

  /// Get all classes for a teacher (including archived)
  Stream<List<ClassModel>> getAllTeacherClasses(String teacherId) {
    debugPrint('ClassService.getAllTeacherClasses: Fetching ALL classes for teacher $teacherId');
    return _classesRef
        .where('teacherId', isEqualTo: teacherId)
        .snapshots()
        .map((snapshot) {
          final classes = snapshot.docs
              .map((doc) => ClassModel.fromFirestore(doc))
              .toList();
          // Sort by createdAt descending on client side
          classes.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          debugPrint('ClassService.getAllTeacherClasses: Got ${classes.length} classes');
          return classes;
        });
  }

  /// Get all classes a student is enrolled in
  Future<List<ClassModel>> getStudentEnrolledClasses(String studentUid) async {
    try {
      debugPrint('ClassService.getStudentEnrolledClasses: Fetching classes for student $studentUid');
      
      // Get the student's enrollments from their user document
      final enrollmentsSnapshot = await _db
          .collection('users')
          .doc(studentUid)
          .collection('enrollments')
          .get();
      
      final classes = <ClassModel>[];
      
      for (final enrollmentDoc in enrollmentsSnapshot.docs) {
        final classId = enrollmentDoc.id;
        final classModel = await getClass(classId);
        if (classModel != null && !classModel.archived) {
          classes.add(classModel);
        }
      }
      
      // Sort by name
      classes.sort((a, b) => a.name.compareTo(b.name));
      
      debugPrint('ClassService.getStudentEnrolledClasses: Got ${classes.length} classes');
      return classes;
    } catch (e) {
      debugPrint('ClassService.getStudentEnrolledClasses: Error - $e');
      return [];
    }
  }

  /// Update class settings
  Future<void> updateClass(String classId, Map<String, dynamic> updates) async {
    try {
      updates['updatedAt'] = FieldValue.serverTimestamp();
      await _classesRef.doc(classId).update(updates);
      debugPrint('ClassService: Updated class $classId');
    } catch (e) {
      debugPrint('ClassService.updateClass: Error - $e');
      rethrow;
    }
  }

  /// Archive a class (soft delete)
  Future<void> archiveClass(String classId) async {
    await updateClass(classId, {'archived': true});
  }

  /// Unarchive a class
  Future<void> unarchiveClass(String classId) async {
    await updateClass(classId, {'archived': false});
  }

  /// Delete a class permanently
  /// This removes the class, all memberships, assignments, and the class code
  Future<void> deleteClass(String classId) async {
    try {
      debugPrint('ClassService.deleteClass: Deleting class $classId');

      // Get the class to find the class code
      final classDoc = await _classesRef.doc(classId).get();
      if (!classDoc.exists) {
        throw Exception('Class not found');
      }

      final classData = classDoc.data()!;
      final classCode = classData['classCode'] as String?;

      // Get all members to remove their enrollments
      final membersSnapshot =
          await _classesRef.doc(classId).collection('members').get();

      // Get all assignments to delete
      final assignmentsSnapshot =
          await _classesRef.doc(classId).collection('assignments').get();

      // BATCH 1: Delete all subcollection documents first
      // (class document must exist for security rules that check teacherId)
      final batch1 = _db.batch();

      // Delete all member documents
      for (final memberDoc in membersSnapshot.docs) {
        batch1.delete(memberDoc.reference);

        // Also delete the user's enrollment document
        batch1.delete(_db
            .collection('users')
            .doc(memberDoc.id)
            .collection('enrollments')
            .doc(classId));
      }

      // Delete all assignment documents
      for (final assignmentDoc in assignmentsSnapshot.docs) {
        batch1.delete(assignmentDoc.reference);
      }

      await batch1.commit();
      debugPrint('ClassService.deleteClass: Deleted subcollection documents');

      // BATCH 2: Delete the class document and class code
      final batch2 = _db.batch();
      
      // Delete class code reservation
      if (classCode != null) {
        batch2.delete(_classCodesRef.doc(classCode));
      }

      // Delete the class document itself
      batch2.delete(_classesRef.doc(classId));

      await batch2.commit();

      debugPrint(
          'ClassService.deleteClass: Successfully deleted class $classId');
    } catch (e) {
      debugPrint('ClassService.deleteClass: Error - $e');
      rethrow;
    }
  }

  /// Rotate class code (invalidate old, create new)
  Future<String> rotateClassCode(String classId, String teacherId) async {
    try {
      // Get current class to find old code
      final classDoc = await _classesRef.doc(classId).get();
      if (!classDoc.exists) {
        throw Exception('Class not found');
      }

      final classData = classDoc.data()!;
      final oldCode = classData['classCode'] as String?;

      // Generate new code
      final newCode = await _generateUniqueClassCode();

      // Use batch for atomic operation
      final batch = _db.batch();

      // Delete old code reservation
      if (oldCode != null) {
        batch.delete(_classCodesRef.doc(oldCode));
      }

      // Create new code reservation
      batch.set(_classCodesRef.doc(newCode), {
        'classId': classId,
        'teacherId': teacherId,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Update class with new code
      batch.update(_classesRef.doc(classId), {
        'classCode': newCode,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();

      debugPrint('ClassService: Rotated class code from $oldCode to $newCode');
      return newCode;
    } catch (e) {
      debugPrint('ClassService.rotateClassCode: Error - $e');
      rethrow;
    }
  }

  /// Toggle class code active status
  Future<void> setClassCodeActive(String classId, bool active) async {
    await updateClass(classId, {'classCodeActive': active});
  }

  // ============================================================================
  // CLASS CODE VALIDATION & JOINING
  // ============================================================================

  /// Validate a class code and get class info
  Future<ClassModel?> validateClassCode(String code) async {
    try {
      debugPrint('ClassService.validateClassCode: Validating code "$code"');
      final normalizedCode = code.toUpperCase().trim();

      debugPrint('ClassService.validateClassCode: Looking up code document...');
      final codeDoc = await _classCodesRef.doc(normalizedCode).get();

      if (!codeDoc.exists) {
        debugPrint(
            'ClassService.validateClassCode: Code "$normalizedCode" not found in classCodes collection');
        return null;
      }

      debugPrint(
          'ClassService.validateClassCode: Found code document: ${codeDoc.data()}');

      final classId = codeDoc.data()?['classId'] as String?;
      if (classId == null) {
        debugPrint(
            'ClassService.validateClassCode: No classId field in code document');
        return null;
      }

      debugPrint(
          'ClassService.validateClassCode: Code maps to class $classId, fetching class...');

      ClassModel? classModel;
      try {
        classModel = await getClass(classId);
      } catch (e) {
        debugPrint('ClassService.validateClassCode: Error fetching class - $e');
        return null;
      }

      if (classModel == null) {
        debugPrint('ClassService.validateClassCode: Class $classId not found');
        return null;
      }

      // Check if code is active
      if (!classModel.classCodeActive) {
        debugPrint(
            'ClassService.validateClassCode: Code is disabled for this class');
        return null;
      }

      debugPrint(
          'ClassService.validateClassCode: Valid code for class "${classModel.name}"');
      return classModel;
    } catch (e) {
      debugPrint('ClassService.validateClassCode: Unexpected error - $e');
      return null;
    }
  }

  /// Join a class using a class code
  Future<ClassMembership> joinClassByCode({
    required String code,
    required String uid,
    String? studentHandle,
  }) async {
    try {
      debugPrint(
          'ClassService.joinClassByCode: User $uid joining with code "$code"');

      // Step 1: Validate code
      debugPrint('ClassService.joinClassByCode: Step 1 - Validating code...');
      final classModel = await validateClassCode(code);
      if (classModel == null) {
        debugPrint('ClassService.joinClassByCode: Code validation failed');
        throw Exception('Invalid or inactive class code');
      }
      debugPrint(
          'ClassService.joinClassByCode: Code valid for class ${classModel.id} (${classModel.name})');

      // Step 2: Check if already a member
      debugPrint(
          'ClassService.joinClassByCode: Step 2 - Checking existing membership...');
      try {
        final existingMembership = await getMembership(classModel.id, uid);
        if (existingMembership != null &&
            existingMembership.status != MembershipStatus.removed) {
          debugPrint(
              'ClassService.joinClassByCode: User is already a member with status ${existingMembership.status}');
          throw Exception('Already a member of this class');
        }
        debugPrint(
            'ClassService.joinClassByCode: User is not already a member');
      } catch (e) {
        if (e.toString().contains('Already a member')) {
          rethrow;
        }
        // If getMembership fails due to permissions, user is not a member (document doesn't exist)
        debugPrint(
            'ClassService.joinClassByCode: getMembership error (likely not a member): $e');
      }

      // Step 3: Determine initial status
      final initialStatus = classModel.requiresApproval
          ? MembershipStatus.pending
          : MembershipStatus.active;
      debugPrint(
          'ClassService.joinClassByCode: Step 3 - Initial status will be $initialStatus');

      // Step 4: Create membership
      debugPrint(
          'ClassService.joinClassByCode: Step 4 - Creating membership documents...');
      final membership = ClassMembership(
        classId: classModel.id,
        uid: uid,
        roleInClass: ClassRole.student,
        status: initialStatus,
        studentHandle: studentHandle,
        joinedAt: DateTime.now(),
      );

      // Use batch for atomic operation
      final batch = _db.batch();

      // Add membership to class
      batch.set(
        _classesRef.doc(classModel.id).collection('members').doc(uid),
        membership.toMap(),
      );

      // Add enrollment to user (reverse index)
      batch.set(
        _db
            .collection('users')
            .doc(uid)
            .collection('enrollments')
            .doc(classModel.id),
        ClassEnrollment(
          classId: classModel.id,
          teacherId: classModel.teacherId,
          roleInClass: ClassRole.student,
          status: initialStatus,
          joinedAt: DateTime.now(),
          classNameSnapshot: classModel.name,
          gradeSnapshot: classModel.grade,
          subjectSnapshot: classModel.subject,
        ).toMap(),
      );

      // Increment student count (only if active)
      if (initialStatus == MembershipStatus.active) {
        batch.update(_classesRef.doc(classModel.id), {
          'studentCount': FieldValue.increment(1),
        });
      }

      await batch.commit();

      debugPrint(
          'ClassService.joinClassByCode: SUCCESS - User $uid joined class ${classModel.id}');
      return membership;
    } catch (e) {
      debugPrint('ClassService.joinClassByCode: FAILED - $e');
      rethrow;
    }
  }

  // ============================================================================
  // MEMBERSHIP MANAGEMENT
  // ============================================================================

  /// Get membership for a user in a class
  Future<ClassMembership?> getMembership(String classId, String uid) async {
    try {
      final doc =
          await _classesRef.doc(classId).collection('members').doc(uid).get();

      if (!doc.exists) return null;
      return ClassMembership.fromFirestore(doc, classId);
    } catch (e) {
      debugPrint('ClassService.getMembership: Error - $e');
      return null;
    }
  }

  /// Get all members of a class
  Stream<List<ClassMembership>> getClassMembers(String classId) {
    return _classesRef
        .doc(classId)
        .collection('members')
        .where('status', isEqualTo: MembershipStatus.active.value)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ClassMembership.fromFirestore(doc, classId))
            .toList());
  }

  /// Get all members including pending/invited
  Stream<List<ClassMembership>> getAllClassMembers(String classId) {
    return _classesRef.doc(classId).collection('members').snapshots().map(
        (snapshot) => snapshot.docs
            .map((doc) => ClassMembership.fromFirestore(doc, classId))
            .toList());
  }

  /// Get all enrollments for a user
  Stream<List<ClassEnrollment>> getUserEnrollments(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('enrollments')
        .where('status', isEqualTo: MembershipStatus.active.value)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ClassEnrollment.fromFirestore(doc))
            .toList());
  }

  /// Add a member to a class (teacher action)
  Future<ClassMembership> addMember({
    required String classId,
    required String uid,
    required String addedBy,
    ClassRole role = ClassRole.student,
    String? studentHandle,
  }) async {
    try {
      final classModel = await getClass(classId);
      if (classModel == null) {
        throw Exception('Class not found');
      }

      final membership = ClassMembership(
        classId: classId,
        uid: uid,
        roleInClass: role,
        status: MembershipStatus.active,
        studentHandle: studentHandle,
        joinedAt: DateTime.now(),
        addedBy: addedBy,
      );

      final batch = _db.batch();

      batch.set(
        _classesRef.doc(classId).collection('members').doc(uid),
        membership.toMap(),
      );

      batch.set(
        _db.collection('users').doc(uid).collection('enrollments').doc(classId),
        ClassEnrollment(
          classId: classId,
          teacherId: classModel.teacherId,
          roleInClass: role,
          status: MembershipStatus.active,
          joinedAt: DateTime.now(),
          classNameSnapshot: classModel.name,
          gradeSnapshot: classModel.grade,
          subjectSnapshot: classModel.subject,
        ).toMap(),
      );

      batch.update(_classesRef.doc(classId), {
        'studentCount': FieldValue.increment(1),
      });

      await batch.commit();

      return membership;
    } catch (e) {
      debugPrint('ClassService.addMember: Error - $e');
      rethrow;
    }
  }

  /// Remove a member from a class (or leave)
  Future<void> removeMember({
    required String classId,
    required String uid,
    bool permanent = false,
  }) async {
    try {
      final batch = _db.batch();

      if (permanent) {
        // Hard delete
        batch.delete(_classesRef.doc(classId).collection('members').doc(uid));
        batch.delete(_db
            .collection('users')
            .doc(uid)
            .collection('enrollments')
            .doc(classId));
      } else {
        // Soft delete (mark as removed)
        batch.update(_classesRef.doc(classId).collection('members').doc(uid), {
          'status': MembershipStatus.removed.value,
        });
        batch.update(
            _db
                .collection('users')
                .doc(uid)
                .collection('enrollments')
                .doc(classId),
            {
              'status': MembershipStatus.removed.value,
            });
      }

      batch.update(_classesRef.doc(classId), {
        'studentCount': FieldValue.increment(-1),
      });

      await batch.commit();

      debugPrint('ClassService: Removed user $uid from class $classId');
    } catch (e) {
      debugPrint('ClassService.removeMember: Error - $e');
      rethrow;
    }
  }

  /// Approve a pending membership
  Future<void> approveMembership(String classId, String uid) async {
    try {
      final batch = _db.batch();

      batch.update(_classesRef.doc(classId).collection('members').doc(uid), {
        'status': MembershipStatus.active.value,
      });

      batch.update(
          _db
              .collection('users')
              .doc(uid)
              .collection('enrollments')
              .doc(classId),
          {
            'status': MembershipStatus.active.value,
          });

      batch.update(_classesRef.doc(classId), {
        'studentCount': FieldValue.increment(1),
      });

      await batch.commit();
    } catch (e) {
      debugPrint('ClassService.approveMembership: Error - $e');
      rethrow;
    }
  }

  /// Update membership (teacher notes, final grade, etc.)
  Future<void> updateMembership(
    String classId,
    String uid,
    Map<String, dynamic> updates,
  ) async {
    try {
      await _classesRef
          .doc(classId)
          .collection('members')
          .doc(uid)
          .update(updates);
    } catch (e) {
      debugPrint('ClassService.updateMembership: Error - $e');
      rethrow;
    }
  }

  /// Update studentHandle (display name) across all class memberships for a user
  /// Call this when a user updates their profile name
  Future<void> updateStudentHandleInAllClasses({
    required String uid,
    required String newDisplayName,
  }) async {
    try {
      // Get all enrollments for this user
      final enrollmentsSnapshot = await _db
          .collection('users')
          .doc(uid)
          .collection('enrollments')
          .get();

      if (enrollmentsSnapshot.docs.isEmpty) {
        debugPrint('ClassService.updateStudentHandleInAllClasses: No enrollments found');
        return;
      }

      // Update studentHandle in each class membership
      final batch = _db.batch();
      for (final enrollment in enrollmentsSnapshot.docs) {
        final classId = enrollment.id;
        batch.update(
          _classesRef.doc(classId).collection('members').doc(uid),
          {'studentHandle': newDisplayName},
        );
      }

      await batch.commit();
      debugPrint('ClassService.updateStudentHandleInAllClasses: Updated ${enrollmentsSnapshot.docs.length} memberships');
    } catch (e) {
      debugPrint('ClassService.updateStudentHandleInAllClasses: Error - $e');
      // Don't rethrow - this is not critical for registration flow
    }
  }

  // ============================================================================
  // EMAIL INVITATIONS
  // ============================================================================

  /// Create an email invitation
  Future<ClassInvite> createInvite({
    required String classId,
    required String email,
    required String createdBy,
    Duration? expiresIn,
  }) async {
    try {
      final classModel = await getClass(classId);
      if (classModel == null) {
        throw Exception('Class not found');
      }

      final normalizedEmail = email.trim().toLowerCase();

      // Check for existing pending invite
      final existingInvites = await _invitesRef
          .where('classId', isEqualTo: classId)
          .where('email', isEqualTo: normalizedEmail)
          .where('status', isEqualTo: InviteStatus.pending.value)
          .get();

      if (existingInvites.docs.isNotEmpty) {
        throw Exception('An invitation is already pending for this email');
      }

      final invite = ClassInvite(
        id: '', // Will be set by Firestore
        classId: classId,
        className: classModel.name,
        email: normalizedEmail,
        status: InviteStatus.pending,
        createdBy: createdBy,
        expiresAt: expiresIn != null
            ? DateTime.now().add(expiresIn)
            : DateTime.now().add(const Duration(days: 7)),
        createdAt: DateTime.now(),
      );

      final docRef = await _invitesRef.add(invite.toMap());

      debugPrint(
          'ClassService: Created invite ${docRef.id} for $normalizedEmail');

      return ClassInvite(
        id: docRef.id,
        classId: invite.classId,
        className: invite.className,
        email: invite.email,
        status: invite.status,
        createdBy: invite.createdBy,
        expiresAt: invite.expiresAt,
        createdAt: invite.createdAt,
      );
    } catch (e) {
      debugPrint('ClassService.createInvite: Error - $e');
      rethrow;
    }
  }

  /// Get pending invites for an email
  Future<List<ClassInvite>> getPendingInvites(String email) async {
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final now = DateTime.now();

      final snapshot = await _invitesRef
          .where('email', isEqualTo: normalizedEmail)
          .where('status', isEqualTo: InviteStatus.pending.value)
          .get();

      return snapshot.docs
          .map((doc) => ClassInvite.fromFirestore(doc))
          .where((invite) =>
              invite.expiresAt == null || invite.expiresAt!.isAfter(now))
          .toList();
    } catch (e) {
      debugPrint('ClassService.getPendingInvites: Error - $e');
      return [];
    }
  }

  /// Claim an invite (join class via invitation)
  Future<ClassMembership> claimInvite({
    required String inviteId,
    required String uid,
    String? studentHandle,
  }) async {
    try {
      final inviteDoc = await _invitesRef.doc(inviteId).get();
      if (!inviteDoc.exists) {
        throw Exception('Invite not found');
      }

      final invite = ClassInvite.fromFirestore(inviteDoc);

      if (!invite.canBeClaimed) {
        throw Exception('Invite is no longer valid');
      }

      // Join the class
      final membership = await joinClassByCode(
        code: '', // Not using code
        uid: uid,
        studentHandle: studentHandle,
      ).catchError((_) async {
        // Direct add since we're claiming an invite
        final classModel = await getClass(invite.classId);
        if (classModel == null) {
          throw Exception('Class not found');
        }

        return addMember(
          classId: invite.classId,
          uid: uid,
          addedBy: invite.createdBy,
          studentHandle: studentHandle,
        );
      });

      // Mark invite as claimed
      await _invitesRef.doc(inviteId).update({
        'status': InviteStatus.claimed.value,
        'claimedAt': FieldValue.serverTimestamp(),
        'claimedBy': uid,
      });

      // Update membership with invite reference
      await updateMembership(invite.classId, uid, {'inviteId': inviteId});

      return membership;
    } catch (e) {
      debugPrint('ClassService.claimInvite: Error - $e');
      rethrow;
    }
  }

  /// Cancel an invite
  Future<void> cancelInvite(String inviteId) async {
    try {
      await _invitesRef.doc(inviteId).update({
        'status': InviteStatus.cancelled.value,
      });
    } catch (e) {
      debugPrint('ClassService.cancelInvite: Error - $e');
      rethrow;
    }
  }

  /// Get invites for a class
  Stream<List<ClassInvite>> getClassInvites(String classId) {
    return _invitesRef
        .where('classId', isEqualTo: classId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ClassInvite.fromFirestore(doc))
            .toList());
  }

  // ============================================================================
  // TEACHER-CREATED STUDENT ACCOUNTS
  // ============================================================================

  /// Create a student account with username/password (teacher action)
  /// Returns map with username and temporaryPassword
  Future<Map<String, String>> createStudentAccount({
    required String classId,
    required String username,
    String? displayName,
  }) async {
    try {
      // This should call a Cloud Function for security
      // For now, we'll create the account directly

      // Generate temporary password
      final tempPassword = _generateTemporaryPassword();

      // The actual account creation should happen via Cloud Function
      // This is a placeholder that stores the intent
      final accountDoc = await _db.collection('pendingStudentAccounts').add({
        'classId': classId,
        'username': username,
        'displayName': displayName,
        'temporaryPassword': tempPassword,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      debugPrint('ClassService: Created pending student account $username');

      return {
        'username': username,
        'temporaryPassword': tempPassword,
        'accountId': accountDoc.id,
      };
    } catch (e) {
      debugPrint('ClassService.createStudentAccount: Error - $e');
      rethrow;
    }
  }

  /// Generate a temporary password
  String _generateTemporaryPassword({int length = 8}) {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    final random = DateTime.now().millisecondsSinceEpoch;
    final buffer = StringBuffer();

    for (int i = 0; i < length; i++) {
      final index = (random * (i + 1) * 7) % chars.length;
      buffer.write(chars[index.abs()]);
    }

    return buffer.toString();
  }

  /// Invite a student by email
  Future<void> inviteStudentByEmail({
    required String classId,
    required String email,
    String? createdBy,
  }) async {
    try {
      // Get class to find teacher ID if createdBy not provided
      final classModel = await getClass(classId);
      if (classModel == null) {
        throw Exception('Class not found');
      }

      // Create an invite
      await createInvite(
        classId: classId,
        email: email.trim().toLowerCase(),
        createdBy: createdBy ?? classModel.teacherId,
      );

      // In production, this would also trigger an email notification
      // via Cloud Function

      debugPrint('ClassService: Sent invite to $email for class $classId');
    } catch (e) {
      debugPrint('ClassService.inviteStudentByEmail: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // USERNAME-BASED INVITATIONS (For existing users)
  // ============================================================================

  /// Search for a user by username
  /// Returns user profile if found, null otherwise
  Future<UserProfile?> searchUserByUsername(String username) async {
    try {
      final normalizedUsername = username.trim().toLowerCase();

      // First check the usernames collection for the UID
      final usernameDoc =
          await _db.collection('usernames').doc(normalizedUsername).get();
      if (!usernameDoc.exists) {
        debugPrint(
            'ClassService.searchUserByUsername: Username "$normalizedUsername" not found');
        return null;
      }

      final ownerUid = usernameDoc.data()?['ownerUid'] as String?;
      if (ownerUid == null) {
        return null;
      }

      // Get the user profile
      final userDoc = await _db.collection('users').doc(ownerUid).get();
      if (!userDoc.exists) {
        return null;
      }

      return UserProfile.fromFirestore(userDoc);
    } catch (e) {
      debugPrint('ClassService.searchUserByUsername: Error - $e');
      return null;
    }
  }

  /// Send a username-based invitation to an existing user
  Future<UsernameInvite> sendUsernameInvitation({
    required String classId,
    required String invitedUserId,
    required String invitedUsername,
    String? invitedUserDisplayName,
    required String createdBy,
    String? teacherDisplayName,
  }) async {
    try {
      final classModel = await getClass(classId);
      if (classModel == null) {
        throw Exception('Class not found');
      }

      // Check if user is already a member
      final existingMembership = await getMembership(classId, invitedUserId);
      if (existingMembership != null &&
          existingMembership.status != MembershipStatus.removed) {
        throw Exception('User is already a member of this class');
      }

      // Check for existing pending invite
      final existingInvites = await _usernameInvitesRef
          .where('classId', isEqualTo: classId)
          .where('invitedUserId', isEqualTo: invitedUserId)
          .where('status', isEqualTo: UsernameInviteStatus.pending.value)
          .get();

      if (existingInvites.docs.isNotEmpty) {
        throw Exception('An invitation is already pending for this user');
      }

      final invite = UsernameInvite(
        id: '', // Will be set by Firestore
        classId: classId,
        className: classModel.name,
        invitedUserId: invitedUserId,
        invitedUsername: invitedUsername,
        invitedUserDisplayName: invitedUserDisplayName,
        status: UsernameInviteStatus.pending,
        createdBy: createdBy,
        teacherDisplayName: teacherDisplayName,
        createdAt: DateTime.now(),
      );

      final docRef = await _usernameInvitesRef.add(invite.toMap());

      debugPrint(
          'ClassService: Created username invite ${docRef.id} for user $invitedUserId');

      return invite.copyWith(id: docRef.id);
    } catch (e) {
      debugPrint('ClassService.sendUsernameInvitation: Error - $e');
      rethrow;
    }
  }

  /// Get pending username invitations for a user (to show them incoming invites)
  Stream<List<UsernameInvite>> getPendingUsernameInvites(String userId) {
    return _usernameInvitesRef
        .where('invitedUserId', isEqualTo: userId)
        .where('status', isEqualTo: UsernameInviteStatus.pending.value)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => UsernameInvite.fromFirestore(doc))
            .toList());
  }

  /// Get pending username invitations for a class (for teacher to see sent invites)
  Stream<List<UsernameInvite>> getClassUsernameInvites(String classId) {
    return _usernameInvitesRef
        .where('classId', isEqualTo: classId)
        .where('status', isEqualTo: UsernameInviteStatus.pending.value)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => UsernameInvite.fromFirestore(doc))
            .toList());
  }

  /// Accept a username invitation (student action)
  Future<ClassMembership> acceptUsernameInvitation({
    required String inviteId,
    required String userId,
    String? studentHandle,
  }) async {
    try {
      final inviteDoc = await _usernameInvitesRef.doc(inviteId).get();
      if (!inviteDoc.exists) {
        throw Exception('Invitation not found');
      }

      final invite = UsernameInvite.fromFirestore(inviteDoc);

      if (!invite.canRespond) {
        throw Exception('Invitation is no longer valid');
      }

      if (invite.invitedUserId != userId) {
        throw Exception('This invitation is not for you');
      }

      // Get the class
      final classModel = await getClass(invite.classId);
      if (classModel == null) {
        throw Exception('Class not found');
      }

      // Add the user to the class
      final membership = await addMember(
        classId: invite.classId,
        uid: userId,
        addedBy: invite.createdBy,
        studentHandle: studentHandle ?? invite.invitedUserDisplayName,
      );

      // Mark invite as accepted
      await _usernameInvitesRef.doc(inviteId).update({
        'status': UsernameInviteStatus.accepted.value,
        'respondedAt': FieldValue.serverTimestamp(),
      });

      debugPrint('ClassService: User $userId accepted invite $inviteId');
      return membership;
    } catch (e) {
      debugPrint('ClassService.acceptUsernameInvitation: Error - $e');
      rethrow;
    }
  }

  /// Decline a username invitation (student action)
  Future<void> declineUsernameInvitation({
    required String inviteId,
    required String userId,
  }) async {
    try {
      final inviteDoc = await _usernameInvitesRef.doc(inviteId).get();
      if (!inviteDoc.exists) {
        throw Exception('Invitation not found');
      }

      final invite = UsernameInvite.fromFirestore(inviteDoc);

      if (invite.invitedUserId != userId) {
        throw Exception('This invitation is not for you');
      }

      await _usernameInvitesRef.doc(inviteId).update({
        'status': UsernameInviteStatus.declined.value,
        'respondedAt': FieldValue.serverTimestamp(),
      });

      debugPrint('ClassService: User $userId declined invite $inviteId');
    } catch (e) {
      debugPrint('ClassService.declineUsernameInvitation: Error - $e');
      rethrow;
    }
  }

  /// Cancel a username invitation (teacher action)
  Future<void> cancelUsernameInvitation(String inviteId) async {
    try {
      await _usernameInvitesRef.doc(inviteId).update({
        'status': UsernameInviteStatus.cancelled.value,
        'respondedAt': FieldValue.serverTimestamp(),
      });
      debugPrint('ClassService: Cancelled username invite $inviteId');
    } catch (e) {
      debugPrint('ClassService.cancelUsernameInvitation: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // USERNAME GENERATION FOR TEACHER-CREATED ACCOUNTS
  // ============================================================================

  /// Generate a unique username from a name
  /// Tries variations until one is available
  Future<String> generateUniqueUsername({
    required String firstName,
    required String lastName,
  }) async {
    final baseUsername = _createBaseUsername(firstName, lastName);

    // Try the base username first
    if (await _isUsernameAvailable(baseUsername)) {
      return baseUsername;
    }

    // Try with numbers
    for (int i = 1; i <= 99; i++) {
      final candidate = '$baseUsername$i';
      if (await _isUsernameAvailable(candidate)) {
        return candidate;
      }
    }

    // Try with random suffix
    final random = Random.secure();
    for (int attempt = 0; attempt < 10; attempt++) {
      final suffix = List.generate(4, (_) => random.nextInt(10)).join();
      final candidate = '$baseUsername$suffix';
      if (await _isUsernameAvailable(candidate)) {
        return candidate;
      }
    }

    throw Exception('Could not generate unique username');
  }

  /// Create base username from name (lowercase, no special chars)
  String _createBaseUsername(String firstName, String lastName) {
    // Normalize: lowercase, remove accents, keep only letters/numbers
    final normalized = '${firstName.toLowerCase()}.${lastName.toLowerCase()}'
        .replaceAll(RegExp(r'[áàäâ]'), 'a')
        .replaceAll(RegExp(r'[éèëê]'), 'e')
        .replaceAll(RegExp(r'[íìïî]'), 'i')
        .replaceAll(RegExp(r'[óòöôő]'), 'o')
        .replaceAll(RegExp(r'[úùüûű]'), 'u')
        .replaceAll(RegExp(r'[ýÿ]'), 'y')
        .replaceAll(RegExp(r'[ñ]'), 'n')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r'[ß]'), 'ss')
        .replaceAll(RegExp(r'[^a-z0-9.]'), '');

    // Ensure minimum length
    if (normalized.length < 3) {
      return 'user${normalized}';
    }

    // Truncate if too long
    if (normalized.length > 15) {
      return normalized.substring(0, 15);
    }

    return normalized;
  }

  /// Check if a username is available
  Future<bool> _isUsernameAvailable(String username) async {
    try {
      final doc =
          await _db.collection('usernames').doc(username.toLowerCase()).get();
      return !doc.exists;
    } catch (e) {
      return false;
    }
  }

  /// Generate a secure temporary password
  static String generateTemporaryPassword({int length = 8}) {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(length, (_) => chars[random.nextInt(chars.length)])
        .join();
  }

  // ============================================================================
  // CREATED STUDENT ACCOUNTS (TEACHER-CREATED)
  // ============================================================================

  /// Store a created student account record
  /// This tracks the credentials until the student activates their account
  Future<void> storeCreatedStudentAccount({
    required String classId,
    required String className,
    required String studentUid,
    required String username,
    required String displayName,
    required String temporaryPassword,
    required String createdBy,
    String? teacherDisplayName,
  }) async {
    try {
      await _createdAccountsRef.doc(studentUid).set({
        'classId': classId,
        'className': className,
        'studentUid': studentUid,
        'username': username,
        'displayName': displayName,
        'temporaryPassword': temporaryPassword,
        'status': CreatedAccountStatus.pending.value,
        'createdBy': createdBy,
        'createdByTeacherId': createdBy, // For Firestore rules compatibility
        if (teacherDisplayName != null)
          'teacherDisplayName': teacherDisplayName,
        'createdAt': FieldValue.serverTimestamp(),
      });
      debugPrint('ClassService: Stored created student account for $username');
    } catch (e) {
      debugPrint('ClassService.storeCreatedStudentAccount: Error - $e');
      rethrow;
    }
  }

  /// Get created student accounts for a class (real-time stream)
  /// Shows only pending accounts (not yet activated)
  Stream<List<CreatedStudentAccount>> getCreatedStudentAccounts(
      String classId) {
    return _createdAccountsRef
        .where('classId', isEqualTo: classId)
        .where('status', isEqualTo: CreatedAccountStatus.pending.value)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => CreatedStudentAccount.fromFirestore(doc))
            .toList());
  }

  /// Get all created student accounts for a class (including activated)
  Stream<List<CreatedStudentAccount>> getAllCreatedStudentAccounts(
      String classId) {
    return _createdAccountsRef
        .where('classId', isEqualTo: classId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => CreatedStudentAccount.fromFirestore(doc))
            .toList());
  }

  /// Mark a created student account as activated and activate class membership
  /// This is called when the student changes their password
  Future<void> activateCreatedStudentAccount(String studentUid) async {
    try {
      // First, get the created account to find the classId
      final accountQuery = await _createdAccountsRef
          .where('studentUid', isEqualTo: studentUid)
          .limit(1)
          .get();
      
      String? classId;
      String? accountDocId;
      
      if (accountQuery.docs.isNotEmpty) {
        final accountDoc = accountQuery.docs.first;
        accountDocId = accountDoc.id;
        classId = accountDoc.data()['classId'] as String?;
        
        // Update the created account status
        await _createdAccountsRef.doc(accountDocId).update({
          'status': CreatedAccountStatus.activated.value,
          'temporaryPassword': FieldValue.delete(), // Remove password once activated
          'activatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        // Fallback: Try to get classId from user profile (initialClassId)
        final userDoc = await _db.collection('users').doc(studentUid).get();
        if (userDoc.exists) {
          classId = userDoc.data()?['initialClassId'] as String?;
          debugPrint('ClassService: No createdStudentAccounts record, using initialClassId: $classId');
        }
      }

      // If we have a classId, activate the membership
      if (classId != null) {
        debugPrint('ClassService: Activating membership for $studentUid in class $classId');
        
        try {
          // Update class membership status to active
          await _db.doc('classes/$classId/members/$studentUid').set(
            {
              'status': 'active',
              'activatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          debugPrint('ClassService: Updated membership status to active');
        } catch (e) {
          debugPrint('ClassService: Failed to update membership status - $e');
        }
        
        try {
          // Update user enrollment status to active
          await _db.doc('users/$studentUid/enrollments/$classId').set(
            {
              'classId': classId,
              'status': 'active',
              'activatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          debugPrint('ClassService: Updated enrollment status to active');
        } catch (e) {
          debugPrint('ClassService: Failed to update enrollment status - $e');
        }
        
        try {
          // Increment student count (was skipped during creation)
          await _db.doc('classes/$classId').update({
            'studentCount': FieldValue.increment(1),
          });
          debugPrint('ClassService: Incremented student count');
        } catch (e) {
          debugPrint('ClassService: Failed to increment student count - $e');
        }
        
        debugPrint('ClassService: Activated membership for $studentUid in class $classId');
      }

      debugPrint('ClassService: Activated student account $studentUid');
    } catch (e) {
      debugPrint('ClassService.activateCreatedStudentAccount: Error - $e');
      // Don't rethrow - this might be called for accounts that weren't tracked
    }
  }

  /// Delete a created student account (unactivated only)
  /// This calls a Cloud Function to properly clean up:
  /// - Firebase Auth user
  /// - User document and subcollections
  /// - Username reservation
  /// - Class membership
  /// - CreatedStudentAccount record
  Future<void> deleteCreatedStudentAccount(
      String classId, String accountId) async {
    try {
      // Get the account data first
      final doc = await _createdAccountsRef.doc(accountId).get();
      if (!doc.exists) {
        throw Exception('Account not found');
      }
      
      final data = doc.data();
      if (data?['classId'] != classId) {
        throw Exception('Account does not belong to this class');
      }

      // Call Cloud Function to properly delete the account
      final functions = FirebaseFunctions.instance;
      final callable = functions.httpsCallable('deleteUnactivatedStudentAccount');
      
      final result = await callable.call({
        'classId': classId,
        'accountId': accountId,
        'studentUid': data?['studentUid'],
        'username': data?['username'],
      });

      if (result.data['success'] != true) {
        throw Exception(result.data['message'] ?? 'Failed to delete account');
      }

      debugPrint('ClassService: Deleted created account $accountId via Cloud Function');
    } catch (e) {
      debugPrint('ClassService.deleteCreatedStudentAccount: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // USERNAME INVITATIONS - ALL STATUSES (FOR TEACHER VIEW)
  // ============================================================================

  /// Get all username invitations for a class (includes pending, declined, cancelled)
  /// For teacher view to see the status of all sent invitations
  Stream<List<UsernameInvite>> getAllClassUsernameInvites(String classId) {
    return _usernameInvitesRef
        .where('classId', isEqualTo: classId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => UsernameInvite.fromFirestore(doc))
            .toList());
  }

  /// Delete a username invitation (teacher action - for declined invites)
  Future<void> deleteUsernameInvitation(String classId, String inviteId) async {
    try {
      // Verify the invite belongs to this class
      final doc = await _usernameInvitesRef.doc(inviteId).get();
      if (doc.exists) {
        final data = doc.data();
        if (data?['classId'] == classId) {
          await _usernameInvitesRef.doc(inviteId).delete();
          debugPrint('ClassService: Deleted username invite $inviteId');
        } else {
          throw Exception('Invitation does not belong to this class');
        }
      }
    } catch (e) {
      debugPrint('ClassService.deleteUsernameInvitation: Error - $e');
      rethrow;
    }
  }

  /// Re-invite a user (reset declined invite to pending)
  Future<void> resendUsernameInvitation(String classId, String inviteId) async {
    try {
      // Verify and update the invite
      final doc = await _usernameInvitesRef.doc(inviteId).get();
      if (doc.exists) {
        final data = doc.data();
        if (data?['classId'] == classId) {
          await _usernameInvitesRef.doc(inviteId).update({
            'status': UsernameInviteStatus.pending.value,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          debugPrint('ClassService: Resent invitation $inviteId');
        } else {
          throw Exception('Invitation does not belong to this class');
        }
      }
    } catch (e) {
      debugPrint('ClassService.resendUsernameInvitation: Error - $e');
      rethrow;
    }
  }

  /// Resend an invitation with full params (creates new invite, cancels old one)
  Future<UsernameInvite> resendUsernameInvitationFull({
    required String oldInviteId,
    required String classId,
    required String invitedUserId,
    required String invitedUsername,
    String? invitedUserDisplayName,
    required String createdBy,
    String? teacherDisplayName,
  }) async {
    try {
      // Cancel the old invite
      await cancelUsernameInvitation(oldInviteId);

      // Create a new invite
      return sendUsernameInvitation(
        classId: classId,
        invitedUserId: invitedUserId,
        invitedUsername: invitedUsername,
        invitedUserDisplayName: invitedUserDisplayName,
        createdBy: createdBy,
        teacherDisplayName: teacherDisplayName,
      );
    } catch (e) {
      debugPrint('ClassService.resendUsernameInvitation: Error - $e');
      rethrow;
    }
  }

  // ============================================================================
  // REAL-TIME CLASS DATA STREAMS
  // ============================================================================

  /// Stream of a single class (real-time updates)
  Stream<ClassModel?> watchClass(String classId) {
    return _classesRef.doc(classId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return ClassModel.fromFirestore(doc);
    });
  }

  /// Stream of class members (real-time updates)
  Stream<List<ClassMembership>> watchClassMembers(String classId) {
    return _classesRef
        .doc(classId)
        .collection('members')
        .where('status', isEqualTo: MembershipStatus.active.value)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ClassMembership.fromFirestore(doc, classId))
            .toList());
  }

  /// Stream of all class members including pending (real-time)
  Stream<List<ClassMembership>> watchAllClassMembers(String classId) {
    return _classesRef.doc(classId).collection('members').snapshots().map(
        (snapshot) => snapshot.docs
            .map((doc) => ClassMembership.fromFirestore(doc, classId))
            .toList());
  }

  /// Stream of user enrollments (real-time updates)
  Stream<List<ClassEnrollment>> watchUserEnrollments(String uid) {
    return _db
        .collection('users')
        .doc(uid)
        .collection('enrollments')
        .where('status', isEqualTo: MembershipStatus.active.value)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ClassEnrollment.fromFirestore(doc))
            .toList());
  }
}
