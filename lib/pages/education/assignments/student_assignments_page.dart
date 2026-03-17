// lib/pages/education/assignments/student_assignments_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../../models/education/education_models.dart';
import '../../../services/assignment_service.dart';
import '../../../services/class_service.dart';
import '../../../theme/app_theme.dart';
import '../../../services/localization_service.dart';

/// Student's unified "To-Do" page showing assignments across all enrolled classes
class StudentAssignmentsPage extends StatefulWidget {
  final Function(String classId, Assignment assignment)? onAssignmentTap;

  const StudentAssignmentsPage({
    super.key,
    this.onAssignmentTap,
  });

  @override
  State<StudentAssignmentsPage> createState() => _StudentAssignmentsPageState();
}

class _StudentAssignmentsPageState extends State<StudentAssignmentsPage>
    with SingleTickerProviderStateMixin {
  final AssignmentService _assignmentService = AssignmentService();
  final ClassService _classService = ClassService();
  late TabController _tabController;

  List<AssignmentWithSubmission> _toDoItems = [];
  Map<String, String> _classNames = {}; // classId -> className
  bool _isLoading = true;
  String? _error;

  // Filters
  String _filterClass = 'all';
  Set<String> _availableClassIds = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadAssignments();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAssignments() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Not authenticated');

      // Get enrolled class IDs
      final enrolledClasses = await _classService.getStudentEnrolledClasses(user.uid);
      final classIds = enrolledClasses.map((c) => c.id).toList();
      
      // Build class names map
      final classNames = <String, String>{};
      for (final c in enrolledClasses) {
        classNames[c.id] = c.name;
      }

      final items = await _assignmentService.getStudentAllAssignments(
        studentUid: user.uid,
        classIds: classIds,
      );

      if (mounted) {
        setState(() {
          _toDoItems = items;
          _classNames = classNames;
          _availableClassIds = classIds.toSet();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  List<AssignmentWithSubmission> get _filteredItems {
    if (_filterClass == 'all') return _toDoItems;
    return _toDoItems.where((item) => item.assignment.classId == _filterClass).toList();
  }

  List<AssignmentWithSubmission> get _upcomingItems => _filteredItems
      .where((item) {
        return !item.assignment.isPastDue && !item.isSubmitted;
      })
      .toList()
    ..sort((a, b) {
      final aDue = a.assignment.dueAt ?? DateTime(2100);
      final bDue = b.assignment.dueAt ?? DateTime(2100);
      return aDue.compareTo(bDue);
    });

  List<AssignmentWithSubmission> get _pastDueItems => _filteredItems
      .where((item) {
        return item.assignment.isPastDue && !item.isSubmitted;
      })
      .toList();

  List<AssignmentWithSubmission> get _completedItems => _filteredItems
      .where((item) => item.isSubmitted)
      .toList()
    ..sort((a, b) {
      final aTime = a.submission?.submittedAt ?? DateTime(1900);
      final bTime = b.submission?.submittedAt ?? DateTime(1900);
      return bTime.compareTo(aTime); // Most recent first
    });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        backgroundColor: AppTheme.surfaceColor,
        title: Text(l10n.tr('my_assignments')),
        actions: [
          // Class filter
          if (_availableClassIds.isNotEmpty)
            PopupMenuButton<String>(
              icon: const Icon(Icons.filter_list_rounded),
              color: AppTheme.cardElevated,
              initialValue: _filterClass,
              onSelected: (value) => setState(() => _filterClass = value),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'all',
                  child: Row(
                    children: [
                      Icon(
                        _filterClass == 'all'
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 18,
                        color: _filterClass == 'all'
                            ? AppTheme.primaryColor
                            : Colors.white.withValues(alpha:0.5),
                      ),
                      const SizedBox(width: 12),
                      Text(l10n.tr('all_classes')),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                ..._availableClassIds.map((classId) => PopupMenuItem(
                  value: classId,
                  child: Row(
                    children: [
                      Icon(
                        _filterClass == classId
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 18,
                        color: _filterClass == classId
                            ? AppTheme.primaryColor
                            : Colors.white.withValues(alpha:0.5),
                      ),
                      const SizedBox(width: 12),
                      Text(_classNames[classId] ?? classId),
                    ],
                  ),
                )),
              ],
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAssignments,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.primaryColor,
          tabs: [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.tr('upcoming')),
                  if (_upcomingItems.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    _buildBadge(_upcomingItems.length, AppTheme.primaryColor),
                  ],
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.tr('past_due')),
                  if (_pastDueItems.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    _buildBadge(_pastDueItems.length, AppTheme.warningColor),
                  ],
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.tr('completed')),
                  if (_completedItems.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    _buildBadge(_completedItems.length, AppTheme.successColor),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _buildErrorState()
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildAssignmentList(_upcomingItems, 'upcoming'),
                        _buildAssignmentList(_pastDueItems, 'pastDue'),
                        _buildAssignmentList(_completedItems, 'completed'),
                      ],
                    ),
        ),
      ),
    );
  }

  Widget _buildBadge(int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count.toString(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    final l10n = LocalizationService.instance;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 48,
            color: AppTheme.errorColor,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.tr('error_loading_assignments'),
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _loadAssignments,
            child: Text(l10n.tr('retry')),
          ),
        ],
      ),
    );
  }

  Widget _buildAssignmentList(List<AssignmentWithSubmission> items, String type) {
    final l10n = LocalizationService.instance;

    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              type == 'completed'
                  ? Icons.task_alt_rounded
                  : Icons.assignment_outlined,
              size: 64,
              color: Colors.white.withValues(alpha:0.2),
            ),
            const SizedBox(height: 16),
            Text(
              type == 'upcoming'
                  ? l10n.tr('no_upcoming_assignments')
                  : type == 'pastDue'
                      ? l10n.tr('no_past_due_assignments')
                      : l10n.tr('no_completed_assignments'),
              style: TextStyle(
                color: Colors.white.withValues(alpha:0.5),
                fontSize: 16,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAssignments,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final assignment = item.assignment;
          final submission = item.submission;
          final className = _classNames[assignment.classId] ?? '';
          final classId = assignment.classId;

          return _StudentAssignmentCard(
            assignment: assignment,
            submission: submission,
            className: className,
            onTap: () => widget.onAssignmentTap?.call(classId, assignment),
            showCompleted: type == 'completed',
          );
        },
      ),
    );
  }
}

