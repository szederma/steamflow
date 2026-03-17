// lib/models/education/class_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Grade band categories for content recommendations
enum GradeBand {
  /// Kindergarten to Grade 2 (ages 5-7)
  k2('K-2'),
  
  /// Grades 3-5 (ages 8-10)
  g35('3-5'),
  
  /// Grades 6-8 (ages 11-13)
  g68('6-8'),
  
  /// Grades 9-12 (ages 14-18)
  g912('9-12');

  final String displayName;
  const GradeBand(this.displayName);

  static GradeBand fromString(String? value) {
    switch (value) {
      case 'K-2':
        return GradeBand.k2;
      case '3-5':
        return GradeBand.g35;
      case '6-8':
        return GradeBand.g68;
      case '9-12':
        return GradeBand.g912;
      default:
        return GradeBand.g35;
    }
  }

  /// Get grade band from a numeric grade (1-12)
  static GradeBand fromGrade(int grade) {
    if (grade <= 2) return GradeBand.k2;
    if (grade <= 5) return GradeBand.g35;
    if (grade <= 8) return GradeBand.g68;
    return GradeBand.g912;
  }

  /// Get numeric grade range
  (int min, int max) get gradeRange {
    switch (this) {
      case GradeBand.k2:
        return (0, 2);
      case GradeBand.g35:
        return (3, 5);
      case GradeBand.g68:
        return (6, 8);
      case GradeBand.g912:
        return (9, 12);
    }
  }
}

/// Difficulty preference for class assignments
enum DifficultyPreference {
  easy('easy'),
  normal('normal'),
  challenge('challenge');

  final String value;
  const DifficultyPreference(this.value);

  static DifficultyPreference fromString(String? value) {
    switch (value) {
      case 'easy':
        return DifficultyPreference.easy;
      case 'challenge':
        return DifficultyPreference.challenge;
      case 'normal':
      default:
        return DifficultyPreference.normal;
    }
  }
}

/// Pace preference for class progression
enum PacePreference {
  slow('slow'),
  normal('normal'),
  fast('fast');

  final String value;
  const PacePreference(this.value);

  static PacePreference fromString(String? value) {
    switch (value) {
      case 'slow':
        return PacePreference.slow;
      case 'fast':
        return PacePreference.fast;
      case 'normal':
      default:
        return PacePreference.normal;
    }
  }
}

/// Class model for educational settings
/// 
/// Stored at: classes/{classId}
class ClassModel {
  final String id;
  final String teacherId;
  final String name;
  
  /// Numeric grade (1-12) or null for mixed grades
  final int? grade;
  
  /// Grade band for content recommendations
  final GradeBand gradeBand;
  
  /// Subject focus (e.g., "Sound / Waves", "Music", "Physics")
  final String? subject;
  
  /// Short, human-friendly class code for joining (e.g., "ABC123")
  final String classCode;
  
  /// Whether the class code is active (can be disabled temporarily)
  final bool classCodeActive;
  
  /// Optional curriculum reference
  final String? curriculum;
  
  /// Difficulty preference for recommendations
  final DifficultyPreference difficultyPreference;
  
  /// Pace preference for progression
  final PacePreference pacePreference;
  
  /// Whether the class is archived
  final bool archived;
  
  /// Whether teacher approval is required to join
  final bool requiresApproval;
  
  /// Whether students can leave the class themselves
  final bool allowSelfLeave;
  
  /// Optional description
  final String? description;
  
  /// School or organization name
  final String? schoolName;
  
  /// Academic year (e.g., "2025-2026")
  final String? academicYear;
  
  final DateTime createdAt;
  final DateTime? updatedAt;
  
  /// Number of active students (denormalized for quick display)
  final int studentCount;

