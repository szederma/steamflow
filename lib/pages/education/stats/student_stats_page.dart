// lib/pages/education/stats/student_stats_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../services/stats_service.dart';
import '../../../services/class_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';

/// Student's personal statistics page showing performance across classes
class StudentStatsPage extends StatefulWidget {
  const StudentStatsPage({super.key});

  @override
  State<StudentStatsPage> createState() => _StudentStatsPageState();
}

class _StudentStatsPageState extends State<StudentStatsPage> {
  final StatsService _statsService = StatsService();
  final ClassService _classService = ClassService();

  StudentOverallStats? _overallStats;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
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

      final stats = await _statsService.getStudentOverallStats(
        studentUid: user.uid,
        classIds: classIds,
      );
      if (mounted) {
        setState(() {
          _overallStats = stats;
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

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        backgroundColor: AppTheme.surfaceColor,
        title: Text(l10n.tr('my_statistics')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadStats,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? _buildErrorState()
                  : _overallStats == null
                      ? _buildEmptyState()
                      : _buildContent(),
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
            l10n.tr('error_loading_stats'),
            style: const TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _loadStats,
            child: Text(l10n.tr('retry')),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final l10n = LocalizationService.instance;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.analytics_outlined,
            size: 64,
            color: Colors.white.withValues(alpha:0.2),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.tr('no_stats_yet'),
            style: TextStyle(
              color: Colors.white.withValues(alpha:0.5),
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('complete_assignments_for_stats'),
            style: TextStyle(
              color: Colors.white.withValues(alpha:0.4),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final l10n = LocalizationService.instance;
    final stats = _overallStats!;

    return RefreshIndicator(
      onRefresh: _loadStats,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Overall summary card
          _buildOverallSummary(l10n, stats),

          const SizedBox(height: 24),

          // Stats by level
          if (stats.perLevelStats.isNotEmpty) ...[
            Text(
              l10n.tr('performance_by_level'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            _buildLevelStats(l10n, stats.perLevelStats),
          ],

          // Recent activity
          const SizedBox(height: 24),
          Text(
            l10n.tr('recent_activity'),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          _buildRecentActivity(l10n),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildOverallSummary(LocalizationService l10n, StudentOverallStats stats) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primaryColor.withValues(alpha:0.2),
            AppTheme.accentPurple.withValues(alpha:0.15),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha:0.1)),
      ),
      child: Column(
        children: [
          // Main score
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  _getScoreColor(stats.averagePercentage).withValues(alpha:0.3),
                  _getScoreColor(stats.averagePercentage).withValues(alpha:0.1),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              border: Border.all(
                color: _getScoreColor(stats.averagePercentage),
                width: 3,
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${stats.averagePercentage.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: _getScoreColor(stats.averagePercentage),
                    ),
                  ),
                  Text(
                    l10n.tr('average'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha:0.6),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Stats row
          Row(
            children: [
              Expanded(
                child: _StatItem(
                  icon: Icons.assignment_turned_in_rounded,
                  value: stats.completedAssignments.toString(),
                  label: l10n.tr('completed'),
                  color: AppTheme.successColor,
                ),
              ),
              Expanded(
                child: _StatItem(
                  icon: Icons.timer_rounded,
                  value: _formatTotalTime(stats.totalTimeSpentSec),
                  label: l10n.tr('total_time'),
                  color: AppTheme.primaryColor,
                ),
              ),
              Expanded(
                child: _StatItem(
                  icon: Icons.school_rounded,
                  value: stats.totalAssignments.toString(),
                  label: l10n.tr('total'),
                  color: AppTheme.accentPurple,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLevelStats(LocalizationService l10n, Map<String, LevelStats> levelStats) {
    final levels = ['grundschule', 'mittelstufe', 'oberstufe'];

    return Row(
      children: levels.map((level) {
        final stats = levelStats[level];
        final color = _getLevelColor(level);
        final icon = _getLevelIcon(level);
        final label = l10n.tr(level);

        return Expanded(
          child: Container(
            margin: EdgeInsets.only(
              right: level != 'oberstufe' ? 12 : 0,
            ),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withValues(alpha:0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha:0.3)),
            ),
            child: Column(
              children: [
                Icon(icon, color: color, size: 28),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                const SizedBox(height: 8),
                if (stats != null && stats.completedAssignments > 0) ...[
                  Text(
                    '${stats.averagePercentage.toStringAsFixed(0)}%',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    '${stats.completedAssignments} ${l10n.tr('done')}',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha:0.5),
                    ),
                  ),
                ] else
                  Text(
                    '—',
                    style: TextStyle(
                      fontSize: 20,
                      color: Colors.white.withValues(alpha:0.3),
                    ),
                  ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRecentActivity(LocalizationService l10n) {
    // Placeholder for recent activity
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha:0.08)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.history_rounded,
            size: 32,
            color: Colors.white.withValues(alpha:0.3),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('activity_coming_soon'),
            style: TextStyle(
              color: Colors.white.withValues(alpha:0.5),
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

  Color _getLevelColor(String level) {
    switch (level) {
      case 'grundschule':
        return const Color(0xFF4CAF50);
      case 'mittelstufe':
        return const Color(0xFF2196F3);
      case 'oberstufe':
        return const Color(0xFF9C27B0);
      default:
        return AppTheme.primaryColor;
    }
  }

  IconData _getLevelIcon(String level) {
    switch (level) {
      case 'grundschule':
        return Icons.child_care_rounded;
      case 'mittelstufe':
        return Icons.school_rounded;
      case 'oberstufe':
        return Icons.workspace_premium_rounded;
      default:
        return Icons.school_rounded;
    }
  }

  String _formatTotalTime(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }
}

/// Small stat item widget
class _StatItem extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _StatItem({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha:0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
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
    );
  }
}
