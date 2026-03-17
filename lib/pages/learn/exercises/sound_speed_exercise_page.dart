// lib/pages/learn/exercises/sound_speed_exercise_page.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../ble/ble_controller.dart';
import '../../../utils/haptics.dart';
import '../../../widgets/app_avatar.dart';
import '../../../services/learning_progress_service.dart';
import '../../../services/localization_service.dart';

/// Lesson step configuration (like harmonics_exercise_page)
class _LessonStep {
  final List<String> textParts;
  final AvatarMood mood;
  final bool showAnimation;

  const _LessonStep({
    required this.textParts,
    this.mood = AvatarMood.happy,
    this.showAnimation = false,
  });
}

/// Speed of Sound (Schallgeschwindigkeit) exercise for Mittelstufe
/// Math exercise: Lightning, Thunder, and the Speed of Sound
///
/// Lesson Steps:
/// 1. Intro - What happens during a thunderstorm?
/// 2. Lightning and Thunder - Why do we hear thunder later?
/// 3. Introducing the speed of sound
/// 4. Explaining the formula v = s/t
///
/// Exercise Steps:
/// 1. Estimation with countdown and instrument
/// 2. Unit conversion
/// 3. Understanding the formula (Multiple Choice)
/// 4. Rearranging formula - Time (with help)
/// 5. Calculate time
/// 6. Rearranging formula - Distance (with help)
/// 7. Calculate distance
/// 8. Comparison with estimation + Completion
class SoundSpeedExercisePage extends StatefulWidget {
  final VoidCallback onBack;
  final BleController bleController;
  final bool isVisible;

  const SoundSpeedExercisePage({
    super.key,
    required this.onBack,
    required this.bleController,
    this.isVisible = true,
  });

  @override
  State<SoundSpeedExercisePage> createState() => _SoundSpeedExercisePageState();
}

