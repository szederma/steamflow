import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../models/education/class_model.dart';
import '../../models/education/class_membership.dart';
import '../../models/education/user_role.dart';
import '../../models/education/user_profile.dart';
import '../../models/education/assignment.dart';
import '../../models/education/username_invite.dart';
import '../../models/education/created_student_account.dart';
import '../../services/class_service.dart';
import '../../services/assignment_service.dart';
import '../../services/education_auth_service.dart';
import '../../services/user_data_service.dart';
import '../../services/localization_service.dart';

/// Detailed view for managing a single class
class ClassDetailPage extends StatefulWidget {
  final String classId;

  const ClassDetailPage({super.key, required this.classId});

  @override
  State<ClassDetailPage> createState() => _ClassDetailPageState();
}

class _ClassDetailPageState extends State<ClassDetailPage>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final ClassService _classService = ClassService();
  final AssignmentService _assignmentService = AssignmentService();

  // Stream subscriptions for real-time updates
  StreamSubscription<ClassModel?>? _classSub;
  StreamSubscription<List<ClassMembership>>? _membersSub;
  StreamSubscription<List<Assignment>>? _assignmentsSub;
  StreamSubscription<List<UsernameInvite>>? _invitesSub;
  StreamSubscription<List<CreatedStudentAccount>>? _createdAccountsSub;

  bool _isLoading = true;
  ClassModel? _classModel;
  List<ClassMembership> _students = [];
  List<Assignment> _assignments = [];
  List<UsernameInvite> _pendingInvites = [];
  List<CreatedStudentAccount> _createdAccounts = [];
  String? _error;
  bool _isTeacher = false;
  String? _teacherName;

  // Cache of user profiles for real-time name updates
  final Map<String, Map<String, dynamic>> _userProfiles = {};
  final Map<String, StreamSubscription<DocumentSnapshot>>
      _profileSubscriptions = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _classSub?.cancel();
    _membersSub?.cancel();
    _assignmentsSub?.cancel();
    _invitesSub?.cancel();
    _createdAccountsSub?.cancel();
    // Cancel all profile subscriptions
    for (final sub in _profileSubscriptions.values) {
      sub.cancel();
    }
    _profileSubscriptions.clear();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) {
          setState(() {
            _error = 'Not logged in';
            _isLoading = false;
          });
        }
        return;
      }

      debugPrint('ClassDetailPage: Loading class ${widget.classId}');

      // First get the class to determine if user is teacher
      final classModel = await _classService.getClass(widget.classId);
      debugPrint('ClassDetailPage: Got class - ${classModel?.name ?? 'null'}');

      if (classModel == null) {
        if (mounted) {
          setState(() {
            _error = 'Class not found or access denied';
            _isLoading = false;
          });
        }
        return;
      }

      // Check if current user is the teacher
      _isTeacher = classModel.teacherId == user.uid;
      debugPrint('ClassDetailPage: User is teacher: $_isTeacher');

      // Initialize tab controller based on role
      _tabController = TabController(length: 3, vsync: this);

      // Get teacher name if user is a student
      if (!_isTeacher) {
        try {
          final teacherProfile = await UserDataService.instance
              .getUserProfile(classModel.teacherId);
          _teacherName = _getFullName(teacherProfile);
        } catch (e) {
          debugPrint('ClassDetailPage: Could not load teacher profile - $e');
          _teacherName = 'Teacher';
        }
      }

      // Set initial class model
      _classModel = classModel;

      // Now subscribe to real-time streams
      _setupRealTimeStreams(user.uid);
    } catch (e) {
      debugPrint('ClassDetailPage: Error loading class - $e');
      if (mounted) {
        setState(() {
          _error = 'Failed to load class: ${e.toString()}';
          _isLoading = false;
        });
      }
    }
  }

  void _setupRealTimeStreams(String userId) {
    // Cancel existing subscriptions
    _classSub?.cancel();
    _membersSub?.cancel();
    _assignmentsSub?.cancel();
    _invitesSub?.cancel();
    _createdAccountsSub?.cancel();

    // Subscribe to class updates
    _classSub = _classService.watchClass(widget.classId).listen(
      (classModel) {
        if (mounted && classModel != null) {
          setState(() {
            _classModel = classModel;
          });
          // Subscribe to teacher profile for real-time name updates
          if (!_isTeacher) {
            _subscribeToUserProfile(classModel.teacherId);
          }
        }
      },
      onError: (e) => debugPrint('ClassDetailPage: Class stream error - $e'),
    );

    // Subscribe to members
    _membersSub = _classService.watchClassMembers(widget.classId).listen(
      (members) {
        debugPrint(
            'ClassDetailPage: Real-time update - ${members.length} members');
        if (mounted) {
          final students =
              members.where((m) => m.roleInClass == ClassRole.student).toList();

          // Subscribe to each student's profile for real-time name updates
          for (final student in students) {
            _subscribeToUserProfile(student.uid);
          }

          setState(() {
            _students = students;
            _isLoading = false;
          });
        }
      },
      onError: (e) {
        debugPrint('ClassDetailPage: Members stream error - $e');
        if (mounted) {
          setState(() {
            _students = [];
            _isLoading = false;
          });
        }
      },
    );

    // Subscribe to assignments
    // IMPORTANT: Students can only read published assignments due to Firestore rules
    // Teachers can read all assignments (draft, published, archived)
    _assignmentsSub = (_isTeacher
        ? _assignmentService.getClassAssignments(widget.classId)
        : _assignmentService.getPublishedAssignments(widget.classId)
    ).listen(
      (assignments) {
        debugPrint(
            'ClassDetailPage: Real-time update - ${assignments.length} assignments (isTeacher: $_isTeacher)');
        if (mounted) {
          setState(() {
            _assignments = assignments;
          });
        }
      },
      onError: (e) {
        debugPrint('ClassDetailPage: Assignments stream error - $e');
        // For students, an error here likely means permission denied
        // Set empty list so they see "no assignments" instead of infinite loading
        if (mounted && !_isTeacher) {
          setState(() {
            _assignments = [];
          });
        }
      },
    );

    // For teachers, also subscribe to invites and created accounts
    if (_isTeacher) {
      _invitesSub =
          _classService.getAllClassUsernameInvites(widget.classId).listen(
        (invites) {
          debugPrint(
              'ClassDetailPage: Real-time update - ${invites.length} invites');
          if (mounted) {
            setState(() {
              _pendingInvites = invites;
            });
          }
        },
        onError: (e) =>
            debugPrint('ClassDetailPage: Invites stream error - $e'),
      );

      _createdAccountsSub =
          _classService.getCreatedStudentAccounts(widget.classId).listen(
        (accounts) {
          debugPrint(
              'ClassDetailPage: Real-time update - ${accounts.length} created accounts');
          if (mounted) {
            setState(() {
              _createdAccounts = accounts;
            });
          }
        },
        onError: (e) =>
            debugPrint('ClassDetailPage: Created accounts stream error - $e'),
      );
    }
  }

  /// Subscribe to a user's profile for real-time name updates
  void _subscribeToUserProfile(String uid) {
    // Skip if already subscribed
    if (_profileSubscriptions.containsKey(uid)) return;

    final subscription = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .snapshots()
        .listen(
      (snapshot) {
        if (mounted && snapshot.exists) {
          setState(() {
            _userProfiles[uid] = snapshot.data() ?? {};
          });
        }
      },
      onError: (e) =>
          debugPrint('ClassDetailPage: Profile stream error for $uid - $e'),
    );

    _profileSubscriptions[uid] = subscription;
  }

  /// Get the full name for a user from the cached profile
  String _getUserFullName(String uid, {String? fallback}) {
    final profile = _userProfiles[uid];
    if (profile != null) {
      return _getFullName(profile);
    }
    return fallback ?? 'Loading...';
  }

  String _getFullName(Map<String, dynamic>? profile) {
    if (profile == null) return 'Unknown';
    final firstName = profile['firstName'] as String? ?? '';
    final lastName = profile['lastName'] as String? ?? '';
    final displayName = profile['displayName'] as String? ?? '';

    if (firstName.isNotEmpty || lastName.isNotEmpty) {
      return '$firstName $lastName'.trim();
    }
    return displayName.isNotEmpty ? displayName : 'Unknown';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.go('/my-class'),
          ),
          title: const Text('Loading...'),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null || _classModel == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.go('/my-class'),
          ),
          title: const Text('Error'),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(_error ?? 'Class not found'),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: () => context.go('/my-class'),
                    child: Text(l10n.tr('back')),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: _loadData,
                    child: Text(l10n.tr('retry')),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // Build different views based on role
    return _isTeacher ? _buildTeacherView() : _buildStudentView();
  }

  Widget _buildTeacherView() {
    final l10n = LocalizationService.instance;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/my-class'),
          tooltip: l10n.tr('back'),
        ),
        title: Text(_classModel!.name),
        actions: [
          // Only teachers see admin menu
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: l10n.tr('more_options'),
            onSelected: (value) {
              switch (value) {
                case 'settings':
                  _openSettings();
                  break;
                case 'delete':
                  _confirmDeleteClass();
                  break;
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'settings',
                child: ListTile(
                  leading: const Icon(Icons.settings_rounded),
                  title: Text(l10n.tr('class_settings')),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: const Icon(Icons.delete_forever_rounded,
                      color: Colors.red),
                  title: Text(l10n.tr('delete_class'),
                      style: const TextStyle(color: Colors.red)),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              icon: const Icon(Icons.people),
              text: '${l10n.tr('students')} (${_students.length})',
            ),
            Tab(
              icon: const Icon(Icons.assignment),
              text: '${l10n.tr('assignments')} (${_assignments.length})',
            ),
            Tab(
              icon: const Icon(Icons.analytics),
              text: l10n.tr('progress'),
            ),
          ],
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: TabBarView(
            controller: _tabController,
            children: [
              _TeacherStudentsTab(
                students: _students,
                classId: widget.classId,
                classCode: _classModel!.classCode,
                pendingInvites: _pendingInvites,
                createdAccounts: _createdAccounts,
                userProfiles: _userProfiles,
                onRefresh: _loadData,
                onAddStudent: _addStudent,
              ),
              _TeacherAssignmentsTab(
                assignments: _assignments,
                classId: widget.classId,
                onRefresh: _loadData,
                onCreateAssignment: _createAssignment,
              ),
              _TeacherProgressTab(
                classId: widget.classId,
                students: _students,
                userProfiles: _userProfiles,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStudentView() {
    final l10n = LocalizationService.instance;
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/my-class'),
          tooltip: l10n.tr('back'),
        ),
        title: Text(_classModel!.name),
        actions: [
          // Students see info about the class
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            tooltip: l10n.tr('class_info'),
            onPressed: _showClassInfo,
          ),
          // Leave class option
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'leave') {
                _confirmLeaveClass();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'leave',
                child: ListTile(
                  leading: const Icon(Icons.exit_to_app, color: Colors.red),
                  title: Text(l10n.tr('leave_class'),
                      style: const TextStyle(color: Colors.red)),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              icon: const Icon(Icons.assignment),
              text: l10n.tr('assignments'),
            ),
            Tab(
              icon: const Icon(Icons.people_outline),
              text: l10n.tr('classmates'),
            ),
            Tab(
              icon: const Icon(Icons.bar_chart_rounded),
              text: l10n.tr('my_progress'),
            ),
          ],
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: TabBarView(
            controller: _tabController,
            children: [
              _StudentAssignmentsTab(
                assignments: _assignments,
                classId: widget.classId,
                studentId: user?.uid ?? '',
              ),
              _StudentClassmatesTab(
                students: _students,
                userProfiles: _userProfiles,
                teacherId: _classModel!.teacherId,
                teacherName: _getUserFullName(_classModel!.teacherId,
                    fallback: _teacherName),
                currentUserId: user?.uid,
              ),
              _StudentProgressTab(
                classId: widget.classId,
                studentId: user?.uid ?? '',
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showClassInfo() {
    final l10n = LocalizationService.instance;
    final teacherDisplayName =
        _getUserFullName(_classModel!.teacherId, fallback: _teacherName);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_classModel!.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_classModel!.description?.isNotEmpty == true) ...[
              Text(_classModel!.description!),
              const SizedBox(height: 16),
            ],
            _InfoRow(
              icon: Icons.person,
              label: l10n.tr('teacher'),
              value: teacherDisplayName,
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.people,
              label: l10n.tr('students'),
              value: '${_students.length}',
            ),
            if (_classModel!.grade != null) ...[
              const SizedBox(height: 8),
              _InfoRow(
                icon: Icons.school,
                label: l10n.tr('grade'),
                value: _classModel!.grade!.toString(),
              ),
            ],
            if (_classModel!.subject != null) ...[
              const SizedBox(height: 8),
              _InfoRow(
                icon: Icons.subject,
                label: l10n.tr('subject'),
                value: _classModel!.subject!,
              ),
            ],
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.tr('close')),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteClass() async {
    final l10n = LocalizationService.instance;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.tr('delete_class_question')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n
                  .tr('delete_class_confirm')
                  .replaceAll('{name}', _classModel!.name),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha:0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withValues(alpha:0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_rounded,
                      color: Colors.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.tr('delete_class_warning'),
                      style: const TextStyle(color: Colors.red, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.tr('delete')),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _classService.deleteClass(widget.classId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.tr('class_deleted_success')),
              backgroundColor: Colors.green,
            ),
          );
          context.go('/my-class');
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${l10n.tr('error')}: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _confirmLeaveClass() async {
    final l10n = LocalizationService.instance;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.tr('leave_class_question')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n
                  .tr('leave_class_confirm')
                  .replaceAll('{name}', _classModel!.name),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha:0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withValues(alpha:0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      color: Colors.orange, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.tr('leave_class_warning'),
                      style:
                          const TextStyle(color: Colors.orange, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.tr('leave')),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _classService.removeMember(
          classId: widget.classId,
          uid: user.uid,
          permanent: true,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.tr('left_class_success')),
              backgroundColor: Colors.green,
            ),
          );
          context.go('/my-class');
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${l10n.tr('error')}: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _openSettings() {
    context.push('/teacher/class/${widget.classId}/settings');
  }

  Future<void> _addStudent() async {
    // Get the current user's display name to pass as teacher name
    final currentUser = FirebaseAuth.instance.currentUser;
    final teacherName = currentUser?.displayName ?? 'Teacher';

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _AddStudentSheet(
        classId: widget.classId,
        classCode: _classModel!.classCode,
        className: _classModel!.name,
        teacherName: teacherName,
      ),
    );

    if (result == true) {
      _loadData();
    }
  }

  Future<void> _createAssignment() async {
    // Navigate to full assignment creation page
    context.push('/class/${widget.classId}/assignment/new');
  }
}

// =============================================================================
// INFO ROW WIDGET
// =============================================================================

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text('$label: ',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            )),
        Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
      ],
    );
  }
}