  const ClassModel({
    required this.id,
    required this.teacherId,
    required this.name,
    this.grade,
    required this.gradeBand,
    this.subject,
    required this.classCode,
    this.classCodeActive = true,
    this.curriculum,
    this.difficultyPreference = DifficultyPreference.normal,
    this.pacePreference = PacePreference.normal,
    this.archived = false,
    this.requiresApproval = false,
    this.allowSelfLeave = true,
    this.description,
    this.schoolName,
    this.academicYear,
    required this.createdAt,
    this.updatedAt,
    this.studentCount = 0,
  });

  factory ClassModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ClassModel.fromMap(data, doc.id);
  }

  factory ClassModel.fromMap(Map<String, dynamic> data, String docId) {
    final grade = data['grade'] as int?;
    return ClassModel(
      id: docId,
      teacherId: data['teacherId'] as String? ?? '',
      name: data['name'] as String? ?? '',
      grade: grade,
      gradeBand: grade != null 
          ? GradeBand.fromGrade(grade)
          : GradeBand.fromString(data['gradeBand'] as String?),
      subject: data['subject'] as String?,
      classCode: data['classCode'] as String? ?? '',
      classCodeActive: data['classCodeActive'] as bool? ?? true,
      curriculum: data['curriculum'] as String?,
      difficultyPreference: DifficultyPreference.fromString(
          data['difficultyPreference'] as String?),
      pacePreference: PacePreference.fromString(
          data['pacePreference'] as String?),
      archived: data['archived'] as bool? ?? false,
      requiresApproval: data['requiresApproval'] as bool? ?? false,
      allowSelfLeave: data['allowSelfLeave'] as bool? ?? true,
      description: data['description'] as String?,
      schoolName: data['schoolName'] as String?,
      academicYear: data['academicYear'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
      studentCount: data['studentCount'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'teacherId': teacherId,
      'name': name,
      if (grade != null) 'grade': grade,
      'gradeBand': gradeBand.displayName,
      if (subject != null) 'subject': subject,
      'classCode': classCode,
      'classCodeActive': classCodeActive,
      if (curriculum != null) 'curriculum': curriculum,
      'difficultyPreference': difficultyPreference.value,
      'pacePreference': pacePreference.value,
      'archived': archived,
      'requiresApproval': requiresApproval,
      'allowSelfLeave': allowSelfLeave,
      if (description != null) 'description': description,
      if (schoolName != null) 'schoolName': schoolName,
      if (academicYear != null) 'academicYear': academicYear,
      'createdAt': Timestamp.fromDate(createdAt),
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
      'studentCount': studentCount,
    };
  }

  ClassModel copyWith({
    String? id,
    String? teacherId,
    String? name,
    int? grade,
    GradeBand? gradeBand,
    String? subject,
    String? classCode,
    bool? classCodeActive,
    String? curriculum,
    DifficultyPreference? difficultyPreference,
    PacePreference? pacePreference,
    bool? archived,
    bool? requiresApproval,
    bool? allowSelfLeave,
    String? description,
    String? schoolName,
    String? academicYear,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? studentCount,
  }) {
    return ClassModel(
      id: id ?? this.id,
      teacherId: teacherId ?? this.teacherId,
      name: name ?? this.name,
      grade: grade ?? this.grade,
      gradeBand: gradeBand ?? this.gradeBand,
      subject: subject ?? this.subject,
      classCode: classCode ?? this.classCode,
      classCodeActive: classCodeActive ?? this.classCodeActive,
      curriculum: curriculum ?? this.curriculum,
      difficultyPreference: difficultyPreference ?? this.difficultyPreference,
      pacePreference: pacePreference ?? this.pacePreference,
      archived: archived ?? this.archived,
      requiresApproval: requiresApproval ?? this.requiresApproval,
      allowSelfLeave: allowSelfLeave ?? this.allowSelfLeave,
      description: description ?? this.description,
      schoolName: schoolName ?? this.schoolName,
      academicYear: academicYear ?? this.academicYear,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      studentCount: studentCount ?? this.studentCount,
    );
  }
}
