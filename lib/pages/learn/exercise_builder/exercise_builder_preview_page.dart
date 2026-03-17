// lib/pages/learn/exercise_builder/exercise_builder_preview_page.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../ble/ble_controller.dart';
import '../../../models/custom_exercise.dart';
import '../../../services/cloud_ai_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';
import '../../../models/tone_configuration.dart';
import '../../../services/tone_range_service.dart';
import '../../../widgets/device_picker.dart';
import '../../../widgets/exercise_animation_widgets.dart';
import '../../../widgets/tone_player_widget.dart';

const double _kMaxContentWidth = 980;

/// Preview/play-through of a custom exercise (as a student would see it).
/// When [bleController] is provided, sensor steps show live BLE readings and success state.
/// [coordinateStepTargetCount] optionally maps step id -> number of targets (from builder) so multi-target is reliable.
class ExerciseBuilderPreviewPage extends StatefulWidget {
  final CustomExercise exercise;
  final VoidCallback onBack;
  final BleController? bleController;
  final Map<String, int>? coordinateStepTargetCount;

  const ExerciseBuilderPreviewPage({
    super.key,
    required this.exercise,
    required this.onBack,
    this.bleController,
    this.coordinateStepTargetCount,
  });

  @override
  State<ExerciseBuilderPreviewPage> createState() => _ExerciseBuilderPreviewPageState();
}

class _ExerciseBuilderPreviewPageState extends State<ExerciseBuilderPreviewPage> {
  late PageController _pageController;
  int _currentIndex = 0;
  final Set<int> _completedStepIndices = {};
  StreamSubscription<AppBleStatus>? _bleStatusSub;

