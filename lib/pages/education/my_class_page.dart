import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/education/class_model.dart';
import '../../models/education/class_membership.dart';
import '../../models/education/username_invite.dart';
import '../../services/class_service.dart';
import '../../services/localization_service.dart';
import '../../services/user_data_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/haptics.dart';

/// Page for managing classes - accessible to teachers, students, and personal users in a class
class MyClassPage extends StatefulWidget {
  final VoidCallback? onBack;

  const MyClassPage({super.key, this.onBack});

  @override
  State<MyClassPage> createState() => _MyClassPageState();
}

class _MyClassPageState extends State<MyClassPage> {
  final ClassService _classService = ClassService();

  // Stream subscriptions for real-time updates
  StreamSubscription<List<ClassModel>>? _teacherClassesSub;
  StreamSubscription<List<ClassEnrollment>>? _enrollmentsSub;
  StreamSubscription<List<UsernameInvite>>? _invitesSub;

  bool _isLoading = true;
  List<ClassModel> _teacherClasses = [];
  List<ClassEnrollment> _studentEnrollments = [];
  List<UsernameInvite> _pendingInvites = [];
  String _userRole = 'personal';

  @override
  void initState() {
    super.initState();
    _initializeWithRole();
  }

  @override
  void dispose() {
    _teacherClassesSub?.cancel();
    _enrollmentsSub?.cancel();
    _invitesSub?.cancel();
    super.dispose();
  }

