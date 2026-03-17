// lib/pages/learn/exercises/sound_propagation_exercise_page.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';
import 'dart:math' as math;
import '../../../ble/ble_controller.dart';
import '../../../utils/haptics.dart';
import '../../../services/audio_service.dart';
import '../../../services/tone_range_service.dart';
import '../../../services/learning_progress_service.dart';
import '../../../services/localization_service.dart';
import '../../../widgets/app_avatar.dart';
import '../../../theme/app_theme.dart';

/// Exercise page teaching longitudinal and transverse waves
/// with interactive animations and STEAMflow BLE integration
///
/// URL structure:
/// - /learn/intermediate/sound-propagation - starts at intro (step 1)
/// - /learn/intermediate/sound-propagation/1 to /6 - lesson steps (1-indexed)
/// - /learn/intermediate/sound-propagation/exercise - exercise mode
class SchallausbreitungExercisePage extends StatefulWidget {
  final VoidCallback onBack;
  final BleController bleController;
  final bool isVisible;

  /// Initial slide to show. Can be:
  /// - "1" to "6" for lesson steps (1-indexed for URL friendliness)
  /// - "exercise" for the exercise mode
  final String? initialSlide;

  const SchallausbreitungExercisePage({
    super.key,
    required this.onBack,
    required this.bleController,
    this.isVisible = true,
    this.initialSlide,
  });

  @override
  State<SchallausbreitungExercisePage> createState() =>
      _SchallausbreitungExercisePageState();
}

