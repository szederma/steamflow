// lib/pages/education/assignments/student_assignment_detail_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../../models/education/education_models.dart';
import '../../../services/assignment_service.dart';
import '../../../services/submission_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';

/// Student's detailed view of an assignment with exercise list
class StudentAssignmentDetailPage extends StatefulWidget {
  final String classId;
  final String assignmentId;
  final Function(String exerciseId)? onExerciseTap;

  const StudentAssignmentDetailPage({
    super.key,
    required this.classId,
    required this.assignmentId,
    this.onExerciseTap,
  });

  @override
  State<StudentAssignmentDetailPage> createState() =>
      _StudentAssignmentDetailPageState();
}

class _StudentAssignmentDetailPageState
    extends State<StudentAssignmentDetailPage> {
  final AssignmentService _assignmentService = AssignmentService();
  final SubmissionService _submissionService = SubmissionService();

  StreamSubscription<Assignment?>? _assignmentSub;
  StreamSubscription<Submission?>? _submissionSub;

  Assignment? _assignment;
  Submission? _submission;
  bool _isLoading = true;
  bool _isSubmitting = false;
  int _elapsedSeconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _subscribeToData();
  }

  @override
  void dispose() {
    _assignmentSub?.cancel();
    _submissionSub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  void _subscribeToData() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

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

    // Watch submission
    _submissionSub?.cancel();
    _submissionSub = _submissionService
        .watchSubmission(
          classId: widget.classId,
          assignmentId: widget.assignmentId,
          studentUid: user.uid,
        )
        .listen(
      (submission) {
        if (mounted) {
          setState(() {
            _submission = submission;
            if (submission != null) {
              _elapsedSeconds = submission.timeSpentSec;
            }
          });
          _updateTimer();
        }
      },
    );
  }

  void _updateTimer() {
    _timer?.cancel();
    if (_submission?.status == SubmissionStatus.inProgress) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() => _elapsedSeconds++);
        }
      });
    }
  }

  int get _completedCount {
    if (_submission == null) return 0;
    return _submission!.exerciseProgress.values
        .where((p) => p.status == ExerciseProgressStatus.completed)
        .length;
  }

  double get _progress {
    if (_assignment == null || _assignment!.exerciseIds.isEmpty) return 0;
    return _completedCount / _assignment!.exerciseIds.length;
  }

  bool get _canSubmit {
    return _submission?.status == SubmissionStatus.inProgress &&
        _completedCount > 0;
  }

  bool get _isCompleted {
    return _submission?.status == SubmissionStatus.submitted ||
        _submission?.status == SubmissionStatus.graded;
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
          constraints: const BoxConstraints(maxWidth: 800),
          child: CustomScrollView(
            slivers: [
              _buildAppBar(l10n),
              SliverToBoxAdapter(child: _buildProgressHeader(l10n)),
              SliverToBoxAdapter(child: _buildDescription(l10n)),
              _buildExerciseList(l10n),
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        ),
      ),
      bottomSheet: _isCompleted ? null : _buildBottomBar(l10n),
    );
  }

  Widget _buildAppBar(LocalizationService l10n) {
    final dateFormat = DateFormat.MMMd().add_jm();

    return SliverAppBar(
      backgroundColor: AppTheme.surfaceColor,
      expandedHeight: 120,
      pinned: true,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          padding: const EdgeInsets.fromLTRB(16, 90, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Row(
                children: [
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
                          '${l10n.tr('due')}: ${dateFormat.format(_assignment!.dueAt!)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: _assignment!.isPastDue
                                ? AppTheme.warningColor
                                : Colors.white.withValues(alpha:0.6),
                          ),
                        ),
                      ],
                    ),
                  const Spacer(),
                  _buildStatusBadge(l10n),
                ],
              ),
            ],
          ),
        ),
        title: Text(
          _assignment!.title,
          style: const TextStyle(fontSize: 18),
        ),
        titlePadding: const EdgeInsets.only(left: 56, bottom: 40, right: 16),
      ),
    );
  }

  Widget _buildStatusBadge(LocalizationService l10n) {
    String text;
    Color color;

    switch (_submission?.status) {
      case SubmissionStatus.notStarted:
      case null:
        text = l10n.tr('not_started');
        color = Colors.grey;
        break;
      case SubmissionStatus.inProgress:
        text = l10n.tr('in_progress');
        color = AppTheme.warningColor;
        break;
      case SubmissionStatus.submitted:
        text = l10n.tr('submitted');
        color = AppTheme.primaryColor;
        break;
      case SubmissionStatus.graded:
        text = l10n.tr('graded');
        color = AppTheme.successColor;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildProgressHeader(LocalizationService l10n) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primaryColor.withValues(alpha:0.15),
            AppTheme.accentPurple.withValues(alpha:0.1),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha:0.1)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Progress circle
              SizedBox(
                width: 80,
                height: 80,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: _progress,
                      strokeWidth: 8,
                      backgroundColor: Colors.white.withValues(alpha:0.1),
                      valueColor: AlwaysStoppedAnimation(
                        _progress >= 1.0
                            ? AppTheme.successColor
                            : AppTheme.primaryColor,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(_progress * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          l10n.tr('complete'),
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

              // Stats
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Exercises completed
                    _buildStatRow(
                      Icons.check_circle_outline_rounded,
                      '$_completedCount / ${_assignment!.exerciseIds.length}',
                      l10n.tr('exercises_done'),
                      AppTheme.successColor,
                    ),
                    const SizedBox(height: 12),
                    // Time spent
                    _buildStatRow(
                      Icons.timer_outlined,
                      _formatDuration(_elapsedSeconds),
                      l10n.tr('time_spent'),
                      AppTheme.primaryColor,
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Grade (if graded)
          if (_submission?.status == SubmissionStatus.graded) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _getScoreColor(_submission!.percentage).withValues(alpha:0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.star_rounded,
                    color: _getScoreColor(_submission!.percentage),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('your_score'),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha:0.6),
                        ),
                      ),
                      Text(
                        '${_submission!.percentage.toStringAsFixed(0)}%',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: _getScoreColor(_submission!.percentage),
                        ),
                      ),
                    ],
                  ),
                  if (_submission!.feedback != null &&
                      _submission!.feedback!.isNotEmpty) ...[
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _showFeedback(l10n),
                      icon: const Icon(Icons.message_rounded, size: 18),
                      label: Text(l10n.tr('feedback')),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatRow(IconData icon, String value, String label, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withValues(alpha:0.5),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDescription(LocalizationService l10n) {
    if (_assignment!.description == null ||
        _assignment!.description!.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.tr('instructions'),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha:0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _assignment!.description!,
              style: TextStyle(
                color: Colors.white.withValues(alpha:0.7),
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildExerciseList(LocalizationService l10n) {
    final exerciseIds = _assignment!.exerciseIds;

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  l10n.tr('exercises'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              );
            }

            final exerciseId = exerciseIds[index - 1];
            final progress = _submission?.exerciseProgress[exerciseId];

            return _ExerciseListItem(
              exerciseId: exerciseId,
              index: index,
              progress: progress,
              isLocked: _isCompleted,
              onTap: () => _handleExerciseTap(exerciseId),
            );
          },
          childCount: exerciseIds.length + 1,
        ),
      ),
    );
  }

  void _handleExerciseTap(String exerciseId) async {
    if (_isCompleted) return;

    // Ensure we have a submission
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // Start assignment if not started
      if (_submission == null ||
          _submission!.status == SubmissionStatus.notStarted) {
        await _submissionService.startAssignment(
          classId: widget.classId,
          assignmentId: widget.assignmentId,
          studentUid: user.uid,
          maxScore: _assignment?.maxScore ?? 100,
          exerciseIds: _assignment?.exerciseIds ?? [],
        );
      }

      // Navigate to exercise
      widget.onExerciseTap?.call(exerciseId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Widget _buildBottomBar(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha:0.1)),
        ),
      ),
      child: SafeArea(
        child: Row(
          children: [
            // Start/Continue button
            if (_submission == null ||
                _submission!.status == SubmissionStatus.notStarted)
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _startAssignment(),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(l10n.tr('start_assignment')),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              )
            else if (_submission!.status == SubmissionStatus.inProgress) ...[
              // Progress indicator
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$_completedCount/${_assignment!.exerciseIds.length} ${l10n.tr('completed')}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha:0.7),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: _progress,
                      backgroundColor: Colors.white.withValues(alpha:0.1),
                      valueColor: AlwaysStoppedAnimation(AppTheme.primaryColor),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Submit button
              FilledButton(
                onPressed: _canSubmit ? _submitAssignment : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.successColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(l10n.tr('submit')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _startAssignment() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await _submissionService.startAssignment(
        classId: widget.classId,
        assignmentId: widget.assignmentId,
        studentUid: user.uid,
        maxScore: _assignment?.maxScore ?? 100,
        exerciseIds: _assignment?.exerciseIds ?? [],
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _submitAssignment() async {
    final l10n = LocalizationService.instance;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Confirm submission
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        title: Text(l10n.tr('submit_assignment')),
        content: Text(
          '$_completedCount/${_assignment!.exerciseIds.length} ${l10n.tr('exercises_completed_confirm')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.successColor,
            ),
            child: Text(l10n.tr('submit')),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isSubmitting = true);

    try {
      await _submissionService.submitAssignment(
        classId: widget.classId,
        assignmentId: widget.assignmentId,
        studentUid: user.uid,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('assignment_submitted')),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showFeedback(LocalizationService l10n) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        title: Text(l10n.tr('teacher_feedback')),
        content: Text(
          _submission!.feedback!,
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.tr('close')),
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
    final secs = seconds % 60;

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    if (minutes > 0) {
      return '${minutes}m ${secs}s';
    }
    return '${secs}s';
  }
}

/// List item for an exercise in the assignment
class _ExerciseListItem extends StatelessWidget {
  final String exerciseId;
  final int index;
  final ExerciseProgress? progress;
  final bool isLocked;
  final VoidCallback? onTap;

  const _ExerciseListItem({
    required this.exerciseId,
    required this.index,
    this.progress,
    this.isLocked = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isCompleted = progress?.status == ExerciseProgressStatus.completed;
    final isInProgress = progress?.status == ExerciseProgressStatus.inProgress;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isCompleted
            ? AppTheme.successColor.withValues(alpha:0.08)
            : Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCompleted
              ? AppTheme.successColor.withValues(alpha:0.3)
              : Colors.white.withValues(alpha:0.08),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isLocked ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Status icon
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isCompleted
                        ? AppTheme.successColor
                        : isInProgress
                            ? AppTheme.warningColor.withValues(alpha:0.2)
                            : Colors.white.withValues(alpha:0.1),
                  ),
                  child: Center(
                    child: isCompleted
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 18,
                          )
                        : Text(
                            index.toString(),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isInProgress
                                  ? AppTheme.warningColor
                                  : Colors.white.withValues(alpha:0.5),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 16),

                // Exercise info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Exercise $index', // TODO: Load actual exercise name
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isLocked
                              ? Colors.white.withValues(alpha:0.5)
                              : Colors.white,
                        ),
                      ),
                      if (progress != null && progress!.attempts > 0)
                        Text(
                          '${progress!.attempts} attempts',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha:0.5),
                          ),
                        ),
                    ],
                  ),
                ),

                // Arrow or lock
                Icon(
                  isLocked
                      ? Icons.lock_rounded
                      : Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: Colors.white.withValues(alpha:0.3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