  /// Initialize by first fetching the user's role, then setting up streams
  Future<void> _initializeWithRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      debugPrint('MyClassPage: No user logged in');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
      return;
    }

    debugPrint('MyClassPage: Initializing for user ${user.uid}');

    // First try cached profile
    var profile = UserDataService.instance.profile;
    debugPrint('MyClassPage: Cached profile = $profile');
    
    // If no cached profile, fetch directly from Firestore
    if (profile == null) {
      debugPrint('MyClassPage: No cached profile, fetching from Firestore...');
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists) {
          profile = doc.data();
          debugPrint('MyClassPage: Fetched profile from Firestore: $profile');
        } else {
          debugPrint('MyClassPage: User document does not exist!');
        }
      } catch (e) {
        debugPrint('MyClassPage: Error fetching profile - $e');
      }
    }

    // Get the role - with detailed debugging
    final roleValue = profile?['role'];
    debugPrint('MyClassPage: Raw role value = "$roleValue" (type: ${roleValue?.runtimeType})');
    _userRole = roleValue as String? ?? 'personal';
    debugPrint('MyClassPage: User role is "$_userRole"');

    // Now initialize streams with the correct role
    _initializeStreams();
  }

  void _initializeStreams() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      debugPrint('MyClassPage: No user logged in');
      setState(() {
        _isLoading = false;
      });
      return;
    }

    debugPrint('MyClassPage: Initializing streams for user ${user.uid} with role $_userRole');

    // Subscribe to pending invitations (real-time)
    _invitesSub = _classService.getPendingUsernameInvites(user.uid).listen(
      (invites) {
        debugPrint('MyClassPage: Real-time update - ${invites.length} pending invites');
        if (mounted) {
          setState(() {
            _pendingInvites = invites;
          });
        }
      },
      onError: (e) {
        debugPrint('MyClassPage: Error in invites stream - $e');
        if (mounted) {
          setState(() {
            _pendingInvites = [];
          });
        }
      },
    );

    // Subscribe to classes/enrollments based on role (real-time)
    if (_userRole == 'teacher') {
      debugPrint('MyClassPage: Subscribing to teacher classes stream');
      _teacherClassesSub = _classService.getTeacherClasses(user.uid).listen(
        (classes) {
          debugPrint('MyClassPage: Real-time update - ${classes.length} teacher classes');
          if (mounted) {
            setState(() {
              _teacherClasses = classes;
              _isLoading = false;
            });
          }
        },
        onError: (e) {
          debugPrint('MyClassPage: Error in teacher classes stream - $e');
          if (mounted) {
            setState(() {
              _teacherClasses = [];
              _isLoading = false;
            });
          }
        },
      );
    } else {
      debugPrint('MyClassPage: Subscribing to student enrollments stream');
      _enrollmentsSub = _classService.watchUserEnrollments(user.uid).listen(
        (enrollments) {
          debugPrint('MyClassPage: Real-time update - ${enrollments.length} enrollments');
          if (mounted) {
            setState(() {
              _studentEnrollments = enrollments;
              _isLoading = false;
            });
          }
        },
        onError: (e) {
          debugPrint('MyClassPage: Error in enrollments stream - $e');
          if (mounted) {
            setState(() {
              _studentEnrollments = [];
              _isLoading = false;
            });
          }
        },
      );
    }
  }

  Future<void> _loadData() async {
    // Cancel existing subscriptions and reinitialize
    await _teacherClassesSub?.cancel();
    await _enrollmentsSub?.cancel();
    await _invitesSub?.cancel();
    _teacherClassesSub = null;
    _enrollmentsSub = null;
    _invitesSub = null;
    
    if (mounted) {
      setState(() {
        _teacherClasses = [];
        _studentEnrollments = [];
        _pendingInvites = [];
        _isLoading = true;
      });
    }
    
    await _initializeWithRole();
  }

  Future<void> _createClass() async {
    final l10n = LocalizationService.instance;
    final nameController = TextEditingController();
    final descController = TextEditingController();

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
        ),
        title: Text(l10n.tr('create_class'), style: AppTheme.headlineSmall),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: l10n.tr('class_name'),
                filled: true,
                fillColor: AppTheme.surfaceColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: descController,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: l10n.tr('class_description'),
                filled: true,
                fillColor: AppTheme.surfaceColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.tr('cancel'),
                style: TextStyle(color: AppTheme.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              if (nameController.text.trim().isNotEmpty) {
                Navigator.pop(context, {
                  'name': nameController.text.trim(),
                  'description': descController.text.trim(),
                });
              }
            },
            child: Text(l10n.tr('create'),
                style: TextStyle(
                    color: AppTheme.primaryColor, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (result != null && mounted) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null) return;

        await _classService.createClass(
          name: result['name']!,
          description: result['description'] ?? '',
          teacherId: user.uid,
        );

        AppHaptics.success();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.tr('create_class_success')),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error: $e'),
              backgroundColor: AppTheme.errorColor,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _joinClass() async {
    final l10n = LocalizationService.instance;
    final codeController = TextEditingController();

    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
        ),
        title: Text(l10n.tr('join_class'), style: AppTheme.headlineSmall),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.tr('enter_6_char_code'),
              style:
                  AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: codeController,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: AppTheme.headlineMedium.copyWith(letterSpacing: 8),
              decoration: InputDecoration(
                hintText: 'ABC123',
                hintStyle: TextStyle(
                  letterSpacing: 8,
                  color: AppTheme.textTertiary,
                ),
                filled: true,
                fillColor: AppTheme.surfaceColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: BorderSide.none,
                ),
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.tr('cancel'),
                style: TextStyle(color: AppTheme.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              if (codeController.text.trim().length == 6) {
                Navigator.pop(
                    context, codeController.text.trim().toUpperCase());
              }
            },
            child: Text(l10n.tr('join'),
                style: TextStyle(
                    color: AppTheme.primaryColor, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (code != null && mounted) {
      // Show loading indicator
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Text(l10n.tr('joining_class')),
            ],
          ),
          duration: const Duration(seconds: 10),
          behavior: SnackBarBehavior.floating,
        ),
      );

      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          return;
        }

        debugPrint('MyClassPage: Joining class with code $code');
        await _classService.joinClassByCode(
          code: code,
          uid: user.uid,
          studentHandle: UserDataService.instance.getDisplayName(),
        );

        AppHaptics.success();
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.tr('join_class_success')),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
          _loadData();
        }
      } catch (e) {
        debugPrint('MyClassPage: Error joining class - $e');
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();

          // Parse error message for user-friendly display
          String errorMessage = e.toString();
          if (errorMessage.contains('Invalid or inactive')) {
            errorMessage = l10n.tr('invalid_class_code');
          } else if (errorMessage.contains('Already a member')) {
            errorMessage = l10n.tr('already_in_class');
          } else if (errorMessage.contains('permission')) {
            errorMessage = l10n.tr('join_permission_error');
          }

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: AppTheme.errorColor,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  void _copyClassCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    AppHaptics.light();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(LocalizationService.instance.tr('code_copied')),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _shareClassCode(String code, String className) {
    final l10n = LocalizationService.instance;
    final message = l10n.tr('share_code_message').replaceAll('{code}', code);
    final fullText = '$className\n$message';
    Clipboard.setData(ClipboardData(text: fullText));
    AppHaptics.light();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.tr('code_copied')),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: widget.onBack != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: widget.onBack,
              )
            : null,
        title: Text(
          l10n.tr('my_class'),
          style: AppTheme.headlineSmall,
        ),
        actions: [
          if (_userRole == 'teacher')
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: l10n.tr('create_class'),
              onPressed: _createClass,
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: _buildBody(),
        ),
      ),
      floatingActionButton: _userRole != 'teacher'
          ? FloatingActionButton.extended(
              onPressed: _joinClass,
              backgroundColor: AppTheme.primaryColor,
              icon: const Icon(Icons.group_add_rounded),
              label: Text(l10n.tr('join_class')),
            )
          : null,
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    // Always show empty state if no classes and no invites
    if (_teacherClasses.isEmpty && _studentEnrollments.isEmpty && _pendingInvites.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Pending invitations (show at the top for visibility)
          if (_pendingInvites.isNotEmpty) ...[
            _buildSectionHeader(
              LocalizationService.instance.tr('pending_invitations'),
              Icons.mail_rounded,
            ),
            const SizedBox(height: 12),
            ..._pendingInvites.map((invite) => _buildInvitationCard(invite)),
            const SizedBox(height: 24),
          ],

          // Classes where user is teacher
          if (_teacherClasses.isNotEmpty) ...[
            _buildSectionHeader(
              LocalizationService.instance.tr('your_classes'),
              Icons.school_rounded,
            ),
            const SizedBox(height: 12),
            ..._teacherClasses.map((c) => _buildTeacherClassCard(c)),
            const SizedBox(height: 24),
          ],

          // Classes where user is a member (student/personal)
          if (_studentEnrollments.isNotEmpty) ...[
            _buildSectionHeader(
              LocalizationService.instance.tr('joined_classes'),
              Icons.group_rounded,
            ),
            const SizedBox(height: 12),
            ..._studentEnrollments.map((e) => _buildStudentClassCard(e)),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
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
                color: AppTheme.primaryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.class_rounded,
                size: 64,
                color: AppTheme.primaryColor,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              l10n.tr('no_classes_yet'),
              style: AppTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              _userRole == 'teacher'
                  ? l10n.tr('create_your_first_class')
                  : l10n.tr('join_class_to_start'),
              style:
                  AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            if (_userRole == 'teacher')
              ElevatedButton.icon(
                onPressed: _createClass,
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.tr('create_class')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              )
            else
              ElevatedButton.icon(
                onPressed: _joinClass,
                icon: const Icon(Icons.group_add_rounded),
                label: Text(l10n.tr('join_class')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppTheme.primaryColor),
        const SizedBox(width: 8),
        Text(
          title,
          style: AppTheme.bodyLarge.copyWith(
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildTeacherClassCard(ClassModel classModel) {
    final l10n = LocalizationService.instance;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: AppTheme.cardDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.go('/class/${classModel.id}'),
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.accentBlue.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.class_rounded,
                        color: AppTheme.accentBlue,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            classModel.name,
                            style: AppTheme.bodyLarge
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          if (classModel.description != null &&
                              classModel.description!.isNotEmpty)
                            Text(
                              classModel.description!,
                              style: AppTheme.bodySmall
                                  .copyWith(color: AppTheme.textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppTheme.textTertiary,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Row(
                  children: [
                    // Class code
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.key_rounded,
                            size: 16,
                            color: AppTheme.textTertiary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${l10n.tr('class_code')}: ',
                            style: AppTheme.bodySmall
                                .copyWith(color: AppTheme.textTertiary),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color:
                                  AppTheme.primaryColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              classModel.classCode,
                              style: AppTheme.bodySmall.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryColor,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Copy code button
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () => _copyClassCode(classModel.classCode),
                      tooltip: l10n.tr('copy_class_code'),
                      visualDensity: VisualDensity.compact,
                    ),
                    // Share button
                    IconButton(
                      icon: const Icon(Icons.share_rounded, size: 18),
                      onPressed: () => _shareClassCode(
                          classModel.classCode, classModel.name),
                      tooltip: l10n.tr('share_class_code'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.people_rounded,
                      size: 16,
                      color: AppTheme.textTertiary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n
                          .tr('student_count')
                          .replaceAll('{count}', '${classModel.studentCount}'),
                      style: AppTheme.bodySmall
                          .copyWith(color: AppTheme.textTertiary),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStudentClassCard(ClassEnrollment enrollment) {
    final l10n = LocalizationService.instance;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: AppTheme.cardDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.go('/class/${enrollment.classId}'),
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.accentGreen.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.school_rounded,
                    color: AppTheme.accentGreen,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        enrollment.classNameSnapshot.isNotEmpty
                            ? enrollment.classNameSnapshot
                            : l10n.tr('unknown_class'),
                        style: AppTheme.bodyLarge
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (enrollment.subjectSnapshot != null &&
                          enrollment.subjectSnapshot!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          enrollment.subjectSnapshot!,
                          style: AppTheme.bodySmall
                              .copyWith(color: AppTheme.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppTheme.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInvitationCard(UsernameInvite invite) {
    final l10n = LocalizationService.instance;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppTheme.accentYellow.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        border: Border.all(
          color: AppTheme.accentYellow.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.accentYellow.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.mail_rounded,
                    color: AppTheme.accentYellow,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('class_invitation'),
                        style: AppTheme.bodySmall.copyWith(
                          color: AppTheme.accentYellow,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        invite.className,
                        style: AppTheme.bodyLarge
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.person_rounded,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  l10n.tr('invited_by').replaceAll(
                    '{name}',
                    invite.teacherDisplayName ?? l10n.tr('teacher'),
                  ),
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _declineInvitation(invite),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textSecondary,
                      side: BorderSide(color: AppTheme.textTertiary),
                    ),
                    child: Text(l10n.tr('decline')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _acceptInvitation(invite),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentGreen,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(l10n.tr('accept')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _acceptInvitation(UsernameInvite invite) async {
    final l10n = LocalizationService.instance;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await _classService.acceptUsernameInvitation(
        inviteId: invite.id,
        userId: user.uid,
        studentHandle: UserDataService.instance.getDisplayName(),
      );

      AppHaptics.success();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('joined_class_success').replaceAll('{class}', invite.className)),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
        _loadData();
      }
    } catch (e) {
      debugPrint('MyClassPage: Error accepting invitation - $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('invitation_accept_error')),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _declineInvitation(UsernameInvite invite) async {
    final l10n = LocalizationService.instance;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.tr('decline_invitation')),
        content: Text(l10n.tr('decline_invitation_confirm').replaceAll('{class}', invite.className)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.tr('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(l10n.tr('decline')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _classService.declineUsernameInvitation(
        inviteId: invite.id,
        userId: user.uid,
      );

      AppHaptics.light();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('invitation_declined')),
            behavior: SnackBarBehavior.floating,
          ),
        );
        _loadData();
      }
    } catch (e) {
      debugPrint('MyClassPage: Error declining invitation - $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('invitation_decline_error')),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}
