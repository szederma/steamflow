// lib/pages/home_page.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../ble/ble_controller.dart';
import '../services/user_data_service.dart';
import '../services/localization_service.dart';
import '../services/learning_progress_service.dart';
import '../services/ai_personalization_service.dart';
import '../services/ai_memory_service.dart';
import '../models/learning_progress.dart';
import '../widgets/device_picker.dart';
import '../widgets/app_avatar.dart';
import '../widgets/battery_indicator.dart';
import '../widgets/ai_suggestion_widgets.dart';
import '../utils/haptics.dart';
import '../theme/app_theme.dart';
import '../widgets/staggered_item.dart';
import '../widgets/animated_scale_tap.dart';
import '../widgets/app_design_system.dart';
import '../router/app_router.dart';

/// Home page - completely redesigned for clarity and professionalism
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final GlobalKey<AppAvatarState> _avatarKey = GlobalKey<AppAvatarState>();

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return StreamBuilder<Map<String, dynamic>?>(
      stream: UserDataService.instance.profileStream,
      initialData: UserDataService.instance.profile,
      builder: (context, profileSnap) {
        final isLoggedIn = FirebaseAuth.instance.currentUser != null;

        return StreamBuilder<AppBleStatus>(
          stream: BleController.I.statusStream,
          initialData: BleController.I.status,
          builder: (context, snap) {
            final status = snap.data ?? AppBleStatus.idle;

            return _HomeContent(
              avatarKey: _avatarKey,
              isLoggedIn: isLoggedIn,
              bleStatus: status,
            );
          },
        );
      },
    );
  }
}

/// Main content of the Home page
class _HomeContent extends StatelessWidget {
  final GlobalKey<AppAvatarState> avatarKey;
  final bool isLoggedIn;
  final AppBleStatus bleStatus;

