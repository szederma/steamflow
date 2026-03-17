// lib/pages/education/assignments/teacher_assignments_tab.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/education/education_models.dart';
import '../../../services/assignment_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';

/// Teacher's assignment list tab showing active, past due, and archived assignments
class TeacherAssignmentsTab extends StatefulWidget {
  final String classId;
  final VoidCallback? onCreateAssignment;
  final Function(Assignment)? onAssignmentTap;

  const TeacherAssignmentsTab({
    super.key,
    required this.classId,
    this.onCreateAssignment,
    this.onAssignmentTap,
  });

  @override
  State<TeacherAssignmentsTab> createState() => _TeacherAssignmentsTabState();
}

class _TeacherAssignmentsTabState extends State<TeacherAssignmentsTab> {
  final AssignmentService _assignmentService = AssignmentService();
  StreamSubscription<List<Assignment>>? _assignmentsSub;
  
  List<Assignment> _assignments = [];
  bool _isLoading = true;
  bool _showArchived = false;

  @override
  void initState() {
    super.initState();
    _subscribeToAssignments();
  }

  @override
  void dispose() {
    _assignmentsSub?.cancel();
    super.dispose();
  }

  void _subscribeToAssignments() {
    _assignmentsSub?.cancel();
    _assignmentsSub = _assignmentService.watchClassAssignments(widget.classId).listen(
      (assignments) {
        if (mounted) {
          setState(() {
            _assignments = assignments;
            _isLoading = false;
          });
        }
      },
      onError: (e) {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      },
    );
  }

  List<Assignment> get _activeAssignments => _assignments
      .where((a) => a.status != AssignmentStatus.archived && !a.isPastDue)
      .toList();

  List<Assignment> get _pastDueAssignments => _assignments
      .where((a) => a.status != AssignmentStatus.archived && a.isPastDue)
      .toList();

  List<Assignment> get _archivedAssignments => _assignments
      .where((a) => a.status == AssignmentStatus.archived)
      .toList();

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_assignments.isEmpty) {
      return _buildEmptyState(l10n);
    }

    return RefreshIndicator(
      onRefresh: () async {
        _subscribeToAssignments();
        await Future.delayed(const Duration(milliseconds: 500));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Active assignments
          if (_activeAssignments.isNotEmpty) ...[
            _buildSectionHeader(
              l10n.tr('active_assignments'),
              Icons.assignment_rounded,
              AppTheme.successColor,
              count: _activeAssignments.length,
            ),
            const SizedBox(height: 12),
            ..._activeAssignments.map((a) => _AssignmentCard(
              assignment: a,
              onTap: () => widget.onAssignmentTap?.call(a),
              onArchive: () => _archiveAssignment(a),
              onDelete: () => _confirmDeleteAssignment(a),
            )),
            const SizedBox(height: 24),
          ],

          // Past due assignments
          if (_pastDueAssignments.isNotEmpty) ...[
            _buildSectionHeader(
              l10n.tr('past_due'),
              Icons.warning_rounded,
              AppTheme.warningColor,
              count: _pastDueAssignments.length,
            ),
            const SizedBox(height: 12),
            ..._pastDueAssignments.map((a) => _AssignmentCard(
              assignment: a,
              onTap: () => widget.onAssignmentTap?.call(a),
              onArchive: () => _archiveAssignment(a),
              onDelete: () => _confirmDeleteAssignment(a),
              isPastDue: true,
            )),
            const SizedBox(height: 24),
          ],

          // Archived toggle
          if (_archivedAssignments.isNotEmpty) ...[
            InkWell(
              onTap: () => setState(() => _showArchived = !_showArchived),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      _showArchived 
                          ? Icons.keyboard_arrow_down_rounded 
                          : Icons.keyboard_arrow_right_rounded,
                      color: Colors.white.withValues(alpha:0.5),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${l10n.tr('archived')} (${_archivedAssignments.length})',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha:0.5),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_showArchived) ...[
              const SizedBox(height: 12),
              ..._archivedAssignments.map((a) => _AssignmentCard(
                assignment: a,
                onTap: () => widget.onAssignmentTap?.call(a),
                onUnarchive: () => _unarchiveAssignment(a),
                onDelete: () => _confirmDeleteAssignment(a),
                isArchived: true,
              )),
            ],
          ],

          // Spacer for FAB
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildEmptyState(LocalizationService l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha:0.1),
                borderRadius: BorderRadius.circular(100),
              ),
              child: Icon(
                Icons.assignment_outlined,
                size: 64,
                color: AppTheme.primaryColor,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              l10n.tr('no_assignments_yet'),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('create_first_assignment_hint'),
              style: TextStyle(
                color: Colors.white.withValues(alpha:0.6),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: widget.onCreateAssignment,
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.tr('create_assignment')),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    String title,
    IconData icon,
    Color color, {
    int? count,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha:0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha:0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              count.toString(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _archiveAssignment(Assignment assignment) async {
    try {
      await _assignmentService.archiveAssignment(widget.classId, assignment.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${assignment.title} archived'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => _unarchiveAssignment(assignment),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to archive: $e')),
        );
      }
    }
  }

  Future<void> _unarchiveAssignment(Assignment assignment) async {
    try {
      await _assignmentService.unarchiveAssignment(widget.classId, assignment.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to unarchive: $e')),
        );
      }
    }
  }

  Future<void> _confirmDeleteAssignment(Assignment assignment) async {
    final l10n = LocalizationService.instance;
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        title: Text(l10n.tr('delete_assignment')),
        content: Text(
          '${l10n.tr('delete_assignment_confirm')} "${assignment.title}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            child: Text(l10n.tr('delete')),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _assignmentService.deleteAssignment(widget.classId, assignment.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${assignment.title} deleted')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete: $e')),
          );
        }
      }
    }
  }
}