// =============================================================================
// TEACHER TABS
// =============================================================================

class _TeacherStudentsTab extends StatelessWidget {
  final List<ClassMembership> students;
  final String classId;
  final String? classCode;
  final List<UsernameInvite> pendingInvites;
  final List<CreatedStudentAccount> createdAccounts;
  final Map<String, Map<String, dynamic>> userProfiles;
  final VoidCallback onRefresh;
  final VoidCallback onAddStudent;

  const _TeacherStudentsTab({
    required this.students,
    required this.classId,
    required this.classCode,
    required this.pendingInvites,
    required this.createdAccounts,
    required this.userProfiles,
    required this.onRefresh,
    required this.onAddStudent,
  });

  /// Get full name from user profile
  String _getUserFullName(String uid, {String? fallback}) {
    final profile = userProfiles[uid];
    if (profile != null) {
      final firstName = profile['firstName'] as String? ?? '';
      final lastName = profile['lastName'] as String? ?? '';
      final displayName = profile['displayName'] as String? ?? '';

      if (firstName.isNotEmpty || lastName.isNotEmpty) {
        return '$firstName $lastName'.trim();
      }
      return displayName.isNotEmpty ? displayName : (fallback ?? 'Unknown');
    }
    return fallback ?? 'Loading...';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    // Filter invites by status
    final pending = pendingInvites
        .where((i) => i.status == UsernameInviteStatus.pending)
        .toList();
    final declined = pendingInvites
        .where((i) => i.status == UsernameInviteStatus.declined)
        .toList();

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Class code banner
          if (classCode != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha:0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue.withValues(alpha:0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.qr_code, color: Colors.blue),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.tr('class_code'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          classCode!,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                            color: Colors.blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, color: Colors.blue),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: classCode!));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.tr('code_copied'))),
                      );
                    },
                    tooltip: l10n.tr('copy_code'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.person_add, color: Colors.blue),
                    onPressed: onAddStudent,
                    tooltip: l10n.tr('add_student'),
                  ),
                ],
              ),
            ),

          // Created accounts (pending activation - show credentials)
          if (createdAccounts.isNotEmpty) ...[
            _SectionHeader(
              title: l10n.tr('created_accounts'),
              subtitle: l10n.tr('pending_activation'),
              icon: Icons.person_add_alt,
              color: Colors.orange,
            ),
            const SizedBox(height: 8),
            ...createdAccounts.map((account) => _CreatedAccountCard(
                  account: account,
                  classId: classId,
                )),
            const SizedBox(height: 16),
          ],

          // Pending invitations
          if (pending.isNotEmpty) ...[
            _SectionHeader(
              title: l10n.tr('pending_invitations'),
              subtitle: '${pending.length} ${l10n.tr('waiting_response')}',
              icon: Icons.mail_outline,
              color: Colors.blue,
            ),
            const SizedBox(height: 8),
            ...pending.map((invite) => _PendingInviteCard(
                  invite: invite,
                  classId: classId,
                )),
            const SizedBox(height: 16),
          ],

          // Declined invitations (show briefly then can dismiss)
          if (declined.isNotEmpty) ...[
            _SectionHeader(
              title: l10n.tr('declined_invitations'),
              subtitle: l10n.tr('can_invite_again'),
              icon: Icons.cancel_outlined,
              color: Colors.red,
            ),
            const SizedBox(height: 8),
            ...declined.map((invite) => _DeclinedInviteCard(
                  invite: invite,
                  classId: classId,
                )),
            const SizedBox(height: 16),
          ],

          // Active students
          _SectionHeader(
            title: l10n.tr('students'),
            subtitle: '${students.length} ${l10n.tr('active')}',
            icon: Icons.people,
            color: Colors.green,
          ),
          const SizedBox(height: 8),

          if (students.isEmpty)
            _EmptyTeacherStudentsState(onAddStudent: onAddStudent)
          else
            ...students.map((student) => _TeacherStudentListItem(
                  student: student,
                  classId: classId,
                  displayName: _getUserFullName(student.uid,
                      fallback: student.studentHandle),
                )),
        ],
      ),
    );
  }
}

