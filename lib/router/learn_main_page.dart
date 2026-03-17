// lib/router/learn_main_page.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../widgets/staggered_item.dart';
import '../widgets/ai_suggestion_widgets.dart';
import '../services/localization_service.dart';
import '../services/learning_progress_service.dart';
import '../services/user_data_service.dart';
import '../services/ai_memory_service.dart';
import '../models/learning_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_scale_tap.dart';
import '../widgets/app_design_system.dart';
import 'app_router.dart';

/// Main Learn page - completely redesigned for clarity and professionalism
class LearnMainPage extends StatefulWidget {
  final VoidCallback? onNavigateToSettings;

  const LearnMainPage({
    super.key,
    this.onNavigateToSettings,
  });

  @override
  State<LearnMainPage> createState() => _LearnMainPageState();
}

class _LearnMainPageState extends State<LearnMainPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;

        if (user == null) {
          return _buildLockedState(context);
        }

        return ListenableBuilder(
          listenable: UserDataService.instance,
          builder: (context, _) {
            final userDataService = UserDataService.instance;
            final hasPreferredLevel = userDataService.hasPreferredLevel;

            // Teachers automatically skip grade selection
            if (userDataService.isTeacher) {
              return const _LearnHomeContent(showAllLevels: true);
            }

            if (!hasPreferredLevel) {
              return _GradeSelectionScreen(
                onGradeSelected: (grade) async {
                  HapticFeedback.mediumImpact();
                  await UserDataService.instance.setGrade(grade);
                },
              );
            }

            return _LearnHomeContent(
              showAllLevels:
                  userDataService.isNotInSchool || userDataService.isTeacher,
            );
          },
        );
      },
    );
  }

  Widget _buildLockedState(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) {
                  return Transform.scale(
                    scale: value,
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppTheme.primaryColor.withValues(alpha: 0.12),
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        size: 38,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 28),
              StaggeredItem(
                index: 0,
                child: Text(
                  l10n.tr('login_required'),
                  style: AppTheme.headlineLarge.copyWith(fontSize: 24),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 12),
              StaggeredItem(
                index: 1,
                child: Text(
                  l10n.tr('login_required_desc'),
                  style: AppTheme.bodyMedium.copyWith(
                    color: AppTheme.textSecondary,
                    height: 1.6,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 32),
              StaggeredItem(
                index: 2,
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      context.go('${AppRoutes.login}?returnTo=/learn');
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                      ),
                      elevation: 0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.login_rounded, size: 20),
                        const SizedBox(width: 10),
                        Text(
                          l10n.tr('go_to_login'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              StaggeredItem(
                index: 3,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.cardColor,
                    borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
                    boxShadow: AppTheme.cardShadow(),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 20,
                        color: AppTheme.infoColor,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.tr('create_account_info'),
                          style: AppTheme.bodySmall.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Main content of the Learn home page
class _LearnHomeContent extends StatelessWidget {
  final bool showAllLevels;

  const _LearnHomeContent({required this.showAllLevels});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 900;
    final isTablet = screenWidth >= 600 && screenWidth < 900;

    return ListenableBuilder(
      listenable: LearningProgressService.instance,
      builder: (context, _) {
        final l10n = LocalizationService.instance;
        final userDataService = UserDataService.instance;
        final progressService = LearningProgressService.instance;

        final preferredLevel = showAllLevels
            ? null
            : (userDataService.preferredLevel ?? 'grundschule');
        final stats = progressService.getStats();
        final recommendation = progressService.getSmartRecommendation(
            preferredLevel: preferredLevel);
        final exerciseToContinue = progressService.getExerciseToContinue();
        final hasProgress =
            stats.completedExercises > 0 || stats.inProgressExercises > 0;

        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: AppPageContainer(
                isDesktop: isDesktop,
                bottomPadding: 100,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildWelcomeSection(
                      context,
                      l10n,
                      userDataService,
                      exerciseToContinue,
                      recommendation,
                      hasProgress,
                      isDesktop,
                    ),
                    AppSectionSpacer(isDesktop: isDesktop),
                    _buildLevelsSection(
                      context,
                      l10n,
                      progressService,
                      preferredLevel,
                      isDesktop,
                      isTablet,
                    ),
                    AppSectionSpacer(isDesktop: isDesktop),
                    _buildPracticeSection(
                        context, l10n, isDesktop, isTablet),
                    AppSectionSpacer(isDesktop: isDesktop),
                    _buildCreateSection(context, l10n, isDesktop, isTablet),
                    AppSectionSpacer(isDesktop: isDesktop),
                    if (hasProgress) ...[
                      _buildProgressSection(
                        context,
                        l10n,
                        progressService,
                        preferredLevel,
                        isDesktop,
                      ),
                      AppSectionSpacer(isDesktop: isDesktop),
                    ],
                    _buildAISection(context, l10n),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // SECTION BUILDERS
  // ════════════════════════════════════════════════════════════════════════════

  Widget _buildWelcomeSection(
    BuildContext context,
    LocalizationService l10n,
    UserDataService userDataService,
    ExerciseProgress? exerciseToContinue,
    ExerciseRecommendation? recommendation,
    bool hasProgress,
    bool isDesktop,
  ) {
    return StaggeredItem(
      index: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Welcome message with user context
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('learn'),
                      style: TextStyle(
                        fontSize: isDesktop ? 32 : 26,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      hasProgress
                          ? l10n.tr('continue_your_journey')
                          : l10n.tr('start_learning_physics'),
                      style: TextStyle(
                        fontSize: isDesktop ? 16 : 14,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // Streak badge if user has a streak
              _buildStreakBadge(),
            ],
          ),
          const SizedBox(height: 20),

          // Quick Action Card (Continue or Start)
          if (exerciseToContinue != null)
            _ContinueLearningCard(exercise: exerciseToContinue)
          else if (recommendation != null)
            _StartLearningCard(recommendation: recommendation),
        ],
      ),
    );
  }

  Widget _buildStreakBadge() {
    final streak = AIMemoryService.instance.currentStreak;
    if (streak <= 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.accentOrange.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppTheme.radiusFull),
        border: Border.all(
            color: AppTheme.accentOrange.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🔥', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 6),
          Text(
            '$streak',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.accentOrange,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLevelsSection(
    BuildContext context,
    LocalizationService l10n,
    LearningProgressService progressService,
    String? preferredLevel,
    bool isDesktop,
    bool isTablet,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionTitle(
          title: l10n.tr('learning_levels'),
          staggerIndex: 1,
          margin: const EdgeInsets.only(bottom: 14),
        ),
        StaggeredItem(
          index: 2,
          child: _LevelsGrid(
            progressService: progressService,
            preferredLevel: preferredLevel,
            isDesktop: isDesktop,
            isTablet: isTablet,
          ),
        ),
      ],
    );
  }

  Widget _buildPracticeSection(
    BuildContext context,
    LocalizationService l10n,
    bool isDesktop,
    bool isTablet,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionTitle(
          title: l10n.tr('practice_and_play'),
          staggerIndex: 3,
          margin: const EdgeInsets.only(bottom: 14),
        ),
        StaggeredItem(
          index: 4,
          child: _PracticeGrid(isDesktop: isDesktop, isTablet: isTablet),
        ),
      ],
    );
  }

  Widget _buildCreateSection(
    BuildContext context,
    LocalizationService l10n,
    bool isDesktop,
    bool isTablet,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionTitle(
          title: l10n.tr('create_and_share'),
          staggerIndex: 5,
          margin: const EdgeInsets.only(bottom: 14),
        ),
        StaggeredItem(
          index: 6,
          child: _CreateGrid(isDesktop: isDesktop, isTablet: isTablet),
        ),
      ],
    );
  }

  Widget _buildProgressSection(
    BuildContext context,
    LocalizationService l10n,
    LearningProgressService progressService,
    String? preferredLevel,
    bool isDesktop,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionTitle(
          title: l10n.tr('your_progress'),
          staggerIndex: 7,
          margin: const EdgeInsets.only(bottom: 14),
        ),
        StaggeredItem(
          index: 8,
          child: _ProgressOverview(
            progressService: progressService,
            preferredLevel: preferredLevel,
            isDesktop: isDesktop,
          ),
        ),
      ],
    );
  }

  Widget _buildAISection(BuildContext context, LocalizationService l10n) {
    return StaggeredItem(
      index: 4,
      child: AISuggestionsBox(
        page: 'learn',
        title: l10n.tr('ai_learning_tips'),
        onNavigate: (route) => context.go(route),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// REUSABLE COMPONENTS
// ══════════════════════════════════════════════════════════════════════════════

/// Continue learning card — prominent action
class _ContinueLearningCard extends StatefulWidget {
  final ExerciseProgress exercise;

  const _ContinueLearningCard({required this.exercise});

  @override
  State<_ContinueLearningCard> createState() => _ContinueLearningCardState();
}

class _ContinueLearningCardState extends State<_ContinueLearningCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final exerciseDef = ExerciseRegistry.allExercises
        .where((e) => e.id == widget.exercise.exerciseId)
        .firstOrNull;

    if (exerciseDef == null) return const SizedBox.shrink();

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedScaleTap(
        scaleDown: AppTheme.pressedScale,
        duration: AppTheme.fastAnimation,
        curve: AppTheme.smoothCurve,
        onTap: () => _navigateToExercise(
            context, widget.exercise.exerciseId, widget.exercise.levelId),
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: AppTheme.cardShadow(tint: AppTheme.accentYellow),
          ),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppTheme.accentYellow.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                ),
                child: const Icon(
                  Icons.play_circle_filled_rounded,
                  color: AppTheme.accentYellow,
                  size: 34,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.accentYellow.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        l10n.tr('continue_where_you_left'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accentYellow,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.tr(exerciseDef.titleKey),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.tr(widget.exercise.levelId),
                      style: AppTheme.bodySmall.copyWith(
                        fontSize: 14,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: AppTheme.normalAnimation,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isHovered
                      ? AppTheme.accentYellow.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: AppTheme.accentYellow,
                  size: 26,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Start learning card for new users
class _StartLearningCard extends StatefulWidget {
  final ExerciseRecommendation recommendation;

  const _StartLearningCard({required this.recommendation});

  @override
  State<_StartLearningCard> createState() => _StartLearningCardState();
}

class _StartLearningCardState extends State<_StartLearningCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final exerciseDef = ExerciseRegistry.allExercises
        .where((e) => e.id == widget.recommendation.exerciseId)
        .firstOrNull;

    if (exerciseDef == null) return const SizedBox.shrink();

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedScaleTap(
        scaleDown: AppTheme.pressedScale,
        duration: AppTheme.fastAnimation,
        curve: AppTheme.smoothCurve,
        onTap: () => _navigateToExercise(context,
            widget.recommendation.exerciseId, widget.recommendation.levelId),
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: AppTheme.cardShadow(tint: AppTheme.accentGreen),
          ),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppTheme.accentGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                ),
                child: const Icon(
                  Icons.rocket_launch_rounded,
                  color: AppTheme.accentGreen,
                  size: 32,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGreen.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        l10n.tr('recommended_for_you'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accentGreen,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.tr(exerciseDef.titleKey),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.tr(widget.recommendation.levelId),
                      style: AppTheme.bodySmall.copyWith(
                        fontSize: 14,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: AppTheme.normalAnimation,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isHovered
                      ? AppTheme.accentGreen.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: AppTheme.accentGreen,
                  size: 26,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grid of learning levels
class _LevelsGrid extends StatelessWidget {
  final LearningProgressService progressService;
  final String? preferredLevel;
  final bool isDesktop;
  final bool isTablet;

  const _LevelsGrid({
    required this.progressService,
    required this.preferredLevel,
    required this.isDesktop,
    required this.isTablet,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    final levels = [
      _LevelInfo(
        id: 'grundschule',
        title: l10n.tr('grundschule'),
        description: l10n.tr('grundschule_desc'),
        icon: Icons.star_rounded,
        color: AppTheme.primaryColor,
        route: AppRoutes.elementary,
      ),
      _LevelInfo(
        id: 'mittelstufe',
        title: l10n.tr('mittelstufe'),
        description: l10n.tr('mittelstufe_desc'),
        icon: Icons.emoji_events_rounded,
        color: AppTheme.accentPurple,
        route: AppRoutes.intermediate,
      ),
      _LevelInfo(
        id: 'oberstufe',
        title: l10n.tr('oberstufe'),
        description: l10n.tr('oberstufe_desc'),
        icon: Icons.workspace_premium_rounded,
        color: AppTheme.accentPink,
        route: AppRoutes.advanced,
      ),
    ];

    if (isDesktop) {
      // Desktop: 3 columns, even spacing
      return Row(
        children: levels.map((level) {
          final progress = progressService.getProgressForLevel(level.id);
          final completed =
              progressService.progress.getCompletedCountForLevel(level.id);
          final total = ExerciseRegistry.getTotalExercisesForLevel(level.id);

          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: level != levels.last ? AppTheme.spacing16 : 0,
              ),
              child: _LevelCard(
                level: level,
                progress: progress,
                completed: completed,
                total: total,
                isPreferred: level.id == preferredLevel,
                isCompact: false,
              ),
            ),
          );
        }).toList(),
      );
    } else if (isTablet) {
      // Tablet: 2 + 1 layout
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildLevelCard(levels[0]),
              ),
              const SizedBox(width: AppTheme.spacing12),
              Expanded(
                child: _buildLevelCard(levels[1]),
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spacing12),
          _buildLevelCard(levels[2]),
        ],
      );
    } else {
      // Mobile: single column, comfortable tap targets
      return Column(
        children: levels
            .map((level) => Padding(
                  padding: EdgeInsets.only(
                    bottom: level != levels.last ? AppTheme.spacing12 : 0,
                  ),
                  child: _buildLevelCard(level),
                ))
            .toList(),
      );
    }
  }

  Widget _buildLevelCard(_LevelInfo level) {
    final progress = progressService.getProgressForLevel(level.id);
    final completed =
        progressService.progress.getCompletedCountForLevel(level.id);
    final total = ExerciseRegistry.getTotalExercisesForLevel(level.id);

    return _LevelCard(
      level: level,
      progress: progress,
      completed: completed,
      total: total,
      isPreferred: level.id == preferredLevel,
      isCompact: !isDesktop,
    );
  }
}

class _LevelInfo {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final String route;

  const _LevelInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.route,
  });
}

/// Individual level card
class _LevelCard extends StatefulWidget {
  final _LevelInfo level;
  final double progress;
  final int completed;
  final int total;
  final bool isPreferred;
  final bool isCompact;

  const _LevelCard({
    required this.level,
    required this.progress,
    required this.completed,
    required this.total,
    required this.isPreferred,
    required this.isCompact,
  });

  @override
  State<_LevelCard> createState() => _LevelCardState();
}

class _LevelCardState extends State<_LevelCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late AnimationController _progressController;
  late Animation<double> _progressAnimation;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _progressAnimation =
        Tween<double>(begin: 0.0, end: widget.progress).animate(CurvedAnimation(
      parent: _progressController,
      curve: Curves.easeOutCubic,
    ));
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _progressController.forward();
    });
  }

  @override
  void didUpdateWidget(_LevelCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress != widget.progress) {
      _progressAnimation = Tween<double>(
        begin: _progressAnimation.value,
        end: widget.progress,
      ).animate(CurvedAnimation(
        parent: _progressController,
        curve: Curves.easeOutCubic,
      ));
      _progressController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedScaleTap(
        scaleDown: AppTheme.pressedScale,
        duration: AppTheme.fastAnimation,
        curve: AppTheme.smoothCurve,
        onTap: () {
          HapticFeedback.lightImpact();
          context.go(widget.level.route);
        },
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: EdgeInsets.symmetric(
            horizontal: widget.isCompact ? AppTheme.spacing16 : AppTheme.spacing20,
            vertical: widget.isCompact ? AppTheme.spacing16 : AppTheme.spacing20,
          ),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: _isHovered
                ? AppTheme.cardShadow(tint: widget.level.color)
                : AppTheme.cardShadow(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppTheme.spacing12),
                    decoration: BoxDecoration(
                      color: widget.level.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                    ),
                    child: Icon(
                      widget.level.icon,
                      color: widget.level.color,
                      size: 24,
                    ),
                  ),
                  const Spacer(),
                  if (widget.isPreferred)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: widget.level.color,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        l10n.tr('your_level'),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  if (!widget.isPreferred)
                    AnimatedContainer(
                      duration: AppTheme.normalAnimation,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: _isHovered
                            ? widget.level.color.withValues(alpha: 0.15)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: _isHovered
                            ? widget.level.color
                            : AppTheme.textTertiary,
                        size: 16,
                      ),
                    ),
                ],
              ),
              SizedBox(height: widget.isCompact ? 14 : 18),
              Text(
                widget.level.title,
                style: TextStyle(
                  fontSize: widget.isCompact ? 17 : 19,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.level.description,
                style: TextStyle(
                  fontSize: widget.isCompact ? 12 : 13,
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (widget.total > 0) ...[
                SizedBox(height: widget.isCompact ? 14 : AppTheme.spacing20),
                Row(
                  children: [
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _progressAnimation,
                        builder: (context, child) {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                            child: LinearProgressIndicator(
                              value: _progressAnimation.value,
                              backgroundColor:
                                  widget.level.color.withValues(alpha:0.15),
                              valueColor: AlwaysStoppedAnimation(
                                widget.level.color,
                              ),
                              minHeight: 6,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: AppTheme.spacing12),
                    Text(
                      '${widget.completed}/${widget.total}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: widget.completed > 0
                            ? widget.level.color
                            : AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Practice and Play grid
class _PracticeGrid extends StatelessWidget {
  final bool isDesktop;
  final bool isTablet;

  const _PracticeGrid({required this.isDesktop, required this.isTablet});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    final items = [
      _PracticeItem(
        title: l10n.tr('learn_songs'),
        description: l10n.tr('classic_melodies'),
        icon: Icons.music_note_rounded,
        color: AppTheme.accentPurple,
        route: AppRoutes.songs,
      ),
      _PracticeItem(
        title: l10n.tr('practice_games'),
        description: l10n.tr('skill_challenges'),
        icon: Icons.videogame_asset_rounded,
        color: AppTheme.accentYellow,
        route: AppRoutes.games,
      ),
    ];

    return Row(
      children: items
          .map((item) => Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: item != items.last ? (isDesktop ? 16 : 12) : 0,
                  ),
                  child: _PracticeCard(item: item, isCompact: !isDesktop),
                ),
              ))
          .toList(),
    );
  }
}

/// Create & Share grid (Exercise Builder)
class _CreateGrid extends StatelessWidget {
  final bool isDesktop;
  final bool isTablet;

  const _CreateGrid({required this.isDesktop, required this.isTablet});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final item = _PracticeItem(
      title: l10n.tr('exercise_builder'),
      description: l10n.tr('exercise_builder_desc'),
      icon: Icons.edit_note_rounded,
      color: AppTheme.accentBlue,
      route: AppRoutes.exerciseBuilder,
    );
    return Row(
      children: [
        Expanded(
          child: _PracticeCard(item: item, isCompact: !isDesktop),
        ),
      ],
    );
  }
}

class _PracticeItem {
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final String route;

  const _PracticeItem({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.route,
  });
}

class _PracticeCard extends StatefulWidget {
  final _PracticeItem item;
  final bool isCompact;

  const _PracticeCard({required this.item, required this.isCompact});

  @override
  State<_PracticeCard> createState() => _PracticeCardState();
}

class _PracticeCardState extends State<_PracticeCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedScaleTap(
        scaleDown: AppTheme.pressedScale,
        duration: AppTheme.fastAnimation,
        curve: AppTheme.smoothCurve,
        onTap: () => context.go(widget.item.route),
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: EdgeInsets.all(widget.isCompact ? 18 : 24),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: _isHovered
                ? AppTheme.cardShadow(tint: widget.item.color)
                : AppTheme.cardShadow(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: widget.item.color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                    ),
                    child: Icon(
                      widget.item.icon,
                      color: widget.item.color,
                      size: 26,
                    ),
                  ),
                  const Spacer(),
                  AnimatedContainer(
                    duration: AppTheme.normalAnimation,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _isHovered
                          ? widget.item.color.withValues(alpha: 0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: _isHovered
                          ? widget.item.color
                          : AppTheme.textTertiary,
                      size: 16,
                    ),
                  ),
                ],
              ),
              SizedBox(height: widget.isCompact ? 14 : 18),
              Text(
                widget.item.title,
                style: TextStyle(
                  fontSize: widget.isCompact ? 16 : 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.item.description,
                style: TextStyle(
                  fontSize: widget.isCompact ? 13 : 14,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Progress overview widget
class _ProgressOverview extends StatelessWidget {
  final LearningProgressService progressService;
  final String? preferredLevel;
  final bool isDesktop;

  const _ProgressOverview({
    required this.progressService,
    required this.preferredLevel,
    required this.isDesktop,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final stats = progressService.getStats();
    final memoryService = AIMemoryService.instance;
    final level = preferredLevel ?? 'grundschule';
    final levelColor = _getLevelColor(level);
    final levelProgress = progressService.getProgressForLevel(level);
    final levelCompleted =
        progressService.progress.getCompletedCountForLevel(level);
    final levelTotal = ExerciseRegistry.getTotalExercisesForLevel(level);

    return Container(
      padding: EdgeInsets.all(isDesktop ? 28 : 24),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        boxShadow: AppTheme.cardShadow(),
      ),
      child: isDesktop
          ? Row(
              children: [
                // Progress circle
                Expanded(
                  flex: 2,
                  child: _ProgressCircle(
                    progress: levelProgress,
                    color: levelColor,
                    label: l10n.tr(level),
                    completed: levelCompleted,
                    total: levelTotal,
                  ),
                ),
                const SizedBox(width: 32),
                Container(
                  width: 1,
                  height: 120,
                  color: AppTheme.cardBorder,
                ),
                const SizedBox(width: 32),
                // Stats
                Expanded(
                  flex: 3,
                  child: _StatsRow(
                    stats: stats,
                    streak: memoryService.currentStreak,
                  ),
                ),
              ],
            )
          : Column(
              children: [
                _ProgressCircle(
                  progress: levelProgress,
                  color: levelColor,
                  label: l10n.tr(level),
                  completed: levelCompleted,
                  total: levelTotal,
                ),
                const SizedBox(height: 24),
                const Divider(color: AppTheme.cardBorder, height: 1),
                const SizedBox(height: 24),
                _StatsRow(
                  stats: stats,
                  streak: memoryService.currentStreak,
                ),
              ],
            ),
    );
  }

  Color _getLevelColor(String level) {
    return switch (level) {
      'grundschule' => AppTheme.primaryColor,
      'mittelstufe' => AppTheme.accentPurple,
      'oberstufe' => AppTheme.accentPink,
      _ => AppTheme.primaryColor,
    };
  }
}

class _ProgressCircle extends StatefulWidget {
  final double progress;
  final Color color;
  final String label;
  final int completed;
  final int total;

  const _ProgressCircle({
    required this.progress,
    required this.color,
    required this.label,
    required this.completed,
    required this.total,
  });

  @override
  State<_ProgressCircle> createState() => _ProgressCircleState();
}

class _ProgressCircleState extends State<_ProgressCircle>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _animation = Tween<double>(begin: 0.0, end: widget.progress).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Row(
      children: [
        SizedBox(
          width: 100,
          height: 100,
          child: AnimatedBuilder(
            animation: _animation,
            builder: (context, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 100,
                    height: 100,
                    child: CircularProgressIndicator(
                      value: _animation.value,
                      strokeWidth: 8,
                      backgroundColor: widget.color.withValues(alpha:0.15),
                      valueColor: AlwaysStoppedAnimation(widget.color),
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: widget.progress * 100),
                    duration: const Duration(milliseconds: 1200),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, child) {
                      return Text(
                        '${value.toInt()}%',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: widget.color,
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.completed} / ${widget.total} ${l10n.tr('exercises')}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  final LearningStats stats;
  final int streak;

  const _StatsRow({required this.stats, required this.streak});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Row(
      children: [
        Expanded(
          child: _StatItem(
            icon: Icons.check_circle_rounded,
            value: '${stats.completedExercises}',
            label: l10n.tr('completed'),
            color: AppTheme.accentGreen,
          ),
        ),
        Expanded(
          child: _StatItem(
            icon: Icons.hourglass_bottom_rounded,
            value: '${stats.inProgressExercises}',
            label: l10n.tr('in_progress'),
            color: AppTheme.accentYellow,
          ),
        ),
        Expanded(
          child: _StatItem(
            icon: Icons.local_fire_department_rounded,
            value: streak > 0 ? '$streak' : '-',
            label: l10n.tr('day_streak'),
            color: streak > 0 ? AppTheme.accentOrange : AppTheme.textTertiary,
          ),
        ),
      ],
    );
  }
}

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
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(height: 10),
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppTheme.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// NAVIGATION HELPER
// ══════════════════════════════════════════════════════════════════════════════

void _navigateToExercise(
    BuildContext context, String exerciseId, String levelId) {
  switch (exerciseId) {
    case 'high_low_tones':
      context.go(AppRoutes.elementaryHighLowTones);
      break;
    case 'build_steamflow':
      context.go(AppRoutes.intermediateBuildSteamflow);
      break;
    case 'sound-propagation':
      context.go(AppRoutes.intermediateSoundPropagation);
      break;
    default:
      if (levelId == 'grundschule') {
        context.go(AppRoutes.elementary);
      } else if (levelId == 'mittelstufe') {
        context.go(AppRoutes.intermediate);
      } else if (levelId == 'oberstufe') {
        context.go(AppRoutes.advanced);
      }
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// GRADE SELECTION SCREEN
// ══════════════════════════════════════════════════════════════════════════════

class _GradeSelectionScreen extends StatefulWidget {
  final Future<void> Function(int grade) onGradeSelected;

  const _GradeSelectionScreen({required this.onGradeSelected});

  @override
  State<_GradeSelectionScreen> createState() => _GradeSelectionScreenState();
}

class _GradeSelectionScreenState extends State<_GradeSelectionScreen> {
  int? _selectedGrade;
  bool _isSubmitting = false;

  Color _getLevelColor(int grade) {
    if (grade == 0) return AppTheme.accentGreen;
    if (grade <= 4) return AppTheme.primaryColor;
    if (grade <= 10) return AppTheme.accentPurple;
    return AppTheme.accentPink;
  }

  Future<void> _submit() async {
    if (_selectedGrade == null || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    await widget.onGradeSelected(_selectedGrade!);
    if (mounted) {
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 900;

    return ListView(
      padding: EdgeInsets.all(isDesktop ? 40 : 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: isDesktop ? 40 : 20),
                // Header
                StaggeredItem(
                  index: 0,
                  child: Center(
                    child: Column(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppTheme.primaryColor.withValues(alpha:0.2),
                                AppTheme.accentPurple.withValues(alpha:0.2),
                              ],
                            ),
                          ),
                          child: const Icon(
                            Icons.school_rounded,
                            size: 36,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          l10n.tr('select_grade'),
                          style: TextStyle(
                            fontSize: isDesktop ? 28 : 24,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l10n.tr('grade_explanation'),
                          style: AppTheme.bodyMedium.copyWith(
                            color: AppTheme.textSecondary,
                            height: 1.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 36),

                // Grade sections
                StaggeredItem(
                  index: 1,
                  child: _GradeSection(
                    title: l10n.tr('grundschule'),
                    subtitle: '${l10n.tr('grades')} 1-4',
                    color: AppTheme.primaryColor,
                    grades: [1, 2, 3, 4],
                    selectedGrade: _selectedGrade,
                    onGradeSelected: (grade) =>
                        setState(() => _selectedGrade = grade),
                  ),
                ),
                const SizedBox(height: 16),

                StaggeredItem(
                  index: 2,
                  child: _GradeSection(
                    title: l10n.tr('mittelstufe'),
                    subtitle: '${l10n.tr('grades')} 5-10',
                    color: AppTheme.accentPurple,
                    grades: [5, 6, 7, 8, 9, 10],
                    selectedGrade: _selectedGrade,
                    onGradeSelected: (grade) =>
                        setState(() => _selectedGrade = grade),
                  ),
                ),
                const SizedBox(height: 16),

                StaggeredItem(
                  index: 3,
                  child: _GradeSection(
                    title: l10n.tr('oberstufe'),
                    subtitle: '${l10n.tr('grades')} 11-12',
                    color: AppTheme.accentPink,
                    grades: [11, 12],
                    selectedGrade: _selectedGrade,
                    onGradeSelected: (grade) =>
                        setState(() => _selectedGrade = grade),
                  ),
                ),
                const SizedBox(height: 16),

                // Not in school option
                StaggeredItem(
                  index: 4,
                  child: _NotInSchoolOption(
                    isSelected: _selectedGrade == 0,
                    onTap: () => setState(() => _selectedGrade = 0),
                  ),
                ),
                const SizedBox(height: 32),

                // Continue button
                StaggeredItem(
                  index: 5,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _selectedGrade != null && !_isSubmitting
                          ? _submit
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _selectedGrade != null
                            ? _getLevelColor(_selectedGrade!)
                            : AppTheme.cardElevated,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppTheme.cardElevated,
                        disabledForegroundColor: AppTheme.textTertiary,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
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
                          : Text(
                              l10n.tr('continue'),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Info
                StaggeredItem(
                  index: 6,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.cardColor,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
                      boxShadow: AppTheme.cardShadow(),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 20,
                          color: AppTheme.infoColor,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n.tr('level_change_info'),
                            style: AppTheme.bodySmall.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GradeSection extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color color;
  final List<int> grades;
  final int? selectedGrade;
  final ValueChanged<int> onGradeSelected;

  const _GradeSection({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.grades,
    required this.selectedGrade,
    required this.onGradeSelected,
  });

  Color _getLevelColor(int grade) {
    if (grade <= 4) return AppTheme.primaryColor;
    if (grade <= 10) return AppTheme.accentPurple;
    return AppTheme.accentPink;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        boxShadow: AppTheme.cardShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: grades.map((grade) {
              final isSelected = selectedGrade == grade;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onGradeSelected(grade);
                },
                child: AnimatedContainer(
                  duration: AppTheme.normalAnimation,
                  curve: AppTheme.smoothCurve,
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _getLevelColor(grade).withValues(alpha: 0.2)
                        : AppTheme.surfaceColor,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                    border: Border.all(
                      color: isSelected
                          ? _getLevelColor(grade)
                          : AppTheme.cardBorder,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '$grade',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected
                            ? _getLevelColor(grade)
                            : AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _NotInSchoolOption extends StatelessWidget {
  final bool isSelected;
  final VoidCallback onTap;

  const _NotInSchoolOption({
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: AnimatedContainer(
        duration: AppTheme.normalAnimation,
        curve: AppTheme.smoothCurve,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.accentGreen.withValues(alpha: 0.15)
              : AppTheme.cardColor,
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          border: Border.all(
            color: isSelected
                ? AppTheme.accentGreen
                : AppTheme.accentGreen.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: AppTheme.cardShadow(),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isSelected
                    ? AppTheme.accentGreen.withValues(alpha:0.2)
                    : AppTheme.surfaceColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      isSelected ? AppTheme.accentGreen : AppTheme.cardBorder,
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Icon(
                Icons.all_inclusive_rounded,
                size: 24,
                color:
                    isSelected ? AppTheme.accentGreen : AppTheme.textSecondary,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tr('not_in_school'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected
                          ? AppTheme.accentGreen
                          : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.tr('not_in_school_desc'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: AppTheme.accentGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check,
                  size: 16,
                  color: Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