/// Card showing an individual assignment
class _AssignmentCard extends StatelessWidget {
  final Assignment assignment;
  final VoidCallback? onTap;
  final VoidCallback? onArchive;
  final VoidCallback? onUnarchive;
  final VoidCallback? onDelete;
  final bool isPastDue;
  final bool isArchived;

  const _AssignmentCard({
    required this.assignment,
    this.onTap,
    this.onArchive,
    this.onUnarchive,
    this.onDelete,
    this.isPastDue = false,
    this.isArchived = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final dateFormat = DateFormat.MMMd().add_jm();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isArchived
            ? Colors.white.withValues(alpha:0.02)
            : Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPastDue
              ? AppTheme.warningColor.withValues(alpha:0.3)
              : Colors.white.withValues(alpha:0.1),
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row
                Row(
                  children: [
                    // Status indicator
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _getStatusColor(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    
                    // Title
                    Expanded(
                      child: Text(
                        assignment.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: isArchived 
                              ? Colors.white.withValues(alpha:0.5) 
                              : Colors.white,
                        ),
                      ),
                    ),

                    // Status badge
                    _buildStatusBadge(l10n),

                    // More menu
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: Colors.white.withValues(alpha:0.5),
                        size: 20,
                      ),
                      color: AppTheme.cardElevated,
                      onSelected: (value) {
                        switch (value) {
                          case 'archive':
                            onArchive?.call();
                            break;
                          case 'unarchive':
                            onUnarchive?.call();
                            break;
                          case 'delete':
                            onDelete?.call();
                            break;
                        }
                      },
                      itemBuilder: (context) => [
                        if (!isArchived)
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
                        if (isArchived)
                          PopupMenuItem(
                            value: 'unarchive',
                            child: Row(
                              children: [
                                const Icon(Icons.unarchive_rounded, size: 20),
                                const SizedBox(width: 12),
                                Text(l10n.tr('unarchive')),
                              ],
                            ),
                          ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_rounded, 
                                size: 20, 
                                color: AppTheme.errorColor,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                l10n.tr('delete'),
                                style: TextStyle(color: AppTheme.errorColor),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Info row
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    // Exercise count
                    _buildInfoChip(
                      Icons.list_alt_rounded,
                      '${assignment.exerciseIds.length} ${l10n.tr('exercises')}',
                    ),

                    // Due date
                    if (assignment.dueAt != null)
                      _buildInfoChip(
                        Icons.schedule_rounded,
                        dateFormat.format(assignment.dueAt!),
                        color: isPastDue ? AppTheme.warningColor : null,
                      ),
                  ],
                ),

                // Stats row (if published)
                if (assignment.isPublished && assignment.statsCache != null) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      // Completion rate
                      _buildStatChip(
                        '${assignment.statsCache!.submittedCount}/${assignment.statsCache!.totalStudents}',
                        l10n.tr('submitted'),
                        AppTheme.successColor,
                      ),
                      // Average score
                      if (assignment.statsCache!.submittedCount > 0)
                        _buildStatChip(
                          '${assignment.statsCache!.avgScore.toStringAsFixed(0)}%',
                          l10n.tr('avg_score'),
                          AppTheme.primaryColor,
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

  Color _getStatusColor() {
    if (isArchived) return Colors.grey;
    if (assignment.isDraft) return AppTheme.warningColor;
    if (isPastDue) return AppTheme.errorColor;
    return AppTheme.successColor;
  }

  Widget _buildStatusBadge(LocalizationService l10n) {
    String text;
    Color color;

    if (isArchived) {
      text = l10n.tr('archived');
      color = Colors.grey;
    } else if (assignment.isDraft) {
      text = l10n.tr('draft');
      color = AppTheme.warningColor;
    } else if (isPastDue) {
      text = l10n.tr('past_due');
      color = AppTheme.errorColor;
    } else {
      text = l10n.tr('published');
      color = AppTheme.successColor;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.15),
        borderRadius: BorderRadius.circular(6),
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

  Widget _buildInfoChip(IconData icon, String text, {Color? color}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color ?? Colors.white.withValues(alpha:0.5)),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            color: color ?? Colors.white.withValues(alpha:0.6),
          ),
        ),
      ],
    );
  }

  Widget _buildStatChip(String value, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color.withValues(alpha:0.8),
            ),
          ),
        ],
      ),
    );
  }
}