// Section header widget
class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '($subtitle)',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

// Created account card showing credentials
class _CreatedAccountCard extends StatefulWidget {
  final CreatedStudentAccount account;
  final String classId;

  const _CreatedAccountCard({
    required this.account,
    required this.classId,
  });

  @override
  State<_CreatedAccountCard> createState() => _CreatedAccountCardState();
}

class _CreatedAccountCardState extends State<_CreatedAccountCard> {
  bool _isDeleting = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = LocalizationService.instance;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Colors.orange.withValues(alpha:0.1),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.orange.withValues(alpha:0.2),
                  radius: 20,
                  child: const Icon(Icons.person_add,
                      color: Colors.orange, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.account.displayName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        l10n.tr('waiting_for_activation'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.orange,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isDeleting)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.red,
                    ),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _showDeleteDialog(context),
                    tooltip: l10n.tr('delete'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // Show credentials only if not activated
            if (widget.account.showCredentials) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.orange.withValues(alpha:0.3),
                  ),
                ),
                child: Column(
                  children: [
                    _CredentialRow(
                      label: l10n.tr('username'),
                      value: widget.account.username,
                      onCopy: () {
                        Clipboard.setData(
                            ClipboardData(text: widget.account.username));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.tr('username_copied'))),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    if (widget.account.temporaryPassword != null)
                      _CredentialRow(
                        label: l10n.tr('temporary_password'),
                        value: widget.account.temporaryPassword!,
                        onCopy: () {
                          Clipboard.setData(
                              ClipboardData(text: widget.account.temporaryPassword!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.tr('password_copied'))),
                          );
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 14, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      l10n.tr('credentials_visible_until_activated'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(BuildContext context) {
    final l10n = LocalizationService.instance;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.tr('delete_account')),
        content: Text(l10n.tr('delete_created_account_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _deleteAccount();
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: Text(l10n.tr('delete')),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAccount() async {
    if (_isDeleting) return;
    
    setState(() => _isDeleting = true);
    
    final l10n = LocalizationService.instance;
    
    try {
      final classService = ClassService();
      await classService.deleteCreatedStudentAccount(
          widget.classId, widget.account.id);
      // Card will be removed from list automatically via stream
    } catch (e) {
      if (mounted) {
        setState(() => _isDeleting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tr('error_deleting_account'))),
        );
      }
    }
  }
}

// Credential row helper
class _CredentialRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onCopy;

  const _CredentialRow({
    required this.label,
    required this.value,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.copy, size: 18),
          onPressed: onCopy,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        ),
      ],
    );
  }
}