/// Card showing an assignment for the student
class _StudentAssignmentCard extends StatelessWidget {
  final Assignment assignment;
  final Submission? submission;
  final String className;
  final VoidCallback? onTap;
  final bool showCompleted;

  const _StudentAssignmentCard({
    required this.assignment,
    this.submission,
    required this.className,
    this.onTap,
    this.showCompleted = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final dateFormat = DateFormat.MMMd().add_jm();
    final isPastDue = assignment.isPastDue;

    // Calculate progress
    int completedExercises = 0;
    if (submission != null) {
      completedExercises = submission!.exerciseProgress.values
          .where((p) => p.status == ExerciseProgressStatus.completed)
          .length;
    }
    final totalExercises = assignment.exerciseIds.length;
    final progress = totalExercises > 0 ? completedExercises / totalExercises : 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isPastDue && !showCompleted
              ? AppTheme.warningColor.withValues(alpha:0.3)
              : Colors.white.withValues(alpha:0.08),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: class name + due date
                Row(
                  children: [
                    // Class tag
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.accentPurple.withValues(alpha:0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        className,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accentPurple,
                        ),
                      ),
                    ),
                    const Spacer(),
                    // Due date
                    if (assignment.dueAt != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: isPastDue && !showCompleted
                                ? AppTheme.warningColor
                                : Colors.white.withValues(alpha:0.5),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            dateFormat.format(assignment.dueAt!),
                            style: TextStyle(
                              fontSize: 12,
                              color: isPastDue && !showCompleted
                                  ? AppTheme.warningColor
                                  : Colors.white.withValues(alpha:0.6),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),

                const SizedBox(height: 16),

                // Title
                Text(
                  assignment.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),

                if (assignment.description != null &&
                    assignment.description!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    assignment.description!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha:0.6),
                      fontSize: 13,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],

                const SizedBox(height: 16),

                // Progress and status row
                Row(
                  children: [
                    // Exercise count
                    _buildInfoChip(
                      Icons.list_alt_rounded,
                      '$completedExercises/$totalExercises ${l10n.tr('exercises')}',
                    ),
                    const SizedBox(width: 12),

                    // Status
                    if (showCompleted && submission != null)
                      Builder(
                        builder: (context) {
                          final sub = submission!;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _getScoreColor(sub.percentage)
                                  .withValues(alpha:0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.star_rounded,
                                  size: 14,
                                  color: _getScoreColor(sub.percentage),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${sub.percentage.toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _getScoreColor(sub.percentage),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      )
                    else if (submission?.status == SubmissionStatus.submitted)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.successColor.withValues(alpha:0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 14,
                              color: AppTheme.successColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              l10n.tr('submitted'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.successColor,
                              ),
                            ),
                          ],
                        ),
                      ),

                    const Spacer(),

                    // Progress bar (for incomplete)
                    if (!showCompleted && submission != null)
                      SizedBox(
                        width: 80,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${(progress * 100).toStringAsFixed(0)}%',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha:0.5),
                              ),
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(
                              value: progress,
                              backgroundColor: Colors.white.withValues(alpha:0.1),
                              valueColor: AlwaysStoppedAnimation(
                                progress >= 1.0
                                    ? AppTheme.successColor
                                    : AppTheme.primaryColor,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),

                // Time spent (if any)
                if (submission != null && submission!.timeSpentSec > 0) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 14,
                        color: Colors.white.withValues(alpha:0.4),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _formatDuration(submission!.timeSpentSec),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha:0.4),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text) {
    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white.withValues(alpha:0.5)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha:0.6),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Color _getScoreColor(double score) {
    if (score >= 90) return AppTheme.successColor;
    if (score >= 70) return AppTheme.primaryColor;
    if (score >= 50) return AppTheme.warningColor;
    return AppTheme.errorColor;
  }

  String _formatDuration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }
}