  const _HomeContent({
    required this.avatarKey,
    required this.isLoggedIn,
    required this.bleStatus,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 900;

    return ListenableBuilder(
      listenable: LocalizationService.instance,
      builder: (context, _) {
        final l10n = LocalizationService.instance;
        final username = UserDataService.instance.getDisplayName();

        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: AppPageContainer(
                isDesktop: isDesktop,
                bottomPadding: 100,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ─── Welcome strip (compact) ───
                    _buildWelcomeStrip(context, l10n, username, isDesktop),

                    AppSectionSpacer(isDesktop: isDesktop),

                    // ─── Hero: Connect device (primary action) ───
                    _buildHeroDeviceCard(context, isDesktop),

                    AppSectionSpacer(isDesktop: isDesktop),

                    // ─── Hub: Play, Learn, Class ───
                    AppSectionTitle(
                      title: l10n.tr('explore'),
                      staggerIndex: 2,
                      margin: const EdgeInsets.only(bottom: 14),
                    ),
                    _buildHubGrid(context, l10n, isDesktop),

                    AppSectionSpacer(isDesktop: isDesktop),

                    // ─── Continue learning (if logged in + has progress) ───
                    if (isLoggedIn) ...[
                      _buildContinueLearningSection(
                          context, l10n, isDesktop),
                      AppSectionSpacer(isDesktop: isDesktop),
                    ],

                    // ─── Assistant ───
                    _buildAssistantSection(context, l10n, isDesktop),

                    // ─── Sign in (if not logged in) ───
                    if (!isLoggedIn) ...[
                      AppSectionSpacer(isDesktop: isDesktop),
                      _buildSignInPrompt(context, l10n),
                    ],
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
  // SECTION BUILDERS — New layout: strip → hero → hub → continue → assistant → sign in
  // ════════════════════════════════════════════════════════════════════════════

  Widget _buildWelcomeStrip(
    BuildContext context,
    LocalizationService l10n,
    String username,
    bool isDesktop,
  ) {
    final fullName = UserDataService.instance.getFullName();
    final avatarLetter = fullName.isNotEmpty ? fullName[0].toUpperCase() : 'U';
    final streak = AIMemoryService.instance.currentStreak;

    return StaggeredItem(
      index: 0,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (!isDesktop) ...[
            Hero(
              tag: 'app_logo',
              child: Image.asset(
                'assets/images/logo2.png',
                height: 40,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.bluetooth_audio_rounded,
                  size: 40,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isLoggedIn
                      ? '${l10n.tr('hello')}, $username'
                      : l10n.tr('welcome_to_steamflow'),
                  style: TextStyle(
                    fontSize: isDesktop ? 30 : 24,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                    letterSpacing: -0.5,
                    height: 1.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  isLoggedIn
                      ? l10n.tr('ready_to_explore')
                      : l10n.tr('lets_get_started'),
                  style: TextStyle(
                    fontSize: isDesktop ? 16 : 14,
                    color: AppTheme.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (isLoggedIn && streak > 0) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.accentOrange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppTheme.radiusFull),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🔥', style: TextStyle(fontSize: 13)),
                  const SizedBox(width: 4),
                  Text(
                    '$streak',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accentOrange,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (isLoggedIn) ...[
            const SizedBox(width: 10),
            CircleAvatar(
              radius: isDesktop ? 22 : 18,
              backgroundColor: AppTheme.cardColor,
              child: Text(
                avatarLetter,
                style: TextStyle(
                  color: AppTheme.primaryColor,
                  fontWeight: FontWeight.bold,
                  fontSize: isDesktop ? 16 : 14,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeroDeviceCard(BuildContext context, bool isDesktop) {
    return StaggeredItem(
      index: 1,
      child: _DeviceConnectionCard(
        status: bleStatus,
        isDesktop: isDesktop,
      ),
    );
  }

  Widget _buildHubGrid(
    BuildContext context,
    LocalizationService l10n,
    bool isDesktop,
  ) {
    final width = MediaQuery.of(context).size.width;
    final useColumn = width < 500;
    const gap = 16.0;

    final tiles = [
      HubNavTile(
        title: l10n.tr('nav_control'),
        subtitle: l10n.tr('control_subtitle'),
        icon: Icons.tune_rounded,
        accentColor: AppTheme.primaryColor,
        staggerIndex: 3,
        onTap: () => context.go(AppRoutes.control),
      ),
      HubNavTile(
        title: l10n.tr('nav_learn'),
        subtitle: l10n.tr('learn_subtitle'),
        icon: Icons.school_rounded,
        accentColor: AppTheme.accentPurple,
        staggerIndex: 4,
        onTap: () => context.go(AppRoutes.learn),
      ),
      HubNavTile(
        title: l10n.tr('nav_class'),
        subtitle: l10n.tr('my_class'),
        icon: Icons.groups_rounded,
        accentColor: AppTheme.accentGreen,
        staggerIndex: 5,
        onTap: () => context.go(AppRoutes.myClass),
      ),
    ];

    if (useColumn) {
      return Column(
        children: [
          for (int i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(height: gap),
            tiles[i],
          ],
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: tiles[0]),
        SizedBox(width: isDesktop ? 20 : gap),
        Expanded(child: tiles[1]),
        SizedBox(width: isDesktop ? 20 : gap),
        Expanded(child: tiles[2]),
      ],
    );
  }

  Widget _buildContinueLearningSection(
    BuildContext context,
    LocalizationService l10n,
    bool isDesktop,
  ) {
    final progressService = LearningProgressService.instance;
    final preferredLevel =
        UserDataService.instance.preferredLevel ?? 'grundschule';
    final exerciseToContinue = progressService.getExerciseToContinue();
    final recommendation =
        progressService.getSmartRecommendation(preferredLevel: preferredLevel);
    final stats = progressService.getStats();
    final hasProgress =
        stats.completedExercises > 0 || stats.inProgressExercises > 0;

    if (!hasProgress && exerciseToContinue == null && recommendation == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionTitle(
          title: l10n.tr('your_learning'),
          staggerIndex: 6,
          margin: const EdgeInsets.only(bottom: 14),
        ),
        if (exerciseToContinue != null)
          StaggeredItem(
            index: 7,
            child: _ContinueLearningCard(
                exercise: exerciseToContinue, isDesktop: isDesktop),
          )
        else if (recommendation != null)
          StaggeredItem(
            index: 7,
            child: _RecommendationCard(
                recommendation: recommendation, isDesktop: isDesktop),
          ),
        if (hasProgress) ...[
          const SizedBox(height: 12),
          StaggeredItem(
            index: 8,
            child: _MiniProgressCard(
                stats: stats, preferredLevel: preferredLevel),
          ),
        ],
      ],
    );
  }

  Widget _buildAssistantSection(
    BuildContext context,
    LocalizationService l10n,
    bool isDesktop,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionTitle(
          title: l10n.tr('ai_assistant'),
          staggerIndex: 9,
          margin: const EdgeInsets.only(bottom: 14),
        ),
        StaggeredItem(
          index: 10,
          child: _AssistantCard(
            avatarKey: avatarKey,
            isLoggedIn: isLoggedIn,
            onNavigate: (route) => context.go(route),
            isDesktop: isDesktop,
          ),
        ),
      ],
    );
  }

  Widget _buildSignInPrompt(BuildContext context, LocalizationService l10n) {
    return StaggeredItem(
      index: 5,
      child: _SignInCard(
        onTap: () => context.go('${AppRoutes.login}?returnTo=/home'),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// REUSABLE COMPONENTS
// ══════════════════════════════════════════════════════════════════════════════

/// Device connection card — hero primary action
class _DeviceConnectionCard extends StatefulWidget {
  final AppBleStatus status;
  final bool isDesktop;

  const _DeviceConnectionCard({required this.status, required this.isDesktop});

  @override
  State<_DeviceConnectionCard> createState() => _DeviceConnectionCardState();
}

class _DeviceConnectionCardState extends State<_DeviceConnectionCard> {
  bool _isHovered = false;

  Color get _statusColor => switch (widget.status) {
        AppBleStatus.connected => AppTheme.successColor,
        AppBleStatus.scanning => AppTheme.primaryColor,
        AppBleStatus.connecting => AppTheme.warningColor,
        AppBleStatus.poweredOff => AppTheme.errorColor,
        AppBleStatus.error => AppTheme.errorColor,
        _ => AppTheme.primaryColor,
      };

  IconData get _statusIcon => switch (widget.status) {
        AppBleStatus.connected => Icons.bluetooth_connected_rounded,
        AppBleStatus.scanning => Icons.bluetooth_searching_rounded,
        AppBleStatus.connecting => Icons.bluetooth_searching_rounded,
        AppBleStatus.poweredOff => Icons.bluetooth_disabled_rounded,
        AppBleStatus.error => Icons.error_outline_rounded,
        _ => Icons.bluetooth_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final isConnected = widget.status == AppBleStatus.connected;
    final canConnect = widget.status == AppBleStatus.idle ||
        widget.status == AppBleStatus.error;
    final isProcessing = widget.status == AppBleStatus.scanning ||
        widget.status == AppBleStatus.connecting;

    final subtitle = switch (widget.status) {
      AppBleStatus.connected => l10n.tr('connected_to_steamflow'),
      AppBleStatus.scanning => l10n.tr('scanning_for_steamflow'),
      AppBleStatus.connecting => l10n.tr('connecting'),
      AppBleStatus.poweredOff => l10n.tr('turn_on_bluetooth'),
      AppBleStatus.error => l10n.tr('could_not_connect_tap_retry'),
      _ => l10n.tr('tap_to_connect'),
    };

    final actionText = switch (widget.status) {
      AppBleStatus.connected => l10n.tr('go_play'),
      AppBleStatus.scanning => l10n.tr('searching'),
      AppBleStatus.connecting => l10n.tr('connecting'),
      AppBleStatus.poweredOff => l10n.tr('enable_bluetooth'),
      AppBleStatus.error => l10n.tr('try_again'),
      _ => l10n.tr('connect_now'),
    };

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: canConnect || isConnected
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: AnimatedScaleTap(
        scaleDown: AppTheme.pressedScale,
        duration: AppTheme.fastAnimation,
        curve: AppTheme.smoothCurve,
        onTap: () {
          AppHaptics.light();
          if (isConnected) {
            context.go(AppRoutes.control);
          } else if (canConnect) {
            showDevicePicker(context);
          }
        },
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: EdgeInsets.all(widget.isDesktop ? 28 : 24),
          decoration: BoxDecoration(
            color: _statusColor.withValues(alpha: _isHovered ? 0.12 : 0.06),
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: _isHovered
                ? AppTheme.cardShadow(tint: _statusColor)
                : AppTheme.cardShadow(),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  // Icon
                  Container(
                    padding: EdgeInsets.all(widget.isDesktop ? 16 : 14),
                    decoration: BoxDecoration(
                      color: _statusColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                    ),
                    child: Icon(
                      _statusIcon,
                      size: widget.isDesktop ? 36 : 32,
                      color: _statusColor,
                    ),
                  ),
                  SizedBox(width: widget.isDesktop ? 20 : 18),

                  // Text content
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.tr('steamflow_device'),
                          style: TextStyle(
                            fontSize: widget.isDesktop ? 22 : 20,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: Text(
                            subtitle,
                            key: ValueKey(widget.status),
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: widget.isDesktop ? 16 : 15,
                              height: 1.35,
                            ),
                          ),
                        ),
                        if (isConnected) ...[
                          const SizedBox(height: 8),
                          const BatteryIndicator(
                            iconSize: 18,
                            showPercentage: true,
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Action button
                  if (!isProcessing)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 12),
                      decoration: BoxDecoration(
                        color: _statusColor.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            actionText,
                            style: TextStyle(
                              color: _statusColor,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            isConnected
                                ? Icons.arrow_forward_rounded
                                : Icons.touch_app_rounded,
                            size: 18,
                            color: _statusColor,
                          ),
                        ],
                      ),
                    ),
                ],
              ),

              // Progress indicator
              if (isProcessing) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                  child: LinearProgressIndicator(
                    backgroundColor: Colors.white.withValues(alpha:0.1),
                    valueColor: AlwaysStoppedAnimation<Color>(_statusColor),
                    minHeight: 4,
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

/// Continue learning card
class _ContinueLearningCard extends StatefulWidget {
  final ExerciseProgress exercise;
  final bool isDesktop;

  const _ContinueLearningCard(
      {required this.exercise, required this.isDesktop});

  @override
  State<_ContinueLearningCard> createState() => _ContinueLearningCardState();
}

class _ContinueLearningCardState extends State<_ContinueLearningCard> {
  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final exerciseDef = ExerciseRegistry.allExercises
        .where((e) => e.id == widget.exercise.exerciseId)
        .firstOrNull;

    if (exerciseDef == null) return const SizedBox.shrink();

    return AnimatedScaleTap(
        scaleDown: AppTheme.pressedScale,
        duration: AppTheme.fastAnimation,
        curve: AppTheme.smoothCurve,
        onTap: () => _navigateToExercise(
            context, widget.exercise.exerciseId, widget.exercise.levelId),
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: EdgeInsets.all(widget.isDesktop ? 24 : 20),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: AppTheme.cardShadow(tint: AppTheme.accentYellow),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accentYellow.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                ),
                child: const Icon(
                  Icons.play_circle_filled_rounded,
                  color: AppTheme.accentYellow,
                  size: 28,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.tr('continue_learning'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.accentYellow,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.tr(exerciseDef.titleKey),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.tr(widget.exercise.levelId),
                      style: AppTheme.bodySmall.copyWith(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                color: AppTheme.accentYellow,
                size: 24,
              ),
            ],
          ),
        ),
    );
  }
}

/// Recommendation card
class _RecommendationCard extends StatefulWidget {
  final ExerciseRecommendation recommendation;
  final bool isDesktop;

  const _RecommendationCard(
      {required this.recommendation, required this.isDesktop});

  @override
  State<_RecommendationCard> createState() => _RecommendationCardState();
}

class _RecommendationCardState extends State<_RecommendationCard> {
  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final exerciseDef = ExerciseRegistry.allExercises
        .where((e) => e.id == widget.recommendation.exerciseId)
        .firstOrNull;

    if (exerciseDef == null) return const SizedBox.shrink();

    final isStartLevel =
        widget.recommendation.type == RecommendationType.startLevel;

    return AnimatedScaleTap(
        scaleDown: AppTheme.pressedScale,
        duration: AppTheme.fastAnimation,
        curve: AppTheme.smoothCurve,
        onTap: () => _navigateToExercise(context,
            widget.recommendation.exerciseId, widget.recommendation.levelId),
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: EdgeInsets.all(widget.isDesktop ? 24 : 20),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: AppTheme.cardShadow(tint: AppTheme.accentGreen),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accentGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                ),
                child: Icon(
                  isStartLevel
                      ? Icons.rocket_launch_rounded
                      : Icons.arrow_forward_rounded,
                  color: AppTheme.accentGreen,
                  size: 28,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isStartLevel
                          ? l10n.tr('start_learning')
                          : l10n.tr('recommended_next'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.accentGreen,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.tr(exerciseDef.titleKey),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.tr(widget.recommendation.levelId),
                      style: AppTheme.bodySmall.copyWith(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                color: AppTheme.accentGreen,
                size: 24,
              ),
            ],
          ),
        ),
    );
  }
}

/// Mini progress card
class _MiniProgressCard extends StatelessWidget {
  final LearningStats stats;
  final String preferredLevel;

  const _MiniProgressCard({required this.stats, required this.preferredLevel});

  Color get _levelColor => switch (preferredLevel) {
        'grundschule' => AppTheme.primaryColor,
        'mittelstufe' => AppTheme.accentPurple,
        'oberstufe' => AppTheme.accentPink,
        _ => AppTheme.primaryColor,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final progressService = LearningProgressService.instance;
    final levelProgress = progressService.getProgressForLevel(preferredLevel);
    final levelCompleted =
        progressService.progress.getCompletedCountForLevel(preferredLevel);
    final levelTotal =
        ExerciseRegistry.getTotalExercisesForLevel(preferredLevel);

    return AnimatedScaleTap(
      scaleDown: AppTheme.pressedScale,
      duration: AppTheme.fastAnimation,
      curve: AppTheme.smoothCurve,
      onTap: () => context.go(AppRoutes.learn),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.cardColor,
          borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
          boxShadow: AppTheme.cardShadow(),
        ),
        child: Row(
          children: [
            // Progress indicator
            SizedBox(
              width: 48,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: levelProgress,
                    strokeWidth: 4,
                    backgroundColor: _levelColor.withValues(alpha:0.15),
                    valueColor: AlwaysStoppedAnimation(_levelColor),
                    strokeCap: StrokeCap.round,
                  ),
                  Text(
                    '${(levelProgress * 100).toInt()}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _levelColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.tr(preferredLevel),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$levelCompleted / $levelTotal ${l10n.tr('exercises')}',
                    style: AppTheme.bodySmall.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.textTertiary,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }
}

/// Assistant card with Dóri
class _AssistantCard extends StatefulWidget {
  final GlobalKey<AppAvatarState>? avatarKey;
  final bool isLoggedIn;
  final void Function(String route)? onNavigate;
  final bool isDesktop;

  const _AssistantCard({
    this.avatarKey,
    required this.isLoggedIn,
    this.onNavigate,
    required this.isDesktop,
  });

  @override
  State<_AssistantCard> createState() => _AssistantCardState();
}

class _AssistantCardState extends State<_AssistantCard> {
  final List<Map<String, dynamic>> _defaultMessages = [
    {'key': 'dori_greeting', 'mood': AvatarMood.excited},
    {'key': 'dori_help', 'mood': AvatarMood.happy},
    {'key': 'dori_connect', 'mood': AvatarMood.happy},
    {'key': 'dori_ready', 'mood': AvatarMood.excited},
  ];

  int _messageIndex = 0;
  int _suggestionIndex = 0;
  AvatarMood _mood = AvatarMood.excited;
  AvatarAction _action = AvatarAction.waving;

  @override
  void initState() {
    super.initState();

    if (widget.isLoggedIn) {
      _refreshSuggestions();
      AIPersonalizationService.instance.addListener(_onServiceUpdate);
    }

    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _action = AvatarAction.speaking;
          _mood = AvatarMood.happy;
        });
        widget.avatarKey?.currentState?.startSpeaking(_getCurrentMessage());
      }
    });

    _startMessageCycle();
  }

  @override
  void dispose() {
    if (widget.isLoggedIn) {
      AIPersonalizationService.instance.removeListener(_onServiceUpdate);
    }
    super.dispose();
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshSuggestions() async {
    await AIPersonalizationService.instance.generateHomeSuggestions();
  }

  List<AISuggestion> _getSuggestions() {
    if (!widget.isLoggedIn) return [];
    final service = AIPersonalizationService.instance;
    if (!service.isAIEnabled('home')) return [];
    return service.getSuggestionsForPage('home');
  }

  String _getCurrentMessage() {
    final suggestions = _getSuggestions();
    if (suggestions.isNotEmpty) {
      return suggestions[_suggestionIndex % suggestions.length].message;
    }
    return LocalizationService.instance
        .tr(_defaultMessages[_messageIndex]['key'] as String);
  }

  AISuggestion? _getCurrentSuggestion() {
    final suggestions = _getSuggestions();
    if (suggestions.isNotEmpty) {
      return suggestions[_suggestionIndex % suggestions.length];
    }
    return null;
  }

  void _startMessageCycle() async {
    await Future.delayed(const Duration(seconds: 8));
    while (mounted) {
      final suggestions = _getSuggestions();
      setState(() {
        if (suggestions.isNotEmpty) {
          _suggestionIndex = (_suggestionIndex + 1) % suggestions.length;
          _mood = AvatarMood.happy;
        } else {
          _messageIndex = (_messageIndex + 1) % _defaultMessages.length;
          _mood = _defaultMessages[_messageIndex]['mood'] as AvatarMood;
        }
      });
      widget.avatarKey?.currentState?.startSpeaking(_getCurrentMessage());
      await Future.delayed(const Duration(seconds: 8));
    }
  }

  void _onAvatarTap() {
    setState(() {
      _mood = AvatarMood.excited;
      _action = AvatarAction.waving;
    });
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (mounted) {
        setState(() {
          _mood = AvatarMood.happy;
          _action = AvatarAction.speaking;
        });
        widget.avatarKey?.currentState?.startSpeaking(_getCurrentMessage());
      }
    });
  }

  void _onSuggestionTap() {
    final suggestion = _getCurrentSuggestion();
    if (suggestion?.actionRoute != null) {
      widget.onNavigate?.call(suggestion!.actionRoute!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final message = _getCurrentMessage();
    final suggestion = _getCurrentSuggestion();
    final suggestions = _getSuggestions();
    final avatarSize = widget.isDesktop ? 100.0 : 85.0;

    return Container(
      padding: EdgeInsets.all(widget.isDesktop ? 24 : 20),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        boxShadow: AppTheme.cardShadow(tint: AppTheme.accentPurple),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Avatar
          SizedBox(
            width: avatarSize,
            height: avatarSize + 10,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                Positioned(
                  bottom: -10,
                  child: AppAvatar(
                    key: widget.avatarKey,
                    size: avatarSize,
                    mood: _mood,
                    action: _action,
                    onTap: _onAvatarTap,
                    showSpeechBubble: false,
                    currentPage: 'Home',
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: widget.isDesktop ? 16 : 14),

          // Message bubble
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap:
                      suggestion?.actionRoute != null ? _onSuggestionTap : null,
                  child: Container(
                    padding: EdgeInsets.all(widget.isDesktop ? 18 : 16),
                    decoration: BoxDecoration(
                      color: AppTheme.cardElevated,
                      borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        buildFormattedAIText(
                          message,
                          baseStyle: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: widget.isDesktop ? 16 : 15,
                            height: 1.5,
                          ),
                        ),
                        if (suggestion?.actionRoute != null) ...[
                          const SizedBox(height: 10),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: AppTheme.accentPurple,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l10n.tr('learn_more'),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.accentPurple,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // Pagination dots
                if (suggestions.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 14, top: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(suggestions.length, (i) {
                        final isActive =
                            i == (_suggestionIndex % suggestions.length);
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: isActive ? 16 : 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 4),
                          decoration: BoxDecoration(
                            color: isActive
                                ? AppTheme.accentPurple
                                : AppTheme.accentPurple.withValues(alpha:0.3),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        );
                      }),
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

/// Sign in card
class _SignInCard extends StatefulWidget {
  final VoidCallback onTap;

  const _SignInCard({required this.onTap});

  @override
  State<_SignInCard> createState() => _SignInCardState();
}

class _SignInCardState extends State<_SignInCard> {
  bool _isHovered = false;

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
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: AppTheme.cardShadow(tint: AppTheme.primaryColor),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                ),
                child: const Icon(
                  Icons.person_add_rounded,
                  color: AppTheme.primaryColor,
                  size: 28,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.tr('sign_in_to_save'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.tr('sign_in_benefit'),
                      style: AppTheme.bodySmall.copyWith(fontSize: 14),
                    ),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: AppTheme.normalAnimation,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isHovered
                      ? AppTheme.primaryColor.withValues(alpha: 0.15)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: AppTheme.primaryColor,
                ),
              ),
            ],
          ),
        ),
      ),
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