class _SchallausbreitungExercisePageState
    extends State<SchallausbreitungExercisePage> with TickerProviderStateMixin {
  // Lesson state - similar to harmonics exercise
  int _currentStep = 0;
  int _currentTextPart = 0;
  bool _showExercise = false;
  bool _exerciseCompleted = false;

  // Matching exercise state
  // Phase: 0 = observation (animation), 1 = matching exercise, 2 = completed with Merksatz
  int _exercisePhase = 0;
  
  // Observation-based statements - user must have watched animation to know the answer
  // correctCategory: 0 = Tonhöhe (Frequenz), 1 = Lautstärke (Amplitude)
  // Statements describe WHAT HAPPENS, user must match to WHAT CAUSES IT
  final List<_MatchingStatement> _statements = [
    // Mixed order - observations that require watching the animation
    _MatchingStatement('Die Teilchen bewegen sich weiter von ihrer Ruheposition weg.', 1),
    _MatchingStatement('Die Teilchen schwingen schneller hin und her.', 0),
    _MatchingStatement('Die Verdichtungen folgen schneller aufeinander.', 0),
    _MatchingStatement('Die Auslenkung der Teilchen wird größer.', 1),
    _MatchingStatement('Die Wellenlänge wird kürzer.', 0),
    _MatchingStatement('Die Teilchen schlagen weiter aus, ohne schneller zu werden.', 1),
    _MatchingStatement('Die Schwingungsgeschwindigkeit der Teilchen erhöht sich.', 0),
    _MatchingStatement('Der Unterschied zwischen Verdichtung und Verdünnung wird stärker.', 1),
  ];
  
  // Track where each statement was placed: null = not placed, 0 = Tonhöhe, 1 = Lautstärke
  late List<int?> _statementPlacements;
  
  // Track which statements were checked and their correctness
  bool _hasChecked = false;
  late List<bool?> _statementCorrectness; // null = not checked, true = correct, false = incorrect

  // Avatar key for Dóri
  final GlobalKey<AppAvatarState> _avatarKey = GlobalKey();
  AvatarMood _currentMood = AvatarMood.happy;

  // Animation controllers
  late AnimationController _waveController;
  late AnimationController _springController;
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  StreamSubscription<BleReading>? _bleSubscription;

  // For the interactive exercise - PhET style particle simulation
  double _currentFrequency = 0.0;
  bool _isPlayingTone = false;
  final List<_WaveRipple> _ripples = [];
  DateTime? _lastRippleTime;

  // Wave propagation tracking - continuous animation (no resetting)

  // Track cumulative animation time for continuous physics
  double _totalAnimationTime =
      0.0; // Cumulative time across all animation cycles
  double _lastAnimationValue = 0.0; // To track animation wraparound

  // Track when the speaker state last changed (for propagation delay)
  double _speakerChangeTime =
      0.0; // When speaker started/stopped/changed frequency

  // Track the previous frequency for wave transitions
  double _previousFrequency = 0.0; // The frequency before the current change

  // Track wave event history for smooth transitions between tones
  // Each event stores: (startTime, frequency, amplitude, isPlaying)
  final List<_WaveEvent> _waveEvents = [];

  // Track which side is currently playing (only one at a time)
  // null = none, true = left, false = right
  bool? _activeSide;
  String? _activeLeftTone; // Currently detected left tone (for visual)
  String? _activeRightTone; // Currently detected right tone (for visual)
  String? _playingTone; // The one tone currently being played
  DateTime? _leftToneTime; // When left tone was detected
  DateTime? _rightToneTime; // When right tone was detected

  // Manual tone selection (when STEAMflow not connected)
  String? _manualSelectedTone; // Tone selected by clicking (null = none)
  bool? _manualSelectedSide; // true = left, false = right

  // Audio engine for playing simple sine waves
  dynamic _audioEngine;

  // Interactive settings
  double _amplitude = 0.7; // 0.0 to 1.0 - affects both visual and audio

  // Lesson steps for Dori Avatar explanations - like harmonics exercise
  List<_LessonStep> get _lessonSteps {
    final l10n = LocalizationService.instance;
    return [
      // Step 0: Introduction
      _LessonStep(
        textParts: [
          l10n.tr('sound_prop_intro_1'),
          l10n.tr('sound_prop_intro_2'),
        ],
        mood: AvatarMood.curious,
        showAnimation: false,
        animationType: null,
      ),
      // Step 1: Longitudinal waves comparison
      _LessonStep(
        textParts: [
          l10n.tr('sound_prop_longitudinal_1'),
          l10n.tr('sound_prop_longitudinal_2'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _WaveAnimationType.comparison,
      ),
      // Step 2: Spring analogy
      _LessonStep(
        textParts: [
          l10n.tr('sound_prop_spring_1'),
          l10n.tr('sound_prop_spring_2'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _WaveAnimationType.spring,
      ),
      // Step 3: Transverse waves
      _LessonStep(
        textParts: [
          l10n.tr('sound_prop_transverse_1'),
          l10n.tr('sound_prop_transverse_2'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _WaveAnimationType.transverse,
      ),
      // Step 4: String to Air
      _LessonStep(
        textParts: [
          l10n.tr('sound_prop_string_1'),
          l10n.tr('sound_prop_string_2'),
        ],
        mood: AvatarMood.excited,
        showAnimation: true,
        animationType: _WaveAnimationType.stringToAir,
      ),
      // Step 5: Particles don't travel
      _LessonStep(
        textParts: [
          l10n.tr('sound_prop_particles_1'),
          l10n.tr('sound_prop_particles_2'),
        ],
        mood: AvatarMood.proud,
        showAnimation: true,
        animationType: _WaveAnimationType.particleMotion,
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

  // Use global tone configuration - no local duplication
  // ToneConfig is imported from utils/tone_config.dart

  @override
  void initState() {
    super.initState();

    // Initialize matching exercise state
    _statementPlacements = List.filled(_statements.length, null);
    _statementCorrectness = List.filled(_statements.length, null);

    // Parse initial slide from URL
    _parseInitialSlide();

    // Single wave controller for synchronized animations - continuous, never resets
    _waveController = AnimationController(
      vsync: this,
      duration:
          const Duration(milliseconds: 3000), // Slower for smoother animation
    )..repeat();

    // Spring controller - slower for clarity
    _springController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )..repeat();

    // Fade and slide animations for lesson transitions
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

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

    _fadeController.forward();
    _slideController.forward();

    _initAudioEngine();
    _setupBleListener();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _avatarKey.currentState?.startWaving();
      _triggerDoriSpeech();
    });
  }

  void _triggerDoriSpeech() {
    if (_currentStep < _lessonSteps.length) {
      final step = _lessonSteps[_currentStep];
      setState(() => _currentMood = step.mood);
      _avatarKey.currentState?.startSpeaking(_currentText);
    }
  }

  /// Parse the initial slide from URL parameter
  void _parseInitialSlide() {
    final slide = widget.initialSlide;
    if (slide == null || slide.isEmpty) {
      return; // Start at intro
    }

    if (slide == 'exercise') {
      _showExercise = true;
      return;
    }

    // Try to parse as step number (1-indexed)
    final stepNum = int.tryParse(slide);
    if (stepNum != null && stepNum >= 1 && stepNum <= _lessonSteps.length) {
      _currentStep = stepNum - 1; // Convert to 0-indexed
    }
  }

  /// Update URL to reflect current lesson step
  void _updateUrlForStep() {
    final stepNum = _currentStep + 1; // Convert to 1-indexed
    context.go('/learn/intermediate/sound-propagation/$stepNum');
  }

  /// Update URL for exercise mode
  void _updateUrlForExercise() {
    context.go('/learn/intermediate/sound-propagation/exercise');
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
        _updateUrlForStep();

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
        _updateUrlForStep();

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

  void _initAudioEngine() {
    // Use unified audio engine for simple sine wave playback
    _audioEngine = AudioService.instance;
  }

  String? _previousTone;

  void _setupBleListener() {
    // BLE listener for updating the wave animation based on current tone
    // Only ONE frequency plays at a time - latest one wins
    _bleSubscription = widget.bleController.readings.listen((reading) {
      if (!_showExercise || _exerciseCompleted) return;

      final now = DateTime.now();

      // Track tones from both sides separately
      String? leftTone;
      String? rightTone;
      double? leftFreq;
      double? rightFreq;

      // Check left sensor
      if (reading.leftCm != null) {
        final result = _mapDistanceToTone(reading.leftCm!, isLeft: true);
        if (result != null) {
          leftTone = result.tone;
          leftFreq = result.frequency;
          // Update timestamp if this is a new tone
          if (leftTone != _activeLeftTone) {
            _leftToneTime = now;
          }
        }
      }

      // Check right sensor
      if (reading.rightCm != null) {
        final result = _mapDistanceToTone(reading.rightCm!, isLeft: false);
        if (result != null) {
          rightTone = result.tone;
          rightFreq = result.frequency;
          // Update timestamp if this is a new tone
          if (rightTone != _activeRightTone) {
            _rightToneTime = now;
          }
        }
      }

      // Update detected tones for visual display
      _activeLeftTone = leftTone;
      _activeRightTone = rightTone;

      // Determine which tone to play - ONLY ONE at a time
      // Latest one wins (most recently changed side gets priority)
      String? toneToPlay;
      double? freqToPlay;
      bool? newActiveSide;

      if (leftTone != null && rightTone != null) {
        // Both sides active - latest one wins
        if (_leftToneTime != null && _rightToneTime != null) {
          if (_leftToneTime!.isAfter(_rightToneTime!)) {
            toneToPlay = leftTone;
            freqToPlay = leftFreq;
            newActiveSide = true; // left
          } else {
            toneToPlay = rightTone;
            freqToPlay = rightFreq;
            newActiveSide = false; // right
          }
        } else if (_leftToneTime != null) {
          toneToPlay = leftTone;
          freqToPlay = leftFreq;
          newActiveSide = true;
        } else {
          toneToPlay = rightTone;
          freqToPlay = rightFreq;
          newActiveSide = false;
        }
      } else if (leftTone != null) {
        toneToPlay = leftTone;
        freqToPlay = leftFreq;
        newActiveSide = true;
      } else if (rightTone != null) {
        toneToPlay = rightTone;
        freqToPlay = rightFreq;
        newActiveSide = false;
      }

      // Handle audio playback
      if (toneToPlay != null && freqToPlay != null) {
        // Play or switch tone
        if (toneToPlay != _playingTone) {
          // Release previous tone if any
          if (_playingTone != null) {
            _audioEngine?.releaseTone(_playingTone!);
          }
          // Play new tone with simple sine wave mode
          _audioEngine?.playTone(toneToPlay,
              volume: _amplitude, useSimpleMode: true);
          _playingTone = toneToPlay;

          // Store previous frequency before changing (for wave continuation)
          _previousFrequency = _currentFrequency;

          // Add wave event for smooth transition (old wave continues, new one starts)
          _waveEvents.add(_WaveEvent(
            startTime: _totalAnimationTime,
            frequency: freqToPlay,
            amplitude: _amplitude,
            isStart: true,
          ));
          // Clean up old events that have propagated out of view
          _waveEvents
              .removeWhere((e) => _totalAnimationTime - e.startTime > 15.0);

          // Mark that speaker state changed (for propagation)
          _speakerChangeTime = _totalAnimationTime;
        }

        // Add ripples for visual effect
        if (_lastRippleTime == null ||
            now.difference(_lastRippleTime!).inMilliseconds > 100) {
          _addRipple(freqToPlay);
          _lastRippleTime = now;
        }

        // Track side and update state
        _activeSide = newActiveSide;

        setState(() {
          _currentFrequency = freqToPlay!;
          _isPlayingTone = true;
        });
        _previousTone = toneToPlay;
      } else {
        // No tone - start stop propagation
        if (_playingTone != null) {
          _audioEngine?.releaseTone(_playingTone!);

          // Add wave event for the stop (wave continues propagating)
          _waveEvents.add(_WaveEvent(
            startTime: _totalAnimationTime,
            frequency: _currentFrequency,
            amplitude: _amplitude,
            isStart: false,
          ));
          // Clean up old events
          _waveEvents
              .removeWhere((e) => _totalAnimationTime - e.startTime > 15.0);

          _playingTone = null;

          // Store the frequency that was playing (for wave continuation during stop)
          _previousFrequency = _currentFrequency;

          // Mark that speaker stopped (for propagation)
          _speakerChangeTime = _totalAnimationTime;
        }

        _activeSide = null;
        _leftToneTime = null;
        _rightToneTime = null;

        setState(() {
          _isPlayingTone = false;
          // Wave keeps going but stop propagates through particles
        });
        _previousTone = null;
      }
    });
  }

  /// Handle manual tone selection when STEAMflow is not connected
  void _handleManualToneSelect(String tone, bool isLeft) async {
    final isConnected = widget.bleController.status == AppBleStatus.connected;
    if (isConnected) return; // Don't allow manual selection when connected

    // Check if clicking the same tone that's already selected -> deselect
    if (_manualSelectedTone == tone && _manualSelectedSide == isLeft) {
      // Deselect - stop playing
      if (_playingTone != null) {
        await _audioEngine?.releaseTone(_playingTone!);

        // Add wave event for stop
        _waveEvents.add(_WaveEvent(
          startTime: _totalAnimationTime,
          frequency: _currentFrequency,
          amplitude: _amplitude,
          isStart: false,
        ));
        _waveEvents
            .removeWhere((e) => _totalAnimationTime - e.startTime > 15.0);

        _playingTone = null;
      }

      setState(() {
        _manualSelectedTone = null;
        _manualSelectedSide = null;

        // Store previous frequency for wave continuation
        _previousFrequency = _currentFrequency;
        _speakerChangeTime = _totalAnimationTime;

        _isPlayingTone = false;
      });
    } else {
      // Select new tone
      // First release any previous tone
      if (_playingTone != null) {
        await _audioEngine?.releaseTone(_playingTone!);
      }

      // Find the frequency for this tone
      final ranges = isLeft ? _rangesLeft : _rangesRight;
      double? freq;
      for (final r in ranges) {
        if (r.tone == tone) {
          freq = r.frequency;
          break;
        }
      }

      if (freq != null) {
        // Play the new tone with simple sine wave mode
        await _audioEngine?.playTone(tone,
            volume: _amplitude, useSimpleMode: true);

        // Add wave event for the new tone
        _waveEvents.add(_WaveEvent(
          startTime: _totalAnimationTime,
          frequency: freq,
          amplitude: _amplitude,
          isStart: true,
        ));
        _waveEvents
            .removeWhere((e) => _totalAnimationTime - e.startTime > 15.0);

        setState(() {
          // Store previous frequency before changing
          _previousFrequency = _currentFrequency;

          _playingTone = tone;
          _manualSelectedTone = tone;
          _manualSelectedSide = isLeft;
          _currentFrequency = freq!;
          _isPlayingTone = true;
          _activeSide = isLeft;

          // Mark speaker change time for wave propagation
          _speakerChangeTime = _totalAnimationTime;
        });

        // Add haptic feedback
        AppHaptics.light();
      }
    }
  }

  // Tone mapping - uses ToneRangeService for configurable ranges
  // BUT maps to ONE OCTAVE HIGHER tones for this exercise (educational purposes)
  // Left side: H4 to C4 (octave 4), Right side: C5 to H5 (octave 5)

  // Map from standard tones (C3-H4) to one-octave-higher tones with frequencies
  static const Map<String, _ToneInfo> _toneToHigherOctave = {
    // Left side: C3-H3 -> C4-H4
    'C3': _ToneInfo('C4', 261.63),
    'D3': _ToneInfo('D4', 293.66),
    'E3': _ToneInfo('E4', 329.63),
    'F3': _ToneInfo('F4', 349.23),
    'G3': _ToneInfo('G4', 392.00),
    'A3': _ToneInfo('A4', 440.00),
    'H3': _ToneInfo('H4', 493.88),
    // Right side: C4-H4 -> C5-H5
    'C4': _ToneInfo('C5', 523.25),
    'D4': _ToneInfo('D5', 587.33),
    'E4': _ToneInfo('E5', 659.25),
    'F4': _ToneInfo('F5', 698.46),
    'G4': _ToneInfo('G5', 783.99),
    'A4': _ToneInfo('A5', 880.00),
    'H4': _ToneInfo('H5', 987.77),
  };

  // Static lists for manual selection UI (keep for compatibility)
  static const List<_RangeTone> _rangesLeft = [
    _RangeTone(min: 3, max: 8.99, tone: 'H4', frequency: 493.88),
    _RangeTone(min: 9, max: 14.99, tone: 'A4', frequency: 440.00),
    _RangeTone(min: 15, max: 20.99, tone: 'G4', frequency: 392.00),
    _RangeTone(min: 21, max: 26.99, tone: 'F4', frequency: 349.23),
    _RangeTone(min: 27, max: 32.99, tone: 'E4', frequency: 329.63),
    _RangeTone(min: 33, max: 38.99, tone: 'D4', frequency: 293.66),
    _RangeTone(min: 39, max: 45, tone: 'C4', frequency: 261.63),
  ];

  static const List<_RangeTone> _rangesRight = [
    _RangeTone(min: 3, max: 8.99, tone: 'C5', frequency: 523.25),
    _RangeTone(min: 9, max: 14.99, tone: 'D5', frequency: 587.33),
    _RangeTone(min: 15, max: 20.99, tone: 'E5', frequency: 659.25),
    _RangeTone(min: 21, max: 26.99, tone: 'F5', frequency: 698.46),
    _RangeTone(min: 27, max: 32.99, tone: 'G5', frequency: 783.99),
    _RangeTone(min: 33, max: 38.99, tone: 'A5', frequency: 880.00),
    _RangeTone(min: 39, max: 45, tone: 'H5', frequency: 987.77),
  ];

  /// Map distance to tone using ToneRangeService, then convert to higher octave
  _ToneResult? _mapDistanceToTone(double cm, {required bool isLeft}) {
    // Use ToneRangeService for distance-to-tone mapping (uses configured widths)
    final baseTone =
        ToneRangeService.instance.mapDistanceToTone(cm, isLeft: isLeft);
    if (baseTone == null) return null;

    // Map to one-octave-higher tone for this exercise
    final higherOctave = _toneToHigherOctave[baseTone];
    if (higherOctave == null) return null;

    return _ToneResult(
        tone: higherOctave.tone, frequency: higherOctave.frequency);
  }

  void _addRipple(double frequency) {
    setState(() {
      _ripples.add(_WaveRipple(
        createdAt: DateTime.now(),
        frequency: frequency,
      ));
      // Remove old ripples
      _ripples.removeWhere(
          (r) => DateTime.now().difference(r.createdAt).inMilliseconds > 3000);
    });
  }

  @override
  void dispose() {
    // Release any playing tone
    if (_previousTone != null) {
      AudioService.instance.releaseTone(_previousTone!);
    }
    _waveController.dispose();
    _springController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _bleSubscription?.cancel();
    super.dispose();
  }

  void _startExercise() {
    AppHaptics.medium();
    final l10n = LocalizationService.instance;

    // Mark exercise as started
    LearningProgressService.instance.startExercise(
      exerciseId: 'sound-propagation',
      levelId: 'mittelstufe',
    );

    setState(() {
      _showExercise = true;
      _currentMood = AvatarMood.encouraging;
    });
    _updateUrlForExercise();
    _avatarKey.currentState?.startSpeaking(
      l10n.tr('sound_prop_exercise_start'),
    );
  }

  void _completeExercise() {
    AppHaptics.success();

    // Save completion to learning progress
    LearningProgressService.instance.completeExercise(
      exerciseId: 'sound-propagation',
      levelId: 'mittelstufe',
    );

    setState(() {
      _exerciseCompleted = true;
      _currentMood = AvatarMood.celebrating;
    });
    _avatarKey.currentState?.startWaving();
  }

  @override
  Widget build(BuildContext context) {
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
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: _showExercise
                    ? (_exerciseCompleted
                        ? _buildCompletionView()
                        : _buildExerciseContent())
                    : _buildLessonView(),
              ),
              if (!_showExercise) _buildBottomNavigation(hasBottomNavbar),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: widget.onBack,
            tooltip: l10n.tr('back'),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tr('schallausbreitung_title'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (!_showExercise)
                  Text(
                    '${_currentStep + 1} / ${_lessonSteps.length}',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withOpacity(0.5),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressDots() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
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
                  ? const Color(0xFF9F6BFF)
                  : isPast
                      ? const Color(0xFF9F6BFF).withOpacity(0.6)
                      : Colors.white.withOpacity(0.25),
              borderRadius: BorderRadius.circular(5),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: const Color(0xFF9F6BFF).withOpacity(0.4),
                        blurRadius: 8,
                        spreadRadius: 1,
                      )
                    ]
                  : null,
            ),
          );
        }),
      ),
    );
  }

  Widget _buildLessonView() {
    final step = _lessonSteps[_currentStep];

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final availableHeight = constraints.maxHeight;
        final hasAnimation = step.showAnimation;

        // Check if we can use side-by-side layout
        final minLeftPanel = 380.0;
        final minRightPanel = hasAnimation ? 420.0 : 0.0;
        final gapAndPadding = hasAnimation ? 100.0 : 48.0;
        final totalMinWidth = minLeftPanel + minRightPanel + gapAndPadding;
        final minHeight = 480.0;

        final canUseSideBySide =
            availableWidth >= totalMinWidth && availableHeight >= minHeight;

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: availableHeight,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: _buildProgressDots(),
                ),
                const SizedBox(height: 16),
                if (canUseSideBySide)
                  SizedBox(
                    height: availableHeight - 80,
                    child: _buildWideScreenLayout(step, constraints),
                  )
                else
                  _buildMobileLayoutContent(step),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildWideScreenLayout(_LessonStep step, BoxConstraints constraints) {
    final hasAnimation = step.showAnimation;
    final availableHeight = constraints.maxHeight;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left side: Speech bubble above avatar
          Flexible(
            flex: hasAnimation ? 4 : 6,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: hasAnimation ? 420 : 500,
                  maxHeight: availableHeight,
                ),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildSpeechBubbleWithTailDown(),
                        const SizedBox(height: 8),
                        AppAvatar(
                          key: _avatarKey,
                          size: 110,
                          mood: _currentMood,
                          showSpeechBubble: false,
                          enableInteractions: true,
                          currentPage: 'Learn - Mittelstufe',
                          currentExercise: 'Schallausbreitung',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hasAnimation) ...[
            const SizedBox(width: 16),
            Container(
              width: 1,
              height: availableHeight * 0.5,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withOpacity(0.0),
                    Colors.white.withOpacity(0.1),
                    Colors.white.withOpacity(0.1),
                    Colors.white.withOpacity(0.0),
                  ],
                  stops: const [0.0, 0.2, 0.8, 1.0],
                ),
              ),
            ),
            const SizedBox(width: 16),
            // Right side: Animation area
            Flexible(
              flex: 5,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 550,
                    maxHeight: availableHeight,
                  ),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: FadeTransition(
                        opacity: _fadeAnimation,
                        child: SlideTransition(
                          position: _slideAnimation,
                          child: _buildAnimationArea(step),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMobileLayoutContent(_LessonStep step) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSpeechBubble(),
              const SizedBox(height: 4),
              AppAvatar(
                key: _avatarKey,
                size: 110,
                mood: _currentMood,
                showSpeechBubble: false,
                enableInteractions: true,
                currentPage: 'Learn - Mittelstufe',
                currentExercise: 'Schallausbreitung',
              ),
              const SizedBox(height: 20),
              if (step.showAnimation)
                FadeTransition(
                  opacity: _fadeAnimation,
                  child: SlideTransition(
                    position: _slideAnimation,
                    child: _buildAnimationArea(step),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpeechBubbleWithTailDown() {
    final step = _lessonSteps[_currentStep];
    final totalParts = step.textParts.length;

    return GestureDetector(
      onTap: _isLastTextPart ? null : _advanceText,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 550),
        switchInCurve: const Cubic(0.0, 0.0, 0.2, 1.0),
        switchOutCurve: const Cubic(0.4, 0.0, 1.0, 1.0),
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: const Interval(0.0, 0.85, curve: Curves.easeOut),
            ),
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, -0.03),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: const Cubic(0.0, 0.0, 0.2, 1.0),
              )),
              child: child,
            ),
          );
        },
        child: Stack(
          key: ValueKey('step_tail_down_$_currentStep'),
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF242424),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppTheme.accentPurple.withOpacity(0.15),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    child: Container(
                      key: ValueKey(
                          'text_tail_down_${_currentStep}_$_currentTextPart'),
                      child: Text(
                        step.textParts[_currentTextPart],
                        style: const TextStyle(
                          fontSize: 16,
                          height: 1.6,
                          color: Colors.white,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                  if (totalParts > 1 && !_isLastTextPart)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF9F6BFF).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_currentTextPart + 1}/$totalParts',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white.withOpacity(0.5),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.touch_app_rounded,
                                  size: 12,
                                  color: Colors.white.withOpacity(0.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              bottom: 0,
              child: CustomPaint(
                size: const Size(20, 14),
                painter: _BubbleTailDownPainter(
                  fillColor: const Color(0xFF242424),
                  borderColor: AppTheme.accentPurple.withOpacity(0.15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeechBubble() {
    final step = _lessonSteps[_currentStep];
    final totalParts = step.textParts.length;

    return GestureDetector(
      onTap: _isLastTextPart ? null : _advanceText,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 550),
        child: Stack(
          key: ValueKey('step_$_currentStep'),
          clipBehavior: Clip.none,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF242424),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppTheme.accentPurple.withOpacity(0.15),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    child: SizedBox(
                      key: ValueKey('text_${_currentStep}_$_currentTextPart'),
                      width: double.infinity,
                      child: Text(
                        _currentText,
                        style: const TextStyle(
                          fontSize: 19,
                          height: 1.6,
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: List.generate(totalParts, (index) {
                          final isActive = index == _currentTextPart;
                          final isPast = index < _currentTextPart;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            margin: const EdgeInsets.only(right: 6),
                            width: isActive ? 22 : 8,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? const Color(0xFF9F6BFF)
                                  : isPast
                                      ? const Color(0xFF9F6BFF).withOpacity(0.5)
                                      : Colors.white.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          );
                        }),
                      ),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 300),
                        opacity: _isLastTextPart ? 0.0 : 1.0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF9F6BFF).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                LocalizationService.instance.tr('tap_to_continue'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF9F6BFF),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.touch_app_rounded,
                                size: 14,
                                color: Color(0xFF9F6BFF),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnimationArea(_LessonStep step) {
    if (step.animationType == null) return const SizedBox.shrink();

    return Container(
      height: 280,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: _buildAnimationWidget(step.animationType!),
      ),
    );
  }

  Widget _buildBottomNavigation(bool hasBottomNavbar) {
    final l10n = LocalizationService.instance;
    final canGoBack = _currentStep > 0 || _currentTextPart > 0;
    final safeAreaBottom = MediaQuery.of(context).padding.bottom;
    final safeBottomPadding = hasBottomNavbar
        ? 90.0 + safeAreaBottom
        : math.max(24.0, safeAreaBottom + 16);

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, safeBottomPadding),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF0A0A0A).withOpacity(0.0),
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
                      side: BorderSide(color: Colors.white.withOpacity(0.25)),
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
                    backgroundColor: const Color(0xFF9F6BFF),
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

  Widget _buildAnimationWidget(_WaveAnimationType type) {
    final l10n = LocalizationService.instance;
    switch (type) {
      case _WaveAnimationType.comparison:
        return _buildComparisonAnimation();
      case _WaveAnimationType.spring:
        return _SpringAnimation(
          controller: _springController,
          compressionLabel: l10n.tr('compression_label'),
          rarefactionLabel: l10n.tr('rarefaction_label'),
          waveSpreadsLabel: l10n.tr('wave_spreads'),
          pressureWaveLabel: l10n.tr('pressure_wave_spring'),
        );
      case _WaveAnimationType.transverse:
        return _TransverseWaveAnimation(
          controller: _waveController,
          oscillationLabel: l10n.tr('transverse_oscillation_label'),
        );
      case _WaveAnimationType.stringToAir:
        return _StringToAirAnimation(
          controller: _waveController,
          stringVibratesLabel: l10n.tr('string_vibrates_label'),
          airPushedLabel: l10n.tr('air_pushed_longitudinal'),
        );
      case _WaveAnimationType.particleMotion:
        return _ParticleMotionAnimation(
          controller: _waveController,
          particleOscillatesLabel: l10n.tr('particle_oscillates_label'),
          energyTravelsLabel: l10n.tr('energy_travels'),
        );
    }
  }

  Widget _buildComparisonAnimation() {
    final l10n = LocalizationService.instance;
    return AnimatedBuilder(
      animation: _waveController,
      builder: (context, child) {
        return CustomPaint(
          painter: _ComparisonPainter(
            _waveController.value,
            longitudinalLabel: l10n.tr('longitudinal_label'),
            transversalLabel: l10n.tr('transversal_label'),
          ),
          size: Size.infinite,
        );
      },
    );
  }

  Widget _buildExerciseContent() {
    final isConnected = widget.bleController.status == AppBleStatus.connected;

    if (_exerciseCompleted) {
      return _buildCompletionView();
    }

    // Phase 0: Observation phase with animation
    if (_exercisePhase == 0) {
      return _buildObservationPhase(isConnected);
    }
    
    // Phase 1: Matching exercise
    if (_exercisePhase == 1) {
      return _buildMatchingExercisePhase();
    }
    
    // Phase 2: Merksatz completion (should go to _exerciseCompleted)
    return _buildCompletionView();
  }

  /// Phase 0: Observation phase - user watches animation and experiments
  Widget _buildObservationPhase(bool isConnected) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 800),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          child: Column(
            children: [
              // Dóri instruction for observation
              _buildObservationInstructionCard(),
              const SizedBox(height: 16),

              // Active tone display
              _buildActiveToneDisplay(),
              const SizedBox(height: 16),

              // Interactive settings panel
              _buildSettingsPanel(),
              const SizedBox(height: 20),

              // Main visualization
              _buildInteractiveWaveVisualization(isConnected),

              const SizedBox(height: 32),

              // Continue to matching exercise button
              FilledButton.icon(
                onPressed: () {
                  setState(() {
                    _exercisePhase = 1;
                  });
                },
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Weiter zur Übung'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF9F6BFF),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Custom tone display for this exercise ONLY
  /// Shows higher octave (C4-H4, C5-H5) with only ONE tone playing at a time
  /// The non-playing side is greyed out
  Widget _buildActiveToneDisplay() {
    // Check connection status for click-to-play feature
    final isConnected = widget.bleController.status == AppBleStatus.connected;

    // Define tone orders for display (higher octave than default TonePlayerWidget)
    const leftTones = ['C4', 'D4', 'E4', 'F4', 'G4', 'A4', 'H4'];
    const rightTones = ['C5', 'D5', 'E5', 'F5', 'G5', 'A5', 'H5'];

    return Column(
      children: [
        // Custom tone grid with greyed-out inactive side
        LayoutBuilder(
          builder: (context, constraints) {
            const int badgeWidth = 44;
            const int badgeHorizontalMargin = 8;
            final perBadge = badgeWidth + badgeHorizontalMargin;
            final leftWidth = leftTones.length * perBadge;
            final rightWidth = rightTones.length * perBadge;
            const int dividerTotal = 2 + 20;
            final requiredWidth = leftWidth + rightWidth + dividerTotal;
            final useSideBySide = constraints.maxWidth >= requiredWidth;

            if (useSideBySide) {
              final l10n = LocalizationService.instance;
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: _buildToneRow(
                      tones: leftTones,
                      activeTone: _activeLeftTone,
                      isPlaying: _activeSide == true, // Left is playing
                      label: l10n.tr('left_side'),
                      accentColor: const Color(0xFF4A90FF),
                      isLeft: true,
                      isConnected: isConnected,
                    ),
                  ),
                  Container(
                    width: 2,
                    height: 140,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withOpacity(0.06),
                          Colors.white.withOpacity(0.18),
                          Colors.white.withOpacity(0.06),
                        ],
                      ),
                    ),
                  ),
                  Flexible(
                    child: _buildToneRow(
                      tones: rightTones,
                      activeTone: _activeRightTone,
                      isPlaying: _activeSide == false, // Right is playing
                      label: l10n.tr('right_side'),
                      accentColor: const Color(0xFF9F6BFF),
                      isLeft: false,
                      isConnected: isConnected,
                    ),
                  ),
                ],
              );
            } else {
              final l10n = LocalizationService.instance;
              return Column(
                children: [
                  _buildToneRow(
                    tones: leftTones,
                    activeTone: _activeLeftTone,
                    isPlaying: _activeSide == true,
                    label: l10n.tr('left_side'),
                    accentColor: const Color(0xFF4A90FF),
                    isLeft: true,
                    isConnected: isConnected,
                  ),
                  const SizedBox(height: 14),
                  _buildToneRow(
                    tones: rightTones,
                    activeTone: _activeRightTone,
                    isPlaying: _activeSide == false,
                    label: l10n.tr('right_side'),
                    accentColor: const Color(0xFF9F6BFF),
                    isLeft: false,
                    isConnected: isConnected,
                  ),
                ],
              );
            }
          },
        ),
        const SizedBox(height: 16),
        // Frequency display
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isPlayingTone
                  ? const Color(0xFF9F6BFF).withOpacity(0.4)
                  : Colors.white.withOpacity(0.1),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.graphic_eq_rounded,
                color: _isPlayingTone
                    ? const Color(0xFF9F6BFF)
                    : Colors.white.withOpacity(0.4),
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                LocalizationService.instance.tr('frequency_label'),
                style: TextStyle(
                  color: Colors.white.withOpacity(0.6),
                  fontSize: 14,
                ),
              ),
              Text(
                _isPlayingTone
                    ? '${_currentFrequency.toStringAsFixed(1)} Hz'
                    : '— Hz',
                style: TextStyle(
                  color: _isPlayingTone
                      ? const Color(0xFF9F6BFF)
                      : Colors.white.withOpacity(0.4),
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Build a row of tone badges for the custom display
  Widget _buildToneRow({
    required List<String> tones,
    required String? activeTone,
    required bool isPlaying,
    required String label,
    required Color accentColor,
    required bool isLeft,
    required bool isConnected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: isPlaying || activeTone == null
                  ? Colors.white.withOpacity(0.7)
                  : Colors.white.withOpacity(0.3), // Grey when not playing
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: tones.map((t) {
              final isActive = t == activeTone;
              final isThisTonePlaying = isActive && isPlaying;
              // Check if this tone is manually selected
              final isManuallySelected =
                  _manualSelectedTone == t && _manualSelectedSide == isLeft;

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildToneBadge(
                    tone: t,
                    isActive: isActive || isManuallySelected,
                    isPlaying: isThisTonePlaying || isManuallySelected,
                    isGreyedOut:
                        !isPlaying && activeTone != null && !isManuallySelected,
                    accentColor: accentColor,
                    isClickable: !isConnected,
                    onTap: () => _handleManualToneSelect(t, isLeft),
                  ),
                  const SizedBox(width: 4),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  /// Build a single tone badge
  Widget _buildToneBadge({
    required String tone,
    required bool isActive,
    required bool isPlaying,
    required bool isGreyedOut,
    required Color accentColor,
    bool isClickable = false,
    VoidCallback? onTap,
  }) {
    Color bg;
    Color border;
    Color text;

    if (isPlaying) {
      // Active and playing - use accent color
      bg = accentColor.withOpacity(0.20);
      border = accentColor;
      text = accentColor;
    } else if (isGreyedOut) {
      // This side is not playing - grey out everything
      bg = Colors.grey.withOpacity(0.08);
      border = Colors.grey.withOpacity(0.2);
      text = Colors.grey.withOpacity(0.4);
    } else if (isActive) {
      // Active but not the playing side
      bg = Colors.white.withOpacity(0.10);
      border = Colors.white.withOpacity(0.35);
      text = Colors.white;
    } else {
      // Inactive
      bg = Colors.white.withOpacity(0.04);
      border = Colors.white.withOpacity(0.10);
      text = Colors.white.withOpacity(0.6);
    }

    final badge = Container(
      width: 44,
      height: 64,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 2),
      ),
      child: Center(
        child: Text(
          tone,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: text,
          ),
        ),
      ),
    );

    // Wrap with GestureDetector if clickable
    if (isClickable && onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: badge,
      );
    }
    return badge;
  }

  /// Settings panel with amplitude (volume) and speed controls
  Widget _buildSettingsPanel() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Amplitude (Volume) slider
          Row(
            children: [
              Icon(
                Icons.volume_up_rounded,
                color: Colors.white.withOpacity(0.7),
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                l10n.tr('amplitude_volume'),
                style: TextStyle(
                  color: Colors.white.withOpacity(0.8),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF9F6BFF).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${(_amplitude * 100).toInt()}%',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF9F6BFF),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: const Color(0xFF9F6BFF),
              inactiveTrackColor: Colors.white.withOpacity(0.1),
              thumbColor: const Color(0xFF9F6BFF),
              overlayColor: const Color(0xFF9F6BFF).withOpacity(0.2),
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            ),
            child: Slider(
              value: _amplitude,
              min: 0.1,
              max: 1.0,
              onChanged: (value) {
                setState(() {
                  _amplitude = value;
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Explanation of how frequency and amplitude affect particle movement
  // ignore: unused_element
  Widget _buildWaveParametersExplanation() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF4A90FF).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.science_rounded,
                  color: Color(0xFF4A90FF),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                l10n.tr('what_affect_freq_amp'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Frequency explanation
          _buildParameterExplanation(
            icon: Icons.speed_rounded,
            iconColor: const Color(0xFF9F6BFF),
            title: l10n.tr('frequency_pitch_title'),
            points: [
              l10n.tr('frequency_pitch_point_1'),
              l10n.tr('frequency_pitch_point_2'),
              l10n.tr('frequency_pitch_point_3'),
              l10n.tr('frequency_pitch_point_4'),
            ],
          ),

          const SizedBox(height: 16),
          Container(
            height: 1,
            color: Colors.white.withOpacity(0.1),
          ),
          const SizedBox(height: 16),

          // Amplitude explanation
          _buildParameterExplanation(
            icon: Icons.height_rounded,
            iconColor: const Color(0xFF4CAF50),
            title: l10n.tr('amplitude_volume_title'),
            points: [
              l10n.tr('amplitude_point_1'),
              l10n.tr('amplitude_point_2'),
              l10n.tr('amplitude_point_3'),
              l10n.tr('amplitude_point_4'),
            ],
          ),

          const SizedBox(height: 16),
          Container(
            height: 1,
            color: Colors.white.withOpacity(0.1),
          ),
          const SizedBox(height: 16),

          // Key insight
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFB74D).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFFFB74D).withOpacity(0.3),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.lightbulb_rounded,
                  color: Color(0xFFFFB74D),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.tr('particles_dont_travel'),
                    style: TextStyle(
                      color: const Color(0xFFFFB74D).withOpacity(0.9),
                      fontSize: 13,
                      height: 1.4,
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

  /// Helper widget for parameter explanation
  Widget _buildParameterExplanation({
    required IconData icon,
    required Color iconColor,
    required String title,
    required List<String> points,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: iconColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...points.map((point) => Padding(
              padding: const EdgeInsets.only(left: 26, bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.6),
                      fontSize: 13,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      point,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.75),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            )),
      ],
    );
  }

  // ignore: unused_element
  Widget _buildExerciseInstructionCard() {
    final isConnected = widget.bleController.status == AppBleStatus.connected;
    final l10n = LocalizationService.instance;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF9F6BFF).withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF9F6BFF).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF9F6BFF).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.pan_tool_rounded,
                  color: Color(0xFF9F6BFF),
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('task'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isConnected
                          ? l10n.tr('task_connected')
                          : l10n.tr('task_not_connected'),
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.8),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Info about different sounds
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF4A90FF).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFF4A90FF).withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isConnected
                      ? Icons.bluetooth_connected_rounded
                      : Icons.touch_app_rounded,
                  color: const Color(0xFF4A90FF),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isConnected
                        ? l10n.tr('steamflow_connected')
                        : l10n.tr('connect_steamflow_hint'),
                    style: TextStyle(
                      color: const Color(0xFF4A90FF).withOpacity(0.9),
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Info about different sounds
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Colors.white.withOpacity(0.1),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.music_note_rounded,
                  color: Colors.white54,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.tr('exercise_uses_different_tones'),
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.6),
                      fontSize: 12,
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

  Widget _buildInteractiveWaveVisualization(bool isConnected) {
    final l10n = LocalizationService.instance;
    return Container(
      height: 400,
      decoration: BoxDecoration(
        color: const Color(0xFF505050), // Gray background like PhET
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AnimatedBuilder(
          animation: _waveController,
          builder: (context, child) {
            // Track cumulative time for continuous physics
            final currentValue = _waveController.value;
            if (currentValue < _lastAnimationValue) {
              // Animation wrapped around, add 1.0 to total
              _totalAnimationTime += 1.0;
            }
            _lastAnimationValue = currentValue;
            final totalTime = _totalAnimationTime + currentValue;

            return CustomPaint(
              painter: _PhETWavePainter(
                animationValue: currentValue,
                totalTime: totalTime,
                frequency: _isPlayingTone ? _currentFrequency : 0,
                previousFrequency: _previousFrequency,
                amplitude: _amplitude,
                isPlaying: _isPlayingTone,
                speakerChangeTime: _speakerChangeTime,
                speakerLabel: l10n.tr('speaker_label'),
                waveEvents: List.from(_waveEvents), // Pass copy of wave events
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _buildInfoPanel() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withOpacity(0.1),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: Colors.white.withOpacity(0.7),
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                l10n.tr('what_you_see'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withOpacity(0.9),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildInfoRow(
            icon: Icons.circle,
            iconColor: Colors.white,
            text: l10n.tr('white_dots_particles'),
          ),
          const SizedBox(height: 8),
          _buildInfoRow(
            icon: Icons.circle,
            iconColor: const Color(0xFF9F6BFF),
            text: l10n.tr('purple_dots_particles'),
          ),
          const SizedBox(height: 8),
          _buildInfoRow(
            icon: Icons.radio_button_unchecked_rounded,
            iconColor: const Color(0xFF9F6BFF).withOpacity(0.5),
            text: l10n.tr('circular_rings_waves'),
          ),
          const SizedBox(height: 8),
          _buildInfoRow(
            icon: Icons.arrow_forward_rounded,
            iconColor: const Color(0xFF4CAF50),
            text: l10n.tr('higher_tone_rings'),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required Color iconColor,
    required String text,
  }) {
    return Row(
      children: [
        Icon(icon, color: iconColor, size: 12),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withOpacity(0.7),
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  /// Observation phase instruction card with Dóri guidance
  Widget _buildObservationInstructionCard() {
    final isConnected = widget.bleController.status == AppBleStatus.connected;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF9F6BFF).withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF9F6BFF).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF9F6BFF).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.visibility_rounded,
                  color: Color(0xFF9F6BFF),
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Beobachte genau!',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isConnected
                          ? 'Lege deine Hand auf das Instrument und beobachte die Animation. Achte darauf, was passiert wenn du verschiedene Töne spielst und die Lautstärke veränderst. Danach gibt es Übungen dazu!'
                          : 'Klicke auf die Töne und beobachte die Animation. Achte darauf, was passiert wenn du verschiedene Töne spielst und die Lautstärke veränderst. Danach gibt es Übungen dazu!',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.8),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFB74D).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFFFFB74D).withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.lightbulb_rounded,
                  color: Color(0xFFFFB74D),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Tipp: Beobachte wie sich die Wellenlänge und die Auslenkung der Teilchen verändern!',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withOpacity(0.8),
                      height: 1.3,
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

  /// Phase 1: Matching exercise where user drags statements to categories
  Widget _buildMatchingExercisePhase() {
    // Check if all statements are placed
    final allPlaced = !_statementPlacements.contains(null);
    // Check if all answers are correct after checking
    final allCorrect = _hasChecked && 
        _statementCorrectness.every((c) => c == true);

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 900),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Instruction
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF9F6BFF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF9F6BFF).withOpacity(0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF9F6BFF).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.drag_indicator_rounded,
                        color: Color(0xFF9F6BFF),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ordne die Beobachtungen zu!',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Was passiert in der Animation? Ziehe jede Beobachtung zu der Veränderung, die sie verursacht.',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withOpacity(0.8),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Two drop zones side by side
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Tonhöhe (Frequency) zone
                  Expanded(
                    child: _buildDropZone(
                      title: 'Veränderung der Tonhöhe',
                      subtitle: '(Frequenz)',
                      categoryIndex: 0,
                      color: const Color(0xFF9F6BFF),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Lautstärke (Amplitude) zone
                  Expanded(
                    child: _buildDropZone(
                      title: 'Veränderung der Lautstärke',
                      subtitle: '(Amplitude)',
                      categoryIndex: 1,
                      color: const Color(0xFF4CAF50),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Unplaced statements
              if (_statementPlacements.contains(null)) ...[
                Text(
                  'Beobachtungen:',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withOpacity(0.9),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (int i = 0; i < _statements.length; i++)
                      if (_statementPlacements[i] == null)
                        _buildDraggableStatement(i),
                  ],
                ),
              ],

              const SizedBox(height: 32),

              // Check button or Continue button
              Center(
                child: allCorrect
                    ? FilledButton.icon(
                        onPressed: () {
                          _completeExercise();
                        },
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Weiter zum Merksatz'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF4CAF50),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 16,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      )
                    : FilledButton.icon(
                        onPressed: allPlaced ? _checkAnswers : null,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Überprüfen'),
                        style: FilledButton.styleFrom(
                          backgroundColor: allPlaced 
                              ? const Color(0xFF4A90FF) 
                              : Colors.grey,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 16,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
              ),

              // Back to animation button
              const SizedBox(height: 16),
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _exercisePhase = 0;
                    });
                  },
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Zurück zur Animation'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white.withOpacity(0.7),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Build a drop zone for one category
  Widget _buildDropZone({
    required String title,
    required String subtitle,
    required int categoryIndex,
    required Color color,
  }) {
    // Get statements placed in this category
    final placedIndices = <int>[];
    for (int i = 0; i < _statementPlacements.length; i++) {
      if (_statementPlacements[i] == categoryIndex) {
        placedIndices.add(i);
      }
    }

    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => true,
      onAcceptWithDetails: (details) {
        setState(() {
          _statementPlacements[details.data] = categoryIndex;
          // Reset check state when moving statements
          _hasChecked = false;
          _statementCorrectness = List.filled(_statements.length, null);
        });
      },
      builder: (context, candidateData, rejectedData) {
        final isHovering = candidateData.isNotEmpty;
        return Container(
          constraints: const BoxConstraints(minHeight: 200),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isHovering 
                ? color.withOpacity(0.2) 
                : color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isHovering 
                  ? color 
                  : color.withOpacity(0.3),
              width: isHovering ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Icon(
                    categoryIndex == 0 
                        ? Icons.music_note_rounded 
                        : Icons.volume_up_rounded,
                    color: color,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: color.withOpacity(0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              
              // Placed statements
              if (placedIndices.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: color.withOpacity(0.3),
                      style: BorderStyle.solid,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      'Ziehe Beobachtungen hierher',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withOpacity(0.4),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                )
              else
                ...placedIndices.map((i) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildPlacedStatement(i, color),
                )),
            ],
          ),
        );
      },
    );
  }

  /// Build a draggable statement card
  Widget _buildDraggableStatement(int index) {
    return Draggable<int>(
      data: index,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF3A3A3A),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            _statements[index].text,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.white,
              height: 1.3,
            ),
          ),
        ),
      ),
      childWhenDragging: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.white.withOpacity(0.1),
          ),
        ),
        child: Text(
          _statements[index].text,
          style: TextStyle(
            fontSize: 13,
            color: Colors.white.withOpacity(0.3),
            height: 1.3,
          ),
        ),
      ),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.white.withOpacity(0.15),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.drag_indicator_rounded,
              color: Colors.white.withOpacity(0.4),
              size: 18,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _statements[index].text,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.white,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Build a placed statement (can be dragged again)
  Widget _buildPlacedStatement(int index, Color categoryColor) {
    final correctness = _statementCorrectness[index];
    Color bgColor;
    Color borderColor;

    if (correctness == true) {
      bgColor = const Color(0xFF4CAF50).withOpacity(0.15);
      borderColor = const Color(0xFF4CAF50).withOpacity(0.5);
    } else if (correctness == false) {
      bgColor = const Color(0xFFE53935).withOpacity(0.15);
      borderColor = const Color(0xFFE53935).withOpacity(0.5);
    } else {
      bgColor = Colors.white.withOpacity(0.08);
      borderColor = Colors.white.withOpacity(0.15);
    }

    return Draggable<int>(
      data: index,
      onDragStarted: () {
        // Remove from current placement when drag starts
        setState(() {
          _statementPlacements[index] = null;
          _hasChecked = false;
          _statementCorrectness = List.filled(_statements.length, null);
        });
      },
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF3A3A3A),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Text(
            _statements[index].text,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.white,
              height: 1.3,
            ),
          ),
        ),
      ),
      childWhenDragging: const SizedBox.shrink(),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            if (correctness == true)
              const Icon(Icons.check_circle_rounded, 
                  color: Color(0xFF4CAF50), size: 18)
            else if (correctness == false)
              const Icon(Icons.cancel_rounded, 
                  color: Color(0xFFE53935), size: 18)
            else
              Icon(Icons.drag_indicator_rounded, 
                  color: Colors.white.withOpacity(0.4), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _statements[index].text,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.9),
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Check if answers are correct
  void _checkAnswers() {
    setState(() {
      _hasChecked = true;
      for (int i = 0; i < _statements.length; i++) {
        final placement = _statementPlacements[i];
        final correctCategory = _statements[i].correctCategory;
        _statementCorrectness[i] = placement == correctCategory;
      }
    });
    
    // Haptic feedback
    final allCorrect = _statementCorrectness.every((c) => c == true);
    if (allCorrect) {
      AppHaptics.success();
    } else {
      AppHaptics.warning();
    }
  }

  Widget _buildCompletionView() {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Success icon
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: const Color(0xFF4CAF50).withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Color(0xFF4CAF50),
                  size: 56,
                ),
              ),
              const SizedBox(height: 24),

              const Text(
                'Super gemacht!',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),

              Text(
                'Du hast die Übung erfolgreich abgeschlossen!',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.white.withOpacity(0.7),
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),

              // Merksatz box
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFFFFB74D).withOpacity(0.15),
                      const Color(0xFFFF9800).withOpacity(0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFFFB74D).withOpacity(0.4),
                    width: 2,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.lightbulb_rounded,
                          color: Color(0xFFFFB74D),
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Merksatz',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFFB74D),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    
                    // Frequency rule
                    _buildMerksatzItem(
                      icon: Icons.music_note_rounded,
                      color: const Color(0xFF9F6BFF),
                      title: 'Tonhöhe (Frequenz)',
                      text: 'Je höher die Frequenz, desto kürzer die Wellenlänge. Die Frequenz bestimmt, wie schnell die Teilchen schwingen.',
                    ),
                    const SizedBox(height: 16),
                    
                    // Amplitude rule
                    _buildMerksatzItem(
                      icon: Icons.volume_up_rounded,
                      color: const Color(0xFF4CAF50),
                      title: 'Lautstärke (Amplitude)',
                      text: 'Je lauter der Ton, desto weiter bewegen sich die Teilchen. Die Amplitude zeigt, wie stark die Auslenkung der Teilchen ist.',
                    ),
                    const SizedBox(height: 16),
                    
                    // Key insight
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: Color(0xFF4A90FF),
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Wichtig: Bei Schallwellen (Longitudinalwellen) schwingen die Teilchen um ihre Ruhelage – es findet kein Materietransport statt.',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withOpacity(0.85),
                                height: 1.4,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              FilledButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Zurück zur Übersicht'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF9F6BFF),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMerksatzItem({
    required IconData icon,
    required Color color,
    required String title,
    required String text,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withOpacity(0.85),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ignore: unused_element
  Widget _buildSummaryCard({
    required IconData icon,
    required String title,
    required String description,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withOpacity(0.6),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ==================== DATA CLASSES ====================

/// Statement for matching exercise
/// correctCategory: 0 = Tonhöhe (Frequency), 1 = Lautstärke (Amplitude)
class _MatchingStatement {
  final String text;
  final int correctCategory;

  const _MatchingStatement(this.text, this.correctCategory);
}

/// Lesson step data for Dori Avatar explanations
class _LessonStep {
  final List<String> textParts;
  final AvatarMood mood;
  final bool showAnimation;
  final _WaveAnimationType? animationType;

  const _LessonStep({
    required this.textParts,
    required this.mood,
    required this.showAnimation,
    this.animationType,
  });
}

enum _WaveAnimationType {
  comparison, // Side-by-side comparison of wave types
  spring, // Spring animation for longitudinal waves
  transverse, // Transverse wave
  stringToAir, // String vibration to air
  particleMotion, // Particle oscillation demo
}

class _WaveRipple {
  final DateTime createdAt;
  final double frequency;

  _WaveRipple({required this.createdAt, required this.frequency});
}

/// Wave event for tracking multiple simultaneous wave propagations
/// When a new tone starts, we create a new event but keep old ones
/// until they propagate out of the visible area
class _WaveEvent {
  final double startTime; // When this wave event started
  final double frequency; // Frequency of this wave
  final double amplitude; // Amplitude at start
  final bool isStart; // true = tone started, false = tone stopped

  _WaveEvent({
    required this.startTime,
    required this.frequency,
    required this.amplitude,
    required this.isStart,
  });
}

/// Helper class for mapping tone names to higher octave with frequency
class _ToneInfo {
  final String tone;
  final double frequency;

  const _ToneInfo(this.tone, this.frequency);
}

/// Helper class for tone range mapping
class _RangeTone {
  final double min;
  final double max;
  final String tone;
  final double frequency;

  const _RangeTone({
    required this.min,
    required this.max,
    required this.tone,
    required this.frequency,
  });
}

/// Result of tone mapping
class _ToneResult {
  final String tone;
  final double frequency;

  const _ToneResult({required this.tone, required this.frequency});
}

/// Helper class for particle position in longitudinal wave animation
class _ParticlePos {
  final double restX;
  final double restY;
  final double randomPhase;

  const _ParticlePos({
    required this.restX,
    required this.restY,
    required this.randomPhase,
  });
}

/// Painter for speech bubble tail pointing down
class _BubbleTailDownPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;

  _BubbleTailDownPainter({required this.fillColor, required this.borderColor});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();

    canvas.drawPath(path, Paint()..color = fillColor);
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ==================== ANIMATION WIDGETS ====================

/// Side-by-side comparison painter showing longitudinal and transverse waves
class _ComparisonPainter extends CustomPainter {
  final double animationValue;
  final String longitudinalLabel;
  final String transversalLabel;

  _ComparisonPainter(
    this.animationValue, {
    required this.longitudinalLabel,
    required this.transversalLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final halfWidth = size.width / 2 - 10;

    // Draw dividing line
    final dividerPaint = Paint()
      ..color = Colors.white.withOpacity(0.2)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(size.width / 2, 20),
      Offset(size.width / 2, size.height - 20),
      dividerPaint,
    );

    // Labels
    _drawLabel(canvas, longitudinalLabel, Offset(halfWidth / 2, 15),
        const Color(0xFF4A90FF));
    _drawLabel(canvas, transversalLabel,
        Offset(size.width / 2 + halfWidth / 2, 15), const Color(0xFF9F6BFF));

    // === LEFT SIDE: Longitudinal Wave ===
    _drawLongitudinalWave(
        canvas, Rect.fromLTWH(10, 40, halfWidth - 20, size.height - 80));

    // === RIGHT SIDE: Transverse Wave ===
    _drawTransverseWave(
        canvas,
        Rect.fromLTWH(
            size.width / 2 + 10, 40, halfWidth - 20, size.height - 80));
  }

  void _drawLabel(Canvas canvas, String text, Offset center, Color color) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
        canvas, Offset(center.dx - textPainter.width / 2, center.dy));
  }

  void _drawLongitudinalWave(Canvas canvas, Rect area) {
    final particlePaint = Paint()..style = PaintingStyle.fill;
    final arrowPaint = Paint()
      ..color = const Color(0xFF4CAF50).withOpacity(0.6)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    // Generate pseudo-random particle positions using a fixed seed for consistency
    // Each row has independent particles that pass movement via collision
    final random = math.Random(42); // Fixed seed for reproducible positions

    const int rows = 5;
    const int particlesPerRow = 12;
    final particleRadius = 4.5;
    final maxDisplacement = area.width * 0.05; // Maximum movement distance

    // Generate random positions for particles (stored as offsets from left edge)
    // Particles are sorted left-to-right within each row for collision propagation
    final List<List<_ParticlePos>> allParticles = [];

    for (int row = 0; row < rows; row++) {
      final rowY = area.top + (row + 1) * area.height / (rows + 1);
      final List<_ParticlePos> rowParticles = [];

      for (int i = 0; i < particlesPerRow; i++) {
        // Base X position with random offset
        final baseX =
            area.left + 15 + (i / (particlesPerRow - 1)) * (area.width - 30);
        final randomOffsetX = (random.nextDouble() - 0.5) * 15;
        final randomOffsetY =
            (random.nextDouble() - 0.5) * (area.height / (rows + 1)) * 0.5;

        rowParticles.add(_ParticlePos(
          restX: baseX + randomOffsetX,
          restY: rowY + randomOffsetY,
          randomPhase: random.nextDouble() * 0.3, // Small random phase offset
        ));
      }

      // Sort by X position for collision propagation
      rowParticles.sort((a, b) => a.restX.compareTo(b.restX));
      allParticles.add(rowParticles);
    }

    // Wave propagation speed - particles start moving when the wave reaches them
    final waveSpeed = area.width * 1.5; // Speed in pixels per animation cycle
    final waveX = area.left + (animationValue * waveSpeed) % (area.width * 2);

    // Draw each row independently
    for (int row = 0; row < rows; row++) {
      final rowParticles = allParticles[row];

      for (int i = 0; i < rowParticles.length; i++) {
        final particle = rowParticles[i];

        // Calculate how far the wave has propagated to this particle
        // Wave starts from left edge, particles start moving when wave reaches them
        final distanceFromWaveStart = particle.restX - area.left;
        final wavePassed = waveX - area.left;

        double displacement = 0.0;
        double intensity = 0.0;

        if (wavePassed >= distanceFromWaveStart) {
          // Wave has reached this particle - it starts oscillating
          // Phase is based on when the wave reached this particle (collision timing)
          final timeSinceReached =
              (wavePassed - distanceFromWaveStart) / waveSpeed;
          final phase = (timeSinceReached * 4 - particle.randomPhase) * math.pi;

          // Oscillate horizontally (longitudinal motion)
          displacement = math.sin(phase) * maxDisplacement;
          intensity = (math.sin(phase) + 1) / 2;

          // Fade out over distance
          final fadeProgress =
              (wavePassed - distanceFromWaveStart) / (area.width * 0.8);
          if (fadeProgress < 1) {
            displacement *= (1 - fadeProgress * 0.3);
          }
        }

        final x = particle.restX + displacement;
        final y = particle.restY;

        // Color based on compression (moving right = compressed, moving left = rarefied)
        particlePaint.color = Color.lerp(
          Colors.white.withOpacity(0.4),
          const Color(0xFF4A90FF),
          intensity,
        )!;

        canvas.drawCircle(Offset(x, y), particleRadius, particlePaint);

        // Draw collision indicator when particles are close to each other
        if (i < rowParticles.length - 1) {
          final nextParticle = rowParticles[i + 1];
          final nextDisplacement =
              wavePassed >= (nextParticle.restX - area.left)
                  ? math.sin((((wavePassed - (nextParticle.restX - area.left)) /
                                      waveSpeed) *
                                  4 -
                              nextParticle.randomPhase) *
                          math.pi) *
                      maxDisplacement
                  : 0.0;
          final nextX = nextParticle.restX + nextDisplacement;

          // Show collision effect when particles are very close
          final distance = nextX - x;
          if (distance < particleRadius * 3 && distance > 0) {
            // Particles are colliding - draw subtle connection
            final collisionPaint = Paint()
              ..color = const Color(0xFF4A90FF).withOpacity(0.3)
              ..strokeWidth = 1;
            canvas.drawLine(Offset(x + particleRadius, y),
                Offset(nextX - particleRadius, y), collisionPaint);
          }
        }
      }
    }

    // Direction arrow
    final arrowY = area.bottom - 10;
    canvas.drawLine(
      Offset(area.left + 20, arrowY),
      Offset(area.right - 20, arrowY),
      arrowPaint,
    );
    // Arrow head
    canvas.drawLine(Offset(area.right - 30, arrowY - 5),
        Offset(area.right - 20, arrowY), arrowPaint);
    canvas.drawLine(Offset(area.right - 30, arrowY + 5),
        Offset(area.right - 20, arrowY), arrowPaint);
  }

  void _drawTransverseWave(Canvas canvas, Rect area) {
    final wavePaint = Paint()
      ..color = const Color(0xFF9F6BFF)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    final particlePaint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.white;

    final centerY = area.top + area.height / 2;
    final amplitude = area.height * 0.3;

    // Draw equilibrium line
    final eqPaint = Paint()
      ..color = Colors.white.withOpacity(0.15)
      ..strokeWidth = 1;
    canvas.drawLine(
        Offset(area.left, centerY), Offset(area.right, centerY), eqPaint);

    // Draw sine wave
    final path = Path();
    path.moveTo(area.left, centerY);

    for (double x = area.left; x <= area.right; x += 2) {
      final normalizedX = (x - area.left) / area.width;
      final phase = normalizedX * 3 * math.pi - animationValue * 2 * math.pi;
      final y = centerY + math.sin(phase) * amplitude;
      path.lineTo(x, y);
    }
    canvas.drawPath(path, wavePaint);

    // Draw particles on wave - moving vertically (perpendicular to wave direction)
    const int numParticles = 6;
    for (int i = 0; i < numParticles; i++) {
      final x = area.left + (area.width / (numParticles + 1)) * (i + 1);
      final normalizedX = (x - area.left) / area.width;
      final phase = normalizedX * 3 * math.pi - animationValue * 2 * math.pi;
      final y = centerY + math.sin(phase) * amplitude;

      particlePaint.color = const Color(0xFF9F6BFF);
      canvas.drawCircle(Offset(x, y), 5, particlePaint);
    }

    // Direction arrow
    final arrowPaint = Paint()
      ..color = const Color(0xFF4CAF50).withOpacity(0.6)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final arrowY = area.bottom - 15;
    canvas.drawLine(Offset(area.left + 20, arrowY),
        Offset(area.right - 20, arrowY), arrowPaint);
    canvas.drawLine(Offset(area.right - 30, arrowY - 5),
        Offset(area.right - 20, arrowY), arrowPaint);
    canvas.drawLine(Offset(area.right - 30, arrowY + 5),
        Offset(area.right - 20, arrowY), arrowPaint);

    // Vertical motion indicator
    final motionPaint = Paint()
      ..color = const Color(0xFF9F6BFF).withOpacity(0.5)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final midX = area.left + area.width * 0.2;
    canvas.drawLine(
        Offset(midX, centerY - 15), Offset(midX, centerY + 15), motionPaint);
  }

  @override
  bool shouldRepaint(_ComparisonPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}

/// Spring animation widget showing longitudinal wave behavior
class _SpringAnimation extends StatelessWidget {
  final AnimationController controller;
  final String compressionLabel;
  final String rarefactionLabel;
  final String waveSpreadsLabel;
  final String pressureWaveLabel;

  const _SpringAnimation({
    required this.controller,
    required this.compressionLabel,
    required this.rarefactionLabel,
    required this.waveSpreadsLabel,
    required this.pressureWaveLabel,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return CustomPaint(
          painter: _SpringPainter(
            controller.value,
            compressionLabel: compressionLabel,
            rarefactionLabel: rarefactionLabel,
            waveSpreadsLabel: waveSpreadsLabel,
            pressureWaveLabel: pressureWaveLabel,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

/// Realistic spring painter showing compression wave traveling through spring
/// Spring coils are drawn as proper curves (not pointed zigzags)
/// Compression only affects spacing between coils, not the coil thickness
class _SpringPainter extends CustomPainter {
  final double animationValue;
  final String compressionLabel;
  final String rarefactionLabel;
  final String waveSpreadsLabel;
  final String pressureWaveLabel;

  _SpringPainter(
    this.animationValue, {
    required this.compressionLabel,
    required this.rarefactionLabel,
    required this.waveSpreadsLabel,
    required this.pressureWaveLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height * 0.5;
    final springStartX = size.width * 0.1;
    final springEndX = size.width * 0.85;
    final springLength = springEndX - springStartX;
    final coilHeight = size.height * 0.28; // Fixed coil height (diameter)

    // Number of coils
    const int numCoils = 18;

    // Draw labels first (at top)
    _drawLabel(canvas, compressionLabel,
        Offset(size.width * 0.28, size.height * 0.08), const Color(0xFFFF6B6B));
    _drawLabel(canvas, rarefactionLabel,
        Offset(size.width * 0.72, size.height * 0.08), const Color(0xFF4A90FF));

    // Draw fixed anchor wall on left
    final anchorPaint = Paint()
      ..color = Colors.white.withOpacity(0.9)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(springStartX - 12, centerY - 40, 10, 80),
        const Radius.circular(2),
      ),
      anchorPaint,
    );

    // Calculate horizontal positions of each coil based on compression wave
    // Compression only affects SPACING between coils, not the coil itself
    final List<double> coilXPositions = [];
    double currentX = springStartX + 5;

    for (int i = 0; i <= numCoils; i++) {
      coilXPositions.add(currentX);

      if (i < numCoils) {
        // Calculate local compression at this point
        final normalizedPos = i / numCoils;
        final phase =
            normalizedPos * 3 * math.pi - animationValue * 2 * math.pi;
        final compression =
            (math.sin(phase) + 1) / 2; // 0 = stretched, 1 = compressed

        // Variable spacing based on compression - coils get closer when compressed
        final baseSpacing = (springLength - 10) / numCoils;
        final spacing = baseSpacing * (0.3 + 1.4 * (1 - compression));
        currentX += spacing;
      }
    }

    // Normalize positions to fit in available space
    final totalLength = coilXPositions.last - coilXPositions.first;
    final scale = (springLength - 10) / totalLength;
    for (int i = 0; i < coilXPositions.length; i++) {
      coilXPositions[i] =
          springStartX + 5 + (coilXPositions[i] - springStartX - 5) * scale;
    }

    // Draw wire connecting all coils (the spring wire that goes up and down)
    final wirePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Draw each coil as a smooth curve (not pointed)
    for (int i = 0; i < numCoils; i++) {
      final x1 = coilXPositions[i];
      final x2 = coilXPositions[i + 1];
      final coilMidX = (x1 + x2) / 2;

      // Calculate compression for coloring
      final normalizedPos = (i + 0.5) / numCoils;
      final phase = normalizedPos * 3 * math.pi - animationValue * 2 * math.pi;
      final compression = (math.sin(phase) + 1) / 2;

      // Color based on compression (red = compressed, blue = stretched)
      final color = Color.lerp(
        const Color(0xFF4A90FF), // Blue - stretched
        const Color(0xFFFF6B6B), // Red - compressed
        compression,
      )!;

      wirePaint.color = color;

      // Alternate between top and bottom for each coil
      final goUp = i % 2 == 0;
      final peakY = centerY + (goUp ? -coilHeight / 2 : coilHeight / 2);

      // Draw coil as a smooth bezier curve (rounded, not pointed)
      final path = Path();
      path.moveTo(x1, centerY);

      // Use quadratic bezier for smooth rounded coil shape
      path.quadraticBezierTo(
        coilMidX,
        peakY,
        x2,
        centerY,
      );

      canvas.drawPath(path, wirePaint);
    }

    // Draw end caps (rounded ends of the spring wire)
    final endCapPaint = Paint()
      ..color = Colors.white.withOpacity(0.8)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(springStartX + 5, centerY), 4, endCapPaint);
    canvas.drawCircle(Offset(coilXPositions.last, centerY), 4, endCapPaint);

    // Draw hand/pusher on right side
    final pushPhase = math.sin(animationValue * 2 * math.pi);
    final pushOffset = pushPhase * 12;

    final handPaint = Paint()
      ..color = const Color(0xFF4CAF50)
      ..style = PaintingStyle.fill;

    // Hand shape
    final handX = springEndX + 15 + pushOffset;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(handX, centerY), width: 20, height: 50),
        const Radius.circular(8),
      ),
      handPaint,
    );

    // Arrow showing push direction
    final arrowPaint = Paint()
      ..color = const Color(0xFF4CAF50).withOpacity(0.8)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    if (pushPhase < 0) {
      // Pushing left
      canvas.drawLine(
          Offset(handX + 15, centerY), Offset(handX + 30, centerY), arrowPaint);
      canvas.drawLine(Offset(handX + 20, centerY - 5),
          Offset(handX + 15, centerY), arrowPaint);
      canvas.drawLine(Offset(handX + 20, centerY + 5),
          Offset(handX + 15, centerY), arrowPaint);
    }

    // Wave direction label at bottom
    _drawLabel(
        canvas,
        '← $waveSpreadsLabel →',
        Offset(size.width / 2, size.height * 0.88),
        Colors.white.withOpacity(0.7));

    // Explanation text
    _drawLabel(
        canvas,
        pressureWaveLabel,
        Offset(size.width / 2, size.height * 0.95),
        Colors.white.withOpacity(0.5));
  }

  void _drawLabel(Canvas canvas, String text, Offset center, Color color) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
        canvas, Offset(center.dx - textPainter.width / 2, center.dy));
  }

  @override
  bool shouldRepaint(_SpringPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}

