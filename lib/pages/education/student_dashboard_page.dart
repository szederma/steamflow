import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../models/education/class_membership.dart';
import '../../models/education/assignment.dart';
import '../../models/education/recommendation.dart';
import '../../services/class_service.dart';
import '../../services/assignment_service.dart';
import '../../services/recommendation_service.dart';

/// Student dashboard showing enrolled classes, assignments, and recommendations
class StudentDashboardPage extends StatefulWidget {
  const StudentDashboardPage({super.key});

  @override
  State<StudentDashboardPage> createState() => _StudentDashboardPageState();
}

class _StudentDashboardPageState extends State<StudentDashboardPage> {
  final ClassService _classService = ClassService();
  final AssignmentService _assignmentService = AssignmentService();
  final RecommendationService _recommendationService = RecommendationService();

  bool _isLoading = true;
  List<ClassEnrollment> _enrollments = [];
  List<Assignment> _upcomingAssignments = [];
  List<StudentRecommendation> _recommendations = [];
  String? _error;

  String? _selectedClassId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Not signed in');
      
      // Load enrollments
      _enrollments = await _classService.getUserEnrollments(user.uid).first;

      // Set default selected class
      if (_enrollments.isNotEmpty && _selectedClassId == null) {
        _selectedClassId = _enrollments.first.classId;
      }

      // Load assignments for selected class
      if (_selectedClassId != null) {
        _upcomingAssignments = await _assignmentService.getPublishedAssignments(_selectedClassId!).first;
      }

      // Load recommendations
      _recommendations = await _recommendationService.generateStudentRecommendations(
        uid: user.uid,
        grade: _enrollments.first.gradeSnapshot ?? 5,
        count: 5,
      );
    } catch (e) {
      _error = 'Failed to load data';
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Learning'),
        actions: [
          IconButton(
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () => context.push('/student/stats'),
            tooltip: 'My Stats',
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: _joinClass,
            tooltip: 'Join a Class',
          ),
        ],
      ),
      body: _buildBody(theme, colorScheme),
    );
  }

  Widget _buildBody(ThemeData theme, ColorScheme colorScheme) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: colorScheme.error),
            const SizedBox(height: 16),
            Text(_error!),
            const SizedBox(height: 16),
            FilledButton(onPressed: _loadData, child: const Text('Retry')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Class switcher (if multiple classes)
            if (_enrollments.length > 1) ...[
              _ClassSwitcher(
                enrollments: _enrollments,
                selectedClassId: _selectedClassId,
                onClassSelected: (classId) {
                  setState(() {
                    _selectedClassId = classId;
                  });
                  _loadData();
                },
              ),
              const SizedBox(height: 24),
            ] else if (_enrollments.length == 1) ...[
              _SingleClassBanner(enrollment: _enrollments.first),
              const SizedBox(height: 24),
            ],

            // Upcoming assignments
            _SectionHeader(
              title: 'Upcoming Assignments',
              icon: Icons.assignment,
              action: _enrollments.isNotEmpty
                  ? TextButton(
                      onPressed: () => context.push('/student/assignments'),
                      child: const Text('See All'),
                    )
                  : null,
            ),
            const SizedBox(height: 12),
            _upcomingAssignments.isEmpty
                ? _EmptyAssignmentsCard(hasClass: _enrollments.isNotEmpty)
                : Column(
                    children: _upcomingAssignments
                        .take(3)
                        .map((a) => _AssignmentCard(
                              assignment: a,
                              onTap: () => _openAssignment(a),
                            ))
                        .toList(),
                  ),
            const SizedBox(height: 24),

            // Recommendations
            _SectionHeader(
              title: 'Recommended for You',
              icon: Icons.lightbulb,
              action: TextButton(
                onPressed: () => context.push('/student/recommendations'),
                child: const Text('More'),
              ),
            ),
            const SizedBox(height: 12),
            _recommendations.isEmpty
                ? _EmptyRecommendationsCard()
                : Column(
                    children: _recommendations
                        .take(3)
                        .map((r) => _RecommendationCard(
                              recommendation: r,
                              onTap: () => _startExercise(r),
                            ))
                        .toList(),
                  ),
            const SizedBox(height: 24),

            // Quick practice button
            if (_enrollments.isEmpty) _JoinClassPrompt(onJoin: _joinClass),
          ],
        ),
      ),
    );
  }

  void _joinClass() {
    context.push('/student/join-class');
  }

  void _openAssignment(Assignment assignment) {
    context.push('/student/class/${assignment.classId}/assignment/${assignment.id}');
  }

  void _startExercise(StudentRecommendation recommendation) {
    context.push('/learn/exercise/${recommendation.exerciseId}');
  }
}