// Pending invite card
class _PendingInviteCard extends StatelessWidget {
  final UsernameInvite invite;
  final String classId;

  const _PendingInviteCard({
    required this.invite,
    required this.classId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = LocalizationService.instance;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Colors.blue.withValues(alpha:0.1),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.blue.withValues(alpha:0.2),
          child: const Icon(Icons.mail_outline, color: Colors.blue),
        ),
        title: Text(
          invite.invitedUserDisplayName ?? invite.invitedUsername,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          '@${invite.invitedUsername} • ${l10n.tr('sent')}: ${_formatDate(invite.createdAt)}',
          style: theme.textTheme.bodySmall,
        ),
        trailing: IconButton(
          icon: const Icon(Icons.cancel_outlined, color: Colors.red),
          onPressed: () => _cancelInvite(context),
          tooltip: l10n.tr('cancel_invitation'),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  void _cancelInvite(BuildContext context) async {
    final l10n = LocalizationService.instance;
    try {
      final classService = ClassService();
      await classService.deleteUsernameInvitation(classId, invite.id);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tr('error_canceling_invitation'))),
        );
      }
    }
  }
}

// Declined invite card with re-invite option
class _DeclinedInviteCard extends StatelessWidget {
  final UsernameInvite invite;
  final String classId;

  const _DeclinedInviteCard({
    required this.invite,
    required this.classId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = LocalizationService.instance;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Colors.red.withValues(alpha:0.1),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.red.withValues(alpha:0.2),
          child: const Icon(Icons.cancel, color: Colors.red),
        ),
        title: Text(
          invite.invitedUserDisplayName ?? invite.invitedUsername,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          '@${invite.invitedUsername} • ${l10n.tr('declined_invitation')}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: Colors.red,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(l10n.tr('re_invite')),
              onPressed: () => _reInvite(context),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.grey),
              onPressed: () => _dismissInvite(context),
              tooltip: l10n.tr('dismiss'),
            ),
          ],
        ),
      ),
    );
  }

  void _reInvite(BuildContext context) async {
    final l10n = LocalizationService.instance;
    try {
      final classService = ClassService();
      await classService.resendUsernameInvitation(classId, invite.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tr('invitation_sent'))),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tr('error_sending_invitation'))),
        );
      }
    }
  }

  void _dismissInvite(BuildContext context) async {
    final l10n = LocalizationService.instance;
    try {
      final classService = ClassService();
      await classService.deleteUsernameInvitation(classId, invite.id);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tr('error_dismissing_invitation'))),
        );
      }
    }
  }
}

class _EmptyTeacherStudentsState extends StatelessWidget {
  final VoidCallback onAddStudent;