/// Transverse wave animation
class _TransverseWaveAnimation extends StatelessWidget {
  final AnimationController controller;
  final String oscillationLabel;

  const _TransverseWaveAnimation({
    required this.controller,
    required this.oscillationLabel,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return CustomPaint(
          painter: _TransverseWavePainter(
            controller.value,
            oscillationLabel: oscillationLabel,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _TransverseWavePainter extends CustomPainter {
  final double animationValue;
  final String oscillationLabel;

  _TransverseWavePainter(this.animationValue, {required this.oscillationLabel});

  @override
  void paint(Canvas canvas, Size size) {
    final wavePaint = Paint()
      ..color = const Color(0xFF9F6BFF)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    final particlePaint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.white;

    final centerY = size.height / 2;
    final amplitude = size.height * 0.25;

    // Draw the wave line
    final path = Path();
    path.moveTo(0, centerY);

    for (double x = 0; x <= size.width; x += 2) {
      final phase =
          (x / size.width) * 4 * math.pi - animationValue * 2 * math.pi;
      final y = centerY + math.sin(phase) * amplitude;
      path.lineTo(x, y);
    }

    canvas.drawPath(path, wavePaint);

    // Draw equilibrium line
    final eqPaint = Paint()
      ..color = Colors.white.withOpacity(0.2)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(0, centerY),
      Offset(size.width, centerY),
      eqPaint,
    );

    // Draw particles on the wave
    const int numParticles = 8;
    for (int i = 0; i < numParticles; i++) {
      final x = (size.width / (numParticles + 1)) * (i + 1);
      final phase =
          (x / size.width) * 4 * math.pi - animationValue * 2 * math.pi;
      final y = centerY + math.sin(phase) * amplitude;

      // Highlight some particles
      if (i == 2 || i == 5) {
        particlePaint.color = const Color(0xFF9F6BFF);
        canvas.drawCircle(Offset(x, y), 10, particlePaint);

        // Draw vertical arrow showing perpendicular motion
        final arrowPaint = Paint()
          ..color = const Color(0xFF4CAF50)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke;

        canvas.drawLine(
          Offset(x, centerY - amplitude - 10),
          Offset(x, centerY + amplitude + 10),
          arrowPaint,
        );
      } else {
        particlePaint.color = Colors.white.withOpacity(0.8);
        canvas.drawCircle(Offset(x, y), 6, particlePaint);
      }
    }

    // Direction arrow
    final arrowPaint = Paint()
      ..color = const Color(0xFF4CAF50).withOpacity(0.5)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(size.width * 0.1, size.height * 0.9),
      Offset(size.width * 0.9, size.height * 0.9),
      arrowPaint,
    );

    // Labels
    final textPainter = TextPainter(
      text: TextSpan(
        text: oscillationLabel,
        style: TextStyle(
          color: Colors.white.withOpacity(0.6),
          fontSize: 11,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(size.width * 0.25, size.height * 0.92),
    );
  }

  @override
  bool shouldRepaint(_TransverseWavePainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}

/// String to Air animation - shows how transverse string vibration creates longitudinal sound
class _StringToAirAnimation extends StatelessWidget {
  final AnimationController controller;
  final String stringVibratesLabel;
  final String airPushedLabel;

  const _StringToAirAnimation({
    required this.controller,
    required this.stringVibratesLabel,
    required this.airPushedLabel,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return CustomPaint(
          painter: _StringToAirPainter(
            controller.value,
            airPushedLabel: airPushedLabel,
            stringVibratesLabel: stringVibratesLabel,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

/// String swings VERTICALLY (left-right) and pushes particles when touching them
/// Particles then propagate the push horizontally (collision chain)
class _StringToAirPainter extends CustomPainter {
  final double animationValue;
  final String airPushedLabel;
  final String stringVibratesLabel;

  _StringToAirPainter(this.animationValue,
      {required this.airPushedLabel, required this.stringVibratesLabel});

  @override
  void paint(Canvas canvas, Size size) {
    // String is positioned VERTICALLY and swings LEFT/RIGHT (transversal)
    // This pushes air particles HORIZONTALLY (longitudinally)

    final stringX = size.width * 0.15; // String on the left
    final stringTop = size.height * 0.15;
    final stringBottom = size.height * 0.85;
    final stringCenterY = size.height * 0.5;

    // String swings left and right (horizontal displacement)
    final stringSwingAmplitude = size.width * 0.06;
    final stringPhase = animationValue * 2 * math.pi;
    final stringDisplacement = math.sin(stringPhase) * stringSwingAmplitude;

    // Draw label at the top for string
    final stringLabel = TextPainter(
      text: TextSpan(
        text: stringVibratesLabel,
        style: const TextStyle(
          color: Color(0xFFFFB84D),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    stringLabel.layout();
    stringLabel.paint(canvas,
        Offset(stringX - stringLabel.width / 2 + 20, size.height * 0.04));

    // Draw anchor points for string (fixed top and bottom)
    final anchorPaint = Paint()
      ..color = Colors.white.withOpacity(0.9)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(stringX - 6, stringTop - 8, 12, 12),
        const Radius.circular(2),
      ),
      anchorPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(stringX - 6, stringBottom - 4, 12, 12),
        const Radius.circular(2),
      ),
      anchorPaint,
    );

    // Draw the vibrating string (vertical, swinging horizontally)
    // Maximum displacement at center, zero at ends (like guitar string)
    final stringPaint = Paint()
      ..color = const Color(0xFFFFB84D)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final stringPath = Path();
    stringPath.moveTo(stringX, stringTop);

    for (double y = stringTop; y <= stringBottom; y += 2) {
      // Sine envelope - max amplitude at center, zero at ends
      final normalizedY = (y - stringTop) / (stringBottom - stringTop);
      final envelope =
          math.sin(normalizedY * math.pi); // 0 at ends, 1 at center
      final x = stringX + envelope * stringDisplacement;
      stringPath.lineTo(x, y);
    }
    canvas.drawPath(stringPath, stringPaint);

    // Draw left-right motion arrows at the center of the string
    final arrowPaint = Paint()
      ..color = const Color(0xFFFFB84D).withOpacity(0.7)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final stringCenterX = stringX + stringDisplacement;

    // Left arrow
    canvas.drawLine(Offset(stringCenterX - 15, stringCenterY),
        Offset(stringCenterX - 30, stringCenterY), arrowPaint);
    canvas.drawLine(Offset(stringCenterX - 25, stringCenterY - 5),
        Offset(stringCenterX - 30, stringCenterY), arrowPaint);
    canvas.drawLine(Offset(stringCenterX - 25, stringCenterY + 5),
        Offset(stringCenterX - 30, stringCenterY), arrowPaint);

    // Right arrow
    canvas.drawLine(Offset(stringCenterX + 15, stringCenterY),
        Offset(stringCenterX + 30, stringCenterY), arrowPaint);
    canvas.drawLine(Offset(stringCenterX + 25, stringCenterY - 5),
        Offset(stringCenterX + 30, stringCenterY), arrowPaint);
    canvas.drawLine(Offset(stringCenterX + 25, stringCenterY + 5),
        Offset(stringCenterX + 30, stringCenterY), arrowPaint);

    // Air particles - they only move when the string has touched them
    // Particles are arranged in rows (horizontal lines)
    // String pushes the first particles, then they push the next ones (collision chain)

    final particleRadius = 5.5;
    final particleSpacing = 20.0;
    final startX =
        stringX + stringSwingAmplitude + 25; // First particle position
    final endX = size.width * 0.92;

    // Calculate how many particles fit
    final numParticles = ((endX - startX) / particleSpacing).floor();

    // 5 rows of particles
    for (int row = -2; row <= 2; row++) {
      final rowY = stringCenterY + row * 25;

      for (int i = 0; i < numParticles; i++) {
        final baseX = startX + i * particleSpacing;

        // Calculate when this particle gets touched by the wave
        // Wave propagates from left to right
        // Each particle starts moving only after the wave reaches it
        final waveSpeed = 4.0; // Relative speed
        final particlePhase = i / numParticles;

        // The wave reaches this particle at a certain animation time
        // After that, the particle oscillates
        final waveArrivalPhase =
            particlePhase * 0.8; // Takes 80% of cycle for wave to cross
        final timeSinceArrival = animationValue - waveArrivalPhase;

        double displacement = 0;
        double intensity = 0;

        if (timeSinceArrival > 0 ||
            (animationValue < 0.2 && particlePhase < 0.2)) {
          // Wave has reached this particle (or we're continuing from previous cycle)
          // Oscillate with decreasing amplitude further from string
          final localPhase =
              (animationValue - waveArrivalPhase) * 2 * math.pi * waveSpeed;
          final distanceFactor =
              1.0 - (i / numParticles) * 0.3; // Slight amplitude decay
          displacement = math.sin(localPhase) * 12 * distanceFactor;
          intensity = (math.cos(localPhase) + 1) / 2; // For coloring
        }

        // Color based on compression/rarefaction
        final airPaint = Paint()
          ..style = PaintingStyle.fill
          ..color = Color.lerp(
            Colors.white.withOpacity(0.35),
            Colors.white.withOpacity(0.95),
            intensity,
          )!;

        canvas.drawCircle(
            Offset(baseX + displacement, rowY), particleRadius, airPaint);
      }
    }

    // Draw direction arrows showing longitudinal propagation
    final waveArrowPaint = Paint()
      ..color = Colors.white.withOpacity(0.6)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    // Arrow pointing right (wave direction)
    final arrowY = size.height * 0.82;
    canvas.drawLine(Offset(size.width * 0.4, arrowY),
        Offset(size.width * 0.7, arrowY), waveArrowPaint);
    canvas.drawLine(Offset(size.width * 0.67, arrowY - 6),
        Offset(size.width * 0.7, arrowY), waveArrowPaint);
    canvas.drawLine(Offset(size.width * 0.67, arrowY + 6),
        Offset(size.width * 0.7, arrowY), waveArrowPaint);

    // Bottom label
    final airLabel = TextPainter(
      text: TextSpan(
        text: airPushedLabel,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    airLabel.layout();
    airLabel.paint(canvas,
        Offset(size.width * 0.55 - airLabel.width / 2, size.height * 0.91));
  }

  @override
  bool shouldRepaint(_StringToAirPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}

/// Particle motion animation showing particles stay near equilibrium
class _ParticleMotionAnimation extends StatelessWidget {
  final AnimationController controller;
  final String particleOscillatesLabel;
  final String energyTravelsLabel;

  const _ParticleMotionAnimation({
    required this.controller,
    required this.particleOscillatesLabel,
    required this.energyTravelsLabel,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return CustomPaint(
          painter: _ParticleMotionPainter(
            controller.value,
            particleOscillatesLabel: particleOscillatesLabel,
            energyTravelsLabel: energyTravelsLabel,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _ParticleMotionPainter extends CustomPainter {
  final double animationValue;
  final String particleOscillatesLabel;
  final String energyTravelsLabel;

  _ParticleMotionPainter(this.animationValue,
      {required this.particleOscillatesLabel,
      required this.energyTravelsLabel});

  @override
  void paint(Canvas canvas, Size size) {
    final particlePaint = Paint()..style = PaintingStyle.fill;
    final trailPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final centerY = size.height / 2;

    // Draw a single tracked particle with its motion trail
    final baseX = size.width / 2;
    final phase = animationValue * 2 * math.pi;
    final displacement = math.sin(phase) * 30;

    // Draw equilibrium position marker
    final eqPaint = Paint()
      ..color = Colors.white.withOpacity(0.2)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(baseX, centerY - 50),
      Offset(baseX, centerY + 50),
      eqPaint,
    );

    // Draw motion trail
    trailPaint.color = const Color(0xFF9F6BFF).withOpacity(0.3);
    canvas.drawLine(
      Offset(baseX - 30, centerY),
      Offset(baseX + 30, centerY),
      trailPaint,
    );

    // Draw the particle
    particlePaint.color = const Color(0xFF9F6BFF);
    canvas.drawCircle(
      Offset(baseX + displacement, centerY),
      12,
      particlePaint,
    );

    // Draw arrows showing oscillation
    final arrowPaint = Paint()
      ..color = const Color(0xFF4CAF50)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    // Left arrow
    canvas.drawLine(
      Offset(baseX - 35, centerY),
      Offset(baseX - 45, centerY),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(baseX - 45, centerY),
      Offset(baseX - 40, centerY - 5),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(baseX - 45, centerY),
      Offset(baseX - 40, centerY + 5),
      arrowPaint,
    );

    // Right arrow
    canvas.drawLine(
      Offset(baseX + 35, centerY),
      Offset(baseX + 45, centerY),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(baseX + 45, centerY),
      Offset(baseX + 40, centerY - 5),
      arrowPaint,
    );
    canvas.drawLine(
      Offset(baseX + 45, centerY),
      Offset(baseX + 40, centerY + 5),
      arrowPaint,
    );

    // Draw wave direction arrow at bottom
    final wavePaint = Paint()
      ..color = Colors.white.withOpacity(0.4)
      ..strokeWidth = 2;

    canvas.drawLine(
      Offset(size.width * 0.2, size.height * 0.85),
      Offset(size.width * 0.8, size.height * 0.85),
      wavePaint,
    );

    // Labels
    final particleLabel = TextPainter(
      text: TextSpan(
        text: particleOscillatesLabel,
        style: TextStyle(
          color: const Color(0xFF9F6BFF).withOpacity(0.8),
          fontSize: 11,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    particleLabel.layout();
    particleLabel.paint(canvas, Offset(baseX - 40, centerY + 60));

    final waveLabel = TextPainter(
      text: TextSpan(
        text: energyTravelsLabel,
        style: TextStyle(
          color: Colors.white.withOpacity(0.6),
          fontSize: 11,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    waveLabel.layout();
    waveLabel.paint(canvas, Offset(size.width * 0.35, size.height * 0.88));
  }

  @override
  bool shouldRepaint(_ParticleMotionPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}

/// PhET-style particle simulation with speaker and randomly distributed particles
/// CIRCULAR WAVE PROPAGATION from speaker (center-left) outward in all directions
///
/// PHYSICS:
/// - FREQUENCY controls OSCILLATION SPEED (how fast particles vibrate)
/// - AMPLITUDE controls DISPLACEMENT DISTANCE (how far particles move)
/// - Collision chain: speaker pushes nearby particles → they hit neighbors → chain reaction
/// - Wave spreads CIRCULARLY from speaker, not just horizontally
/// - Multiple wave events can coexist: old waves continue while new ones start
class _PhETWavePainter extends CustomPainter {
  final double animationValue;
  final double totalTime;
  final double frequency;
  final double previousFrequency;
  final double amplitude;
  final bool isPlaying;
  final double speakerChangeTime;
  final String speakerLabel;
  final List<_WaveEvent> waveEvents;

  // Pre-generated random particle positions (seeded for consistency)
  static List<Offset>? _cachedParticlePositions;
  static int? _cachedParticleCount;
  
  // Random highlighted particle indices (approx 30 purple particles)
  static Set<int>? _cachedHighlightedIndices;
  static int? _cachedHighlightedParticleCount;

  _PhETWavePainter({
    required this.animationValue,
    required this.totalTime,
    required this.frequency,
    required this.previousFrequency,
    required this.amplitude,
    required this.isPlaying,
    required this.speakerChangeTime,
    required this.speakerLabel,
    required this.waveEvents,
  });

  @override
  void paint(Canvas canvas, Size size) {
    _drawSpeaker(canvas, size);
    _drawRandomParticles(canvas, size);
  }

  void _drawSpeaker(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    const speakerX = 50.0;
    const speakerWidth = 65.0;
    const speakerHeight = 130.0;

    // Speaker membrane oscillation
    // FREQUENCY = how fast it oscillates
    // AMPLITUDE = how far it moves
    double membraneOffset = 0.0;
    if (isPlaying) {
      final oscillationSpeed = 0.8 + (frequency / 200).clamp(0, 4);
      final phase = totalTime * oscillationSpeed * 2 * math.pi;
      final maxDisplacement = 5 + amplitude * 25;
      membraneOffset = math.sin(phase) * maxDisplacement;
    }

    // Speaker cabinet
    final cabinetPaint = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.fill;

    final cabinetRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(speakerX, centerY),
        width: speakerWidth,
        height: speakerHeight,
      ),
      const Radius.circular(10),
    );
    canvas.drawRRect(cabinetRect, cabinetPaint);

    final borderPaint = Paint()
      ..color = const Color(0xFF444444)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawRRect(cabinetRect, borderPaint);

    // Main woofer
    const wooferRadius = 36.0;
    final wooferCenterY = centerY - 5;

    final surroundPaint = Paint()
      ..color = const Color(0xFF252525)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
        Offset(speakerX, wooferCenterY), wooferRadius + 4, surroundPaint);

    final framePaint = Paint()
      ..color = const Color(0xFF3A3A3A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawCircle(
        Offset(speakerX, wooferCenterY), wooferRadius + 4, framePaint);

    // Membrane cone layers
    final membranePaint = Paint()..style = PaintingStyle.fill;

    membranePaint.color = const Color(0xFF353535);
    canvas.drawCircle(Offset(speakerX + membraneOffset * 0.3, wooferCenterY),
        wooferRadius - 2, membranePaint);

    membranePaint.color = const Color(0xFF404040);
    canvas.drawCircle(Offset(speakerX + membraneOffset * 0.5, wooferCenterY),
        wooferRadius - 8, membranePaint);

    membranePaint.color = const Color(0xFF4A4A4A);
    canvas.drawCircle(Offset(speakerX + membraneOffset * 0.7, wooferCenterY),
        wooferRadius - 14, membranePaint);

    // Cone ridges
    final ridgePaint = Paint()
      ..color = const Color(0xFF555555)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (int i = 1; i <= 4; i++) {
      final r = (wooferRadius - 2) * (i / 5);
      final ridgeOffset = membraneOffset * (0.3 + i * 0.15);
      canvas.drawCircle(
          Offset(speakerX + ridgeOffset, wooferCenterY), r, ridgePaint);
    }

    // Dust cap (center)
    final dustCapColor =
        isPlaying ? const Color(0xFF5CAF50) : const Color(0xFF3A3A3A);
    final dustCapPaint = Paint()
      ..color = dustCapColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
        Offset(speakerX + membraneOffset, wooferCenterY), 12, dustCapPaint);

    final highlightPaint = Paint()
      ..color = Colors.white.withOpacity(isPlaying ? 0.35 : 0.15)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(speakerX + membraneOffset - 3, wooferCenterY - 3),
        4, highlightPaint);

    final dustCapRingPaint = Paint()
      ..color = dustCapColor.withOpacity(0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(
        Offset(speakerX + membraneOffset, wooferCenterY), 12, dustCapRingPaint);

    // Tweeter
    const tweeterRadius = 9.0;
    final tweeterCenterY = centerY - 48;

    final tweeterSurroundPaint = Paint()
      ..color = const Color(0xFF252525)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(speakerX, tweeterCenterY), tweeterRadius + 3,
        tweeterSurroundPaint);

    final tweeterPaint = Paint()
      ..color = const Color(0xFFD4AF37)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(speakerX + membraneOffset * 0.2, tweeterCenterY),
        tweeterRadius, tweeterPaint);

    canvas.drawCircle(
        Offset(speakerX + membraneOffset * 0.2 - 2, tweeterCenterY - 2),
        3,
        highlightPaint);

    // Port
    final portPaint = Paint()
      ..color = const Color(0xFF080808)
      ..style = PaintingStyle.fill;
    final portRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(speakerX, centerY + 45),
        width: 26,
        height: 11,
      ),
      const Radius.circular(5.5),
    );
    canvas.drawRRect(portRect, portPaint);

    // Label
    final labelPainter = TextPainter(
      text: TextSpan(
        text: speakerLabel,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 10,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    labelPainter.layout();
    labelPainter.paint(
      canvas,
      Offset(
          speakerX - labelPainter.width / 2, centerY + speakerHeight / 2 + 10),
    );
  }

  /// Generate particle positions in a uniform grid pattern with equal spacing
  /// Particles are placed ALL AROUND the speaker for circular wave visualization
  List<Offset> _generateGridParticles(Size size) {
    // Use uniform spacing for truly circular wave appearance
    const double spacing = 22.0; // Equal spacing in both directions

    // Speaker is at left-center, we place particles all around it
    // Leave a small gap around the speaker itself
    const speakerX = 50.0;
    final speakerY = size.height / 2;
    const speakerRadius = 70.0; // Don't place particles inside this radius

    // Area for particles - entire visible area
    final minX = 10.0;
    final maxX = size.width - 10;
    final minY = 10.0;
    final maxY = size.height - 10;

    // Calculate grid dimensions based on uniform spacing
    final cols = ((maxX - minX) / spacing).floor() + 1;
    final rows = ((maxY - minY) / spacing).floor() + 1;

    // Use cached positions if available
    final expectedCount = cols * rows;
    if (_cachedParticlePositions != null &&
        _cachedParticleCount == expectedCount) {
      return _cachedParticlePositions!;
    }

    final particles = <Offset>[];

    // Generate particles in a uniform square grid, excluding area near speaker
    for (int row = 0; row < rows; row++) {
      for (int col = 0; col < cols; col++) {
        final x = minX + col * spacing;
        final y = minY + row * spacing;

        // Check distance from speaker center - skip if too close
        final dx = x - speakerX;
        final dy = y - speakerY;
        final distFromSpeaker = math.sqrt(dx * dx + dy * dy);

        if (distFromSpeaker > speakerRadius) {
          particles.add(Offset(x, y));
        }
      }
    }

    _cachedParticlePositions = particles;
    _cachedParticleCount = expectedCount;
    return particles;
  }

  void _drawRandomParticles(Canvas canvas, Size size) {
    final particlePaint = Paint()..style = PaintingStyle.fill;

    // Speaker center (the source of circular waves)
    const speakerCenterX = 50.0;
    final speakerCenterY = size.height / 2;
    final speakerCenter = Offset(speakerCenterX, speakerCenterY);

    // Get grid-arranged particle REST positions (now surrounding the speaker)
    final restPositions = _generateGridParticles(size);

    // Particle radius - medium size for visibility and tracking
    const particleRadius = 4.0;
    const highlightedRadius = 6.0;

    // Wave propagation speed - faster for better visibility
    const double propagationSpeed = 180.0; // Faster wave movement

    // Maximum distance for calculations - edge of visible area
    final maxDistance = math.max(size.width, size.height);

    // STEP 1: Calculate displacement for each particle based on ALL wave events
    // Each particle is affected by whichever wave event has reached it
    final List<Offset> finalPositions = [];
    final List<double> distances = [];
    final List<double> compressionValues = [];

    for (int i = 0; i < restPositions.length; i++) {
      final restPos = restPositions[i];

      // Calculate distance from speaker CENTER to this particle's rest position
      final distanceFromSpeaker = (restPos - speakerCenter).distance;
      distances.add(distanceFromSpeaker);

      // Angle from speaker to particle (for radial movement direction - OUTWARD from speaker)
      final angle =
          math.atan2(restPos.dy - speakerCenterY, restPos.dx - speakerCenterX);

      double totalDisplacement = 0.0;
      double compression = 0.5;

      // Process all wave events - find which one affects this particle
      // Go through events from newest to oldest to find the most recent one that reached this particle
      for (int e = waveEvents.length - 1; e >= 0; e--) {
        final event = waveEvents[e];
        final timeSinceEvent = totalTime - event.startTime;
        final waveFrontRadius = timeSinceEvent * propagationSpeed;

        // Skip if wave hasn't reached this particle yet
        if (distanceFromSpeaker > waveFrontRadius) continue;

        // Skip if wave has completely passed (beyond the edge + some buffer)
        if (waveFrontRadius > maxDistance + 100) continue;

        // This wave event affects this particle
        final eventFrequency = event.frequency;
        final eventAmplitude = event.amplitude;

        // AMPLITUDE controls DISPLACEMENT DISTANCE (louder = bigger movement)
        final maxDisplacement = 6 + eventAmplitude * 35; // 6 to 41 pixels

        // FREQUENCY controls how many wave rings are visible (wavelength)
        // Higher frequency = tighter rings (shorter wavelength)
        final wavelength = 80.0 -
            (eventFrequency / 20).clamp(0, 50); // 80 to 30 pixels between rings

        // Phase based ONLY on radial distance - all particles at same distance move together
        // This creates perfect circular symmetry
        final wavePhase = (distanceFromSpeaker / wavelength) * 2 * math.pi;

        // Time-based animation - the wave pattern moves outward over time (faster)
        final timePhase = timeSinceEvent * (1.5 + eventFrequency / 400);

        // Combined phase - wave rings expand outward from speaker
        final phase = wavePhase - timePhase * 2 * math.pi;

        // Calculate displacement - particles push OUTWARD when wave peak passes
        // (1 + sin) / 2 gives 0 to 1, so movement is always outward
        double displacement = ((1 + math.sin(phase)) / 2) * maxDisplacement;

        // Compression for coloring - bright where particles bunch, dim where spread
        compression = (1 + math.sin(phase)) / 2;

        // Smooth wave arrival (gradual start when wave first reaches particle)
        final arrivalDistance = waveFrontRadius - distanceFromSpeaker;
        final arrivalFactor = (arrivalDistance / 30.0).clamp(0.0, 1.0);
        displacement *= arrivalFactor;

        // EDGE FADE-OUT: Wave disappears at window edges, no reflection
        // Use large fade zone so wave dissipates before reaching edge
        final distToRight = size.width - restPos.dx;
        final distToLeft = restPos.dx;
        final distToTop = restPos.dy;
        final distToBottom = size.height - restPos.dy;
        final distToEdge =
            [distToRight, distToLeft, distToTop, distToBottom].reduce(math.min);
        const edgeFadeZone = 100.0; // Large fade zone to prevent any wall reflection
        if (distToEdge < edgeFadeZone) {
          final edgeFactor = (distToEdge / edgeFadeZone).clamp(0.0, 1.0);
          displacement *= edgeFactor * edgeFactor; // Quadratic falloff for smoother fade
        }

        // If this is a STOP event, also apply fade out based on stop wave front
        if (!event.isStart) {
          // For stop events, the wave fades out from the speaker outward
          final stopFrontRadius = timeSinceEvent * propagationSpeed;
          if (distanceFromSpeaker < stopFrontRadius) {
            // Stop wave has passed this particle - fade out
            final fadeDistance = stopFrontRadius - distanceFromSpeaker;
            final fadeFactor = 1.0 - (fadeDistance / 80.0).clamp(0.0, 1.0);
            displacement *= fadeFactor;
          }
        }

        // Gentle damping with distance (rings fade as they spread outward)
        final damping =
            (1.0 - (distanceFromSpeaker / maxDistance) * 0.3).clamp(0.5, 1.0);
        displacement *= damping;

        totalDisplacement += displacement;
        break; // Use only the most recent event that reached this particle
      }

      // If no wave events, check if currently playing (fallback)
      if (waveEvents.isEmpty && isPlaying && frequency > 0) {
        final timeSinceChange = totalTime - speakerChangeTime;
        final waveFrontRadius = timeSinceChange * propagationSpeed;

        if (distanceFromSpeaker <= waveFrontRadius) {
          final maxDisplacement = 6 + amplitude * 35;
          final wavelength = 80.0 - (frequency / 20).clamp(0, 50);
          final wavePhase = (distanceFromSpeaker / wavelength) * 2 * math.pi;
          final timePhase = timeSinceChange * (1.5 + frequency / 400);
          final phase = wavePhase - timePhase * 2 * math.pi;

          // Particles push OUTWARD in circular rings
          totalDisplacement = ((1 + math.sin(phase)) / 2) * maxDisplacement;
          compression = (1 + math.sin(phase)) / 2;

          final arrivalFactor =
              ((waveFrontRadius - distanceFromSpeaker) / 30.0).clamp(0.0, 1.0);
          totalDisplacement *= arrivalFactor;

          // Edge fade-out - large zone to prevent wall reflection
          final distToRight = size.width - restPos.dx;
          final distToLeft = restPos.dx;
          final distToTop = restPos.dy;
          final distToBottom = size.height - restPos.dy;
          final distToEdge = [distToRight, distToLeft, distToTop, distToBottom]
              .reduce(math.min);
          const edgeFadeZone = 100.0;
          if (distToEdge < edgeFadeZone) {
            final edgeFactor = (distToEdge / edgeFadeZone).clamp(0.0, 1.0);
            totalDisplacement *= edgeFactor * edgeFactor; // Quadratic falloff
          }

          final damping =
              (1.0 - (distanceFromSpeaker / maxDistance) * 0.3).clamp(0.5, 1.0);
          totalDisplacement *= damping;
        }
      }

      compressionValues.add(compression);

      // Apply displacement in RADIAL direction (OUTWARD from speaker center)
      // Clamp positions to stay within screen bounds (no edge bunching)
      final rawX = restPos.dx + math.cos(angle) * totalDisplacement;
      final rawY = restPos.dy + math.sin(angle) * totalDisplacement;
      final finalX = rawX.clamp(5.0, size.width - 5.0);
      final finalY = rawY.clamp(5.0, size.height - 5.0);

      finalPositions.add(Offset(finalX, finalY));
    }

    // Generate random highlighted particle indices (consistent across frames)
    // Approximately 30 purple particles randomly distributed, no neighbors
    if (_cachedHighlightedIndices == null || 
        _cachedHighlightedParticleCount != restPositions.length) {
      final random = math.Random(42); // Fixed seed for consistency
      _cachedHighlightedIndices = <int>{};
      _cachedHighlightedParticleCount = restPositions.length;
      final targetCount = 30.clamp(0, restPositions.length);
      const minDistance = 50.0; // Minimum distance between purple particles
      
      // Create shuffled list of all indices
      final allIndices = List.generate(restPositions.length, (i) => i);
      allIndices.shuffle(random);
      
      // Select particles ensuring minimum spacing
      for (final idx in allIndices) {
        if (_cachedHighlightedIndices!.length >= targetCount) break;
        
        final candidatePos = restPositions[idx];
        bool tooClose = false;
        
        // Check distance to all already selected purple particles
        for (final existingIdx in _cachedHighlightedIndices!) {
          final existingPos = restPositions[existingIdx];
          final dx = candidatePos.dx - existingPos.dx;
          final dy = candidatePos.dy - existingPos.dy;
          final dist = math.sqrt(dx * dx + dy * dy);
          if (dist < minDistance) {
            tooClose = true;
            break;
          }
        }
        
        if (!tooClose) {
          _cachedHighlightedIndices!.add(idx);
        }
      }
    }

    // STEP 2: Draw all particles with compression-based coloring
    for (int i = 0; i < restPositions.length; i++) {
      final pos = finalPositions[i];
      final compression = compressionValues[i];

      // Randomly selected purple particles for easier tracking
      final isHighlighted = _cachedHighlightedIndices?.contains(i) ?? false;
      final radius = isHighlighted ? highlightedRadius : particleRadius;

      if (isHighlighted) {
        // Purple highlighted particles (easier to track individual motion)
        particlePaint.color = const Color(0xFF9F6BFF);
        final glowPaint = Paint()
          ..color = const Color(0xFF9F6BFF).withOpacity(0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
        canvas.drawCircle(pos, radius + 2, glowPaint);
      } else {
        // Color based on compression to visualize wave pattern:
        // Compressed zones (particles close together) = BRIGHT
        // Rarefied zones (particles spread apart) = DIM
        // This creates visible "bands" showing the circular wave fronts
        final brightness = 0.3 + compression * 0.7; // 0.3 to 1.0
        particlePaint.color = Colors.white.withOpacity(brightness);
      }

      canvas.drawCircle(pos, radius, particlePaint);

      // Small 3D highlight on non-highlighted particles
      if (!isHighlighted) {
        final highlightPaint = Paint()
          ..color = Colors.white.withOpacity(0.3)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(
          Offset(pos.dx - radius * 0.25, pos.dy - radius * 0.25),
          radius * 0.3,
          highlightPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PhETWavePainter oldDelegate) =>
      oldDelegate.animationValue != animationValue ||
      oldDelegate.totalTime != totalTime ||
      oldDelegate.frequency != frequency ||
      oldDelegate.previousFrequency != previousFrequency ||
      oldDelegate.amplitude != amplitude ||
      oldDelegate.isPlaying != isPlaying ||
      oldDelegate.speakerChangeTime != speakerChangeTime ||
      oldDelegate.waveEvents.length != waveEvents.length;
}