  String? get _effectivePreviewLanguage =>
      widget.exercise.languageMode == ExerciseLanguageMode.fixed
          ? widget.exercise.fixedLanguage
          : null;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    LocalizationService.instance
        .setPreviewLanguageOverride(_effectivePreviewLanguage);
    final ble = widget.bleController;
    if (ble != null) {
      _bleStatusSub = ble.statusStream.listen((_) {
        if (mounted) setState(() {});
      });
    }
    final steps = widget.exercise.steps;
    if (steps.isNotEmpty && _isContentOnlyStep(steps[0])) {
      _completedStepIndices.add(0);
    }
  }

  @override
  void dispose() {
    LocalizationService.instance.setPreviewLanguageOverride(null);
    _bleStatusSub?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _markStepCompleted(int stepIndex) {
    if (mounted) setState(() => _completedStepIndices.add(stepIndex));
  }

  bool _isContentOnlyStep(ExerciseStep step) {
    return step is ExplanationStep || step is AnimationStep || step is InfoCardStep;
  }

  void _goTo(int index) {
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    LocalizationService.instance
        .setPreviewLanguageOverride(_effectivePreviewLanguage);
    final l10n = LocalizationService.instance;
    final steps = widget.exercise.steps;
    final hasSteps = steps.isNotEmpty;
    final screenW = MediaQuery.of(context).size.width;
    final isWide = screenW > 600;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: widget.onBack,
        ),
        centerTitle: true,
        title: Text(
          widget.exercise.title.isEmpty ? l10n.tr('preview') : widget.exercise.title,
          style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: !hasSteps
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inbox_rounded, size: 56, color: AppTheme.textTertiary),
                    const SizedBox(height: 16),
                    Text(
                      l10n.tr('add_first_step'),
                      style: AppTheme.bodyLarge.copyWith(color: AppTheme.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                // Step progress dots
                _StepProgressBar(
                  total: steps.length,
                  current: _currentIndex,
                  completedIndices: _completedStepIndices,
                  onTap: _goTo,
                ),
                // Step content
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    physics: _StepGatedPhysics(
                      allowForward: _completedStepIndices.contains(_currentIndex),
                    ),
                    itemCount: steps.length,
                    onPageChanged: (i) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _currentIndex = i;
                        if (i < steps.length && _isContentOnlyStep(steps[i])) {
                          _completedStepIndices.add(i);
                        }
                      });
                    },
                    itemBuilder: (context, index) {
                      return _KeepAliveStep(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            isWide ? 32 : 16,
                            12,
                            isWide ? 32 : 16,
                            24,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: _kMaxContentWidth),
                              child: _StepPreview(
                                step: steps[index],
                                stepIndex: index,
                                index: index + 1,
                                total: steps.length,
                                bleController: widget.bleController,
                                onStepCompleted: () => _markStepCompleted(index),
                                coordinateStepTargetCount: widget.coordinateStepTargetCount,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Bottom navigation
                _BottomNav(
                  currentIndex: _currentIndex,
                  total: steps.length,
                  canGoNext: _completedStepIndices.contains(_currentIndex),
                  onPrevious: _currentIndex > 0 ? () => _goTo(_currentIndex - 1) : null,
                  onNext: _currentIndex < steps.length - 1 && _completedStepIndices.contains(_currentIndex)
                      ? () => _goTo(_currentIndex + 1)
                      : null,
                  onDone: widget.onBack,
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Blocks forward swiping when the current step isn't completed yet.
// Backward swiping is always allowed.
// ---------------------------------------------------------------------------
class _StepGatedPhysics extends ScrollPhysics {
  final bool allowForward;

  const _StepGatedPhysics({this.allowForward = true, super.parent});

  @override
  _StepGatedPhysics applyTo(ScrollPhysics? ancestor) {
    return _StepGatedPhysics(
      allowForward: allowForward,
      parent: buildParent(ancestor),
    );
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    if (!allowForward && value > position.pixels) {
      return value - position.pixels;
    }
    return super.applyBoundaryConditions(position, value);
  }
}

// ---------------------------------------------------------------------------
// Keeps each step's state alive when switching pages (inputs, answers, etc.)
// ---------------------------------------------------------------------------
class _KeepAliveStep extends StatefulWidget {
  final Widget child;

  const _KeepAliveStep({required this.child});

  @override
  State<_KeepAliveStep> createState() => _KeepAliveStepState();
}

class _KeepAliveStepState extends State<_KeepAliveStep> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

// ---------------------------------------------------------------------------
// Step Progress Bar (segmented dots)
// ---------------------------------------------------------------------------
class _StepProgressBar extends StatelessWidget {
  final int total;
  final int current;
  final Set<int> completedIndices;
  final ValueChanged<int> onTap;

  const _StepProgressBar({
    required this.total,
    required this.current,
    required this.completedIndices,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kMaxContentWidth),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    '${l10n.tr('step')} ${current + 1} / $total',
                    style: AppTheme.caption.copyWith(color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Text(
                    '${((current + 1) / total * 100).round()}%',
                    style: AppTheme.caption.copyWith(color: AppTheme.primaryColor, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: List.generate(total, (i) {
                  final done = i <= current;
                  final canTap = i <= current ||
                      (i == current + 1 && completedIndices.contains(current));
                  return Expanded(
                    child: GestureDetector(
                      onTap: canTap ? () => onTap(i) : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeInOutCubic,
                        height: i == current ? 7 : 5,
                        margin: EdgeInsets.only(right: i < total - 1 ? 3 : 0),
                        decoration: BoxDecoration(
                          color: done
                              ? AppTheme.primaryColor
                              : AppTheme.cardBorder,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bottom Navigation
// ---------------------------------------------------------------------------
class _BottomNav extends StatelessWidget {
  final int currentIndex;
  final int total;
  final bool canGoNext;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onDone;

  const _BottomNav({
    required this.currentIndex,
    required this.total,
    this.canGoNext = true,
    this.onPrevious,
    this.onNext,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final isLast = currentIndex >= total - 1;
    final screenW = MediaQuery.of(context).size.width;
    final hasShellNavBar = screenW <= 800;
    final systemBottom = MediaQuery.of(context).viewPadding.bottom;
    final extraBottom = hasShellNavBar
        ? systemBottom + AppTheme.bottomNavHeight + 28
        : systemBottom;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        border: Border(top: BorderSide(color: AppTheme.cardBorder)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: extraBottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _kMaxContentWidth),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  if (onPrevious != null)
                    TextButton.icon(
                      onPressed: onPrevious,
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: Text(l10n.tr('previous')),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    )
                  else
                    const SizedBox(width: 80),
                  const Spacer(),
                  if (!isLast)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!canGoNext)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              l10n.tr('complete_step_to_continue'),
                              style: AppTheme.caption.copyWith(color: AppTheme.textSecondary, fontStyle: FontStyle.italic),
                            ),
                          ),
                        FilledButton.icon(
                          onPressed: onNext,
                          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                          label: Text(l10n.tr('next')),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ],
                    )
                  else
                    FilledButton.icon(
                      onPressed: onDone,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(l10n.tr('done')),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accentGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Step Preview Router
// ---------------------------------------------------------------------------
class _StepPreview extends StatelessWidget {
  final ExerciseStep step;
  final int stepIndex;
  final int index;
  final int total;
  final BleController? bleController;
  final VoidCallback? onStepCompleted;
  final Map<String, int>? coordinateStepTargetCount;

  const _StepPreview({
    required this.step,
    required this.stepIndex,
    required this.index,
    required this.total,
    this.bleController,
    this.onStepCompleted,
    this.coordinateStepTargetCount,
  });

  @override
  Widget build(BuildContext context) {
    return switch (step) {
      ExplanationStep s => _ExplanationPreview(step: s),
      AnimationStep s => _AnimationStepPreview(step: s),
      SensorTaskStep s => bleController != null
          ? _SensorTaskPreviewWithBle(step: s, bleController: bleController!, onStepCompleted: onStepCompleted)
          : _SensorTaskPreview(step: s),
      QuizStep s => _QuizPreview(step: s, onStepCompleted: onStepCompleted),
      MatchingStep s => _MatchingPreview(step: s, onStepCompleted: onStepCompleted),
      FillBlanksStep s => _FillBlanksPreview(step: s, onStepCompleted: onStepCompleted),
      TrueFalseStep s => _TrueFalsePreview(step: s, onStepCompleted: onStepCompleted),
      OrderingStep s => _OrderingPreview(step: s, onStepCompleted: onStepCompleted),
      InfoCardStep s => _InfoCardPreview(step: s),
      FreeResponseStep s => _FreeResponsePreview(step: s, onStepCompleted: onStepCompleted),
      CalculationStep s => _CalculationPreview(step: s, onStepCompleted: onStepCompleted),
      SortCategoriesStep s => _SortCategoriesPreview(step: s, onStepCompleted: onStepCompleted),
      ToneTargetGameStep s => bleController != null
          ? _ToneTargetGamePreview(step: s, bleController: bleController!, onStepCompleted: onStepCompleted)
          : _ToneTargetGamePreviewNoBle(step: s),
      CoordinateTargetStep s => bleController != null
          ? KeyedSubtree(
              key: ValueKey('coord_${s.id}_${coordinateStepTargetCount?[s.id] ?? s.numberOfTargets}_${s.targetMode.name}_${s.targetPoints.length}'),
              child: _CoordinateTargetPreview(
                step: s,
                bleController: bleController!,
                onStepCompleted: onStepCompleted,
                requiredTargetCountOverride: coordinateStepTargetCount?[s.id],
              ),
            )
          : _CoordinateTargetPreviewNoBle(step: s),
      SingleAxisTargetStep s => bleController != null
          ? _SingleAxisTargetPreview(step: s, bleController: bleController!, onStepCompleted: onStepCompleted)
          : _SingleAxisTargetPreviewNoBle(step: s),
      _ => const SizedBox.shrink(),
    };
  }
}

// ---------------------------------------------------------------------------
// Shared card wrapper
// ---------------------------------------------------------------------------
class _StepCard extends StatelessWidget {
  final Color? accentColor;
  final Widget child;

  const _StepCard({this.accentColor, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: accentColor != null
            ? Border.all(color: accentColor!.withValues(alpha: 0.3), width: 1.5)
            : Border.all(color: AppTheme.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Small colored label for interactive step types.
class _StepTypeLabel extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _StepTypeLabel({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Explanation Preview - clean content-first
// ---------------------------------------------------------------------------
class _ExplanationPreview extends StatelessWidget {
  final ExplanationStep step;

  const _ExplanationPreview({required this.step});

  @override
  Widget build(BuildContext context) {
    if (step.content.isEmpty && !step.hasAnimation) {
      return _StepCard(
        child: Center(
          child: Text(
            LocalizationService.instance.tr('explanation_hint'),
            style: AppTheme.bodyMedium.copyWith(color: AppTheme.textTertiary, fontStyle: FontStyle.italic),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return _StepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (step.content.isNotEmpty)
            SelectableText(
              step.content,
              style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.7),
            ),
          if (step.hasAnimation && step.animationType != null && step.animationType!.isNotEmpty) ...[
            if (step.content.isNotEmpty) const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ExerciseAnimationPlayer(
                animationType: step.animationType!,
                animationConfig: normalizeSchemaConfigForPreview(Map<String, dynamic>.from(step.animationConfig)),
                caption: step.animationDescription,
                height: 220,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Animation Step Preview
// ---------------------------------------------------------------------------
class _AnimationStepPreview extends StatelessWidget {
  final AnimationStep step;

  const _AnimationStepPreview({required this.step});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    if (step.animationType.isEmpty) {
      return _StepCard(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              l10n.tr('describe_animation_hint'),
              style: AppTheme.bodyMedium.copyWith(color: AppTheme.textTertiary),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return _StepCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (step.caption.isNotEmpty) ...[
            Text(
              step.caption,
              style: AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 16),
          ],
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ExerciseAnimationPlayer(
              animationType: step.animationType.isNotEmpty ? step.animationType : 'schema',
              animationConfig: normalizeSchemaConfigForPreview(Map<String, dynamic>.from(step.animationConfig)),
              caption: step.caption.isNotEmpty ? null : (step.animationDescription.isNotEmpty ? step.animationDescription : null),
              height: 240,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sensor Task Preview (no BLE controller - show connect CTA)
// ---------------------------------------------------------------------------
class _SensorTaskPreview extends StatelessWidget {
  final SensorTaskStep step;

  const _SensorTaskPreview({required this.step});

  (IconData icon, String label, Color color) _style(LocalizationService l10n) {
    switch (step.taskType) {
      case SensorTaskType.distanceReading:
        return (Icons.straighten_rounded, l10n.tr('block_distance_task'), AppTheme.accentGreen);
      case SensorTaskType.toneMatch:
        return (Icons.music_note_rounded, l10n.tr('block_sound_task'), AppTheme.accentPurple);
      case SensorTaskType.holdDistance:
        return (Icons.timer_rounded, l10n.tr('block_hold_task'), const Color(0xFF00897B));
      case SensorTaskType.toneSequence:
        return (Icons.queue_music_rounded, l10n.tr('block_sequence_task'), const Color(0xFF7B1FA2));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final (icon, label, color) = _style(l10n);
    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: icon, label: label, color: color),
          const SizedBox(height: 16),
          Text(
            step.instructions.isEmpty ? l10n.tr('task_instructions_hint') : step.instructions,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
          ),
          const SizedBox(height: 20),
          _SteamflowConnectCard(
            color: color,
            onConnect: () => showDevicePicker(context),
          ),
        ],
      ),
    );
  }
}

/// Reusable card: connect STEAMflow device CTA.
class _SteamflowConnectCard extends StatelessWidget {
  final Color color;
  final VoidCallback onConnect;

  const _SteamflowConnectCard({required this.color, required this.onConnect});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sensors_rounded, size: 28, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.tr('steamflow_connect_required'),
                  style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('steamflow_connect_required_desc'),
            style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onConnect,
            icon: const Icon(Icons.bluetooth_searching_rounded, size: 20),
            label: Text(l10n.tr('steamflow_connect_btn')),
            style: FilledButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sensor task with BLE: when connected shows tone player + live feedback; when not, shows connect CTA.
class _SensorTaskPreviewWithBle extends StatefulWidget {
  final SensorTaskStep step;
  final BleController bleController;
  final VoidCallback? onStepCompleted;

  const _SensorTaskPreviewWithBle({required this.step, required this.bleController, this.onStepCompleted});

  @override
  State<_SensorTaskPreviewWithBle> createState() => _SensorTaskPreviewWithBleState();
}

class _SensorTaskPreviewWithBleState extends State<_SensorTaskPreviewWithBle> {
  StreamSubscription<BleReading>? _readingSub;
  StreamSubscription<AppBleStatus>? _statusSub;
  BleReading? _reading;
  AppBleStatus _status = AppBleStatus.idle;
  bool _soundTaskSuccess = false;
  int _sequenceIndex = 0;
  bool _sequenceTaskSuccess = false;
  bool _holdTaskSuccess = false;
  double _holdAccumulatedSec = 0;
  DateTime? _lastInRangeAt;
  bool _reportedCompletion = false;

  void _checkAndReportCompletion() {
    if (_reportedCompletion || !mounted) return;
    final step = widget.step;
    final done = step.taskType == SensorTaskType.distanceReading && _distanceSuccess
        || step.taskType == SensorTaskType.toneMatch && _soundTaskSuccess
        || step.taskType == SensorTaskType.holdDistance && _holdTaskSuccess
        || step.taskType == SensorTaskType.toneSequence && _sequenceTaskSuccess;
    if (done) {
      _reportedCompletion = true;
      widget.onStepCompleted?.call();
    }
  }

  /// Reading in cm for the configured sensor side (left, right, or either).
  double? _readingCm() {
    final side = widget.step.sensorSide;
    if (side == SensorSide.left) return _reading?.leftCm;
    if (side == SensorSide.right) return _reading?.rightCm;
    final l = _reading?.leftCm;
    final r = _reading?.rightCm;
    if (l != null && r != null) return (l + r) / 2;
    return l ?? r;
  }

  @override
  void initState() {
    super.initState();
    _reading = widget.bleController.lastReading;
    _status = widget.bleController.status;
    _readingSub = widget.bleController.readings.listen((r) {
      if (!mounted) return;
      final step = widget.step;
      if (step.taskType == SensorTaskType.holdDistance && !_holdTaskSuccess) {
        final inRange = _isInRangeForHold(r);
        final now = DateTime.now();
        if (inRange) {
          final prev = _lastInRangeAt ?? now;
          _lastInRangeAt = now;
          final delta = now.difference(prev).inMilliseconds / 1000.0;
          final accumulated = _holdAccumulatedSec + delta;
          final need = (step.holdDurationSeconds ?? 3).toDouble();
          if (accumulated >= need) {
            setState(() {
              _holdTaskSuccess = true;
              _holdAccumulatedSec = need;
            });
            HapticFeedback.mediumImpact();
            _checkAndReportCompletion();
          } else {
            setState(() => _holdAccumulatedSec = accumulated);
          }
        } else {
          _lastInRangeAt = null;
          setState(() => _holdAccumulatedSec = 0);
        }
      }
      setState(() => _reading = r);
      _checkAndReportCompletion();
    });
    _statusSub = widget.bleController.statusStream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
  }

  bool _isInRangeForHold(BleReading r) {
    double? cm;
    switch (widget.step.sensorSide) {
      case SensorSide.left:
        cm = r.leftCm;
        break;
      case SensorSide.right:
        cm = r.rightCm;
        break;
      case SensorSide.both:
        cm = r.leftCm ?? r.rightCm;
        break;
    }
    if (cm == null) return false;
    final s = widget.step;
    switch (s.successCondition) {
      case SensorSuccessCondition.anyReading:
        return true;
      case SensorSuccessCondition.withinRange:
        final min = s.rangeMinCm ?? 0;
        final max = s.rangeMaxCm ?? 500;
        return cm >= min && cm <= max;
      case SensorSuccessCondition.exactValue:
        final target = s.targetValueCm ?? 0;
        return (cm - target).abs() < 2;
    }
  }

  @override
  void dispose() {
    _readingSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }

  bool get _distanceSuccess {
    final s = widget.step;
    if (s.taskType != SensorTaskType.distanceReading) return false;
    final cm = _readingCm();
    if (cm == null) return false;
    switch (s.successCondition) {
      case SensorSuccessCondition.anyReading:
        return true;
      case SensorSuccessCondition.withinRange:
        final min = s.rangeMinCm ?? 0;
        final max = s.rangeMaxCm ?? 500;
        return cm >= min && cm <= max;
      case SensorSuccessCondition.exactValue:
        final target = s.targetValueCm ?? 0;
        return (cm - target).abs() < 2;
    }
  }

  String get _liveReadingLabel {
    switch (widget.step.sensorSide) {
      case SensorSide.left:
        return _reading?.leftCm != null ? '${_reading!.leftCm!.toStringAsFixed(1)} cm' : '—';
      case SensorSide.right:
        return _reading?.rightCm != null ? '${_reading!.rightCm!.toStringAsFixed(1)} cm' : '—';
      case SensorSide.both:
        return _reading?.leftCm != null || _reading?.rightCm != null
            ? 'L: ${_reading?.leftCm?.toStringAsFixed(1) ?? "—"}  R: ${_reading?.rightCm?.toStringAsFixed(1) ?? "—"} cm'
            : '—';
    }
  }

  (IconData icon, String label, Color color) _stepStyle() {
    final l10n = LocalizationService.instance;
    switch (widget.step.taskType) {
      case SensorTaskType.distanceReading:
        return (Icons.straighten_rounded, l10n.tr('block_distance_task'), AppTheme.accentGreen);
      case SensorTaskType.toneMatch:
        return (Icons.music_note_rounded, l10n.tr('block_sound_task'), AppTheme.accentPurple);
      case SensorTaskType.holdDistance:
        return (Icons.timer_rounded, l10n.tr('block_hold_task'), const Color(0xFF00897B));
      case SensorTaskType.toneSequence:
        return (Icons.queue_music_rounded, l10n.tr('block_sequence_task'), const Color(0xFF7B1FA2));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final (icon, label, color) = _stepStyle();
    final isDistance = widget.step.taskType == SensorTaskType.distanceReading;
    final isHold = widget.step.taskType == SensorTaskType.holdDistance;
    final isSound = widget.step.taskType == SensorTaskType.toneMatch;
    final isSequence = widget.step.taskType == SensorTaskType.toneSequence;
    final showDistanceStrip = isDistance || isHold;
    final connected = _status == AppBleStatus.connected;

    if (!connected) {
      return _StepCard(
        accentColor: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StepTypeLabel(icon: icon, label: label, color: color),
            const SizedBox(height: 16),
            Text(
              widget.step.instructions.isEmpty ? l10n.tr('task_instructions_hint') : widget.step.instructions,
              style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
            ),
            const SizedBox(height: 20),
            _SteamflowConnectCard(
              color: color,
              onConnect: () => showDevicePicker(context),
            ),
          ],
        ),
      );
    }

    final tones = widget.step.targetTones;
    final currentTone = tones.isNotEmpty && _sequenceIndex < tones.length ? tones[_sequenceIndex] : null;

    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: icon, label: label, color: color),
          const SizedBox(height: 16),
          Text(
            widget.step.instructions.isEmpty ? l10n.tr('task_instructions_hint') : widget.step.instructions,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 200,
            child: TonePlayerWidget(
              isVisible: true,
              showLabels: true,
              showWaveform: false,
              showLiveDistances: isDistance || isHold,
              targetTone: isSound ? (widget.step.targetTone ?? 'C4') : (isSequence ? currentTone : null),
              hideTargetTone: isDistance || isHold,
              onToneMatched: isSound
                  ? (_) {
                      if (!_soundTaskSuccess && mounted) {
                        setState(() => _soundTaskSuccess = true);
                        HapticFeedback.mediumImpact();
                        _checkAndReportCompletion();
                      }
                    }
                  : isSequence && currentTone != null
                      ? (tone) {
                          if (tone == currentTone && mounted && _sequenceIndex < tones.length) {
                            setState(() {
                              _sequenceIndex++;
                              if (_sequenceIndex >= tones.length) _sequenceTaskSuccess = true;
                            });
                            HapticFeedback.mediumImpact();
                            _checkAndReportCompletion();
                          }
                        }
                      : null,
              enhancedMode: false,
            ),
          ),
          const SizedBox(height: 16),
          if (showDistanceStrip) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        l10n.tr('live_reading'),
                        style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _liveReadingLabel,
                          style: AppTheme.bodyLarge.copyWith(color: color, fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isDistance && _distanceSuccess)
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 24),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  widget.step.successMessage ?? l10n.tr('success'),
                                  style: AppTheme.bodyMedium.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (isHold && _holdTaskSuccess)
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 24),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  widget.step.successMessage ?? l10n.tr('success'),
                                  style: AppTheme.bodyMedium.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (isHold && !_holdTaskSuccess) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: (_holdAccumulatedSec / ((widget.step.holdDurationSeconds ?? 3).toDouble())).clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: color.withValues(alpha: 0.2),
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.tr('hold_progress').replaceAll('{sec}', _holdAccumulatedSec.toStringAsFixed(1)).replaceAll('{total}', '${widget.step.holdDurationSeconds ?? 3} s'),
                      style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
          ] else if (isSound) ...[
            if (_soundTaskSuccess)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.accentGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.accentGreen.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.step.successMessage ?? l10n.tr('success'),
                        style: AppTheme.bodyLarge.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  l10n.tr('steamflow_play_tone_hint').replaceAll('{tone}', widget.step.targetTone ?? 'C4'),
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, fontStyle: FontStyle.italic),
                ),
              ),
          ] else if (isSequence) ...[
            if (_sequenceTaskSuccess)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.accentGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.accentGreen.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.step.successMessage ?? l10n.tr('success'),
                        style: AppTheme.bodyLarge.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              Text(
                l10n.tr('tone_sequence_play_order'),
                style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: tones.asMap().entries.map((e) {
                  final i = e.key;
                  final t = e.value;
                  final done = i < _sequenceIndex;
                  final current = i == _sequenceIndex;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: current ? color.withValues(alpha: 0.2) : (done ? AppTheme.accentGreen.withValues(alpha: 0.15) : color.withValues(alpha: 0.08)),
                      borderRadius: BorderRadius.circular(8),
                      border: current ? Border.all(color: color, width: 2) : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (done) Icon(Icons.check_rounded, size: 16, color: AppTheme.accentGreen),
                        if (done) const SizedBox(width: 4),
                        Text('${i + 1}. $t', style: AppTheme.bodyMedium.copyWith(
                          color: current ? color : AppTheme.textPrimary,
                          fontWeight: current ? FontWeight.w600 : FontWeight.normal,
                        )),
                      ],
                    ),
                  );
                }).toList(),
              ),
              if (currentTone != null) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.tr('sequence_next_tone').replaceAll('{tone}', currentTone),
                  style: AppTheme.bodySmall.copyWith(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tone Target Game Preview (no BLE: show connect CTA)
// ---------------------------------------------------------------------------
class _ToneTargetGamePreviewNoBle extends StatelessWidget {
  final ToneTargetGameStep step;

  const _ToneTargetGamePreviewNoBle({required this.step});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFFE91E63);
    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.games_rounded, label: l10n.tr('block_tone_target_game'), color: color),
          const SizedBox(height: 16),
          Text(
            step.instructions.isEmpty ? l10n.tr('tone_target_game_instructions_hint') : step.instructions,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
          ),
          const SizedBox(height: 20),
          _SteamflowConnectCard(color: color, onConnect: () => showDevicePicker(context)),
        ],
      ),
    );
  }
}

bool _toneMatchesChallenge(ToneTargetChallenge c, String playedTone) {
  final tones = ToneConfiguration.allTones;
  final idx = tones.indexOf(playedTone);
  if (idx < 0) return false;
  switch (c.kind) {
    case ToneTargetKind.single:
      return c.toneSingle == playedTone;
    case ToneTargetKind.range:
      final minT = c.toneRangeMin;
      final maxT = c.toneRangeMax;
      if (minT == null || maxT == null) return false;
      final minIdx = tones.indexOf(minT);
      final maxIdx = tones.indexOf(maxT);
      if (minIdx < 0 || maxIdx < 0) return false;
      final lo = minIdx < maxIdx ? minIdx : maxIdx;
      final hi = minIdx < maxIdx ? maxIdx : minIdx;
      return idx >= lo && idx <= hi;
    case ToneTargetKind.tonePlusMinusOne:
      final center = c.toneCenter;
      if (center == null) return false;
      final centerIdx = tones.indexOf(center);
      if (centerIdx < 0) return false;
      return (idx - centerIdx).abs() <= 1;
  }
}

String? _challengeDisplayTone(ToneTargetChallenge c) {
  switch (c.kind) {
    case ToneTargetKind.single:
      return c.toneSingle;
    case ToneTargetKind.range:
      if (c.toneRangeMin != null && c.toneRangeMax != null) return '${c.toneRangeMin}–${c.toneRangeMax}';
      return null;
    case ToneTargetKind.tonePlusMinusOne:
      return c.toneCenter != null ? '${c.toneCenter} ±1' : null;
  }
}

// ---------------------------------------------------------------------------
// Tone Target Game Preview (with BLE)
// ---------------------------------------------------------------------------
class _ToneTargetGamePreview extends StatefulWidget {
  final ToneTargetGameStep step;
  final BleController bleController;
  final VoidCallback? onStepCompleted;

  const _ToneTargetGamePreview({required this.step, required this.bleController, this.onStepCompleted});

  @override
  State<_ToneTargetGamePreview> createState() => _ToneTargetGamePreviewState();
}

class _ToneTargetGamePreviewState extends State<_ToneTargetGamePreview> {
  List<int> _queue = [];
  int _queueIndex = 0;
  int _triesLeft = 0;
  bool _completed = false;
  StreamSubscription<AppBleStatus>? _statusSub;
  AppBleStatus _status = AppBleStatus.idle;

  @override
  void initState() {
    super.initState();
    _statusSub = widget.bleController.statusStream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
    _buildQueue();
  }

  void _buildQueue() {
    final step = widget.step;
    if (step.challenges.isEmpty) return;
    var indices = List<int>.generate(step.challenges.length, (i) => i);
    if (step.shuffleChallenges && indices.length > 1) {
      indices.shuffle();
    }
    if (step.completionMode == ToneTargetCompletionMode.count) {
      final n = step.completionCount.clamp(1, indices.length);
      indices = indices.take(n).toList();
    }
    setState(() {
      _queue = indices;
      _queueIndex = 0;
      _triesLeft = step.triesPerTarget;
      _completed = false;
    });
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    super.dispose();
  }

  ToneTargetChallenge? get _currentChallenge {
    if (_queue.isEmpty || _queueIndex >= _queue.length) return null;
    final step = widget.step;
    final idx = _queue[_queueIndex];
    return step.challenges[idx];
  }

  void _onTonePlayed(String tone) {
    final c = _currentChallenge;
    if (c == null || _completed) return;
    if (!_toneMatchesChallenge(c, tone)) {
      setState(() => _triesLeft = _triesLeft - 1);
      if (_triesLeft <= 0) _advanceToNext();
      return;
    }
    _advanceToNext();
  }

  void _advanceToNext() {
    if (_queueIndex + 1 >= _queue.length) {
      setState(() => _completed = true);
      widget.onStepCompleted?.call();
      HapticFeedback.mediumImpact();
      return;
    }
    setState(() {
      _queueIndex++;
      _triesLeft = widget.step.triesPerTarget;
    });
    HapticFeedback.mediumImpact();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFFE91E63);
    if (_status != AppBleStatus.connected) {
      return _StepCard(
        accentColor: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StepTypeLabel(icon: Icons.games_rounded, label: l10n.tr('block_tone_target_game'), color: color),
            const SizedBox(height: 16),
            Text(
              widget.step.instructions.isEmpty ? l10n.tr('tone_target_game_instructions_hint') : widget.step.instructions,
              style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
            ),
            const SizedBox(height: 20),
            _SteamflowConnectCard(color: color, onConnect: () => showDevicePicker(context)),
          ],
        ),
      );
    }
    final c = _currentChallenge;
    if (c == null || _queue.isEmpty) {
      return _StepCard(
        accentColor: color,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l10n.tr('tone_target_no_challenges'),
              style: AppTheme.bodyMedium.copyWith(color: AppTheme.textTertiary),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final displayTone = _challengeDisplayTone(c);
    final isSingle = c.kind == ToneTargetKind.single;
    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.games_rounded, label: l10n.tr('block_tone_target_game'), color: color),
          const SizedBox(height: 16),
          Text(
            widget.step.instructions.isEmpty ? l10n.tr('tone_target_game_instructions_hint') : widget.step.instructions,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
          ),
          if (_completed) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.accentGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.accentGreen.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.step.successMessage ?? l10n.tr('success'),
                      style: AppTheme.bodyLarge.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Text(
                    '${l10n.tr('target')} ${_queueIndex + 1} / ${_queue.length}',
                    style: AppTheme.bodySmall.copyWith(color: color, fontWeight: FontWeight.w600),
                  ),
                  if (widget.step.triesPerTarget > 1) ...[
                    const SizedBox(width: 12),
                    Text(
                      l10n.tr('tries_left').replaceAll('{n}', '$_triesLeft'),
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              c.instruction.isEmpty ? (displayTone ?? l10n.tr('hit_target_tone')) : c.instruction,
              style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w500, height: 1.5),
            ),
            if (displayTone != null) ...[
              const SizedBox(height: 4),
              Text(
                displayTone,
                style: AppTheme.bodySmall.copyWith(color: color, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: TonePlayerWidget(
                isVisible: true,
                showLabels: true,
                showWaveform: false,
                showLiveDistances: false,
                targetTone: isSingle ? (c.toneSingle ?? 'C4') : null,
                hideTargetTone: !isSingle,
                onTonePlayed: _onTonePlayed,
                enhancedMode: false,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Format coordinate value for display (e.g. 5.0 -> "5", 3.25 -> "3.25").
String _formatCoord(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
}

// ---------------------------------------------------------------------------
// Coordinate Target Preview (maths: hit point on coordinate system, left=Y right=X)
// ---------------------------------------------------------------------------
class _CoordinateTargetPreviewNoBle extends StatelessWidget {
  final CoordinateTargetStep step;

  const _CoordinateTargetPreviewNoBle({required this.step});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFF1565C0);
    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.gps_fixed_rounded, label: l10n.tr('block_coordinate_target'), color: color),
          const SizedBox(height: 16),
          Text(
            step.instructions.isEmpty ? l10n.tr('coordinate_target_instructions_default') : step.instructions,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
          ),
          const SizedBox(height: 20),
          _SteamflowConnectCard(color: color, onConnect: () => showDevicePicker(context)),
        ],
      ),
    );
  }
}

class _CoordinateTargetPreview extends StatefulWidget {
  final CoordinateTargetStep step;
  final BleController bleController;
  final VoidCallback? onStepCompleted;
  final int? requiredTargetCountOverride;

  const _CoordinateTargetPreview({
    required this.step,
    required this.bleController,
    this.onStepCompleted,
    this.requiredTargetCountOverride,
  });

  @override
  State<_CoordinateTargetPreview> createState() => _CoordinateTargetPreviewState();
}

class _CoordinateTargetPreviewState extends State<_CoordinateTargetPreview> {
  StreamSubscription<BleReading>? _sub;
  StreamSubscription<AppBleStatus>? _statusSub;
  BleReading? _reading;
  AppBleStatus _status = AppBleStatus.idle;
  bool _reportedCompletion = false;
  late List<CoordinatePoint> _targets;
  int _currentTargetIndex = 0;
  double _holdAccumulatedSec = 0;
  /// Position where user started holding (must hold still here). Null = not holding.
  double? _holdStartX;
  double? _holdStartY;
  DateTime? _holdLastTickAt;
  bool _showCorrectForCurrent = false;
  bool _showIncorrectForCurrent = false;

  static double _randomInRange(math.Random r, double min, double max, CoordinateRandomStyle style) {
    switch (style) {
      case CoordinateRandomStyle.wholeNumbers:
        final lo = min.ceil();
        final hi = max.floor();
        if (lo > hi) return min;
        return (lo + r.nextInt((hi - lo).toInt() + 1)).toDouble();
      case CoordinateRandomStyle.halfSteps:
        final lo = (min * 2).ceil();
        final hi = (max * 2).floor();
        if (lo > hi) return min;
        return (lo + r.nextInt((hi - lo).toInt() + 1)) / 2.0;
      case CoordinateRandomStyle.any:
        return min + r.nextDouble() * (max - min);
    }
  }

  /// Required number of targets from step (cached at init so we never complete early).
  late int _requiredTargetCount;

  /// Build targets list from current step. Always returns a list of length n.
  List<CoordinatePoint> _buildTargetsFromStep(CoordinateTargetStep s, int n) {
    n = n.clamp(1, 50);
    List<CoordinatePoint> list;
    if (s.targetMode == CoordinateTargetMode.random) {
      final r = math.Random();
      list = List.generate(n, (_) => CoordinatePoint(
        x: _randomInRange(r, s.xMin, s.xMax, s.randomStyle),
        y: _randomInRange(r, s.yMin, s.yMax, s.randomStyle),
      ));
    } else if (n == 1 && s.targetPoints.isEmpty) {
      list = [CoordinatePoint(x: s.targetX, y: s.targetY)];
    } else {
      list = List<CoordinatePoint>.from(s.targetPoints.take(n));
      while (list.length < n) {
        list.add(CoordinatePoint(x: s.targetX, y: s.targetY));
      }
    }
    return list;
  }

  /// Ensure _targets has exactly _requiredTargetCount elements (pad or trim).
  void _ensureTargetsCount() {
    final s = widget.step;
    final n = _requiredTargetCount;
    if (_targets.length == n) return;
    if (_targets.length < n) {
      if (s.targetMode == CoordinateTargetMode.random) {
        final r = math.Random();
        while (_targets.length < n) {
          _targets.add(CoordinatePoint(
            x: _randomInRange(r, s.xMin, s.xMax, s.randomStyle),
            y: _randomInRange(r, s.yMin, s.yMax, s.randomStyle),
          ));
        }
      } else {
        while (_targets.length < n) {
          _targets.add(CoordinatePoint(x: s.targetX, y: s.targetY));
        }
      }
    } else {
      _targets = _targets.take(n).toList();
    }
  }

  int get _effectiveRequiredCount =>
      widget.requiredTargetCountOverride ?? widget.step.numberOfTargets.clamp(1, 50);

  @override
  void initState() {
    super.initState();
    final s = widget.step;
    _requiredTargetCount = _effectiveRequiredCount;
    _targets = _buildTargetsFromStep(s, _requiredTargetCount);
    _ensureTargetsCount();
    _reading = widget.bleController.lastReading;
    _status = widget.bleController.status;
    _sub = widget.bleController.readings.listen((r) {
      if (mounted) setState(() => _reading = r);
      _updateHold();
    });
    _statusSub = widget.bleController.statusStream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
    // Re-apply required count on next frame (use override from builder when present).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final stepN = _effectiveRequiredCount;
      if (stepN != _requiredTargetCount || _targets.length != stepN) {
        setState(() {
          _requiredTargetCount = stepN;
          _ensureTargetsCount();
          if (_currentTargetIndex >= _targets.length && _targets.length > 0) {
            _currentTargetIndex = _targets.length - 1;
          }
        });
      }
    });
  }

  @override
  void didUpdateWidget(_CoordinateTargetPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final s = widget.step;
    final old = oldWidget.step;
    final newRequired = _effectiveRequiredCount;
    final oldRequired = oldWidget.requiredTargetCountOverride ?? old.numberOfTargets.clamp(1, 50);
    if (newRequired != oldRequired ||
        s.targetMode != old.targetMode ||
        s.targetPoints.length != old.targetPoints.length ||
        _targets.length != newRequired) {
      setState(() {
        _requiredTargetCount = newRequired;
        _targets = _buildTargetsFromStep(s, _requiredTargetCount);
        _ensureTargetsCount();
        if (_currentTargetIndex >= _targets.length && _targets.length > 0) {
          _currentTargetIndex = _targets.length - 1;
        }
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }

  /// True only when (x,y) is inside the coordinate system bounds [xMin..xMax], [yMin..yMax].
  bool _isWithinCoordinateRange(double x, double y) {
    final s = widget.step;
    return x >= s.xMin && x <= s.xMax && y >= s.yMin && y <= s.yMax;
  }

  /// Effective tolerance: at least 0.3 so sensor imprecision doesn't mark correct positions wrong.
  /// For whole-number targets use 0.5 so rounding to integer is accepted; for .5 targets use 0.25.
  double _effectiveToleranceX(double targetX) {
    final s = widget.step;
    final base = s.tolerance;
    if (targetX == targetX.roundToDouble()) return base < 0.5 ? 0.5 : base;
    if ((targetX * 2).roundToDouble() / 2 == targetX) return base < 0.25 ? 0.25 : base;
    return base < 0.3 ? 0.3 : base;
  }

  double _effectiveToleranceY(double targetY) {
    final s = widget.step;
    final base = s.tolerance;
    if (targetY == targetY.roundToDouble()) return base < 0.5 ? 0.5 : base;
    if ((targetY * 2).roundToDouble() / 2 == targetY) return base < 0.25 ? 0.25 : base;
    return base < 0.3 ? 0.3 : base;
  }

  void _updateHold() {
    if (_reportedCompletion || !mounted || _currentTargetIndex >= _targets.length) return;
    // While showing correct/incorrect feedback, don't process new holds.
    // Without this guard, every BLE reading during the 800ms "Correct!" window
    // would schedule another Future.delayed callback, each incrementing
    // _currentTargetIndex and burning through all remaining targets instantly.
    if (_showCorrectForCurrent || _showIncorrectForCurrent) return;
    final (x, y) = _currentCoord();
    final s = widget.step;
    final target = _targets[_currentTargetIndex];
    final now = DateTime.now();
    if (x == null || y == null) {
      setState(() {
        _holdStartX = null;
        _holdStartY = null;
        _holdAccumulatedSec = 0;
        _holdLastTickAt = null;
      });
      return;
    }
    // Only count as "selection" when within the coordinate system range.
    if (!_isWithinCoordinateRange(x, y)) {
      setState(() {
        _holdStartX = null;
        _holdStartY = null;
        _holdAccumulatedSec = 0;
        _holdLastTickAt = null;
      });
      return;
    }
    // Hold at any position: must stay still (within tolerance of where they started).
    final startX = _holdStartX ?? x;
    final startY = _holdStartY ?? y;
    final movedAway = (x - startX).abs() > s.tolerance || (y - startY).abs() > s.tolerance;
    if (movedAway) {
      setState(() {
        _holdStartX = x;
        _holdStartY = y;
        _holdAccumulatedSec = 0;
        _holdLastTickAt = now;
      });
      return;
    }
    // Still at same position: set hold start if first tick, then accumulate
    if (_holdStartX == null || _holdStartY == null) {
      setState(() {
        _holdStartX = x;
        _holdStartY = y;
        _holdLastTickAt = now;
      });
      return;
    }
    final prev = _holdLastTickAt ?? now;
    _holdLastTickAt = now;
    final deltaSec = now.difference(prev).inMilliseconds / 1000.0;
    final accumulated = _holdAccumulatedSec + deltaSec;
    final need = s.holdDurationSeconds;
    if (accumulated >= need) {
      // Hold complete: reveal if this position was correct or not (with sensor-friendly tolerance)
      final tolX = _effectiveToleranceX(target.x);
      final tolY = _effectiveToleranceY(target.y);
      final inRange = (x - target.x).abs() <= tolX && (y - target.y).abs() <= tolY;
      if (inRange) {
        setState(() {
          _holdAccumulatedSec = need;
          _showCorrectForCurrent = true;
          _showIncorrectForCurrent = false;
        });
        Future.delayed(const Duration(milliseconds: 800), () {
          if (!mounted) return;
          final nextIndex = _currentTargetIndex + 1;
          final stepWants = _effectiveRequiredCount;
          // If step requires multiple targets but we have too few, pad and advance without completing.
          if (_targets.length < stepWants) {
            setState(() {
              _requiredTargetCount = stepWants;
              _ensureTargetsCount();
              _showCorrectForCurrent = false;
              _currentTargetIndex = nextIndex;
              _holdAccumulatedSec = 0;
              _holdStartX = null;
              _holdStartY = null;
              _holdLastTickAt = null;
            });
            HapticFeedback.mediumImpact();
            return;
          }
          setState(() {
            _showCorrectForCurrent = false;
            _currentTargetIndex = nextIndex;
            _holdAccumulatedSec = 0;
            _holdStartX = null;
            _holdStartY = null;
            _holdLastTickAt = null;
          });
          // Never complete after first target unless there is exactly one target (require second, third, ... when multiple).
          final allTargetsDone = nextIndex >= _targets.length &&
              _targets.length >= _requiredTargetCount &&
              nextIndex >= _requiredTargetCount &&
              (nextIndex >= 2 || _targets.length == 1);
          if (allTargetsDone) {
            _reportedCompletion = true;
            widget.onStepCompleted?.call();
            HapticFeedback.mediumImpact();
          } else {
            HapticFeedback.mediumImpact();
          }
        });
      } else {
        setState(() {
          _holdAccumulatedSec = 0;
          _holdStartX = null;
          _holdStartY = null;
          _holdLastTickAt = null;
          _showCorrectForCurrent = false;
          _showIncorrectForCurrent = true;
        });
        Future.delayed(const Duration(milliseconds: 2000), () {
          if (mounted) setState(() => _showIncorrectForCurrent = false);
        });
      }
    } else {
      setState(() => _holdAccumulatedSec = accumulated);
    }
  }

  /// Map sensor cm to coordinate using user's device config. Left = Y (reversed), Right = X.
  (double?, double?) _currentCoord() {
    final r = _reading;
    final leftCm = r?.leftCm;
    final rightCm = r?.rightCm;
    if (leftCm == null && rightCm == null) return (null, null);
    final tr = ToneRangeService.instance;
    final minLeft = ToneConfiguration.minDistance;
    final maxLeft = minLeft + tr.getTotalRange(isLeft: true);
    final minRight = ToneConfiguration.minDistance;
    final maxRight = minRight + tr.getTotalRange(isLeft: false);
    final s = widget.step;
    // Y from left: closer to sensor (small cm) = high Y, far (large cm) = low Y
    double? y;
    if (leftCm != null) {
      final t = (leftCm - minLeft) / (maxLeft - minLeft).clamp(0.001, double.infinity);
      y = s.yMax - t * (s.yMax - s.yMin);
    }
    // X from right: small cm = small X, large cm = large X
    double? x;
    if (rightCm != null) {
      final t = (rightCm - minRight) / (maxRight - minRight).clamp(0.001, double.infinity);
      x = s.xMin + t * (s.xMax - s.xMin);
    }
    return (x, y);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFF1565C0);
    if (_status != AppBleStatus.connected) {
      return _StepCard(
        accentColor: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StepTypeLabel(icon: Icons.gps_fixed_rounded, label: l10n.tr('block_coordinate_target'), color: color),
            const SizedBox(height: 16),
            Text(
              widget.step.instructions.isEmpty ? l10n.tr('coordinate_target_instructions_default') : widget.step.instructions,
              style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
            ),
            const SizedBox(height: 20),
            _SteamflowConnectCard(color: color, onConnect: () => showDevicePicker(context)),
          ],
        ),
      );
    }
    final (currentX, currentY) = _currentCoord();
    final s = widget.step;
    final allDone = _currentTargetIndex >= _targets.length;
    final currentTarget = _currentTargetIndex < _targets.length ? _targets[_currentTargetIndex] : null;
    final inRange = currentTarget != null && currentX != null && currentY != null &&
        (currentX - currentTarget.x).abs() <= s.tolerance && (currentY - currentTarget.y).abs() <= s.tolerance;

    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.gps_fixed_rounded, label: l10n.tr('block_coordinate_target'), color: color),
          const SizedBox(height: 16),
          Text(
            widget.step.instructions.isEmpty ? l10n.tr('coordinate_target_instructions_default') : widget.step.instructions,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('coordinate_hold_any_position_hint'),
            style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 8),
          _DeviceFromAboveIllustration(xMin: s.xMin, xMax: s.xMax, yMin: s.yMin, yMax: s.yMax),
          const SizedBox(height: 12),
          if (currentTarget != null) ...[
            if (_targets.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  l10n.tr('coordinate_target_n_of_m').replaceAll('{n}', '${_currentTargetIndex + 1}').replaceAll('{m}', '${_targets.length}'),
                  style: AppTheme.bodySmall.copyWith(color: color, fontWeight: FontWeight.w600),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'P(',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color, letterSpacing: 0.5),
                  ),
                  Text(
                    _formatCoord(currentTarget.x),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                  ),
                  Text(
                    ' | ',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textSecondary),
                  ),
                  Text(
                    _formatCoord(currentTarget.y),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                  ),
                  Text(
                    ')',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color, letterSpacing: 0.5),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Center(
            child: SizedBox(
              width: 360,
              height: 360,
              child: currentTarget != null
                  ? _CoordinateSystemWidget(
                      xMin: s.xMin,
                      xMax: s.xMax,
                      yMin: s.yMin,
                      yMax: s.yMax,
                      targetX: currentTarget.x,
                      targetY: currentTarget.y,
                      currentX: currentX,
                      currentY: currentY,
                      tolerance: s.tolerance,
                      showTargetPoint: s.showTargetPoint,
                    )
                  : const SizedBox(),
            ),
          ),
          if (currentX != null || currentY != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${l10n.tr('current_position')}: (${currentX?.toStringAsFixed(1) ?? "—"}, ${currentY?.toStringAsFixed(1) ?? "—"})',
                style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
              ),
            ),
          if (currentTarget != null && !allDone) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.surfaceColor.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.cardBorder),
              ),
              child: Row(
                children: [
                  Icon(
                    (_holdStartX != null && _holdStartY != null) ? Icons.timer_rounded : Icons.touch_app_rounded,
                    size: 20,
                    color: (_holdStartX != null && _holdStartY != null) ? AppTheme.accentGreen : AppTheme.textTertiary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      (_holdStartX != null && _holdStartY != null)
                          ? l10n.tr('coordinate_hold_progress').replaceAll('{sec}', _holdAccumulatedSec.toStringAsFixed(1)).replaceAll('{total}', s.holdDurationSeconds.toStringAsFixed(1))
                          : l10n.tr('coordinate_hold_instruction').replaceAll('{n}', s.holdDurationSeconds.toStringAsFixed(0)),
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
            if (_holdStartX != null && _holdStartY != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (_holdAccumulatedSec / s.holdDurationSeconds).clamp(0.0, 1.0),
                    backgroundColor: AppTheme.cardColor,
                    valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accentGreen),
                    minHeight: 6,
                  ),
                ),
              ),
          ],
          if (_showCorrectForCurrent) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.accentGreen.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.accentGreen.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 24),
                  const SizedBox(width: 10),
                  Text(
                    l10n.tr('coordinate_correct'),
                    style: AppTheme.bodyLarge.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
          if (_showIncorrectForCurrent) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.errorColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.errorColor.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.cancel_rounded, color: AppTheme.errorColor, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.tr('coordinate_incorrect'),
                      style: AppTheme.bodyLarge.copyWith(color: AppTheme.errorColor, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (allDone) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.accentGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.accentGreen.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.step.successMessage ?? l10n.tr('success'),
                      style: AppTheme.bodyLarge.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Device-from-above illustration: left = Y (left sensor), center = device, right = X (right sensor), with min/max.
class _DeviceFromAboveIllustration extends StatelessWidget {
  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;

  const _DeviceFromAboveIllustration({required this.xMin, required this.xMax, required this.yMin, required this.yMax});

  static String _fmt(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(1).replaceAll(RegExp(r'\.?0+$'), '');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const blue = Color(0xFF1565C0);
    const green = Color(0xFF2E7D32);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.tr('coordinate_device_from_above'),
            style: AppTheme.caption.copyWith(color: AppTheme.textSecondary, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left = Y axis (left sensor)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                  decoration: BoxDecoration(
                    color: blue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: blue.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Y', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: blue)),
                      const SizedBox(height: 2),
                      Text(
                        l10n.tr('axis_y_left_sensor'),
                        style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, fontSize: 9),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_fmt(yMin), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 10)),
                              Text('min', style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 8)),
                            ],
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_fmt(yMax), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 10)),
                              Text('max', style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 8)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Center: device / sensors icon
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppTheme.cardColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.cardBorder),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2)),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.sensors_rounded, size: 28, color: AppTheme.textPrimary),
                    const SizedBox(height: 2),
                    Text(
                      'STEAMflow',
                      style: AppTheme.bodySmall.copyWith(fontSize: 8, color: AppTheme.textTertiary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Right = X axis (right sensor)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                  decoration: BoxDecoration(
                    color: green.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: green.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('X', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: green)),
                      const SizedBox(height: 2),
                      Text(
                        l10n.tr('axis_x_right_sensor'),
                        style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, fontSize: 9),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_fmt(xMin), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 10)),
                              Text('min', style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 8)),
                            ],
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_fmt(xMax), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 10)),
                              Text('max', style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 8)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Coordinate system with optional target point and current position.
