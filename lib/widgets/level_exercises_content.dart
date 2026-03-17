// lib/widgets/level_exercises_content.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'animated_card.dart';
import 'staggered_item.dart';
import '../services/localization_service.dart';
import '../services/learning_progress_service.dart';
import '../models/learning_progress.dart';
import '../theme/app_theme.dart';

/// Display data for one exercise in the level exercises list
class LevelExerciseItem {
  final String id;
  final String titleKey;
  final String descriptionKey;
  final IconData icon;
  final String difficultyKey;
  final int durationMinutes;

  const LevelExerciseItem({
    required this.id,
    required this.titleKey,
    required this.descriptionKey,
    required this.icon,
    required this.difficultyKey,
    required this.durationMinutes,
  });
}

/// Shared content for a level's exercises: header, progress, continue section, grid/list.
/// Responsive: list on narrow, 2-col grid on tablet, 2–3 col on desktop. Uses AppTheme.
class LevelExercisesContent extends StatelessWidget {
  final String levelId;
  final String levelTitleKey;
  final Color levelColor;
  final List<LevelExerciseItem> exercises;
  final VoidCallback onBack;
  final void Function(String exerciseId) onExerciseSelected;

  const LevelExercisesContent({
    super.key,
    required this.levelId,
    required this.levelTitleKey,
    required this.levelColor,
    required this.exercises,
    required this.onBack,
    required this.onExerciseSelected,
  });