class _SoundSpeedExercisePageState extends State<SoundSpeedExercisePage>
    with TickerProviderStateMixin {
  // Lesson state (like harmonics)
  int _currentStep = 0;
  int _currentTextPart = 0;
  bool _showExercise = false;
  bool _exerciseCompleted = false;

  // Exercise step within exercise mode
  int _exerciseStep = 0;

  // Random values for each exercise run
  late double _gewitterEntfernungKm;
  late int _gewitterEntfernungM;
  late double _korrekteZeit;
  static const double _schallgeschwindigkeit = 340.0;

  // Estimation tracking
  double? _userEstimation;
  bool _estimationStarted = false;
  DateTime? _estimationStartTime;
  Timer? _countdownTimer;
  Timer? _elapsedTimer;
  int _countdown = 3;
  bool _showLightning = false;
  bool _estimationDone = false;
  double _elapsedSeconds = 0.0;
  bool _waitingForHand = false;

  // BLE subscription
  StreamSubscription? _distanceSubscription;

  // Input controllers
  final TextEditingController _inputController = TextEditingController();

  // Answer tracking
  String? _feedbackMessage;
  bool? _isCorrect;
  int? _selectedFormulaIndex;
  bool _showHelp = false;
  int _helpStep = 0;

  // Avatar
  final GlobalKey<AppAvatarState> _avatarKey = GlobalKey();
  AvatarMood _currentMood = AvatarMood.happy;

  // Scroll
  final ScrollController _scrollController = ScrollController();

  // Animation controllers
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late AnimationController _lightningController;
  late AnimationController _pulseController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _pulseAnimation;

  // Lesson steps - Dóri explains step by step (like harmonics)
  List<_LessonStep> get _lessonSteps {
    final l10n = LocalizationService.instance;
    return [
      // Step 0: Introduction - What happens during a thunderstorm?
      _LessonStep(
        textParts: [
          l10n.tr('dori_speed_intro_1'),
          l10n.tr('dori_speed_intro_2'),
        ],
        mood: AvatarMood.curious,
        showAnimation: true,
      ),
      // Step 1: Lightning and Thunder
      _LessonStep(
        textParts: [
          l10n.tr('dori_speed_lightning_1'),
          l10n.tr('dori_speed_lightning_2'),
          l10n.tr('dori_speed_lightning_3'),
        ],
        mood: AvatarMood.thinking,
        showAnimation: true,
      ),
      // Step 2: Light vs. Sound
      _LessonStep(
        textParts: [
          l10n.tr('dori_speed_lightvsound_1'),
          l10n.tr('dori_speed_lightvsound_2'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
      ),
      // Step 3: Introducing speed of sound
      _LessonStep(
        textParts: [
          l10n.tr('dori_speed_explain_1'),
          l10n.tr('dori_speed_explain_2'),
          l10n.tr('dori_speed_explain_3'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: false,
      ),
      // Step 4: The formula
      _LessonStep(
        textParts: [
          l10n.tr('dori_speed_formula_1'),
          l10n.tr('dori_speed_formula_2'),
          l10n.tr('dori_speed_formula_3'),
        ],
        mood: AvatarMood.proud,
        showAnimation: false,
      ),
    ];
  }

  bool get _isLastTextPart {
    if (_currentStep >= _lessonSteps.length) return true;
    return _currentTextPart >= _lessonSteps[_currentStep].textParts.length - 1;
  }

  bool get _isLastStep => _currentStep >= _lessonSteps.length - 1;

  String get _currentText {
    if (_currentStep >= _lessonSteps.length) return '';
    final step = _lessonSteps[_currentStep];
    if (_currentTextPart >= step.textParts.length) return step.textParts.last;
    return step.textParts[_currentTextPart];
  }

  @override
  void initState() {
    super.initState();
    _generateRandomValues();
    _initAnimations();
    _setupBleListener();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _avatarKey.currentState?.startWaving();
      _triggerDoriSpeech();
    });
  }

  void _generateRandomValues() {
    final random = Random();
    final distances = [1.0, 1.5, 2.0, 2.5, 3.0];
    _gewitterEntfernungKm = distances[random.nextInt(distances.length)];
    _gewitterEntfernungM = (_gewitterEntfernungKm * 1000).toInt();
    _korrekteZeit = _gewitterEntfernungM / _schallgeschwindigkeit;
  }

  void _setupBleListener() {
    _distanceSubscription =
        widget.bleController.readingStream.listen((reading) {
      final distance = reading.leftCm ?? reading.rightCm;
      if (_waitingForHand && distance != null && distance < 100) {
        _onHandPlaced();
      }
    });
  }

  void _initAnimations() {
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _lightningController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: const Cubic(0.25, 0.1, 0.25, 1.0),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.08, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: const Cubic(0.0, 0.0, 0.2, 1.0),
    ));

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _fadeController.forward();
    _slideController.forward();
  }

  void _markExerciseStarted() {
    LearningProgressService.instance.startExercise(
      exerciseId: 'sound-speed',
      levelId: 'mittelstufe',
    );
  }

  void _triggerDoriSpeech() {
    if (_currentStep < _lessonSteps.length) {
      final step = _lessonSteps[_currentStep];
      setState(() => _currentMood = step.mood);
      _avatarKey.currentState?.startSpeaking(_currentText);
    }
  }

  void _advanceText() {
    AppHaptics.light();
    if (!_isLastTextPart) {
      setState(() => _currentTextPart++);
      _triggerDoriSpeech();
    }
  }

  void _goToNextStep() {
    AppHaptics.light();
    if (!_isLastStep) {
      _slideAnimation = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(-0.12, 0),
      ).animate(CurvedAnimation(
        parent: _slideController,
        curve: const Cubic(0.4, 0.0, 1.0, 1.0),
      ));

      _fadeController.reverse().then((_) {
        setState(() {
          _currentStep++;
          _currentTextPart = 0;
        });

        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 400),
            curve: const Cubic(0.0, 0.0, 0.2, 1.0),
          );
        }

        _slideAnimation = Tween<Offset>(
          begin: const Offset(0.12, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: _slideController,
          curve: const Cubic(0.0, 0.0, 0.2, 1.0),
        ));

        _slideController.forward(from: 0);
        _fadeController.forward();
        _triggerDoriSpeech();
      });

      _slideController.forward(from: 0);
    } else {
      _startExercise();
    }
  }

  void _goToPreviousStep() {
    if (_currentTextPart > 0) {
      AppHaptics.light();
      setState(() => _currentTextPart--);
      _triggerDoriSpeech();
    } else if (_currentStep > 0) {
      AppHaptics.light();
      _slideAnimation = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.12, 0),
      ).animate(CurvedAnimation(
        parent: _slideController,
        curve: const Cubic(0.4, 0.0, 1.0, 1.0),
      ));

      _fadeController.reverse().then((_) {
        setState(() {
          _currentStep--;
          _currentTextPart = _lessonSteps[_currentStep].textParts.length - 1;
        });

        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 400),
            curve: const Cubic(0.0, 0.0, 0.2, 1.0),
          );
        }

        _slideAnimation = Tween<Offset>(
          begin: const Offset(-0.12, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: _slideController,
          curve: const Cubic(0.0, 0.0, 0.2, 1.0),
        ));

        _slideController.forward(from: 0);
        _fadeController.forward();
        _triggerDoriSpeech();
      });

      _slideController.forward(from: 0);
    }
  }

  void _startExercise() {
    final l10n = LocalizationService.instance;
    AppHaptics.medium();
    setState(() {
      _showExercise = true;
      _exerciseStep = 0;
      _currentMood = AvatarMood.encouraging;
    });
    _avatarKey.currentState?.startSpeaking(
      l10n
          .tr('dori_speed_exercise_start')
          .replaceAll('{distance}', '$_gewitterEntfernungKm'),
    );
    _markExerciseStarted();
  }

  void _goBackFromExercise() {
    AppHaptics.light();
    setState(() {
      _showExercise = false;
      _currentStep = _lessonSteps.length - 1;
      _currentTextPart = _lessonSteps[_currentStep].textParts.length - 1;
    });
    _triggerDoriSpeech();
  }

  void _nextExerciseStep() {
    if (_exerciseStep < 7) {
      setState(() {
        _exerciseStep++;
        _feedbackMessage = null;
        _isCorrect = null;
        _selectedFormulaIndex = null;
        _inputController.clear();
        _currentMood = AvatarMood.happy;
        _showHelp = false;
        _helpStep = 0;
      });
    } else {
      _completeExercise();
    }
  }

  void _completeExercise() {
    LearningProgressService.instance.completeExercise(
      exerciseId: 'sound-speed',
      levelId: 'mittelstufe',
    );
    setState(() {
      _exerciseCompleted = true;
      _currentMood = AvatarMood.celebrating;
    });
    _avatarKey.currentState?.startWaving();
    AppHaptics.success();
  }

  void _restartExercise() {
    setState(() {
      _generateRandomValues();
      _showExercise = false;
      _exerciseCompleted = false;
      _currentStep = 0;
      _currentTextPart = 0;
      _exerciseStep = 0;
      _userEstimation = null;
      _estimationStarted = false;
      _estimationDone = false;
      _countdown = 3;
      _elapsedSeconds = 0.0;
      _showLightning = false;
      _waitingForHand = false;
      _feedbackMessage = null;
      _isCorrect = null;
      _selectedFormulaIndex = null;
      _inputController.clear();
      _showHelp = false;
      _helpStep = 0;
    });
    _triggerDoriSpeech();
    context.go('/learn/intermediate/sound-speed');
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _slideController.dispose();
    _lightningController.dispose();
    _pulseController.dispose();
    _scrollController.dispose();
    _inputController.dispose();
    _countdownTimer?.cancel();
    _elapsedTimer?.cancel();
    _distanceSubscription?.cancel();
    super.dispose();
  }

  // === ESTIMATION LOGIC ===
  void _startCountdown() {
    setState(() {
      _estimationStarted = true;
      _countdown = 3;
    });

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_countdown > 1) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
        _showLightningFlash();
      }
    });
  }

  void _showLightningFlash() {
    setState(() {
      _showLightning = true;
      _waitingForHand = true;
      _elapsedSeconds = 0.0;
    });

    _lightningController.forward().then((_) {
      _lightningController.reverse();
    });

    _estimationStartTime = DateTime.now();

    _elapsedTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (_waitingForHand) {
        setState(() {
          _elapsedSeconds =
              DateTime.now().difference(_estimationStartTime!).inMilliseconds /
                  1000.0;
        });
      } else {
        timer.cancel();
      }
    });

    AppHaptics.heavy();
  }

  void _onHandPlaced() {
    if (!_waitingForHand || _estimationDone) return;

    _elapsedTimer?.cancel();
    final elapsed = DateTime.now().difference(_estimationStartTime!);

    setState(() {
      _userEstimation = elapsed.inMilliseconds / 1000.0;
      _elapsedSeconds = _userEstimation!;
      _estimationDone = true;
      _waitingForHand = false;
      _showLightning = false;
    });

    AppHaptics.success();
  }

  void _simulateHandPlacement() {
    _onHandPlaced();
  }

  // === ANSWER CHECKING ===
  void _checkUnitConversion() {
    final l10n = LocalizationService.instance;
    final input =
        _inputController.text.trim().replaceAll(',', '.').replaceAll(' ', '');
    final value = double.tryParse(input);

    if (value == _gewitterEntfernungM.toDouble()) {
      setState(() {
        _isCorrect = true;
        _feedbackMessage = l10n
            .tr('unit_correct')
            .replaceAll('{km}', '$_gewitterEntfernungKm')
            .replaceAll('{m}', '$_gewitterEntfernungM');
        _currentMood = AvatarMood.happy;
      });
      AppHaptics.success();
    } else {
      setState(() {
        _isCorrect = false;
        _feedbackMessage =
            l10n.tr('unit_wrong').replaceAll('{km}', '$_gewitterEntfernungKm');
        _currentMood = AvatarMood.thinking;
      });
      AppHaptics.error();
    }
  }

  void _checkFormulaUnderstanding(int index) {
    final l10n = LocalizationService.instance;
    setState(() {
      _selectedFormulaIndex = index;
      if (index == 1) {
        _isCorrect = true;
        _feedbackMessage = l10n.tr('formula_correct');
        _currentMood = AvatarMood.happy;
        AppHaptics.success();
      } else {
        _isCorrect = false;
        _feedbackMessage = l10n.tr('formula_wrong');
        _currentMood = AvatarMood.thinking;
        AppHaptics.error();
      }
    });
  }

  void _checkTimeFormula() {
    final l10n = LocalizationService.instance;
    final input = _inputController.text
        .trim()
        .toLowerCase()
        .replaceAll(' ', '')
        .replaceAll('*', '·');

    final correct = input.contains('t=s/v') ||
        input.contains('t=s÷v') ||
        input == 's/v' ||
        input == 's÷v';

    if (correct) {
      setState(() {
        _isCorrect = true;
        _feedbackMessage = l10n.tr('time_formula_correct');
        _currentMood = AvatarMood.happy;
      });
      AppHaptics.success();
    } else {
      setState(() {
        _isCorrect = false;
        _feedbackMessage = l10n.tr('time_formula_wrong');
        _currentMood = AvatarMood.thinking;
      });
      AppHaptics.error();
    }
  }

  void _checkTimeCalculation() {
    final l10n = LocalizationService.instance;
    final input =
        _inputController.text.trim().replaceAll(',', '.').replaceAll(' ', '');
    final value = double.tryParse(input);

    if (value != null) {
      final difference = (value - _korrekteZeit).abs();
      if (difference <= 0.1) {
        setState(() {
          _isCorrect = true;
          _feedbackMessage = l10n
              .tr('time_calc_correct')
              .replaceAll('{time}', _korrekteZeit.toStringAsFixed(2));
          _currentMood = AvatarMood.happy;
        });
        AppHaptics.success();
      } else {
        setState(() {
          _isCorrect = false;
          _feedbackMessage = l10n
              .tr('time_calc_wrong')
              .replaceAll('{distance}', '$_gewitterEntfernungM');
          _currentMood = AvatarMood.thinking;
        });
        AppHaptics.error();
      }
    } else {
      setState(() {
        _isCorrect = false;
        _feedbackMessage = l10n.tr('please_enter_number');
        _currentMood = AvatarMood.thinking;
      });
    }
  }

  void _checkDistanceFormula() {
    final l10n = LocalizationService.instance;
    final input = _inputController.text
        .trim()
        .toLowerCase()
        .replaceAll(' ', '')
        .replaceAll('*', '·')
        .replaceAll('x', '·');

    final correct = input.contains('s=v·t') ||
        input.contains('s=v*t') ||
        input.contains('s=t·v') ||
        input.contains('s=t*v') ||
        input == 'v·t' ||
        input == 'v*t' ||
        input == 't·v' ||
        input == 't*v';

    if (correct) {
      setState(() {
        _isCorrect = true;
        _feedbackMessage = l10n.tr('distance_formula_correct');
        _currentMood = AvatarMood.happy;
      });
      AppHaptics.success();
    } else {
      setState(() {
        _isCorrect = false;
        _feedbackMessage = l10n.tr('distance_formula_wrong');
        _currentMood = AvatarMood.thinking;
      });
      AppHaptics.error();
    }
  }

  void _checkDistanceCalculation() {
    final l10n = LocalizationService.instance;
    final input =
        _inputController.text.trim().replaceAll(',', '.').replaceAll(' ', '');
    final value = double.tryParse(input);

    const givenTime = 6.0;
    final correctDistance = (_schallgeschwindigkeit * givenTime).toInt();

    if (value != null && (value - correctDistance).abs() <= 10) {
      setState(() {
        _isCorrect = true;
        _feedbackMessage = l10n
            .tr('distance_calc_correct')
            .replaceAll('{distance}', '$correctDistance')
            .replaceAll('{km}', (correctDistance / 1000).toStringAsFixed(1));
        _currentMood = AvatarMood.happy;
      });
      AppHaptics.success();
    } else {
      setState(() {
        _isCorrect = false;
        _feedbackMessage = l10n.tr('distance_calc_wrong');
        _currentMood = AvatarMood.thinking;
      });
      AppHaptics.error();
    }
  }

  void _checkDeltaT() {
    final l10n = LocalizationService.instance;
    final input =
        _inputController.text.trim().replaceAll(',', '.').replaceAll(' ', '');
    final value = double.tryParse(input);

    if (value != null && _userEstimation != null) {
      final correctDelta = (_userEstimation! - _korrekteZeit).abs();
      final difference = (value - correctDelta).abs();

      if (difference <= 0.2) {
        setState(() {
          _isCorrect = true;
          _currentMood = AvatarMood.happy;

          if (correctDelta <= 0.5) {
            _feedbackMessage = l10n
                .tr('excellent_estimate')
                .replaceAll('{seconds}', correctDelta.toStringAsFixed(1));
          } else if (correctDelta <= 1.5) {
            _feedbackMessage = l10n
                .tr('good_estimate')
                .replaceAll('{seconds}', correctDelta.toStringAsFixed(1));
          } else {
            _feedbackMessage = l10n
                .tr('off_estimate')
                .replaceAll('{seconds}', correctDelta.toStringAsFixed(1));
          }
        });
        AppHaptics.success();
      } else {
        setState(() {
          _isCorrect = false;
          _feedbackMessage = l10n
              .tr('comparison_check_wrong')
              .replaceAll('{estimate}', _userEstimation!.toStringAsFixed(1))
              .replaceAll('{actual}', _korrekteZeit.toStringAsFixed(2));
          _currentMood = AvatarMood.thinking;
        });
        AppHaptics.error();
      }
    }
  }

  void _toggleHelp() {
    setState(() {
      _showHelp = !_showHelp;
      _helpStep = 0;
    });
  }

  void _nextHelpStep() {
    setState(() => _helpStep++);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    final hasBottomNavbar = bottomPadding > 0 ||
        screenHeight < 800 ||
        (screenWidth < 600 && screenHeight < 1000);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: AvatarEyeTrackingRegion(
        avatarKey: _avatarKey,
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                children: [
                  _buildHeader(l10n),
                  Expanded(
                    child: _showExercise
                        ? (_exerciseCompleted
                            ? _buildCompletionView(l10n)
                            : _buildExerciseView(l10n))
                        : _buildLessonView(l10n),
                  ),
                  if (!_showExercise)
                    _buildBottomNavigation(l10n, hasBottomNavbar),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: _showExercise ? _goBackFromExercise : widget.onBack,
            tooltip: l10n.tr('back'),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tr('speed_of_sound_title'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (!_showExercise)
                  Text(
                    '${_currentStep + 1} / ${_lessonSteps.length}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 13,
                    ),
                  )
                else if (!_exerciseCompleted)
                  Text(
                    l10n
                        .tr('exercise_of')
                        .replaceAll('{current}', '${_exerciseStep + 1}')
                        .replaceAll('{total}', '8'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
          if (!_showExercise) _buildProgressDots(),
        ],
      ),
    );
  }

  Widget _buildProgressDots() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(_lessonSteps.length, (index) {
          final isActive = index == _currentStep;
          final isPast = index < _currentStep;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: isActive ? 24 : 10,
            height: 10,
            decoration: BoxDecoration(
              color: isActive
                  ? const Color(0xFF4ECDC4)
                  : isPast
                      ? const Color(0xFF4ECDC4).withValues(alpha: 0.6)
                      : Colors.white.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(5),
            ),
          );
        }),
      ),
    );
  }

  // === LESSON VIEW (like harmonics) ===
  Widget _buildLessonView(LocalizationService l10n) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // Animation based on current step
              if (_lessonSteps[_currentStep].showAnimation)
                _buildStepAnimation(l10n),

              // Avatar explanation
              _buildAvatarSection(l10n),
              const SizedBox(height: 20),

              // Info boxes - only show when relevant
              if (_currentStep >= 3) _buildSpeedOfSoundInfo(l10n),
              if (_currentStep >= 4) _buildFormulaInfo(l10n),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepAnimation(LocalizationService l10n) {
    return Container(
      height: 180,
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1a1a2e), Color(0xFF16213e), Color(0xFF0f3460)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Stack(
        children: [
          // Clouds
          Positioned(top: 20, left: 20, child: _buildCloud(60)),
          Positioned(top: 10, left: 80, child: _buildCloud(100)),
          Positioned(top: 30, right: 40, child: _buildCloud(70)),

          // Lightning bolt (animated)
          Center(
            child: AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: _pulseAnimation.value,
                  child: Icon(
                    Icons.bolt_rounded,
                    size: 70,
                    color: Colors.yellow.withValues(alpha: 0.9),
                  ),
                );
              },
            ),
          ),

          // Person
          Positioned(
            bottom: 20,
            right: 40,
            child: Column(
              children: [
                Icon(Icons.person_rounded,
                    color: Colors.white.withValues(alpha: 0.7), size: 32),
                Text(l10n.tr('you'),
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCloud(double width) {
    return Container(
      width: width,
      height: width * 0.5,
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(width / 2),
      ),
    );
  }

  Widget _buildAvatarSection(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(
                key: _avatarKey,
                size: 56,
                mood: _currentMood,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('dori_explains'),
                      style: const TextStyle(
                        color: Color(0xFF4ECDC4),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _getLocalizedLessonText(l10n),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        height: 1.5,
                      ),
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

  String _getLocalizedLessonText(LocalizationService l10n) {
    // Map lesson step and text part to translation keys
    final keys = [
      ['dori_speed_intro_1', 'dori_speed_intro_2'],
      [
        'dori_speed_lightning_1',
        'dori_speed_lightning_2',
        'dori_speed_lightning_3'
      ],
      ['dori_speed_lightvsound_1', 'dori_speed_lightvsound_2'],
      ['dori_speed_explain_1', 'dori_speed_explain_2', 'dori_speed_explain_3'],
      ['dori_speed_formula_1', 'dori_speed_formula_2', 'dori_speed_formula_3'],
    ];

    if (_currentStep < keys.length &&
        _currentTextPart < keys[_currentStep].length) {
      return l10n.tr(keys[_currentStep][_currentTextPart]);
    }
    return _currentText;
  }

  Widget _buildSpeedOfSoundInfo(LocalizationService l10n) {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF4ECDC4).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: const Color(0xFF4ECDC4).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.speed_rounded, color: Color(0xFF4ECDC4), size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tr('speed_of_sound_label'),
                  style: const TextStyle(
                    color: Color(0xFF4ECDC4),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.tr('speed_of_sound_value'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormulaInfo(LocalizationService l10n) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF6BCF6B).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: const Color(0xFF6BCF6B).withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.functions_rounded,
                  color: Color(0xFF6BCF6B), size: 24),
              const SizedBox(width: 12),
              Text(
                l10n.tr('the_formula'),
                style: const TextStyle(
                  color: Color(0xFF6BCF6B),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'v = s / t',
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('velocity_equals'),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation(
      LocalizationService l10n, bool hasBottomNavbar) {
    final canGoBack = _currentStep > 0 || _currentTextPart > 0;
    final safeAreaBottom = MediaQuery.of(context).padding.bottom;
    final safeBottomPadding = hasBottomNavbar
        ? 90.0 + safeAreaBottom
        : max(24.0, safeAreaBottom + 16);

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, safeBottomPadding),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF0A0A0A).withValues(alpha: 0.0),
            const Color(0xFF0A0A0A),
          ],
          stops: const [0.0, 0.2],
        ),
      ),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Row(
            children: [
              if (canGoBack)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _goToPreviousStep,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: Text(l10n.tr('back'),
                        style: const TextStyle(fontSize: 15)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.25)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              if (canGoBack) const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _isLastTextPart ? _goToNextStep : _advanceText,
                  icon: Icon(
                    _isLastTextPart && _isLastStep
                        ? Icons.play_arrow_rounded
                        : Icons.arrow_forward_rounded,
                    size: 22,
                  ),
                  label: Text(
                    _isLastTextPart
                        ? (_isLastStep
                            ? l10n.tr('start_exercise')
                            : l10n.tr('next'))
                        : l10n.tr('continue'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: const Color(0xFF4ECDC4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // === EXERCISE VIEW ===
  Widget _buildExerciseView(LocalizationService l10n) {
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Progress indicator for exercise
          _buildExerciseProgress(),
          const SizedBox(height: 16),

          // Current exercise step content
          _buildCurrentExerciseStep(l10n),
        ],
      ),
    );
  }

  Widget _buildExerciseProgress() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(8, (index) {
          final isActive = index == _exerciseStep;
          final isPast = index < _exerciseStep;
          return Container(
            width: isActive ? 24 : 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: isActive
                  ? const Color(0xFF6BCF6B)
                  : isPast
                      ? const Color(0xFF6BCF6B).withValues(alpha: 0.5)
                      : Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(4),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCurrentExerciseStep(LocalizationService l10n) {
    switch (_exerciseStep) {
      case 0:
        return _buildEstimationStep(l10n);
      case 1:
        return _buildUnitConversionStep(l10n);
      case 2:
        return _buildFormulaUnderstandingStep(l10n);
      case 3:
        return _buildTimeFormulaStep(l10n);
      case 4:
        return _buildTimeCalculationStep(l10n);
      case 5:
        return _buildDistanceFormulaStep(l10n);
      case 6:
        return _buildDistanceCalculationStep(l10n);
      case 7:
        return _buildComparisonStep(l10n);
      default:
        return _buildCompletionView(l10n);
    }
  }

  // === EXERCISE STEP 0: ESTIMATION ===
  Widget _buildEstimationStep(LocalizationService l10n) {
    return Column(
      children: [
        // Info about the distance - only now introduced!
        _buildExerciseInfoBox(
          icon: Icons.cloud_rounded,
          title: l10n.tr('storm_distance'),
          value: '$_gewitterEntfernungKm km',
          color: const Color(0xFF4ECDC4),
        ),
        const SizedBox(height: 16),

        // Estimation animation area
        _buildEstimationAnimation(l10n),
        const SizedBox(height: 16),

        // Dóri explanation
        _buildDoriExplanation(
          _getDoriTextForEstimation(l10n),
          l10n,
        ),
        const SizedBox(height: 20),

        // Action buttons
        _buildEstimationButtons(l10n),
      ],
    );
  }

  String _getDoriTextForEstimation(LocalizationService l10n) {
    if (!_estimationStarted) {
      return l10n.tr('estimation_instruction');
    } else if (!_showLightning && _countdown > 0) {
      return l10n.tr('get_ready');
    } else if (_waitingForHand) {
      return l10n.tr('lightning_now');
    } else if (_estimationDone) {
      return l10n
          .tr('time_stopped')
          .replaceAll('{time}', _userEstimation!.toStringAsFixed(1));
    }
    return '';
  }

  Widget _buildExerciseInfoBox({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEstimationAnimation(LocalizationService l10n) {
    return Container(
      height: 200,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1a1a2e), Color(0xFF16213e), Color(0xFF0f3460)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _showLightning
              ? Colors.yellow.withValues(alpha: 0.8)
              : Colors.white.withValues(alpha: 0.1),
          width: _showLightning ? 3 : 1,
        ),
      ),
      child: Stack(
        children: [
          // Clouds
          Positioned(top: 40, left: 30, child: _buildCloud(60)),
          Positioned(top: 35, left: 80, child: _buildCloud(90)),

          // Countdown
          if (_estimationStarted && !_showLightning && _countdown > 0)
            Center(
              child: Text(
                '$_countdown',
                style: const TextStyle(
                  color: Colors.yellow,
                  fontSize: 80,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

          // Lightning
          if (_showLightning || (_estimationStarted && _countdown == 0))
            Positioned(
              top: 50,
              left: 0,
              right: 0,
              child: Icon(
                Icons.bolt_rounded,
                size: 60,
                color: _showLightning
                    ? Colors.yellow
                    : Colors.yellow.withValues(alpha: 0.3),
              ),
            ),

          // Timer display
          if (_waitingForHand || _estimationDone)
            Positioned(
              bottom: 60,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_elapsedSeconds.toStringAsFixed(1)} s',
                    style: TextStyle(
                      color: _estimationDone
                          ? const Color(0xFF6BCF6B)
                          : Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
            ),

          // Person
          Positioned(
            bottom: 20,
            right: 40,
            child: Column(
              children: [
                Icon(Icons.person_rounded,
                    color: Colors.white.withValues(alpha: 0.7), size: 32),
                Text(l10n.tr('you'),
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDoriExplanation(String text, LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(
            key: _avatarKey,
            size: 48,
            mood: _currentMood,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Dóri:',
                  style: TextStyle(
                    color: Color(0xFF4ECDC4),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEstimationButtons(LocalizationService l10n) {
    if (!_estimationStarted) {
      return ElevatedButton.icon(
        onPressed: _startCountdown,
        icon: const Icon(Icons.bolt_rounded),
        label: Text(l10n.tr('start_countdown')),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.yellow,
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        ),
      );
    } else if (_waitingForHand) {
      return OutlinedButton.icon(
        onPressed: _simulateHandPlacement,
        icon: const Icon(Icons.pan_tool_rounded),
        label: Text(l10n.tr('hand_placed_test')),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white70,
          side: const BorderSide(color: Colors.white30),
        ),
      );
    } else if (_estimationDone) {
      return ElevatedButton.icon(
        onPressed: _nextExerciseStep,
        icon: const Icon(Icons.arrow_forward_rounded),
        label: Text(l10n.tr('next')),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF6BCF6B),
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  // === EXERCISE STEP 1: UNIT CONVERSION ===
  Widget _buildUnitConversionStep(LocalizationService l10n) {
    return Column(
      children: [
        _buildExerciseInfoBox(
          icon: Icons.cloud_rounded,
          title: l10n.tr('storm_distance'),
          value: '$_gewitterEntfernungKm km',
          color: const Color(0xFF4ECDC4),
        ),
        const SizedBox(height: 16),
        _buildDoriExplanation(
          l10n.tr('unit_conversion_instruction'),
          l10n,
        ),
        const SizedBox(height: 20),
        _buildInputCard(
          question: '$_gewitterEntfernungKm km = ? m',
          suffix: 'm',
          onCheck: _checkUnitConversion,
          l10n: l10n,
        ),
      ],
    );
  }

  // === EXERCISE STEP 2: FORMULA UNDERSTANDING ===
  Widget _buildFormulaUnderstandingStep(LocalizationService l10n) {
    return Column(
      children: [
        _buildFormulaInfo(l10n),
        const SizedBox(height: 16),
        _buildDoriExplanation(
          l10n.tr('formula_understanding_question'),
          l10n,
        ),
        const SizedBox(height: 20),
        _buildMultipleChoiceCard(l10n),
      ],
    );
  }

  Widget _buildMultipleChoiceCard(LocalizationService l10n) {
    final options = [
      l10n.tr('formula_option_a'),
      l10n.tr('formula_option_b'),
      l10n.tr('formula_option_c'),
      l10n.tr('formula_option_d'),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          ...List.generate(options.length, (index) {
            final isSelected = _selectedFormulaIndex == index;

            Color borderColor = Colors.white.withValues(alpha: 0.2);
            Color bgColor = Colors.transparent;

            if (isSelected && _isCorrect != null) {
              if (_isCorrect!) {
                borderColor = const Color(0xFF6BCF6B);
                bgColor = const Color(0xFF6BCF6B).withValues(alpha: 0.2);
              } else {
                borderColor = Colors.red;
                bgColor = Colors.red.withValues(alpha: 0.2);
              }
            } else if (isSelected) {
              borderColor = const Color(0xFF4ECDC4);
              bgColor = const Color(0xFF4ECDC4).withValues(alpha: 0.1);
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                onTap: _isCorrect == true
                    ? null
                    : () => _checkFormulaUnderstanding(index),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: borderColor, width: isSelected ? 2 : 1),
                  ),
                  child: Text(
                    options[index],
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            );
          }),
          if (_feedbackMessage != null) _buildFeedbackMessage(l10n),
          if (_isCorrect == true)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: _buildNextButton(l10n),
            ),
        ],
      ),
    );
  }

  // === EXERCISE STEP 3: TIME FORMULA ===
  Widget _buildTimeFormulaStep(LocalizationService l10n) {
    return Column(
      children: [
        _buildSpeedOfSoundInfo(l10n),
        const SizedBox(height: 12),
        _buildFormulaInfo(l10n),
        const SizedBox(height: 16),
        _buildDoriExplanationWithHelp(
          l10n.tr('time_formula_instruction'),
          l10n,
        ),
        const SizedBox(height: 16),
        if (_showHelp) _buildTimeFormulaHelp(l10n),
        const SizedBox(height: 16),
        _buildFormulaInputCard(
          startFormula: 'v = s / t',
          question: 't = ?',
          onCheck: _checkTimeFormula,
          l10n: l10n,
        ),
      ],
    );
  }

  Widget _buildDoriExplanationWithHelp(String text, LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(
            size: 48,
            mood: _currentMood,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Dóri:',
                      style: TextStyle(
                        color: Color(0xFF4ECDC4),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: _toggleHelp,
                      icon: Icon(
                        Icons.help_outline_rounded,
                        color: _showHelp
                            ? const Color(0xFF4ECDC4)
                            : Colors.white54,
                      ),
                      tooltip: l10n.tr('show_help'),
                    ),
                  ],
                ),
                Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeFormulaHelp(LocalizationService l10n) {
    final helpSteps = [
      {
        'title': l10n.tr('step_1_multiply'),
        'content': l10n.tr('step_1_content'),
      },
      {
        'title': l10n.tr('step_2_solve'),
        'content': l10n.tr('step_2_content'),
      },
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF4ECDC4).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: const Color(0xFF4ECDC4).withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb_rounded,
                  color: Color(0xFF4ECDC4), size: 20),
              const SizedBox(width: 8),
              Text(
                l10n.tr('rearrangement_help'),
                style: const TextStyle(
                  color: Color(0xFF4ECDC4),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_helpStep < helpSteps.length) ...[
            Text(
              helpSteps[_helpStep]['title']!,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              helpSteps[_helpStep]['content']!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 14,
                fontFamily: 'monospace',
              ),
            ),
            if (_helpStep < helpSteps.length - 1)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextButton(
                  onPressed: _nextHelpStep,
                  child: Text(l10n.tr('next_step')),
                ),
              ),
          ],
        ],
      ),
    );
  }

  // === EXERCISE STEP 4: TIME CALCULATION ===
  Widget _buildTimeCalculationStep(LocalizationService l10n) {
    return Column(
      children: [
        _buildExerciseInfoBox(
          icon: Icons.straighten_rounded,
          title: l10n.tr('distance_label'),
          value: 's = $_gewitterEntfernungM m',
          color: const Color(0xFF4ECDC4),
        ),
        const SizedBox(height: 12),
        _buildExerciseInfoBox(
          icon: Icons.speed_rounded,
          title: l10n.tr('speed_of_sound_label'),
          value: 'v = 340 m/s',
          color: const Color(0xFF4ECDC4),
        ),
        const SizedBox(height: 16),
        _buildDoriExplanation(
          l10n.tr('time_calculation_instruction'),
          l10n,
        ),
        const SizedBox(height: 20),
        _buildCalculationCard(
          formula: 't = s / v',
          hint: l10n.tr('insert_values'),
          suffix: 's',
          onCheck: _checkTimeCalculation,
          l10n: l10n,
        ),
      ],
    );
  }

  // === EXERCISE STEP 5: DISTANCE FORMULA ===
  Widget _buildDistanceFormulaStep(LocalizationService l10n) {
    return Column(
      children: [
        _buildFormulaInfo(l10n),
        const SizedBox(height: 16),
        _buildDoriExplanationWithHelp(
          l10n.tr('distance_formula_instruction'),
          l10n,
        ),
        const SizedBox(height: 16),
        if (_showHelp) _buildDistanceFormulaHelp(l10n),
        const SizedBox(height: 16),
        _buildFormulaInputCard(
          startFormula: 'v = s / t',
          question: 's = ?',
          onCheck: _checkDistanceFormula,
          l10n: l10n,
        ),
      ],
    );
  }

  Widget _buildDistanceFormulaHelp(LocalizationService l10n) {
    final helpSteps = [
      {
        'title': l10n.tr('distance_help_step_1_title'),
        'content': l10n.tr('distance_help_step_1_content'),
      },
      {
        'title': l10n.tr('distance_help_step_2_title'),
        'content': l10n.tr('distance_help_step_2_content'),
      },
      {
        'title': l10n.tr('distance_help_step_3_title'),
        'content': l10n.tr('distance_help_step_3_content'),
      },
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF4ECDC4).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: const Color(0xFF4ECDC4).withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb_rounded,
                  color: Color(0xFF4ECDC4), size: 20),
              const SizedBox(width: 8),
              Text(
                l10n.tr('rearrangement_help'),
                style: const TextStyle(
                  color: Color(0xFF4ECDC4),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_helpStep < helpSteps.length) ...[
            Text(
              helpSteps[_helpStep]['title']!,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              helpSteps[_helpStep]['content']!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 14,
                fontFamily: 'monospace',
              ),
            ),
            if (_helpStep < helpSteps.length - 1)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextButton(
                  onPressed: _nextHelpStep,
                  child: Text(l10n.tr('next_step')),
                ),
              ),
          ],
        ],
      ),
    );
  }

  // === EXERCISE STEP 6: DISTANCE CALCULATION ===
  Widget _buildDistanceCalculationStep(LocalizationService l10n) {
    return Column(
      children: [
        _buildExerciseInfoBox(
          icon: Icons.timer_rounded,
          title: l10n.tr('time_label'),
          value: 't = 6 s',
          color: const Color(0xFF4ECDC4),
        ),
        const SizedBox(height: 12),
        _buildExerciseInfoBox(
          icon: Icons.speed_rounded,
          title: l10n.tr('speed_of_sound_label'),
          value: 'v = 340 m/s',
          color: const Color(0xFF4ECDC4),
        ),
        const SizedBox(height: 16),
        _buildDoriExplanation(
          l10n.tr('distance_calculation_situation'),
          l10n,
        ),
        const SizedBox(height: 20),
        _buildCalculationCard(
          formula: 's = v · t',
          hint: l10n.tr('insert_values'),
          suffix: 'm',
          onCheck: _checkDistanceCalculation,
          l10n: l10n,
        ),
      ],
    );
  }

  // === EXERCISE STEP 7: COMPARISON ===
  Widget _buildComparisonStep(LocalizationService l10n) {
    return Column(
      children: [
        _buildDoriExplanation(
          l10n.tr('comparison_instruction'),
          l10n,
        ),
        const SizedBox(height: 16),

        // Comparison boxes
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l10n.tr('your_estimate'),
                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
              Text(
                '${_userEstimation?.toStringAsFixed(1) ?? "?"} s',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF6BCF6B).withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l10n.tr('calculated_time'),
                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
              Text(
                '${_korrekteZeit.toStringAsFixed(2)} s',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Text(
                l10n.tr('calculate_difference'),
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
              const SizedBox(height: 8),
              const Text(
                'Δt = |t₁ - t₂|',
                style: TextStyle(
                  color: Color(0xFF4ECDC4),
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        _buildInputCard(
          question: 'Δt = ',
          suffix: 's',
          onCheck: _checkDeltaT,
          l10n: l10n,
        ),

        if (_isCorrect == true)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: ElevatedButton.icon(
              onPressed: _completeExercise,
              icon: const Icon(Icons.check_rounded),
              label: Text(l10n.tr('complete_exercise')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6BCF6B),
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
            ),
          ),
      ],
    );
  }

  // === SHARED INPUT WIDGETS ===
  Widget _buildInputCard({
    required String question,
    required String suffix,
    required VoidCallback onCheck,
    required LocalizationService l10n,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isCorrect == null
              ? Colors.white.withValues(alpha: 0.1)
              : _isCorrect!
                  ? const Color(0xFF6BCF6B)
                  : Colors.red,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                question,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
              SizedBox(
                width: 100,
                child: TextField(
                  controller: _inputController,
                  enabled: _isCorrect != true,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace',
                  ),
                  decoration: InputDecoration(
                    hintText: '?',
                    hintStyle:
                        TextStyle(color: Colors.white.withValues(alpha: 0.3)),
                    border: const UnderlineInputBorder(),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.3)),
                    ),
                    focusedBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFF4ECDC4)),
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onSubmitted: (_) => onCheck(),
                ),
              ),
              Text(
                ' $suffix',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_feedbackMessage != null) ...[
            _buildFeedbackMessage(l10n),
            const SizedBox(height: 16),
          ],
          if (_isCorrect != true)
            ElevatedButton.icon(
              onPressed: onCheck,
              icon: const Icon(Icons.check_rounded),
              label: Text(l10n.tr('check')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4ECDC4),
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              ),
            ),
          if (_isCorrect == true) _buildNextButton(l10n),
        ],
      ),
    );
  }

  Widget _buildFormulaInputCard({
    required String startFormula,
    required String question,
    required VoidCallback onCheck,
    required LocalizationService l10n,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isCorrect == null
              ? Colors.white.withValues(alpha: 0.1)
              : _isCorrect!
                  ? const Color(0xFF6BCF6B)
                  : Colors.red,
        ),
      ),
      child: Column(
        children: [
          Text(
            '${l10n.tr('starting_formula')}: $startFormula',
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7), fontSize: 14),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${question.split('=')[0]}= ',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _inputController,
                  enabled: _isCorrect != true,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace',
                  ),
                  decoration: InputDecoration(
                    hintText: '?',
                    hintStyle:
                        TextStyle(color: Colors.white.withValues(alpha: 0.3)),
                    border: const UnderlineInputBorder(),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.3)),
                    ),
                    focusedBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFF4ECDC4)),
                    ),
                    isDense: true,
                  ),
                  keyboardType: TextInputType.text,
                  textAlign: TextAlign.center,
                  onSubmitted: (_) => onCheck(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_feedbackMessage != null) ...[
            _buildFeedbackMessage(l10n),
            const SizedBox(height: 16),
          ],
          if (_isCorrect != true)
            ElevatedButton.icon(
              onPressed: onCheck,
              icon: const Icon(Icons.check_rounded),
              label: Text(l10n.tr('check')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4ECDC4),
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              ),
            ),
          if (_isCorrect == true) _buildNextButton(l10n),
        ],
      ),
    );
  }

  Widget _buildCalculationCard({
    required String formula,
    required String hint,
    required String suffix,
    required VoidCallback onCheck,
    required LocalizationService l10n,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isCorrect == null
              ? Colors.white.withValues(alpha: 0.1)
              : _isCorrect!
                  ? const Color(0xFF6BCF6B)
                  : Colors.red,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF6BCF6B).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              formula,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            hint,
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6), fontSize: 13),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${formula.split('=')[0].trim()} = ',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
              SizedBox(
                width: 100,
                child: TextField(
                  controller: _inputController,
                  enabled: _isCorrect != true,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace',
                  ),
                  decoration: InputDecoration(
                    hintText: '?',
                    hintStyle:
                        TextStyle(color: Colors.white.withValues(alpha: 0.3)),
                    border: const UnderlineInputBorder(),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.3)),
                    ),
                    focusedBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFF4ECDC4)),
                    ),
                    isDense: true,
                  ),
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onSubmitted: (_) => onCheck(),
                ),
              ),
              Text(
                ' $suffix',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_feedbackMessage != null) ...[
            _buildFeedbackMessage(l10n),
            const SizedBox(height: 16),
          ],
          if (_isCorrect != true)
            ElevatedButton.icon(
              onPressed: onCheck,
              icon: const Icon(Icons.check_rounded),
              label: Text(l10n.tr('check')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4ECDC4),
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              ),
            ),
          if (_isCorrect == true) _buildNextButton(l10n),
        ],
      ),
    );
  }

  Widget _buildFeedbackMessage(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _isCorrect == true
            ? const Color(0xFF6BCF6B).withValues(alpha: 0.15)
            : Colors.red.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _isCorrect == true
              ? const Color(0xFF6BCF6B).withValues(alpha: 0.3)
              : Colors.red.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            _isCorrect == true
                ? Icons.check_circle_rounded
                : Icons.info_rounded,
            color: _isCorrect == true ? const Color(0xFF6BCF6B) : Colors.orange,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _feedbackMessage!,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNextButton(LocalizationService l10n) {
    return ElevatedButton.icon(
      onPressed: _nextExerciseStep,
      icon: const Icon(Icons.arrow_forward_rounded),
      label: Text(l10n.tr('next')),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF6BCF6B),
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
      ),
    );
  }

  // === COMPLETION VIEW ===
  Widget _buildCompletionView(LocalizationService l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF6BCF6B).withValues(alpha: 0.2),
              const Color(0xFF4ECDC4).withValues(alpha: 0.1),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: const Color(0xFF6BCF6B).withValues(alpha: 0.3),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.emoji_events_rounded,
              size: 80,
              color: Color(0xFFFFD700),
            ),
            const SizedBox(height: 24),
            Text(
              l10n.tr('speed_exercise_complete_title'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tr('speed_exercise_complete_message'),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),

            // Merksatz
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    l10n.tr('memory_tip'),
                    style: const TextStyle(
                      color: Color(0xFF4ECDC4),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.tr('memory_tip_content'),
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'v = s / t',
                    style: TextStyle(
                      color: Color(0xFF6BCF6B),
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _restartExercise,
                  icon: const Icon(Icons.replay_rounded),
                  label: Text(l10n.tr('try_again_btn')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white30),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                  ),
                ),
                const SizedBox(width: 16),
                ElevatedButton.icon(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: Text(l10n.tr('finished_btn')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6BCF6B),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
