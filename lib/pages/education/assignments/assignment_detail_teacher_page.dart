// lib/pages/education/assignments/assignment_detail_teacher_page.dart
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/education/education_models.dart';
import '../../../services/assignment_service.dart';
import '../../../services/stats_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';

/// Teacher's view of assignment detail with stats dashboard
class AssignmentDetailTeacherPage extends StatefulWidget {
  final String classId;
  final String assignmentId;
  final Function(String studentUid)? onStudentTap;

  const AssignmentDetailTeacherPage({
    super.key,
    required this.classId,
    required this.assignmentId,
    this.onStudentTap,
  });

  @override
  State<AssignmentDetailTeacherPage> createState() =>
      _AssignmentDetailTeacherPageState();
}

class _AssignmentDetailTeacherPageState
    extends State<AssignmentDetailTeacherPage> {
  final AssignmentService _assignmentService = AssignmentService();
  final StatsService _statsService = StatsService();

  StreamSubscription<Assignment?>? _assignmentSub;
  StreamSubscription<List<Submission>>? _submissionsSub;

  Assignment? _assignment;
  List<Submission> _submissions = [];
  Map<String, String> _studentNames = {}; // uid -> displayName
  bool _isLoading = true;
  String _sortBy = 'name'; // name, score, status, time
  bool _sortAsc = true;
  String _filterStatus = 'all'; // all, notStarted, inProgress, submitted, graded

  @override
  void initState() {
    super.initState();
    _subscribeToData();
  }

  @override
  void dispose() {
    _assignmentSub?.cancel();
    _submissionsSub?.cancel();
    super.dispose();
  }

  void _subscribeToData() {
    // Watch assignment
    _assignmentSub?.cancel();
    _assignmentSub = _assignmentService
        .watchAssignment(widget.classId, widget.assignmentId)
        .listen(
      (assignment) {
        if (mounted) {
          setState(() {
            _assignment = assignment;
            _isLoading = false;
          });
        }
      },
      onError: (e) {
        if (mounted) setState(() => _isLoading = false);
      },
    );

    // Watch submissions (gradebook view)
    _loadGradebook();
  }

  Future<void> _loadGradebook() async {
    try {
      // First, get the class members to get student UIDs
      // For now, we'll get submissions directly from the assignment
      final submissionsSnapshot = await _assignmentService.getSubmissionsForAssignment(
        classId: widget.classId,
        assignmentId: widget.assignmentId,
      );
      if (mounted) {
        setState(() {
          _submissions = submissionsSnapshot;
          // Build student names map (TODO: fetch from class members)
          for (final s in submissionsSnapshot) {
            _studentNames[s.studentUid] = s.studentUid; // Placeholder
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading gradebook: $e');
    }
  }

  List<Submission> get _filteredSubmissions {
    var result = List<Submission>.from(_submissions);

    // Filter
    if (_filterStatus != 'all') {
      result = result.where((s) {
        switch (_filterStatus) {
          case 'notStarted':
            return s.status == SubmissionStatus.notStarted;
          case 'inProgress':
            return s.status == SubmissionStatus.inProgress;
          case 'submitted':
            return s.status == SubmissionStatus.submitted;
          case 'graded':
            return s.status == SubmissionStatus.graded;
          default:
            return true;
        }
      }).toList();
    }

    // Sort
    result.sort((a, b) {
      int cmp;
      switch (_sortBy) {
        case 'name':
          cmp = (_studentNames[a.studentUid] ?? '')
              .compareTo(_studentNames[b.studentUid] ?? '');
          break;
        case 'score':
          cmp = a.score.compareTo(b.score);
          break;
        case 'status':
          cmp = a.status.index.compareTo(b.status.index);
          break;
        case 'time':
          cmp = a.lastActivityAt.compareTo(b.lastActivityAt);
          break;
        default:
          cmp = 0;
      }
      return _sortAsc ? cmp : -cmp;
    });

    return result;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.surfaceColor,
        appBar: AppBar(backgroundColor: AppTheme.surfaceColor),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_assignment == null) {
      return Scaffold(
        backgroundColor: AppTheme.surfaceColor,
        appBar: AppBar(backgroundColor: AppTheme.surfaceColor),
        body: Center(
          child: Text(
            l10n.tr('assignment_not_found'),
            style: TextStyle(color: Colors.white.withValues(alpha:0.6)),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: CustomScrollView(
            slivers: [
              // App bar
              _buildAppBar(l10n),

              // Stats header
              SliverToBoxAdapter(
                child: _buildStatsHeader(l10n),
              ),

              // Filter and sort row
              SliverToBoxAdapter(
                child: _buildFilterSortRow(l10n),
              ),

              // Student list
              _buildStudentList(l10n),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(LocalizationService l10n) {
    final dateFormat = DateFormat.MMMd().add_jm();

    return SliverAppBar(
      backgroundColor: AppTheme.surfaceColor,
      expandedHeight: 140,
      pinned: true,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          padding: const EdgeInsets.fromLTRB(16, 100, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Row(
                children: [
                  // Status badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _getStatusColor().withValues(alpha:0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _getStatusLabel(l10n),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _getStatusColor(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Due date
                  if (_assignment!.dueAt != null)
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: _assignment!.isPastDue
                              ? AppTheme.warningColor
                              : Colors.white.withValues(alpha:0.5),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          dateFormat.format(_assignment!.dueAt!),
                          style: TextStyle(
                            fontSize: 12,
                            color: _assignment!.isPastDue
                                ? AppTheme.warningColor
                                : Colors.white.withValues(alpha:0.6),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _assignment!.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.edit_rounded),
          onPressed: _editAssignment,
          tooltip: l10n.tr('edit'),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded),
          color: AppTheme.cardElevated,
          onSelected: _handleMenuAction,
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'refresh_stats',
              child: Row(
                children: [
                  const Icon(Icons.refresh_rounded, size: 20),
                  const SizedBox(width: 12),
                  Text(l10n.tr('refresh_stats')),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'export',
              child: Row(
                children: [
                  const Icon(Icons.download_rounded, size: 20),
                  const SizedBox(width: 12),
                  Text(l10n.tr('export_grades')),
                ],
              ),
            ),
            const PopupMenuDivider(),
            if (_assignment!.status != AssignmentStatus.archived)
              PopupMenuItem(
                value: 'archive',
                child: Row(
                  children: [
                    const Icon(Icons.archive_rounded, size: 20),
                    const SizedBox(width: 12),
                    Text(l10n.tr('archive')),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Color _getStatusColor() {
    if (_assignment!.status == AssignmentStatus.archived) return Colors.grey;
    if (_assignment!.isDraft) return AppTheme.warningColor;
    if (_assignment!.isPastDue) return AppTheme.errorColor;
    return AppTheme.successColor;
  }

  String _getStatusLabel(LocalizationService l10n) {
    if (_assignment!.status == AssignmentStatus.archived) {
      return l10n.tr('archived');
    }
    if (_assignment!.isDraft) return l10n.tr('draft');
    if (_assignment!.isPastDue) return l10n.tr('past_due');
    return l10n.tr('published');
  }

  Widget _buildStatsHeader(LocalizationService l10n) {
    final stats = _assignment!.statsCache;
    final totalStudents = stats?.totalStudents ?? _submissions.length;
    final submittedCount = stats?.submittedCount ?? 
        _submissions.where((s) => s.status == SubmissionStatus.submitted || 
                                  s.status == SubmissionStatus.graded).length;
    final gradedCount = _submissions.where((s) => s.status == SubmissionStatus.graded).length;
    final avgScore = stats?.avgScore ?? 0.0;
    final completionRate = totalStudents > 0 
        ? submittedCount / totalStudents 
        : 0.0;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha:0.08)),
      ),
      child: Column(
        children: [
          // Top row: completion donut + main stats
          Row(
            children: [
              // Completion donut
              SizedBox(
                width: 100,
                height: 100,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(100, 100),
                      painter: _DonutPainter(
                        completionRate: completionRate,
                        strokeWidth: 10,
                        backgroundColor: Colors.white.withValues(alpha:0.1),
                        foregroundColor: AppTheme.successColor,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(completionRate * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          l10n.tr('submitted'),
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha:0.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              
              // Stats grid
              Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatItem(
                            l10n.tr('total_students'),
                            totalStudents.toString(),
                            Icons.people_rounded,
                            AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildStatItem(
                            l10n.tr('submitted'),
                            submittedCount.toString(),
                            Icons.check_circle_rounded,
                            AppTheme.successColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatItem(
                            l10n.tr('graded'),
                            gradedCount.toString(),
                            Icons.grading_rounded,
                            AppTheme.accentPurple,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildStatItem(
                            l10n.tr('avg_score'),
                            submittedCount > 0 
                                ? '${avgScore.toStringAsFixed(0)}%'
                                : '—',
                            Icons.analytics_rounded,
                            AppTheme.warningColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color: color.withValues(alpha:0.8),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSortRow(LocalizationService l10n) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // Filter dropdown
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha:0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha:0.1)),
            ),
            child: DropdownButton<String>(
              value: _filterStatus,
              dropdownColor: AppTheme.cardElevated,
              underline: const SizedBox(),
              icon: Icon(
                Icons.filter_list_rounded,
                color: Colors.white.withValues(alpha:0.5),
                size: 18,
              ),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              onChanged: (value) {
                if (value != null) setState(() => _filterStatus = value);
              },
              items: [
                DropdownMenuItem(
                  value: 'all',
                  child: Text(l10n.tr('all_students')),
                ),
                DropdownMenuItem(
                  value: 'notStarted',
                  child: Text(l10n.tr('not_started')),
                ),
                DropdownMenuItem(
                  value: 'inProgress',
                  child: Text(l10n.tr('in_progress')),
                ),
                DropdownMenuItem(
                  value: 'submitted',
                  child: Text(l10n.tr('submitted')),
                ),
                DropdownMenuItem(
                  value: 'graded',
                  child: Text(l10n.tr('graded')),
                ),
              ],
            ),
          ),

          const Spacer(),

          // Sort dropdown
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha:0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha:0.1)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<String>(
                  value: _sortBy,
                  dropdownColor: AppTheme.cardElevated,
                  underline: const SizedBox(),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  onChanged: (value) {
                    if (value != null) setState(() => _sortBy = value);
                  },
                  items: [
                    DropdownMenuItem(
                      value: 'name',
                      child: Text(l10n.tr('sort_by_name')),
                    ),
                    DropdownMenuItem(
                      value: 'score',
                      child: Text(l10n.tr('sort_by_score')),
                    ),
                    DropdownMenuItem(
                      value: 'status',
                      child: Text(l10n.tr('sort_by_status')),
                    ),
                    DropdownMenuItem(
                      value: 'time',
                      child: Text(l10n.tr('sort_by_time')),
                    ),
                  ],
                ),
                InkWell(
                  onTap: () => setState(() => _sortAsc = !_sortAsc),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      _sortAsc
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      color: Colors.white.withValues(alpha:0.5),
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentList(LocalizationService l10n) {
    final submissions = _filteredSubmissions;

    if (submissions.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.person_search_rounded,
                size: 48,
                color: Colors.white.withValues(alpha:0.2),
              ),
              const SizedBox(height: 16),
              Text(
                _filterStatus == 'all'
                    ? l10n.tr('no_students_enrolled')
                    : l10n.tr('no_matching_students'),
                style: TextStyle(color: Colors.white.withValues(alpha:0.5)),
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final submission = submissions[index];
            final studentName = _studentNames[submission.studentUid] ?? 
                submission.studentUid;
            
            return _StudentSubmissionCard(
              submission: submission,
              studentName: studentName,
              assignment: _assignment!,
              onTap: () => widget.onStudentTap?.call(submission.studentUid),
              onGrade: () => _showGradeDialog(submission, studentName),
            );
          },
          childCount: submissions.length,
        ),
      ),
    );
  }

  void _editAssignment() {
    // TODO: Navigate to edit page
    // context.push('/class/${widget.classId}/assignment/${widget.assignmentId}/edit');
  }

  void _handleMenuAction(String action) async {
    switch (action) {
      case 'refresh_stats':
        await _statsService.updateAssignmentStatsCache(
          classId: widget.classId,
          assignmentId: widget.assignmentId,
          totalStudents: _submissions.length,
        );
        _loadGradebook();
        break;
      case 'export':
        // TODO: Implement export
        break;
      case 'archive':
        await _assignmentService.archiveAssignment(
          widget.classId,
          widget.assignmentId,
        );
        if (mounted) Navigator.of(context).pop();
        break;
    }
  }

  void _showGradeDialog(Submission submission, String studentName) {
    final l10n = LocalizationService.instance;
    final scoreController = TextEditingController(
      text: submission.score.toString(),
    );
    final feedbackController = TextEditingController(
      text: submission.feedback ?? '',
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        title: Text('${l10n.tr('grade')}: $studentName'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: scoreController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: l10n.tr('score_percent'),
                hintText: '0-100',
                filled: true,
                fillColor: Colors.white.withValues(alpha:0.05),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: feedbackController,
              maxLines: 3,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: l10n.tr('feedback_optional'),
                filled: true,
                fillColor: Colors.white.withValues(alpha:0.05),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            onPressed: () async {
              final score = double.tryParse(scoreController.text);
              if (score != null && score >= 0 && score <= 100) {
                // TODO: Call submission service to grade
                Navigator.of(context).pop();
                _loadGradebook();
              }
            },
            child: Text(l10n.tr('save_grade')),
          ),
        ],
      ),
    );
  }
}

/// Card showing a student's submission status
class _StudentSubmissionCard extends StatelessWidget {
  final Submission submission;
  final String studentName;
  final Assignment assignment;
  final VoidCallback? onTap;
  final VoidCallback? onGrade;

  const _StudentSubmissionCard({
    required this.submission,
    required this.studentName,
    required this.assignment,
    this.onTap,
    this.onGrade,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final completedCount = submission.exerciseProgress.values
        .where((p) => p.status == ExerciseProgressStatus.completed)
        .length;
    final totalExercises = assignment.exerciseIds.length;
    final progress = totalExercises > 0 ? completedCount / totalExercises : 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha:0.08)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Avatar
                CircleAvatar(
                  backgroundColor: _getStatusColor().withValues(alpha:0.2),
                  child: Text(
                    studentName.isNotEmpty ? studentName[0].toUpperCase() : '?',
                    style: TextStyle(
                      color: _getStatusColor(),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // Name and status
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        studentName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _buildStatusChip(l10n),
                          const SizedBox(width: 8),
                          // Progress
                          Text(
                            '$completedCount/$totalExercises',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha:0.5),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Score or grade button
                if (submission.status == SubmissionStatus.graded)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _getScoreColor(submission.percentage).withValues(alpha:0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${submission.percentage.toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _getScoreColor(submission.percentage),
                      ),
                    ),
                  )
                else if (submission.status == SubmissionStatus.submitted)
                  TextButton(
                    onPressed: onGrade,
                    child: Text(l10n.tr('grade')),
                  )
                else
                  // Progress bar
                  SizedBox(
                    width: 60,
                    child: Column(
                      children: [
                        LinearProgressIndicator(
                          value: progress,
                          backgroundColor: Colors.white.withValues(alpha:0.1),
                          valueColor: AlwaysStoppedAnimation(_getStatusColor()),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${(progress * 100).toStringAsFixed(0)}%',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha:0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _getStatusColor() {
    switch (submission.status) {
      case SubmissionStatus.notStarted:
        return Colors.grey;
      case SubmissionStatus.inProgress:
        return AppTheme.warningColor;
      case SubmissionStatus.submitted:
        return AppTheme.primaryColor;
      case SubmissionStatus.graded:
        return AppTheme.successColor;
    }
  }

  Widget _buildStatusChip(LocalizationService l10n) {
    String label;
    switch (submission.status) {
      case SubmissionStatus.notStarted:
        label = l10n.tr('not_started');
        break;
      case SubmissionStatus.inProgress:
        label = l10n.tr('in_progress');
        break;
      case SubmissionStatus.submitted:
        label = l10n.tr('submitted');
        break;
      case SubmissionStatus.graded:
        label = l10n.tr('graded');
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: _getStatusColor().withValues(alpha:0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: _getStatusColor(),
        ),
      ),
    );
  }

  Color _getScoreColor(double score) {
    if (score >= 90) return AppTheme.successColor;
    if (score >= 70) return AppTheme.primaryColor;
    if (score >= 50) return AppTheme.warningColor;
    return AppTheme.errorColor;
  }
}

/// Custom painter for the donut chart
class _DonutPainter extends CustomPainter {
  final double completionRate;
  final double strokeWidth;
  final Color backgroundColor;
  final Color foregroundColor;

  _DonutPainter({
    required this.completionRate,
    required this.strokeWidth,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Background circle
    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);

    // Foreground arc
    if (completionRate > 0) {
      final fgPaint = Paint()
        ..color = foregroundColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * completionRate,
        false,
        fgPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.completionRate != completionRate;
  }
}