class _CoordinateSystemWidget extends StatelessWidget {
  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;
  final double targetX;
  final double targetY;
  final double? currentX;
  final double? currentY;
  final double tolerance;
  final bool showTargetPoint;

  const _CoordinateSystemWidget({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.targetX,
    required this.targetY,
    this.currentX,
    this.currentY,
    required this.tolerance,
    this.showTargetPoint = true,
  });

  @override
  Widget build(BuildContext context) {
    const padding = 44.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final xRange = (xMax - xMin).clamp(0.001, double.infinity);
        final yRange = (yMax - yMin).clamp(0.001, double.infinity);
        final availableW = w - padding * 2;
        final availableH = h - padding * 2;
        // Equal scale: one data unit = same pixels on X and Y (square aspect per unit).
        final scale = math.min(availableW / xRange, availableH / yRange);
        final chartW = scale * xRange;
        final chartH = scale * yRange;
        final offsetX = padding + (availableW - chartW) / 2;
        final offsetY = padding + (availableH - chartH) / 2;
        double toX(double x) => offsetX + (x - xMin) / xRange * chartW;
        double toY(double y) => offsetY + (yMax - y) / yRange * chartH;
        return CustomPaint(
          size: Size(w, h),
          painter: _CoordinateSystemPainter(
            xMin: xMin,
            xMax: xMax,
            yMin: yMin,
            yMax: yMax,
            targetX: targetX,
            targetY: targetY,
            currentX: currentX,
            currentY: currentY,
            tolerance: tolerance,
            showTargetPoint: showTargetPoint,
            toX: toX,
            toY: toY,
            chartW: chartW,
            chartH: chartH,
            padding: padding,
            left: offsetX,
            top: offsetY,
            right: offsetX + chartW,
            bottom: offsetY + chartH,
          ),
        );
      },
    );
  }
}