  const _EmptyTeacherStudentsState({required this.onAddStudent});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Icon(
                Icons.people_outline,
                size: 64,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              l10n.tr('no_students_yet'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('share_code_or_add_students'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onAddStudent,
              icon: const Icon(Icons.person_add),
              label: Text(l10n.tr('add_students')),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeacherStudentListItem extends StatefulWidget {
  final ClassMembership student;
  final String classId;
  final String displayName;

  const _TeacherStudentListItem({
    required this.student,
    required this.classId,
    required this.displayName,
  });

  @override
  State<_TeacherStudentListItem> createState() =>
      _TeacherStudentListItemState();
}

class _TeacherStudentListItemState extends State<_TeacherStudentListItem> {
  bool? _canResetPassword;

  @override
  void initState() {
    super.initState();
    _checkCanResetPassword();
  }

  Future<void> _checkCanResetPassword() async {
    try {
      final currentUserId = FirebaseAuth.instance.currentUser?.uid;
      if (currentUserId == null) {
        if (mounted) setState(() => _canResetPassword = false);
        return;
      }

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.student.uid)
          .get();

      if (!mounted) return;

      if (doc.exists) {
        final data = doc.data();
        final internalEmail = data?['internalLoginEmail'] as String?;
        final realEmail = data?['email'] as String?;
        final createdByTeacherId = data?['createdByTeacherId'] as String?;

        // Can reset password if:
        // 1. Has internalLoginEmail with pseudo domain (teacher-created account)
        // 2. AND either has no real email linked, or real email is same as internal email
        // 3. AND the current teacher created this account
        final isPseudoEmail = internalEmail != null &&
            internalEmail.endsWith('@studentemail.steamflow.hu');
        final hasLinkedRealEmail = realEmail != null &&
            realEmail.isNotEmpty &&
            realEmail != internalEmail &&
            !realEmail.endsWith('@studentemail.steamflow.hu');
        final isCreatedByThisTeacher = createdByTeacherId == currentUserId;

        setState(() {
          _canResetPassword = isPseudoEmail && !hasLinkedRealEmail && isCreatedByThisTeacher;
        });
      } else {
        setState(() {
          _canResetPassword = false;
        });
      }
    } catch (e) {
      debugPrint('Error checking reset password eligibility: $e');
      if (mounted) {
        setState(() {
          _canResetPassword = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    // Use full name from real-time profile (passed via displayName)
    final displayName = widget.displayName;
    final initials = _getInitials(displayName);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: colorScheme.primaryContainer,
          child: Text(
            initials,
            style: TextStyle(
              color: colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Row(
          children: [
            Text(displayName,
                style: const TextStyle(fontWeight: FontWeight.w500)),
            // Show indicator if this is a teacher-created account
            if (_canResetPassword == true) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: l10n.tr('teacher_created_account'),
                child: Icon(
                  Icons.school,
                  size: 16,
                  color: colorScheme.primary.withValues(alpha:0.7),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          '${l10n.tr('joined')} ${_formatDate(widget.student.joinedAt)}',
          style: theme.textTheme.bodySmall,
        ),
        trailing: PopupMenuButton(
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'view',
              child: ListTile(
                leading: const Icon(Icons.visibility),
                title: Text(l10n.tr('view_progress')),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            // Show reset password option for teacher-created accounts without linked email
            if (_canResetPassword == true)
              PopupMenuItem(
                value: 'reset_password',
                child: ListTile(
                  leading: const Icon(Icons.lock_reset, color: Colors.orange),
                  title: Text(l10n.tr('reset_password'),
                      style: const TextStyle(color: Colors.orange)),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            PopupMenuItem(
              value: 'remove',
              child: ListTile(
                leading: const Icon(Icons.person_remove, color: Colors.red),
                title: Text(l10n.tr('remove'),
                    style: const TextStyle(color: Colors.red)),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ],
          onSelected: (value) async {
            if (value == 'remove') {
              await _confirmRemoveStudent(
                  context, widget.student, widget.classId, l10n);
            } else if (value == 'reset_password') {
              await _showResetPasswordDialog(
                  context, widget.student, widget.classId, l10n);
            }
          },
        ),
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'Unknown';
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inDays == 0) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return '${date.month}/${date.day}/${date.year}';
  }

  Future<void> _showResetPasswordDialog(
    BuildContext context,
    ClassMembership student,
    String classId,
    LocalizationService l10n,
  ) async {
    final displayName = student.studentHandle ?? l10n.tr('student');
    String? newPassword;
    bool isResetting = false;
    String? resultPassword;
    String? error;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(l10n.tr('reset_password')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (resultPassword != null) ...[
                  Text(
                    l10n.tr('password_reset_success'),
                    style: const TextStyle(color: Colors.green),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.tr('new_password'),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                resultPassword!,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy),
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: resultPassword!));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(l10n.tr('password_copied'))),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n
                        .tr('share_password_with_student')
                        .replaceAll('{name}', displayName),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ] else ...[
                  Text(
                    l10n
                        .tr('reset_password_confirm')
                        .replaceAll('{name}', displayName),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    decoration: InputDecoration(
                      labelText: l10n.tr('new_password_optional'),
                      hintText: l10n.tr('leave_empty_auto_generate'),
                      border: const OutlineInputBorder(),
                    ),
                    obscureText: true,
                    onChanged: (v) => newPassword = v.isEmpty ? null : v,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  ],
                ],
              ],
            ),
            actions: [
              if (resultPassword != null)
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(l10n.tr('done')),
                )
              else ...[
                TextButton(
                  onPressed: isResetting ? null : () => Navigator.pop(ctx),
                  child: Text(l10n.tr('cancel')),
                ),
                FilledButton(
                  onPressed: isResetting
                      ? null
                      : () async {
                          setDialogState(() {
                            isResetting = true;
                            error = null;
                          });
                          try {
                            final functions = FirebaseFunctions.instance;
                            final result = await functions
                                .httpsCallable('resetStudentPassword')
                                .call({
                              'classId': classId,
                              'studentUid': student.uid,
                              if (newPassword != null)
                                'newPassword': newPassword,
                            });
                            setDialogState(() {
                              resultPassword = result.data['temporaryPassword'];
                              isResetting = false;
                            });
                          } catch (e) {
                            setDialogState(() {
                              error = e.toString();
                              isResetting = false;
                            });
                          }
                        },
                  child: isResetting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.tr('reset')),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmRemoveStudent(
    BuildContext context,
    ClassMembership student,
    String classId,
    LocalizationService l10n,
  ) async {
    final displayName = student.studentHandle ?? l10n.tr('student');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('remove_student_question')),
        content: Text(
          l10n.tr('remove_student_confirm').replaceAll('{name}', displayName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.tr('remove')),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        final classService = ClassService();
        await classService.removeMember(
          classId: classId,
          uid: student.uid,
          permanent: true,
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.tr('student_removed_success')),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${l10n.tr('error')}: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }
}

class _TeacherAssignmentsTab extends StatelessWidget {
  final List<Assignment> assignments;
  final String classId;
  final VoidCallback onRefresh;
  final VoidCallback onCreateAssignment;

  const _TeacherAssignmentsTab({
    required this.assignments,
    required this.classId,
    required this.onRefresh,
    required this.onCreateAssignment,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    if (assignments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Icon(
                  Icons.assignment_outlined,
                  size: 64,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                l10n.tr('no_assignments_yet'),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('create_assignments_for_students'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onCreateAssignment,
                icon: const Icon(Icons.add),
                label: Text(l10n.tr('create_assignment')),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${assignments.length} ${l10n.tr('assignments').toLowerCase()}',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              FilledButton.icon(
                onPressed: onCreateAssignment,
                icon: const Icon(Icons.add, size: 18),
                label: Text(l10n.tr('new')),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => onRefresh(),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: assignments.length,
              itemBuilder: (context, index) {
                final assignment = assignments[index];
                return _AssignmentCard(assignment: assignment, classId: classId, isTeacher: true);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _TeacherProgressTab extends StatelessWidget {
  final String classId;
  final List<ClassMembership> students;
  final Map<String, Map<String, dynamic>> userProfiles;

  const _TeacherProgressTab({
    required this.classId,
    required this.students,
    required this.userProfiles,
  });

  /// Get full name from user profile
  String _getUserFullName(String uid, {String? fallback}) {
    final profile = userProfiles[uid];
    if (profile != null) {
      final firstName = profile['firstName'] as String? ?? '';
      final lastName = profile['lastName'] as String? ?? '';
      final displayName = profile['displayName'] as String? ?? '';

      if (firstName.isNotEmpty || lastName.isNotEmpty) {
        return '$firstName $lastName'.trim();
      }
      return displayName.isNotEmpty ? displayName : (fallback ?? 'Unknown');
    }
    return fallback ?? 'Loading...';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    if (students.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.analytics_outlined,
                size: 64,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                l10n.tr('no_progress_data'),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('add_students_to_see_progress'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    // TODO: Implement actual progress tracking
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: students.length,
      itemBuilder: (context, index) {
        final student = students[index];
        final displayName =
            _getUserFullName(student.uid, fallback: student.studentHandle);

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: colorScheme.primaryContainer,
              child: Text(
                _getInitials(displayName),
                style: TextStyle(color: colorScheme.onPrimaryContainer),
              ),
            ),
            title: Text(displayName),
            subtitle: Text(l10n.tr('progress_not_available')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              // TODO: View student progress
            },
          ),
        );
      },
    );
  }

  String _getInitials(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

// =============================================================================
// STUDENT TABS
// =============================================================================

class _StudentAssignmentsTab extends StatelessWidget {
  final List<Assignment> assignments;
  final String classId;
  final String studentId;

  const _StudentAssignmentsTab({
    required this.assignments,
    required this.classId,
    required this.studentId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    // Debug: Log assignments received
    debugPrint('_StudentAssignmentsTab: Received ${assignments.length} assignments');
    for (final a in assignments) {
      debugPrint('  - "${a.title}" status=${a.status.name} id=${a.id}');
    }

    // Note: Assignments are already filtered to published only by the query
    // (students can only read published assignments per Firestore rules)
    // But we still filter here as a safety check
    final visibleAssignments = assignments
        .where((a) => a.status == AssignmentStatus.published)
        .toList();

    if (visibleAssignments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Icon(
                  Icons.assignment_outlined,
                  size: 64,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                l10n.tr('no_assignments_yet'),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('teacher_will_add_assignments'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {},
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: visibleAssignments.length,
        itemBuilder: (context, index) {
          final assignment = visibleAssignments[index];
          return _AssignmentCard(assignment: assignment, classId: classId, isTeacher: false);
        },
      ),
    );
  }
}

class _StudentClassmatesTab extends StatelessWidget {
  final List<ClassMembership> students;
  final String? teacherName;
  final String? teacherId;
  final String? currentUserId;
  final Map<String, Map<String, dynamic>> userProfiles;

  const _StudentClassmatesTab({
    required this.students,
    required this.teacherName,
    this.teacherId,
    this.currentUserId,
    required this.userProfiles,
  });

  /// Get full name from user profile
  String _getUserFullName(String uid, {String? fallback}) {
    final profile = userProfiles[uid];
    if (profile != null) {
      final firstName = profile['firstName'] as String? ?? '';
      final lastName = profile['lastName'] as String? ?? '';
      final displayName = profile['displayName'] as String? ?? '';

      if (firstName.isNotEmpty || lastName.isNotEmpty) {
        return '$firstName $lastName'.trim();
      }
      return displayName.isNotEmpty ? displayName : (fallback ?? 'Unknown');
    }
    return fallback ?? 'Loading...';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    // Filter out current user from classmates list
    final classmates = currentUserId != null
        ? students.where((s) => s.uid != currentUserId).toList()
        : students;

    // Get teacher's real-time name
    final teacherDisplayName = teacherId != null
        ? _getUserFullName(teacherId!, fallback: teacherName)
        : (teacherName ?? l10n.tr('teacher'));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Teacher info card
        Card(
          color: colorScheme.primaryContainer.withValues(alpha:0.3),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: colorScheme.primary,
              child: Icon(
                Icons.school,
                color: colorScheme.onPrimary,
              ),
            ),
            title: Text(
              teacherDisplayName,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(l10n.tr('teacher')),
          ),
        ),
        const SizedBox(height: 16),

        // Classmates header
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '${l10n.tr('classmates')} (${classmates.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),

        // Classmates list
        if (classmates.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                l10n.tr('no_classmates_yet'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          ...classmates.map((student) {
            // Use real-time name from profile, fallback to studentHandle
            final displayName = _getUserFullName(
              student.uid,
              fallback: student.studentHandle ?? l10n.tr('student'),
            );
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  child: Text(
                    _getInitials(displayName),
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                ),
                title: Text(displayName),
              ),
            );
          }),
      ],
    );
  }

  String _getInitials(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

class _StudentProgressTab extends StatelessWidget {
  final String classId;
  final String studentId;

  const _StudentProgressTab({
    required this.classId,
    required this.studentId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    // TODO: Implement actual progress tracking for student
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Icon(
                Icons.bar_chart_rounded,
                size: 64,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              l10n.tr('your_progress'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('progress_coming_soon'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            // Placeholder stats
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _ProgressStat(
                  icon: Icons.assignment_turned_in,
                  label: l10n.tr('completed'),
                  value: '0',
                  color: Colors.green,
                ),
                _ProgressStat(
                  icon: Icons.pending_actions,
                  label: l10n.tr('pending'),
                  value: '0',
                  color: Colors.orange,
                ),
                _ProgressStat(
                  icon: Icons.star,
                  label: l10n.tr('score'),
                  value: '-',
                  color: Colors.amber,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _ProgressStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha:0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 28),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// SHARED WIDGETS
// =============================================================================

class _AssignmentCard extends StatelessWidget {
  final Assignment assignment;
  final String classId;
  final bool isTeacher;

  const _AssignmentCard({
    required this.assignment,
    required this.classId,
    required this.isTeacher,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final statusColor = switch (assignment.status) {
      AssignmentStatus.draft => Colors.grey,
      AssignmentStatus.published => Colors.blue,
      AssignmentStatus.archived => Colors.orange,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () {
          if (isTeacher) {
            // Teacher: go to assignment stats/detail page
            context.push('/class/$classId/assignment/${assignment.id}');
          } else {
            // Student: go to student assignment detail page
            context.push('/student/class/$classId/assignment/${assignment.id}');
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      assignment.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  // Only show status badge for teachers
                  if (isTeacher)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha:0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        assignment.status.name.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              if (assignment.description != null) ...[
                const SizedBox(height: 8),
                Text(
                  assignment.description!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.quiz,
                        size: 16,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${assignment.exerciseIds.length} exercises',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  if (assignment.dueAt != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule,
                          size: 16,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Due ${_formatDate(assignment.dueAt!)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.month}/${date.day}';
  }
}

class _AddStudentSheet extends StatefulWidget {
  final String classId;
  final String? classCode;
  final String? className;
  final String? teacherName;

  const _AddStudentSheet({
    required this.classId,
    this.classCode,
    this.className,
    this.teacherName,
  });

  @override
  State<_AddStudentSheet> createState() => _AddStudentSheetState();
}

class _AddStudentSheetState extends State<_AddStudentSheet>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final _formKey = GlobalKey<FormState>();

  // Controllers for creating new account
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();

  // Controller for searching existing user
  final _searchUsernameController = TextEditingController();

  bool _isLoading = false;
  bool _isSearching = false;
  String? _error;
  String? _generatedUsername;
  UserProfile? _foundUser;
  bool _isOwnUser = false; // Track if found user is the current user

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() {
          _error = null;
          _foundUser = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _searchUsernameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = LocalizationService.instance;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: colorScheme.onSurfaceVariant.withValues(alpha:0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Text(
                      l10n.tr('add_student'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Tab bar
              TabBar(
                controller: _tabController,
                tabs: [
                  Tab(
                    icon: const Icon(Icons.person_add),
                    text: l10n.tr('create_account'),
                  ),
                  Tab(
                    icon: const Icon(Icons.search),
                    text: l10n.tr('invite_existing'),
                  ),
                ],
              ),

              // Error message
              if (_error != null)
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline,
                          color: colorScheme.onErrorContainer),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(color: colorScheme.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),

              // Tab content
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildCreateAccountTab(theme, l10n, scrollController),
                    _buildInviteExistingTab(theme, l10n, scrollController),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCreateAccountTab(
    ThemeData theme,
    LocalizationService l10n,
    ScrollController scrollController,
  ) {
    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Description
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(alpha:0.3),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.tr('create_account_description'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // First and Last Name row
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _firstNameController,
                    decoration: InputDecoration(
                      labelText: '${l10n.tr('first_name')} *',
                      prefixIcon: const Icon(Icons.person),
                    ),
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => _updateGeneratedUsername(),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return l10n.tr('required');
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _lastNameController,
                    decoration: InputDecoration(
                      labelText: '${l10n.tr('last_name')} *',
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => _updateGeneratedUsername(),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return l10n.tr('required');
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Generated username preview
            if (_generatedUsername != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: theme.colorScheme.outline.withValues(alpha:0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('generated_username'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.badge,
                            color: theme.colorScheme.primary, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          _generatedUsername!,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('username_auto_generated'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 24),

            FilledButton.icon(
              onPressed: _isLoading ? null : _createStudentAccount,
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.person_add),
              label: Text(l10n.tr('create_student_account')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInviteExistingTab(
    ThemeData theme,
    LocalizationService l10n,
    ScrollController scrollController,
  ) {
    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Description
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(alpha:0.3),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.tr('invite_existing_description'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Username search
          TextFormField(
            controller: _searchUsernameController,
            decoration: InputDecoration(
              labelText: l10n.tr('search_by_username'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _isSearching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      icon: const Icon(Icons.search),
                      onPressed: _searchUser,
                    ),
            ),
            textInputAction: TextInputAction.search,
            onFieldSubmitted: (_) => _searchUser(),
          ),
          const SizedBox(height: 16),

          // Found user card
          if (_foundUser != null) ...[
            Card(
              color:
                  _isOwnUser ? theme.colorScheme.surfaceContainerHighest : null,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: _isOwnUser
                              ? theme.colorScheme.secondaryContainer
                              : theme.colorScheme.primaryContainer,
                          child: _isOwnUser
                              ? Icon(
                                  Icons.person,
                                  color: theme.colorScheme.onSecondaryContainer,
                                )
                              : Text(
                                  _getInitials(_foundUser!.displayName),
                                  style: TextStyle(
                                    color: theme.colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _foundUser!.displayName,
                                      style:
                                          theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (_isOwnUser) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.secondary,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        l10n.tr('you'),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: theme.colorScheme.onSecondary,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                '@${_foundUser!.username}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          _isOwnUser ? Icons.block : Icons.check_circle,
                          color: _isOwnUser
                              ? theme.colorScheme.outline
                              : Colors.green,
                        ),
                      ],
                    ),
                    if (!_isOwnUser) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isLoading ? null : _sendInvitation,
                          icon: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.send),
                          label: Text(l10n.tr('send_invitation')),
                        ),
                      ),
                    ],
                    if (_isOwnUser) ...[
                      const SizedBox(height: 12),
                      Text(
                        l10n.tr('cannot_invite_yourself'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],

          // No user found message
          if (_searchUsernameController.text.isNotEmpty &&
              _foundUser == null &&
              !_isSearching) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.person_off,
                    size: 48,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.tr('user_not_found'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.tr('try_creating_account'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _updateGeneratedUsername() async {
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();

    if (firstName.isEmpty || lastName.isEmpty) {
      setState(() {
        _generatedUsername = null;
      });
      return;
    }

    try {
      final classService = ClassService();
      final username = await classService.generateUniqueUsername(
        firstName: firstName,
        lastName: lastName,
      );
      if (mounted) {
        setState(() {
          _generatedUsername = username;
        });
      }
    } catch (e) {
      // Ignore errors during typing
    }
  }

  Future<void> _searchUser() async {
    final username = _searchUsernameController.text.trim();
    if (username.isEmpty) return;

    setState(() {
      _isSearching = true;
      _error = null;
      _foundUser = null;
      _isOwnUser = false;
    });

    try {
      final classService = ClassService();
      final user = await classService.searchUserByUsername(username);

      if (mounted) {
        final currentUserId = FirebaseAuth.instance.currentUser?.uid;
        final isOwnUser = user != null && user.uid == currentUserId;

        setState(() {
          _foundUser = user;
          _isOwnUser = isOwnUser;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isSearching = false;
        });
      }
    }
  }

  Future<void> _createStudentAccount() async {
    if (!_formKey.currentState!.validate()) return;
    if (_generatedUsername == null) {
      setState(() {
        _error = 'Please wait for username to be generated';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final l10n = LocalizationService.instance;

    try {
      final firstName = _firstNameController.text.trim();
      final lastName = _lastNameController.text.trim();
      final currentUser = FirebaseAuth.instance.currentUser;

      if (currentUser == null) {
        throw Exception('Not logged in');
      }

      final authService = EducationAuthService();
      final result = await authService.createTeacherStudentAccount(
        username: _generatedUsername!,
        firstName: firstName,
        lastName: lastName,
        classId: widget.classId,
        teacherId: currentUser.uid,
        teacherDisplayName: widget.teacherName,
      );

      // Cloud Function already creates the createdStudentAccounts record
      // No need to call storeCreatedStudentAccount

      if (mounted) {
        Navigator.of(context).pop(true);

        // Show credentials dialog
        _showCredentialsDialog(
          context: context,
          fullName: '$firstName $lastName',
          username: result['username'] ?? _generatedUsername!,
          password: result['temporaryPassword'] ?? '',
          l10n: l10n,
        );
      }
    } catch (e) {
      debugPrint('Error creating student account: $e');
      if (mounted) {
        setState(() {
          if (e.toString().contains('already taken')) {
            _error = l10n.tr('username_already_taken');
          } else {
            _error = l10n.tr('add_student_error');
          }
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _sendInvitation() async {
    if (_foundUser == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final l10n = LocalizationService.instance;

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        throw Exception('Not logged in');
      }

      final classService = ClassService();
      await classService.sendUsernameInvitation(
        classId: widget.classId,
        invitedUserId: _foundUser!.uid,
        invitedUsername: _foundUser!.username ?? '',
        invitedUserDisplayName: _foundUser!.displayName,
        createdBy: currentUser.uid,
        teacherDisplayName: widget.teacherName,
      );

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('invitation_sent')),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error sending invitation: $e');
      if (mounted) {
        setState(() {
          final errorStr = e.toString();
          if (errorStr.contains('already a member')) {
            _error = l10n.tr('already_in_class');
          } else if (errorStr.contains('already pending')) {
            _error = l10n.tr('invitation_already_pending');
          } else if (errorStr.contains('PERMISSION_DENIED') ||
              errorStr.contains('permission-denied')) {
            _error = 'Permission denied - check Firestore rules';
          } else if (errorStr.contains('indexes') ||
              errorStr.contains('index')) {
            _error = 'Database index building - please try again in a minute';
          } else {
            _error = '${l10n.tr('add_student_error')}: $errorStr';
          }
          _isLoading = false;
        });
      }
    }
  }

  void _showCredentialsDialog({
    required BuildContext context,
    required String fullName,
    required String username,
    required String password,
    required LocalizationService l10n,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.green),
            const SizedBox(width: 8),
            Text(l10n.tr('student_account_created')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.tr('share_credentials')),
            const SizedBox(height: 16),
            _CredentialRow(
              label: l10n.tr('name'),
              value: fullName,
              onCopy: () {
                Clipboard.setData(ClipboardData(text: fullName));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.tr('copied'))),
                );
              },
            ),
            const SizedBox(height: 8),
            _CredentialRow(
              label: l10n.tr('username'),
              value: username,
              onCopy: () {
                Clipboard.setData(ClipboardData(text: username));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.tr('username_copied'))),
                );
              },
            ),
            const SizedBox(height: 8),
            _CredentialRow(
              label: l10n.tr('password'),
              value: password,
              onCopy: () {
                Clipboard.setData(ClipboardData(text: password));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.tr('password_copied'))),
                );
              },
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha:0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withValues(alpha:0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning, color: Colors.orange, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.tr('change_password_reminder'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(
                text:
                    '${l10n.tr('name')}: $fullName\n${l10n.tr('username')}: $username\n${l10n.tr('password')}: $password',
              ));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.tr('credentials_copied'))),
              );
            },
            icon: const Icon(Icons.copy),
            label: Text(l10n.tr('copy')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.tr('done')),
          ),
        ],
      ),
    );
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[parts.length - 1][0]}'.toUpperCase();
  }
}

class _CreateAssignmentSheet extends StatefulWidget {
  final String classId;

  const _CreateAssignmentSheet({required this.classId});

  @override
  State<_CreateAssignmentSheet> createState() => _CreateAssignmentSheetState();
}

class _CreateAssignmentSheetState extends State<_CreateAssignmentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  bool _isLoading = false;
  String? _error;
  DateTime? _dueDate;
  final List<String> _selectedExercises = [];

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Create Assignment',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 24),

            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: colorScheme.onErrorContainer),
                ),
              ),
              const SizedBox(height: 16),
            ],

            Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _titleController,
                    decoration: const InputDecoration(
                      labelText: 'Assignment Title *',
                      hintText: 'e.g., Week 1: Introduction to Notes',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a title';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _descriptionController,
                    decoration: const InputDecoration(
                      labelText: 'Description (optional)',
                      hintText: 'Instructions for students',
                    ),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today),
                    title: Text(_dueDate == null
                        ? 'Set due date (optional)'
                        : 'Due: ${_dueDate!.month}/${_dueDate!.day}/${_dueDate!.year}'),
                    trailing: _dueDate != null
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              setState(() {
                                _dueDate = null;
                              });
                            },
                          )
                        : null,
                    onTap: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate:
                            DateTime.now().add(const Duration(days: 7)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (date != null) {
                        setState(() {
                          _dueDate = date;
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Exercise selection placeholder
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.quiz_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Select exercises (coming soon)',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            FilledButton(
              onPressed: _isLoading ? null : _create,
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create Assignment'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Not signed in');

      final assignmentService = AssignmentService();

      await assignmentService.createAssignment(
        classId: widget.classId,
        createdBy: user.uid,
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
        exerciseIds:
            _selectedExercises.isEmpty ? ['placeholder'] : _selectedExercises,
        dueAt: _dueDate,
      );

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      setState(() {
        _error = 'Failed to create assignment. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }
}