class _ClassSwitcher extends StatelessWidget {
  final List<ClassEnrollment> enrollments;
  final String? selectedClassId;
  final ValueChanged<String> onClassSelected;

  const _ClassSwitcher({
    required this.enrollments,
    required this.selectedClassId,
    required this.onClassSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: enrollments.map((e) {
          final isSelected = e.classId == selectedClassId;
          return Expanded(
            child: GestureDetector(
              onTap: () => onClassSelected(e.classId),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  e.classNameSnapshot.isNotEmpty ? e.classNameSnapshot : 'Class',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isSelected
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _SingleClassBanner extends StatelessWidget {
  final ClassEnrollment enrollment;

  const _SingleClassBanner({required this.enrollment});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withValues(alpha:0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.orange,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.school,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  enrollment.classNameSnapshot.isNotEmpty 
                      ? enrollment.classNameSnapshot 
                      : 'My Class',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (enrollment.subjectSnapshot != null)
                  Text(
                    enrollment.subjectSnapshot!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget? action;

  const _SectionHeader({
    required this.title,
    required this.icon,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const Spacer(),
        if (action != null) action!,
      ],
    );
  }
}

class _EmptyAssignmentsCard extends StatelessWidget {
  final bool hasClass;

  const _EmptyAssignmentsCard({required this.hasClass});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(
            Icons.assignment_outlined,
            size: 48,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            hasClass
                ? 'No assignments right now'
                : 'Join a class to see assignments',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  final Assignment assignment;
  final VoidCallback onTap;

  const _AssignmentCard({required this.assignment, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isDueSoon = assignment.dueAt != null &&
        assignment.dueAt!.difference(DateTime.now()).inDays < 2;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDueSoon
                      ? Colors.orange.withValues(alpha:0.1)
                      : colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.assignment,
                  color: isDueSoon
                      ? Colors.orange
                      : colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      assignment.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.quiz,
                          size: 14,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${assignment.exerciseIds.length} exercises',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (assignment.dueAt != null) ...[
                          const SizedBox(width: 12),
                          Icon(
                            Icons.schedule,
                            size: 14,
                            color: isDueSoon
                                ? Colors.orange
                                : colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatDueDate(assignment.dueAt!),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: isDueSoon
                                  ? Colors.orange
                                  : colorScheme.onSurfaceVariant,
                              fontWeight:
                                  isDueSoon ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDueDate(DateTime date) {
    final now = DateTime.now();
    final diff = date.difference(now);

    if (diff.isNegative) return 'Overdue';
    if (diff.inDays == 0) return 'Due today';
    if (diff.inDays == 1) return 'Due tomorrow';
    if (diff.inDays < 7) return 'Due in ${diff.inDays} days';
    return 'Due ${date.month}/${date.day}';
  }
}

class _EmptyRecommendationsCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(
            Icons.lightbulb_outline,
            size: 48,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'Complete some exercises to get personalized recommendations',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  final StudentRecommendation recommendation;
  final VoidCallback onTap;

  const _RecommendationCard({
    required this.recommendation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final typeColor = switch (recommendation.type) {
      RecommendationType.remediation => Colors.orange,
      RecommendationType.nextStep => Colors.blue,
      RecommendationType.challenge => Colors.purple,
      RecommendationType.review => Colors.green,
      RecommendationType.practice => Colors.teal,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha:0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _getTypeIcon(recommendation.type),
                  color: typeColor,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recommendation.exerciseTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      recommendation.explanation ?? recommendation.type.displayName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: typeColor.withValues(alpha:0.1),
                  foregroundColor: typeColor,
                ),
                child: const Text('Start'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getTypeIcon(RecommendationType type) {
    return switch (type) {
      RecommendationType.remediation => Icons.refresh,
      RecommendationType.nextStep => Icons.add_circle,
      RecommendationType.challenge => Icons.trending_up,
      RecommendationType.review => Icons.replay,
      RecommendationType.practice => Icons.auto_awesome,
    };
  }
}

class _JoinClassPrompt extends StatelessWidget {
  final VoidCallback onJoin;

  const _JoinClassPrompt({required this.onJoin});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.withValues(alpha:0.3)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.group_add,
            size: 48,
            color: Colors.blue,
          ),
          const SizedBox(height: 16),
          Text(
            'Join a Class',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Enter your class code to join your teacher\'s class and receive assignments.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onJoin,
            icon: const Icon(Icons.qr_code),
            label: const Text('Enter Class Code'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.blue,
            ),
          ),
        ],
      ),
    );
  }
}