class _CoordinateSystemPainter extends CustomPainter {
  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;
  final double targetX;
  final double targetY;
  final double? currentX;
  final double? currentY;
  final double tolerance;
  final bool showTargetPoint;
  final double Function(double) toX;
  final double Function(double) toY;
  final double chartW;
  final double chartH;
  final double padding;
  final double left;
  final double top;
  final double right;
  final double bottom;

  _CoordinateSystemPainter({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
    required this.targetX,
    required this.targetY,
    this.currentX,
    this.currentY,
    required this.tolerance,
    this.showTargetPoint = true,
    required this.toX,
    required this.toY,
    required this.chartW,
    required this.chartH,
    required this.padding,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const axisColor = Color(0xFF1565C0);
    const targetColor = Color(0xFFE65100);
    const currentColor = Color(0xFF2E7D32);
    final axisPaint = Paint()..color = axisColor..strokeWidth = 1.5..style = PaintingStyle.stroke;
    final targetPaint = Paint()..color = targetColor..style = PaintingStyle.fill;
    final currentPaint = Paint()..color = currentColor..style = PaintingStyle.fill;
    final gridPaint = Paint()..color = axisColor.withValues(alpha: 0.15)..strokeWidth = 1..style = PaintingStyle.stroke;

    final x0 = toX(0);
    final y0 = toY(0);

    for (double x = xMin; x <= xMax; x += 1) {
      if (x == 0) continue;
      final px = toX(x);
      if (px >= left && px <= right) {
        canvas.drawLine(Offset(px, top), Offset(px, bottom), gridPaint);
      }
    }
    for (double y = yMin; y <= yMax; y += 1) {
      if (y == 0) continue;
      final py = toY(y);
      if (py >= top && py <= bottom) {
        canvas.drawLine(Offset(left, py), Offset(right, py), gridPaint);
      }
    }
    canvas.drawLine(Offset(x0, top), Offset(x0, bottom), axisPaint);
    canvas.drawLine(Offset(left, y0), Offset(right, y0), axisPaint);

    // Tick step: aim for ~5–12 main points (e.g. -10 to 10 -> step 1 or 2)
    double niceStep(double range) {
      if (range <= 0) return 1.0;
      if (range <= 2) return 0.5;
      if (range <= 5) return 1.0;
      if (range <= 12) return 1.0;
      if (range <= 25) return 2.0;
      if (range <= 50) return 5.0;
      if (range <= 120) return 10.0;
      if (range <= 250) return 20.0;
      return 50.0;
    }

    const axisLabelColor = Color(0xFF1565C0);
    const tickLen = 5.0;
    final labelStyle = TextStyle(color: axisLabelColor, fontSize: 11, fontWeight: FontWeight.w500);

    final xRange = (xMax - xMin).clamp(0.001, double.infinity);
    final xStep = niceStep(xRange);
    double vx = (xMin / xStep).floorToDouble() * xStep;
    if (vx < xMin) vx += xStep;
    while (vx <= xMax) {
      final px = toX(vx);
      if (px >= left && px <= right) {
        canvas.drawLine(Offset(px, y0), Offset(px, y0 + tickLen), axisPaint);
        final numText = vx == vx.roundToDouble() ? vx.toInt().toString() : vx.toStringAsFixed(1);
        final tp = TextPainter(
          text: TextSpan(text: numText, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(px - tp.width / 2, y0 + tickLen + 2));
      }
      vx += xStep;
    }

    final yRange = (yMax - yMin).clamp(0.001, double.infinity);
    final yStep = niceStep(yRange);
    double vy = (yMin / yStep).floorToDouble() * yStep;
    if (vy < yMin) vy += yStep;
    final zeroOnXAxis = xMin <= 0 && 0 <= xMax; // so we drew "0" on x-axis at origin
    while (vy <= yMax) {
      final py = toY(vy);
      if (py >= top && py <= bottom) {
        canvas.drawLine(Offset(x0 - tickLen, py), Offset(x0, py), axisPaint);
        // Only one "0" at origin: skip y-axis number when vy==0 and x-axis already has it
        final skipYZero = (vy == 0 && zeroOnXAxis);
        if (!skipYZero) {
          final numText = vy == vy.roundToDouble() ? vy.toInt().toString() : vy.toStringAsFixed(1);
          final tp = TextPainter(
            text: TextSpan(text: numText, style: labelStyle),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(x0 - tickLen - tp.width - 4, py - tp.height / 2));
        }
      }
      vy += yStep;
    }

    // Axis labels at ends of axes: large and clear, not on top of numbers
    const axisLabelFontSize = 18.0;
    const axisLabelGap = 12.0;
    final yLabel = TextPainter(
      text: TextSpan(
        text: 'y',
        style: TextStyle(
          color: axisLabelColor,
          fontSize: axisLabelFontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    yLabel.paint(canvas, Offset(x0 - yLabel.width - axisLabelGap, top - yLabel.height - axisLabelGap));

    final xLabel = TextPainter(
      text: TextSpan(
        text: 'x',
        style: TextStyle(
          color: axisLabelColor,
          fontSize: axisLabelFontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    xLabel.paint(canvas, Offset(right + axisLabelGap, y0 - xLabel.height / 2));

    if (showTargetPoint) {
      canvas.drawCircle(Offset(toX(targetX), toY(targetY)), 10, targetPaint);
      canvas.drawCircle(Offset(toX(targetX), toY(targetY)), 12, axisPaint);
    }
    if (currentX != null && currentY != null) {
      canvas.drawCircle(Offset(toX(currentX!), toY(currentY!)), 8, currentPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CoordinateSystemPainter old) =>
      old.currentX != currentX || old.currentY != currentY || old.showTargetPoint != showTargetPoint;
}

// ---------------------------------------------------------------------------
// Single Axis Target Preview (maths: reach value on one axis)
// ---------------------------------------------------------------------------
class _SingleAxisTargetPreviewNoBle extends StatelessWidget {
  final SingleAxisTargetStep step;

  const _SingleAxisTargetPreviewNoBle({required this.step});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFF2E7D32);
    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.show_chart_rounded, label: l10n.tr('block_single_axis_target'), color: color),
          const SizedBox(height: 16),
          Text(
            step.instructions.isEmpty ? l10n.tr('single_axis_target_instructions_default') : step.instructions,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
          ),
          const SizedBox(height: 20),
          _SteamflowConnectCard(color: color, onConnect: () => showDevicePicker(context)),
        ],
      ),
    );
  }
}

class _SingleAxisTargetPreview extends StatefulWidget {
  final SingleAxisTargetStep step;
  final BleController bleController;
  final VoidCallback? onStepCompleted;

  const _SingleAxisTargetPreview({required this.step, required this.bleController, this.onStepCompleted});

  @override
  State<_SingleAxisTargetPreview> createState() => _SingleAxisTargetPreviewState();
}

class _SingleAxisTargetPreviewState extends State<_SingleAxisTargetPreview> {
  StreamSubscription<BleReading>? _sub;
  StreamSubscription<AppBleStatus>? _statusSub;
  BleReading? _reading;
  AppBleStatus _status = AppBleStatus.idle;
  bool _reportedCompletion = false;

  @override
  void initState() {
    super.initState();
    _reading = widget.bleController.lastReading;
    _status = widget.bleController.status;
    _sub = widget.bleController.readings.listen((r) {
      if (mounted) setState(() => _reading = r);
      _checkSuccess();
    });
    _statusSub = widget.bleController.statusStream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }

  void _checkSuccess() {
    if (_reportedCompletion || !mounted) return;
    final v = _currentValue();
    if (v == null) return;
    final s = widget.step;
    if ((v - s.targetValue).abs() <= s.tolerance) {
      _reportedCompletion = true;
      widget.onStepCompleted?.call();
      HapticFeedback.mediumImpact();
    }
  }

  double? _currentValue() {
    final r = _reading;
    final tr = ToneRangeService.instance;
    final minCm = ToneConfiguration.minDistance;
    final s = widget.step;
    if (s.axis == DeviceAxis.x) {
      final rightCm = r?.rightCm;
      if (rightCm == null) return null;
      final maxCm = minCm + tr.getTotalRange(isLeft: false);
      final t = (rightCm - minCm) / (maxCm - minCm).clamp(0.001, double.infinity);
      return s.axisMin + t * (s.axisMax - s.axisMin);
    } else {
      final leftCm = r?.leftCm;
      if (leftCm == null) return null;
      final maxCm = minCm + tr.getTotalRange(isLeft: true);
      final t = (leftCm - minCm) / (maxCm - minCm).clamp(0.001, double.infinity);
      return s.axisMax - t * (s.axisMax - s.axisMin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFF2E7D32);
    if (_status != AppBleStatus.connected) {
      return _StepCard(
        accentColor: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StepTypeLabel(icon: Icons.show_chart_rounded, label: l10n.tr('block_single_axis_target'), color: color),
            const SizedBox(height: 16),
            Text(
              widget.step.instructions.isEmpty ? l10n.tr('single_axis_target_instructions_default') : widget.step.instructions,
              style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
            ),
            const SizedBox(height: 20),
            _SteamflowConnectCard(color: color, onConnect: () => showDevicePicker(context)),
          ],
        ),
      );
    }
    final current = _currentValue();
    final s = widget.step;
    final success = current != null && (current - s.targetValue).abs() <= s.tolerance;
    final axisLabel = s.axis == DeviceAxis.x ? l10n.tr('axis_x_right_sensor') : l10n.tr('axis_y_left_sensor');

    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.show_chart_rounded, label: l10n.tr('block_single_axis_target'), color: color),
          const SizedBox(height: 16),
          Text(
            widget.step.instructions.isEmpty ? l10n.tr('single_axis_target_instructions_default') : widget.step.instructions,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$axisLabel: ${s.axisMin} → ${s.axisMax}', style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary)),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: CustomPaint(
                          size: const Size(double.infinity, 48),
                          painter: _NumberLinePainter(
                            min: s.axisMin,
                            max: s.axisMax,
                            target: s.targetValue,
                            current: current,
                            tolerance: s.tolerance,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  current != null ? current.toStringAsFixed(1) : '—',
                  style: AppTheme.bodyLarge.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          if (success) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.accentGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.accentGreen.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.step.successMessage ?? l10n.tr('success'),
                      style: AppTheme.bodyLarge.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NumberLinePainter extends CustomPainter {
  final double min;
  final double max;
  final double target;
  final double? current;
  final double tolerance;

  _NumberLinePainter({required this.min, required this.max, required this.target, required this.tolerance, this.current});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    double toX(double v) => (v - min) / (max - min).clamp(0.001, double.infinity) * w;
    final linePaint = Paint()..color = const Color(0xFF2E7D32)..strokeWidth = 2..style = PaintingStyle.stroke;
    final targetPaint = Paint()..color = const Color(0xFFE65100)..style = PaintingStyle.fill;
    final currentPaint = Paint()..color = const Color(0xFF1565C0)..style = PaintingStyle.fill;
    canvas.drawLine(Offset(0, size.height / 2), Offset(w, size.height / 2), linePaint);
    canvas.drawCircle(Offset(toX(target), size.height / 2), 10, targetPaint);
    if (current != null) {
      canvas.drawCircle(Offset(toX(current!), size.height / 2), 8, currentPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _NumberLinePainter old) => old.current != current;
}

// ---------------------------------------------------------------------------
// Quiz Preview
// ---------------------------------------------------------------------------
class _QuizPreview extends StatefulWidget {
  final QuizStep step;
  final VoidCallback? onStepCompleted;
  const _QuizPreview({required this.step, this.onStepCompleted});
  @override
  State<_QuizPreview> createState() => _QuizPreviewState();
}

class _QuizPreviewState extends State<_QuizPreview> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final correctIndex = widget.step.options.indexWhere((o) => o.isCorrect);
    final showResult = _selectedIndex != null;

    return _StepCard(
      accentColor: AppTheme.accentYellow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.quiz_rounded, label: l10n.tr('block_quiz'), color: AppTheme.accentYellow),
          const SizedBox(height: 16),
          Text(
            widget.step.question.isEmpty ? l10n.tr('quiz_question_hint') : widget.step.question,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 20),
          ...widget.step.options.asMap().entries.map((e) {
            final i = e.key;
            final opt = e.value;
            final isSelected = _selectedIndex == i;
            Color bg = AppTheme.surfaceColor;
            Color border = AppTheme.cardBorder;
            IconData icon = Icons.radio_button_unchecked_rounded;
            Color iconColor = AppTheme.textTertiary;

            if (showResult) {
              if (i == correctIndex) {
                bg = AppTheme.accentGreen.withValues(alpha: 0.12);
                border = AppTheme.accentGreen;
                icon = Icons.check_circle_rounded;
                iconColor = AppTheme.accentGreen;
              } else if (isSelected) {
                bg = AppTheme.errorColor.withValues(alpha: 0.12);
                border = AppTheme.errorColor;
                icon = Icons.cancel_rounded;
                iconColor = AppTheme.errorColor;
              }
            } else if (isSelected) {
              border = AppTheme.accentYellow;
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: bg,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: showResult ? null : () {
                    setState(() => _selectedIndex = i);
                    HapticFeedback.selectionClick();
                    widget.onStepCompleted?.call();
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      border: Border.all(color: border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(icon, size: 22, color: iconColor),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            opt.text.isEmpty ? '${l10n.tr('option')} ${i + 1}' : opt.text,
                            style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          if (showResult && widget.step.explanation != null && widget.step.explanation!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ExplanationBox(text: widget.step.explanation!),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Matching Preview
// ---------------------------------------------------------------------------
class _MatchingPreview extends StatefulWidget {
  final MatchingStep step;
  final VoidCallback? onStepCompleted;
  const _MatchingPreview({required this.step, this.onStepCompleted});
  @override
  State<_MatchingPreview> createState() => _MatchingPreviewState();
}

class _MatchingPreviewState extends State<_MatchingPreview> {
  late Map<int, String?> _placements;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    _placements = {for (int i = 0; i < widget.step.pairs.length; i++) i: null};
  }

  bool get _allPlaced => _placements.values.every((v) => v != null);

  void _check() {
    if (!_allPlaced) return;
    setState(() => _checked = true);
    HapticFeedback.mediumImpact();
    widget.onStepCompleted?.call();
  }

  int get _correctCount {
    int c = 0;
    for (int i = 0; i < widget.step.pairs.length; i++) {
      if (_placements[i] == widget.step.pairs[i].category) c++;
    }
    return c;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFF26A69A);
    final categories = widget.step.categories;
    final isMobile = MediaQuery.of(context).size.width < 500;

    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.compare_arrows_rounded, label: l10n.tr('block_matching'), color: color),
          if (widget.step.instructions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(widget.step.instructions, style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.5)),
          ],
          const SizedBox(height: 20),
          ...widget.step.pairs.asMap().entries.map((e) {
            final i = e.key;
            final pair = e.value;
            final placed = _placements[i];
            final isCorrect = _checked && placed == pair.category;
            final isWrong = _checked && placed != null && placed != pair.category;
            final resultColor = isCorrect ? AppTheme.accentGreen : (isWrong ? AppTheme.errorColor : null);

            if (isMobile) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (_checked)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Icon(
                              isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                              size: 18,
                              color: resultColor,
                            ),
                          ),
                        Expanded(
                          child: Text(pair.item, style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w500)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: DropdownButtonFormField<String>(
                        initialValue: placed,
                        isExpanded: true,
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: resultColor?.withValues(alpha: 0.5) ?? AppTheme.cardBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: resultColor?.withValues(alpha: 0.5) ?? AppTheme.cardBorder),
                          ),
                          filled: resultColor != null,
                          fillColor: resultColor?.withValues(alpha: 0.08),
                        ),
                        dropdownColor: AppTheme.cardColor,
                        hint: Text(l10n.tr('select_category'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary)),
                        items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c, style: AppTheme.bodySmall.copyWith(color: AppTheme.textPrimary)))).toList(),
                        onChanged: _checked ? null : (v) => setState(() => _placements[i] = v),
                      ),
                    ),
                  ],
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  if (_checked)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                        size: 20,
                        color: resultColor,
                      ),
                    ),
                  Expanded(
                    flex: 3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: resultColor?.withValues(alpha: 0.08) ?? AppTheme.surfaceColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: resultColor?.withValues(alpha: 0.4) ?? AppTheme.cardBorder),
                      ),
                      child: Text(pair.item, style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_forward_rounded, size: 16, color: AppTheme.textTertiary),
                  ),
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: placed,
                      isExpanded: true,
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      ),
                      dropdownColor: AppTheme.cardColor,
                      hint: Text(l10n.tr('select_category'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary)),
                      items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c, style: AppTheme.bodySmall.copyWith(color: AppTheme.textPrimary)))).toList(),
                      onChanged: _checked ? null : (v) => setState(() => _placements[i] = v),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 16),
          if (!_checked)
            Center(child: _CheckButton(onPressed: _allPlaced ? _check : null, color: color))
          else ...[
            _ResultBanner(correct: _correctCount, total: widget.step.pairs.length),
            if (widget.step.explanation != null && widget.step.explanation!.isNotEmpty) ...[
              const SizedBox(height: 12),
              _ExplanationBox(text: widget.step.explanation!),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Fill-in-the-Blanks Preview
// ---------------------------------------------------------------------------
class _FillBlanksPreview extends StatefulWidget {
  final FillBlanksStep step;
  final VoidCallback? onStepCompleted;
  const _FillBlanksPreview({required this.step, this.onStepCompleted});
  @override
  State<_FillBlanksPreview> createState() => _FillBlanksPreviewState();
}

class _FillBlanksPreviewState extends State<_FillBlanksPreview> {
  late List<TextEditingController> _ctrls;
  bool _checked = false;
  late List<bool> _correct;

  @override
  void initState() {
    super.initState();
    final count = '___'.allMatches(widget.step.textWithBlanks).length;
    _ctrls = List.generate(count, (_) => TextEditingController());
    _correct = List.filled(count, false);
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _check() {
    setState(() {
      _checked = true;
      for (int i = 0; i < _ctrls.length && i < widget.step.answers.length; i++) {
        _correct[i] = _ctrls[i].text.trim().toLowerCase() == widget.step.answers[i].trim().toLowerCase();
      }
    });
    HapticFeedback.mediumImpact();
    widget.onStepCompleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFFEF6C00);
    final parts = widget.step.textWithBlanks.split('___');
    final allCorrect = _checked && _correct.every((c) => c);

    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.short_text_rounded, label: l10n.tr('block_fill_blanks'), color: color),
          const SizedBox(height: 16),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: List.generate(parts.length + _ctrls.length, (idx) {
              if (idx.isEven) {
                final partIdx = idx ~/ 2;
                if (partIdx < parts.length) {
                  return Text(parts[partIdx], style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 2.0));
                }
                return const SizedBox.shrink();
              } else {
                final blankIdx = idx ~/ 2;
                if (blankIdx >= _ctrls.length) return const SizedBox.shrink();
                final borderColor = _checked
                    ? (_correct[blankIdx] ? AppTheme.accentGreen : AppTheme.errorColor)
                    : color;
                return Container(
                  width: 110,
                  margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: TextField(
                    controller: _ctrls[blankIdx],
                    enabled: !_checked,
                    onChanged: (_) => setState(() {}),
                    textAlign: TextAlign.center,
                    style: AppTheme.bodyMedium.copyWith(
                      color: _checked
                          ? (_correct[blankIdx] ? AppTheme.accentGreen : AppTheme.errorColor)
                          : AppTheme.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      isDense: true,
                      border: UnderlineInputBorder(borderSide: BorderSide(color: borderColor, width: 2)),
                      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor, width: 2)),
                      focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor, width: 2.5)),
                      disabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor, width: 2)),
                    ),
                  ),
                );
              }
            }),
          ),
          if (_checked && !allCorrect) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.errorColor.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${l10n.tr('correct_answers')}:', style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
                  const SizedBox(height: 6),
                  ...widget.step.answers.asMap().entries.map((e) => Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '${e.key + 1}. ${e.value}',
                          style: AppTheme.bodySmall.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                        ),
                      )),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (!_checked)
            Center(child: _CheckButton(onPressed: _ctrls.any((c) => c.text.trim().isNotEmpty) ? _check : null, color: color))
          else if (allCorrect)
            _ResultBanner(correct: _ctrls.length, total: _ctrls.length),
          if (_checked && widget.step.explanation != null && widget.step.explanation!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ExplanationBox(text: widget.step.explanation!),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// True/False Preview
// ---------------------------------------------------------------------------
class _TrueFalsePreview extends StatefulWidget {
  final TrueFalseStep step;
  final VoidCallback? onStepCompleted;
  const _TrueFalsePreview({required this.step, this.onStepCompleted});
  @override
  State<_TrueFalsePreview> createState() => _TrueFalsePreviewState();
}

class _TrueFalsePreviewState extends State<_TrueFalsePreview> {
  bool? _answer;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFF5C6BC0);
    final answered = _answer != null;
    final isCorrect = answered && _answer == widget.step.isTrue;

    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.thumbs_up_down_rounded, label: l10n.tr('block_true_false'), color: color),
          const SizedBox(height: 16),
          Text(
            widget.step.statement.isEmpty ? l10n.tr('true_false_statement_hint') : widget.step.statement,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _TFButton(
                  label: l10n.tr('true_label'),
                  icon: Icons.check_rounded,
                  color: AppTheme.accentGreen,
                  selected: _answer == true,
                  showResult: answered,
                  isCorrectChoice: widget.step.isTrue == true,
                  onTap: answered ? null : () {
                    setState(() => _answer = true);
                    HapticFeedback.mediumImpact();
                    widget.onStepCompleted?.call();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TFButton(
                  label: l10n.tr('false_label'),
                  icon: Icons.close_rounded,
                  color: AppTheme.errorColor,
                  selected: _answer == false,
                  showResult: answered,
                  isCorrectChoice: widget.step.isTrue == false,
                  onTap: answered ? null : () {
                    setState(() => _answer = false);
                    HapticFeedback.mediumImpact();
                    widget.onStepCompleted?.call();
                  },
                ),
              ),
            ],
          ),
          if (answered) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (isCorrect ? AppTheme.accentGreen : AppTheme.errorColor).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(isCorrect ? Icons.celebration_rounded : Icons.info_outline_rounded, size: 22,
                    color: isCorrect ? AppTheme.accentGreen : AppTheme.errorColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isCorrect ? l10n.tr('correct') : l10n.tr('incorrect'),
                      style: AppTheme.bodyMedium.copyWith(
                        color: isCorrect ? AppTheme.accentGreen : AppTheme.errorColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (answered && widget.step.explanation != null && widget.step.explanation!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ExplanationBox(text: widget.step.explanation!),
          ],
        ],
      ),
    );
  }
}