  /// Breakpoints: mobile < 600, tablet 600–899, desktop >= 900
  static bool _isDesktop(double width) => width >= 900;
  static bool _isTablet(double width) => width >= 600 && width < 900;
  static bool _useGrid(double width) => width >= 600;
  static int _gridCrossCount(double width) {
    if (width >= 1100) return 3;
    if (width >= 600) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final width = MediaQuery.of(context).size.width;
    final padding = _isDesktop(width)
        ? const EdgeInsets.fromLTRB(32, 20, 32, 120)
        : _isTablet(width)
            ? const EdgeInsets.fromLTRB(24, 16, 24, 100)
            : const EdgeInsets.fromLTRB(20, 12, 20, 100);
    final maxContentWidth = _isDesktop(width) ? 1100.0 : 900.0;
    final showDescriptionOnCards = width >= 700;

    return ListenableBuilder(
      listenable: LearningProgressService.instance,
      builder: (context, _) {
        final progressService = LearningProgressService.instance;
        final inProgressExercises = exercises.where((e) {
          final p = progressService.progress.getExerciseProgress(e.id);
          return p?.isInProgress ?? false;
        }).toList();

        return Scaffold(
          backgroundColor: AppTheme.surfaceColor,
          body: SafeArea(
            child: Column(
              children: [
                _buildHeader(context, l10n, progressService, width),
                Expanded(
                  child: ListView(
                    padding: padding,
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: maxContentWidth),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildProgressCard(context, l10n, progressService),
                              if (inProgressExercises.isNotEmpty) ...[
                                const SizedBox(height: 24),
                                _buildContinueSection(
                                  context,
                                  l10n,
                                  progressService,
                                  inProgressExercises,
                                ),
                              ],
                              const SizedBox(height: 28),
                              _buildSectionHeader(l10n),
                              const SizedBox(height: 16),
                              _buildExercisesLayout(
                                context,
                                l10n,
                                progressService,
                                width,
                                showDescriptionOnCards,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    LocalizationService l10n,
    LearningProgressService progressService,
    double width,
  ) {
    final completed =
        progressService.progress.getCompletedCountForLevel(levelId);
    final total = ExerciseRegistry.getTotalExercisesForLevel(levelId);
    final isWide = width >= 600;

    return Material(
      color: AppTheme.surfaceColor,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isWide ? 24 : 16,
          vertical: isWide ? 12 : 8,
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              color: AppTheme.textPrimary,
              onPressed: () {
                HapticFeedback.lightImpact();
                onBack();
              },
              tooltip: l10n.tr('back'),
              style: IconButton.styleFrom(
                minimumSize: const Size(48, 48),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.tr(levelTitleKey),
                    style: AppTheme.headlineLarge.copyWith(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$completed / $total ${l10n.tr('exercises_completed')}',
                    style: AppTheme.bodySmall.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressCard(
    BuildContext context,
    LocalizationService l10n,
    LearningProgressService progressService,
  ) {
    final progress = progressService.getProgressForLevel(levelId);
    final completed =
        progressService.progress.getCompletedCountForLevel(levelId);
    final total = ExerciseRegistry.getTotalExercisesForLevel(levelId);
    final inProgress =
        progressService.progress.getInProgressCountForLevel(levelId);

    return Container(
      padding: const EdgeInsets.all(AppTheme.spacing20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            levelColor.withValues(alpha:0.12),
            levelColor.withValues(alpha:0.04),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        border: Border.all(
          color: levelColor.withValues(alpha:0.25),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: levelColor.withValues(alpha:0.2),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: Icon(
                  completed == total
                      ? Icons.emoji_events_rounded
                      : Icons.trending_up_rounded,
                  color: levelColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      completed == total
                          ? l10n.tr('level_completed')
                          : l10n.tr('your_progress'),
                      style: AppTheme.headlineSmall.copyWith(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$completed ${l10n.tr("completed")}, $inProgress ${l10n.tr("in_progress")}',
                      style: AppTheme.bodySmall.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$completed / $total',
                style: AppTheme.headlineSmall.copyWith(
                  fontWeight: FontWeight.w700,
                  color: levelColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: levelColor.withValues(alpha:0.15),
              valueColor: AlwaysStoppedAnimation<Color>(levelColor),
              minHeight: 8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContinueSection(
    BuildContext context,
    LocalizationService l10n,
    LearningProgressService progressService,
    List<LevelExerciseItem> inProgressExercises,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.warningColor.withValues(alpha:0.2),
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              ),
              child: Icon(
                Icons.play_circle_filled_rounded,
                color: AppTheme.warningColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              l10n.tr('continue_learning'),
              style: AppTheme.headlineSmall.copyWith(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...inProgressExercises.map((exercise) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _ContinueCard(
              exercise: exercise,
              levelColor: levelColor,
              onTap: () => onExerciseSelected(exercise.id),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildSectionHeader(LocalizationService l10n) {
    return Row(
      children: [
        Icon(
          Icons.grid_view_rounded,
          color: AppTheme.textSecondary,
          size: 20,
        ),
        const SizedBox(width: 10),
        Text(
          l10n.tr('all_exercises'),
          style: AppTheme.headlineSmall.copyWith(
            color: AppTheme.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: levelColor.withValues(alpha:0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '${exercises.length}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: levelColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExercisesLayout(
    BuildContext context,
    LocalizationService l10n,
    LearningProgressService progressService,
    double width,
    bool showDescription,
  ) {
    final useGrid = _useGrid(width);
    final crossCount = _gridCrossCount(width);

    if (useGrid && crossCount > 1) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = (constraints.maxWidth - (crossCount - 1) * 16) /
              crossCount.clamp(1, 4);
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: exercises.asMap().entries.map((entry) {
              final index = entry.key;
              final exercise = entry.value;
              return StaggeredItem(
                index: index,
                child: SizedBox(
                  width: itemWidth,
                  child: _ExerciseCard(
                    exercise: exercise,
                    levelColor: levelColor,
                    progressService: progressService,
                    showDescription: showDescription,
                    onTap: () => onExerciseSelected(exercise.id),
                    onMarkIncomplete: () => _showUncompleteDialog(
                      context,
                      exercise.id,
                      l10n,
                    ),
                  ),
                ),
              );
            }).toList(),
          );
        },
      );
    }

    return Column(
      children: exercises.asMap().entries.map((entry) {
        final index = entry.key;
        final exercise = entry.value;
        return StaggeredItem(
          index: index,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: index < exercises.length - 1 ? 12 : 0,
            ),
            child: _ExerciseCard(
              exercise: exercise,
              levelColor: levelColor,
              progressService: progressService,
              showDescription: false,
              onTap: () => onExerciseSelected(exercise.id),
              onMarkIncomplete: () =>
                  _showUncompleteDialog(context, exercise.id, l10n),
            ),
          ),
        );
      }).toList(),
    );
  }

  void _showUncompleteDialog(
    BuildContext context,
    String exerciseId,
    LocalizationService l10n,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
        title: Text(
          l10n.tr('mark_as_incomplete'),
          style: const TextStyle(color: AppTheme.textPrimary),
        ),
        content: Text(
          l10n.tr('mark_as_incomplete_confirm'),
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            onPressed: () {
              LearningProgressService.instance.uncompleteExercise(
                exerciseId: exerciseId,
                levelId: levelId,
              );
              Navigator.of(ctx).pop();
            },
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorColor),
            child: Text(l10n.tr('confirm')),
          ),
        ],
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  final LevelExerciseItem exercise;
  final Color levelColor;
  final VoidCallback onTap;

  const _ContinueCard({
    required this.exercise,
    required this.levelColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return AnimatedCard(
      onTap: onTap,
      color: AppTheme.warningColor.withValues(alpha:0.08),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: AppTheme.warningColor.withValues(alpha:0.3),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
        padding: const EdgeInsets.all(AppTheme.spacing16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.warningColor.withValues(alpha:0.15),
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              ),
              child: Icon(
                exercise.icon,
                color: AppTheme.warningColor,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tr(exercise.titleKey),
                    style: AppTheme.headlineSmall.copyWith(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.tr('resume_progress'),
                    style: AppTheme.bodySmall.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.warningColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_forward_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExerciseCard extends StatefulWidget {
  final LevelExerciseItem exercise;
  final Color levelColor;
  final LearningProgressService progressService;
  final bool showDescription;
  final VoidCallback onTap;
  final VoidCallback onMarkIncomplete;

  const _ExerciseCard({
    required this.exercise,
    required this.levelColor,
    required this.progressService,
    required this.showDescription,
    required this.onTap,
    required this.onMarkIncomplete,
  });

  @override
  State<_ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<_ExerciseCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final progress =
        widget.progressService.progress.getExerciseProgress(widget.exercise.id);
    final isCompleted = progress?.isCompleted ?? false;
    final isInProgress = progress?.isInProgress ?? false;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: AnimatedContainer(
          duration: AppTheme.fastAnimation,
          padding: const EdgeInsets.all(AppTheme.spacing16),
          decoration: BoxDecoration(
            color: AppTheme.cardColor.withValues(alpha:_hovered ? 0.5 : 1),
            borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
            border: Border.all(
              color: _hovered
                  ? widget.levelColor.withValues(alpha:0.35)
                  : AppTheme.cardBorder,
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isCompleted
                              ? AppTheme.successColor.withValues(alpha:0.15)
                              : widget.levelColor.withValues(alpha:0.15),
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusSmall),
                        ),
                        child: Icon(
                          widget.exercise.icon,
                          color: isCompleted
                              ? AppTheme.successColor
                              : widget.levelColor,
                          size: 24,
                        ),
                      ),
                      if (isCompleted)
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: AppTheme.successColor,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              size: 10,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  if (isCompleted)
                    _StatusChip(
                      icon: Icons.check_rounded,
                      color: AppTheme.successColor,
                    )
                  else if (isInProgress)
                    _StatusChip(
                      icon: Icons.play_arrow_rounded,
                      color: AppTheme.warningColor,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                l10n.tr(widget.exercise.titleKey),
                style: AppTheme.headlineSmall.copyWith(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (widget.showDescription) ...[
                const SizedBox(height: 6),
                Text(
                  l10n.tr(widget.exercise.descriptionKey),
                  style: AppTheme.bodySmall.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.access_time_rounded,
                    size: 14,
                    color: AppTheme.textTertiary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${widget.exercise.durationMinutes} ${l10n.tr('min')}',
                    style: AppTheme.bodySmall.copyWith(
                      color: AppTheme.textTertiary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  _DifficultyStars(
                    difficultyKey: widget.exercise.difficultyKey,
                    color: widget.levelColor,
                  ),
                ],
              ),
              if (isCompleted) ...[
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: widget.onMarkIncomplete,
                  child: Text(
                    l10n.tr('mark_as_incomplete'),
                    style: AppTheme.bodySmall.copyWith(
                      color: AppTheme.textTertiary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _StatusChip({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 14, color: color),
    );
  }
}

class _DifficultyStars extends StatelessWidget {
  final String difficultyKey;
  final Color color;

  const _DifficultyStars({
    required this.difficultyKey,
    required this.color,
  });

  static int _starsFor(String key) {
    switch (key) {
      case 'exercise_simple':
      case 'exercise_beginner':
        return 1;
      case 'exercise_entry':
      case 'exercise_medium':
        return 2;
      case 'exercise_advanced':
        return 3;
      default:
        return 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final stars = _starsFor(difficultyKey);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        return Icon(
          i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
          size: 14,
          color: i < stars
              ? color.withValues(alpha:0.9)
              : AppTheme.textTertiary.withValues(alpha:0.5),
        );
      }),
    );
  }
}