class _TFButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final bool showResult;
  final bool isCorrectChoice;
  final VoidCallback? onTap;
  const _TFButton({required this.label, required this.icon, required this.color, required this.selected, required this.showResult, required this.isCorrectChoice, this.onTap});

  @override
  Widget build(BuildContext context) {
    Color bgColor = AppTheme.surfaceColor;
    Color borderColor = AppTheme.cardBorder;
    if (showResult && isCorrectChoice) {
      bgColor = AppTheme.accentGreen.withValues(alpha: 0.12);
      borderColor = AppTheme.accentGreen;
    } else if (showResult && selected && !isCorrectChoice) {
      bgColor = AppTheme.errorColor.withValues(alpha: 0.12);
      borderColor = AppTheme.errorColor;
    } else if (selected) {
      bgColor = color.withValues(alpha: 0.12);
      borderColor = color;
    }
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            border: Border.all(color: borderColor, width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: showResult ? (isCorrectChoice ? AppTheme.accentGreen : (selected ? AppTheme.errorColor : AppTheme.textTertiary)) : color),
              const SizedBox(width: 8),
              Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: showResult ? (isCorrectChoice ? AppTheme.accentGreen : (selected ? AppTheme.errorColor : AppTheme.textTertiary)) : color)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ordering Preview
// ---------------------------------------------------------------------------
class _OrderingPreview extends StatefulWidget {
  final OrderingStep step;
  final VoidCallback? onStepCompleted;
  const _OrderingPreview({required this.step, this.onStepCompleted});
  @override
  State<_OrderingPreview> createState() => _OrderingPreviewState();
}

class _OrderingPreviewState extends State<_OrderingPreview> {
  late List<String> _items;
  bool _checked = false;
  late List<bool> _correct;

  @override
  void initState() {
    super.initState();
    _items = List<String>.from(widget.step.correctOrder);
    _items.shuffle();
    _correct = List.filled(_items.length, false);
  }

  void _check() {
    setState(() {
      _checked = true;
      for (int i = 0; i < _items.length; i++) {
        _correct[i] = i < widget.step.correctOrder.length && _items[i] == widget.step.correctOrder[i];
      }
    });
    HapticFeedback.mediumImpact();
    widget.onStepCompleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const color = Color(0xFFAB47BC);
    final allCorrect = _checked && _correct.every((c) => c);

    return _StepCard(
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.sort_rounded, label: l10n.tr('block_ordering'), color: color),
          if (widget.step.instructions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(widget.step.instructions, style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.5)),
          ],
          const SizedBox(height: 20),
          if (!_checked)
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _items.length,
              onReorder: (oldIndex, newIndex) {
                setState(() {
                  if (newIndex > oldIndex) newIndex--;
                  final item = _items.removeAt(oldIndex);
                  _items.insert(newIndex, item);
                });
              },
              itemBuilder: (context, i) {
                return Container(
                  key: ValueKey('ordering_${i}_${_items[i]}'),
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.drag_handle_rounded, color: AppTheme.textTertiary, size: 20),
                      const SizedBox(width: 12),
                      Container(
                        width: 24, height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_items[i], style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary))),
                    ],
                  ),
                );
              },
            )
          else
            ...List.generate(_items.length, (i) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: (_correct[i] ? AppTheme.accentGreen : AppTheme.errorColor).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: (_correct[i] ? AppTheme.accentGreen : AppTheme.errorColor).withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _correct[i] ? Icons.check_circle_rounded : Icons.cancel_rounded,
                        size: 20,
                        color: _correct[i] ? AppTheme.accentGreen : AppTheme.errorColor,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_items[i], style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary))),
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 16),
          if (!_checked)
            Center(child: _CheckButton(onPressed: _items.isNotEmpty ? _check : null, color: color))
          else if (allCorrect)
            _ResultBanner(correct: _items.length, total: _items.length),
          if (_checked && !allCorrect) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.infoColor.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${l10n.tr('correct_order')}:', style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
                  const SizedBox(height: 6),
                  ...widget.step.correctOrder.asMap().entries.map((e) => Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '${e.key + 1}. ${e.value}',
                          style: AppTheme.bodySmall.copyWith(color: AppTheme.accentGreen, fontWeight: FontWeight.w600),
                        ),
                      )),
                ],
              ),
            ),
          ],
          if (_checked && widget.step.explanation != null && widget.step.explanation!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ExplanationBox(text: widget.step.explanation!),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Info Card Preview
// ---------------------------------------------------------------------------
class _InfoCardPreview extends StatelessWidget {
  final InfoCardStep step;
  const _InfoCardPreview({required this.step});

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color) = switch (step.cardStyle) {
      InfoCardStyle.tip => (Icons.tips_and_updates_rounded, AppTheme.accentYellow),
      InfoCardStyle.warning => (Icons.warning_amber_rounded, AppTheme.errorColor),
      InfoCardStyle.keyConcept => (Icons.lightbulb_rounded, const Color(0xFF42A5F5)),
      InfoCardStyle.funFact => (Icons.auto_awesome_rounded, AppTheme.accentPink),
    };

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  step.title.isEmpty
                      ? LocalizationService.instance.tr('block_info_card')
                      : step.title,
                  style: AppTheme.headlineSmall.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (step.content.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              step.content,
              style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.7),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Free Response Preview (AI-verified open answer)
// ---------------------------------------------------------------------------
class _FreeResponsePreview extends StatefulWidget {
  final FreeResponseStep step;
  final VoidCallback? onStepCompleted;
  const _FreeResponsePreview({required this.step, this.onStepCompleted});
  @override
  State<_FreeResponsePreview> createState() => _FreeResponsePreviewState();
}

class _FreeResponsePreviewState extends State<_FreeResponsePreview> {
  final _ctrl = TextEditingController();
  bool _submitted = false;
  bool _loading = false;
  String? _feedback;
  bool? _accepted;

  int get _wordCount => _ctrl.text.trim().isEmpty ? 0 : _ctrl.text.trim().split(RegExp(r'\s+')).length;

  Future<void> _submit() async {
    if (_ctrl.text.trim().isEmpty) return;
    if (widget.step.minWords > 0 && _wordCount < widget.step.minWords) return;
    setState(() { _loading = true; });

    try {
      final cloud = CloudAIService();
      final response = await cloud.chat(
        messages: [
          {
            'role': 'system',
            'content': 'You are a teacher grading a student\'s free-text answer. '
                'The exercise prompt was: "${widget.step.prompt}"\n'
                'The teacher described the correct answer as: "${widget.step.gradingCriteria}"\n'
                'Sample correct answer: "${widget.step.sampleAnswer}"\n\n'
                'Grade the student\'s response. Reply with EXACTLY this JSON format (no extra text):\n'
                '{"accepted": true/false, "feedback": "1-3 sentence feedback explaining why"}\n'
                'Be fair — accept answers that demonstrate understanding even if wording differs.',
          },
          {'role': 'user', 'content': _ctrl.text.trim()},
        ],
        context: {'topic': 'free_response_grading'},
      );
      final content = response.content.trim();
      try {
        final json = jsonDecode(content);
        if (json is Map) {
          _accepted = json['accepted'] as bool? ?? false;
          _feedback = json['feedback'] as String? ?? '';
        }
      } catch (_) {
        _accepted = null;
        _feedback = content;
      }
    } catch (e) {
      _feedback = 'Could not verify answer. Please try again.';
      _accepted = null;
    }

    if (mounted) {
      setState(() { _submitted = true; _loading = false; });
      if (!widget.step.requireCorrectBeforeContinue || _accepted == true) {
        widget.onStepCompleted?.call();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const accent = Color(0xFF00897B);

    return _StepCard(
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.edit_note_rounded, label: l10n.tr('block_free_response'), color: accent),
          const SizedBox(height: 16),
          Text(
            widget.step.prompt.isEmpty ? l10n.tr('free_response_default_prompt') : widget.step.prompt,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _ctrl,
            maxLines: 6,
            enabled: !_submitted,
            style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
            decoration: InputDecoration(
              hintText: l10n.tr('write_your_answer'),
              hintStyle: TextStyle(color: AppTheme.textTertiary),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppTheme.cardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppTheme.cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: accent, width: 2),
              ),
              contentPadding: const EdgeInsets.all(16),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '${l10n.tr('words')}: $_wordCount${widget.step.minWords > 0 ? ' / ${widget.step.minWords} min' : ''}',
                style: AppTheme.caption.copyWith(
                  color: widget.step.minWords > 0 && _wordCount < widget.step.minWords
                      ? AppTheme.errorColor
                      : AppTheme.textTertiary,
                ),
              ),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 16),
          if (!_submitted && !_loading)
            Center(
              child: FilledButton.icon(
                onPressed: _ctrl.text.trim().isEmpty || (widget.step.minWords > 0 && _wordCount < widget.step.minWords)
                    ? null
                    : _submit,
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(l10n.tr('submit_for_review')),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: accent.withValues(alpha: 0.3),
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          if (_loading)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SizedBox(
                      width: 28, height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: accent),
                    ),
                    const SizedBox(height: 12),
                    Text(l10n.tr('ai_reviewing'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary)),
                  ],
                ),
              ),
            ),
          if (_submitted && _feedback != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (_accepted == true ? AppTheme.accentGreen : _accepted == false ? AppTheme.errorColor : AppTheme.accentYellow).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: (_accepted == true ? AppTheme.accentGreen : _accepted == false ? AppTheme.errorColor : AppTheme.accentYellow).withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _accepted == true ? Icons.check_circle_rounded : _accepted == false ? Icons.cancel_rounded : Icons.help_outline_rounded,
                    size: 22,
                    color: _accepted == true ? AppTheme.accentGreen : _accepted == false ? AppTheme.errorColor : AppTheme.accentYellow,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _accepted == true ? l10n.tr('answer_accepted') : _accepted == false ? l10n.tr('answer_not_accepted') : l10n.tr('review_unclear'),
                          style: AppTheme.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                        ),
                        const SizedBox(height: 6),
                        Text(_feedback!, style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, height: 1.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.textTertiary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.smart_toy_outlined, size: 16, color: AppTheme.textTertiary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.tr('ai_grading_disclaimer'),
                      style: AppTheme.caption.copyWith(color: AppTheme.textTertiary, fontSize: 11, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.step.requireCorrectBeforeContinue && _accepted == false)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  l10n.tr('free_response_retry_until_accepted_hint'),
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, fontStyle: FontStyle.italic),
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => setState(() { _submitted = false; _feedback = null; _accepted = null; }),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(l10n.tr('try_again')),
                style: TextButton.styleFrom(foregroundColor: accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Calculation Preview
// ---------------------------------------------------------------------------
class _CalculationPreview extends StatefulWidget {
  final CalculationStep step;
  final VoidCallback? onStepCompleted;
  const _CalculationPreview({required this.step, this.onStepCompleted});
  @override
  State<_CalculationPreview> createState() => _CalculationPreviewState();
}

class _CalculationPreviewState extends State<_CalculationPreview> {
  final _ctrl = TextEditingController();
  bool _checked = false;
  bool _correct = false;
  bool _showHint = false;

  void _check() {
    final val = double.tryParse(_ctrl.text.trim().replaceAll(',', '.'));
    if (val == null) return;
    final diff = (val - widget.step.correctAnswer).abs();
    setState(() {
      _checked = true;
      _correct = diff <= widget.step.tolerance;
    });
    widget.onStepCompleted?.call();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const accent = Color(0xFFE65100);

    return _StepCard(
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.calculate_rounded, label: l10n.tr('block_calculation'), color: accent),
          const SizedBox(height: 16),
          Text(
            widget.step.question,
            style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.6, fontWeight: FontWeight.w500),
          ),
          if (widget.step.hint.isNotEmpty) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => setState(() => _showHint = !_showHint),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline_rounded, size: 16, color: AppTheme.accentYellow),
                  const SizedBox(width: 6),
                  Text(
                    _showHint ? l10n.tr('hide_hint') : l10n.tr('show_hint'),
                    style: AppTheme.caption.copyWith(color: AppTheme.accentYellow, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            if (_showHint)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 22),
                child: Text(widget.step.hint, style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, fontStyle: FontStyle.italic)),
              ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  enabled: !_checked,
                  style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: '?',
                    hintStyle: TextStyle(color: AppTheme.textTertiary),
                    suffixText: widget.step.unit.isNotEmpty ? widget.step.unit : null,
                    suffixStyle: AppTheme.bodyLarge.copyWith(color: AppTheme.textSecondary),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _checked ? (_correct ? AppTheme.accentGreen : AppTheme.errorColor) : AppTheme.cardBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: accent, width: 2),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!_checked)
            Center(child: _CheckButton(onPressed: _ctrl.text.trim().isNotEmpty ? _check : null, color: accent)),
          if (_checked) ...[
            _ResultBanner(correct: _correct ? 1 : 0, total: 1),
            if (!_correct) ...[
              const SizedBox(height: 10),
              Text(
                '${l10n.tr('correct_answer')}: ${widget.step.correctAnswer}${widget.step.tolerance > 0 ? ' (\u00b1${widget.step.tolerance})' : ''}'
                '${widget.step.unit.isNotEmpty ? ' ${widget.step.unit}' : ''}',
                style: AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary),
              ),
            ],
            if (widget.step.explanation != null && widget.step.explanation!.isNotEmpty) ...[
              const SizedBox(height: 12),
              _ExplanationBox(text: widget.step.explanation!),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sort Categories Preview
// ---------------------------------------------------------------------------
class _SortCategoriesPreview extends StatefulWidget {
  final SortCategoriesStep step;
  final VoidCallback? onStepCompleted;
  const _SortCategoriesPreview({required this.step, this.onStepCompleted});
  @override
  State<_SortCategoriesPreview> createState() => _SortCategoriesPreviewState();
}

class _SortCategoriesPreviewState extends State<_SortCategoriesPreview> {
  late List<String> _pool;
  late Map<String, List<String>> _buckets;
  bool _checked = false;
  int _correctCount = 0;

  @override
  void initState() {
    super.initState();
    _pool = List<String>.from(widget.step.allItems)..shuffle();
    _buckets = { for (final c in widget.step.categories) c.name: <String>[] };
  }

  void _moveToCategory(String item, String category) {
    setState(() {
      _pool.remove(item);
      for (final list in _buckets.values) {
        list.remove(item);
      }
      _buckets[category]!.add(item);
    });
  }

  void _returnToPool(String item, String category) {
    setState(() {
      _buckets[category]!.remove(item);
      _pool.add(item);
    });
  }

  void _check() {
    int correct = 0;
    for (final cat in widget.step.categories) {
      for (final item in cat.items) {
        if (_buckets[cat.name]?.contains(item) ?? false) {
          correct++;
        }
      }
    }
    setState(() { _checked = true; _correctCount = correct; });
    widget.onStepCompleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const accent = Color(0xFF8E24AA);
    final totalItems = widget.step.allItems.length;

    return _StepCard(
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepTypeLabel(icon: Icons.category_rounded, label: l10n.tr('block_sort_categories'), color: accent),
          const SizedBox(height: 16),
          if (widget.step.instructions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(widget.step.instructions, style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, height: 1.5)),
            ),
          if (_pool.isNotEmpty) ...[
            Text(l10n.tr('items_to_sort'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _pool.map((item) {
                return Draggable<String>(
                  data: item,
                  feedback: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.cardColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: accent),
                      ),
                      child: Text(item, style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary)),
                    ),
                  ),
                  childWhenDragging: Opacity(
                    opacity: 0.3,
                    child: Chip(label: Text(item), backgroundColor: AppTheme.surfaceColor),
                  ),
                  child: Chip(
                    label: Text(item, style: AppTheme.bodySmall.copyWith(color: AppTheme.textPrimary)),
                    backgroundColor: AppTheme.surfaceColor,
                    side: BorderSide(color: AppTheme.cardBorder),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
          ],
          ...widget.step.categories.map((cat) {
            final catItems = _buckets[cat.name] ?? [];
            final isCorrectCat = _checked;
            return DragTarget<String>(
              onAcceptWithDetails: (details) => _moveToCategory(details.data, cat.name),
              builder: (context, candidateData, rejectedData) {
                final hovering = candidateData.isNotEmpty;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: hovering ? accent.withValues(alpha: 0.08) : AppTheme.surfaceColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: hovering ? accent : AppTheme.cardBorder, width: hovering ? 2 : 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.folder_rounded, size: 18, color: accent),
                          const SizedBox(width: 8),
                          Text(cat.name, style: AppTheme.bodyMedium.copyWith(fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
                        ],
                      ),
                      if (catItems.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: catItems.map((item) {
                            final correct = isCorrectCat && cat.items.contains(item);
                            final wrong = isCorrectCat && !cat.items.contains(item);
                            return Chip(
                              label: Text(item, style: AppTheme.bodySmall.copyWith(
                                color: wrong ? AppTheme.errorColor : correct ? AppTheme.accentGreen : AppTheme.textPrimary,
                              )),
                              deleteIcon: _checked ? null : const Icon(Icons.close_rounded, size: 14),
                              onDeleted: _checked ? null : () => _returnToPool(item, cat.name),
                              backgroundColor: wrong
                                  ? AppTheme.errorColor.withValues(alpha: 0.08)
                                  : correct
                                      ? AppTheme.accentGreen.withValues(alpha: 0.08)
                                      : AppTheme.cardColor,
                              side: BorderSide(color: wrong ? AppTheme.errorColor.withValues(alpha: 0.3) : correct ? AppTheme.accentGreen.withValues(alpha: 0.3) : AppTheme.cardBorder),
                            );
                          }).toList(),
                        ),
                      ] else
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: Text(l10n.tr('drop_items_here'), style: AppTheme.caption.copyWith(color: AppTheme.textTertiary)),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          }),
          const SizedBox(height: 12),
          if (!_checked)
            Center(child: _CheckButton(onPressed: _pool.isEmpty ? _check : null, color: accent)),
          if (_checked) ...[
            _ResultBanner(correct: _correctCount, total: totalItems),
            if (widget.step.explanation != null && widget.step.explanation!.isNotEmpty) ...[
              const SizedBox(height: 12),
              _ExplanationBox(text: widget.step.explanation!),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared Widgets
// ---------------------------------------------------------------------------

class _CheckButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Color color;
  const _CheckButton({this.onPressed, required this.color});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.check_rounded, size: 20),
      label: Text(l10n.tr('check_answers')),
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class _ResultBanner extends StatelessWidget {
  final int correct;
  final int total;
  const _ResultBanner({required this.correct, required this.total});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final allCorrect = correct == total;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: (allCorrect ? AppTheme.accentGreen : AppTheme.accentYellow).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            allCorrect ? Icons.celebration_rounded : Icons.info_outline_rounded,
            size: 22,
            color: allCorrect ? AppTheme.accentGreen : AppTheme.accentYellow,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              allCorrect ? l10n.tr('all_correct') : '$correct / $total ${l10n.tr('correct')}',
              style: AppTheme.bodyMedium.copyWith(
                color: allCorrect ? AppTheme.accentGreen : AppTheme.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExplanationBox extends StatelessWidget {
  final String text;
  const _ExplanationBox({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.infoColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.infoColor.withValues(alpha: 0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline_rounded, size: 18, color: AppTheme.infoColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, height: 1.5)),
          ),
        ],
      ),
    );
  }
}
