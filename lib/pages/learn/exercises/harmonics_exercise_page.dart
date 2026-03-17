// lib/pages/learn/exercises/harmonics_exercise_page.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';
import 'dart:math' as math;
import '../../../ble/ble_controller.dart';
import '../../../utils/haptics.dart';
import '../../../widgets/app_avatar.dart';
import '../../../services/audio_service.dart';
import '../../../services/learning_progress_service.dart';
import '../../../instruments/unified_audio_engine.dart' as audio_engine;
import '../../../instruments/unified_audio_engine.dart' show AudioEffectOptions;
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/tone_player_widget.dart';
import '../../../models/sound_preset.dart';
import '../../../widgets/sound_preset_widgets.dart';

/// Harmonics (Oberschwingungen) exercise for Mittelstufe
/// Teaches harmonics, timbre, and sound creation with interactive visualizations
/// Based on real piano and flute synthesis from HTML sound files
///
/// URL structure:
/// - /learn/intermediate/harmonics - starts at intro (step 1)
/// - /learn/intermediate/harmonics/1 to /7 - lesson steps (1-indexed)
/// - /learn/intermediate/harmonics/exercise - exercise (all stages: freeplay, piano, flute)
class HarmonicsExercisePage extends StatefulWidget {
  final VoidCallback onBack;
  final BleController bleController;
  final bool isVisible;

  /// Initial slide to show. Can be:
  /// - "1" to "7" for lesson steps (1-indexed for URL friendliness)
  /// - "exercise" for the exercise (starts at free play stage)
  final String? initialSlide;

  const HarmonicsExercisePage({
    super.key,
    required this.onBack,
    required this.bleController,
    this.isVisible = true,
    this.initialSlide,
  });

  @override
  State<HarmonicsExercisePage> createState() => _HarmonicsExercisePageState();
}

class _HarmonicsExercisePageState extends State<HarmonicsExercisePage>
    with TickerProviderStateMixin {
  // Lesson state
  int _currentStep = 0;
  int _currentTextPart = 0;
  bool _showExercise = false;
  bool _exerciseCompleted = false;

  // Exercise stages: 0=free play, 1=piano challenge, 2=flute challenge
  int _exerciseStage = 0;
  bool _pianoChallengePassed = false;
  bool _fluteChallengePassed = false;

  // Avatar key for Dóri
  final GlobalKey<AppAvatarState> _avatarKey = GlobalKey();
  AvatarMood _currentMood = AvatarMood.happy;

  // Scroll state
  final ScrollController _scrollController = ScrollController();
  bool _canScrollUp = false;
  bool _canScrollDown = false;

  // Audio engine
  dynamic _audioEngine;
  bool _isPlayingSound = false;

  // Animation controllers
  late AnimationController _fadeController;
  late AnimationController _waveController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _waveAnimation;
  late Animation<Offset> _slideAnimation;

  // Current fundamental frequency for display (default C4)
  double _fundamentalFrequency = 261.0;

  // Harmonic mixer state (fundamental + 7 overtones = 8 total)
  List<double> _harmonicLevels = [1.0, 0.3, 0.2, 0.15, 0.1, 0.08, 0.05, 0.03];

  // Selected instrument for comparison
  String _selectedInstrument = 'piano';

  // ========== REAL PIANO DATA FROM piano_soundtest/index.html ==========
  // Piano: 8 partials with inharmonicity and A/B beating (+0.5 Hz)
  // Frequencies from TONE_FREQS for C4: [261, 528, 791, 1052, 1322, 1578, 1839, 2107]
  // Envelope values at t=1s from DEFAULT_SERIES_8 (converted from dB to linear 0-1)
  static const Map<String, List<double>> _pianoToneFreqs = {
    "C3": [132, 264, 398, 531, 660, 793, 924, 1058],
    "D3": [149, 297, 445, 592, 742, 893, 1039, 1184],
    "E3": [168, 334, 500, 669, 838, 1017, 1204, 1399],
    "F3": [177, 354, 532, 704, 879, 1070, 1262, 1462],
    "G3": [198, 398, 592, 791, 992, 1193, 1387, 1575],
    "A3": [227, 441, 667, 888, 1103, 1316, 1521, 1770],
    "H3": [253, 497, 745, 993, 1243, 1492, 1738, 1994],
    "C4": [261, 528, 791, 1052, 1322, 1578, 1839, 2107],
    "D4": [293, 592, 886, 1185, 1484, 1788, 2079, 2379],
    "E4": [334, 666, 998, 1330, 1662, 1994, 2318, 2660],
    "F4": [350, 703, 1056, 1397, 1754, 2101, 2447, 2798],
    "G4": [392, 781, 1176, 1575, 1970, 2371, 2754, 3178],
    "A4": [438, 881, 1321, 1770, 2215, 2651, 3090, 3539],
    "H4": [492, 994, 1492, 1994, 2501, 2988, 3510, 4014],
  };

  // Piano envelope at t=1 second (intensities from dB converted to linear scale)
  // From DEFAULT_SERIES_8: Fund=-22dB, H1=-25dB, H2=-45dB, H3=-45dB, H4=-40dB, H5=-36dB, H6=-35dB, H7=-38dB
  static List<double> _dbToLinear(List<double> dbValues) {
    return dbValues
        .map((db) =>
            db <= -100 ? 0.0 : math.pow(10, db / 20).clamp(0.0, 1.0).toDouble())
        .toList();
  }

  static final List<double> _pianoHarmonicIntensities =
      _dbToLinear([-22.0, -25.0, -45.0, -45.0, -40.0, -36.0, -35.0, -38.0]);

  // Normalized to max = 1.0 for display
  static List<double> get _pianoHarmonicProfile {
    final maxVal = _pianoHarmonicIntensities.reduce((a, b) => a > b ? a : b);
    return _pianoHarmonicIntensities
        .map((v) => (v / maxVal).clamp(0.0, 1.0))
        .toList();
  }

  // ========== REAL FLUTE DATA FROM flute_soundtest/index.html ==========
  // Flute: 5 harmonics with breath noise
  // Harmonic amplitudes: [1.0, 0.35, 0.20, 0.10, 0.05] (with bandpass at 2x fundamental)
  static const List<double> _fluteHarmonicAmplitudes = [
    1.0,
    0.35,
    0.20,
    0.10,
    0.05,
    0.02,
    0.01,
    0.005
  ];

  static List<double> get _fluteHarmonicProfile => _fluteHarmonicAmplitudes;

  // ========== AUDIO EFFECTS (toggleable in exercise) ==========
  bool _effectBeating = true; // Schwebung (A + B oscillators at +0.5 Hz)
  bool _effectInharmonicity = true; // Piano string stiffness
  bool _effectAttackSweep = true; // Low-pass sweep on attack
  bool _effectBreathNoise = false; // Flute breath noise

  // Track which effect explanation is currently open (null = none)
  String? _openEffectExplanation;

  // Track if challenge results should be shown (after clicking "Überprüfen")
  bool _showChallengeResults = false;

  // German effect explanations (hardcoded)
  static const Map<String, String> _effectExplanationsDE = {
    'beating': 'Zwei Oszillatoren mit +0,5 Hz Versatz erzeugen ein leichtes Wackeln im Ton - wie bei echten Klaviersaiten.',
    'inharmonicity': 'Klaviersaiten-Steifigkeit verschiebt höhere Obertöne leicht nach oben - das macht den warmen Klavierklang aus.',
    'attack': 'Tiefpass-Filter-Sweep beim Notenstart (12000→3000 Hz) - simuliert den harten Anschlag einer Saite.',
    'breath': 'Sanftes Luftgeräusch für Blasinstrumente wie Flöte - macht den Klang natürlicher.',
  };

  // ========== STEAMFLOW TRY-OUT MODE ==========
  bool _steamflowModeEnabled = false;
  StreamSubscription<AppBleStatus>? _bleStatusSub;
  bool _isDeviceConnected = false;
  String? _currentPlayingTone;

  // Target effects for challenges (what the user must match)
  // Piano: beating, inharmonicity, attack sweep ON; breath noise OFF
  static const Map<String, bool> _pianoTargetEffects = {
    'beating': true,
    'inharmonicity': true,
    'attackSweep': true,
    'breathNoise': false,
  };
  // Flute: only breath noise ON; others OFF
  static const Map<String, bool> _fluteTargetEffects = {
    'beating': false,
    'inharmonicity': false,
    'attackSweep': false,
    'breathNoise': true,
  };

  // Instrument harmonic profiles (for compatibility)
  static Map<String, List<double>> get _instrumentProfiles => {
        'piano': _pianoHarmonicProfile,
        'flute': _fluteHarmonicProfile,
      };

  List<_LessonStep> get _lessonSteps {
    final l10n = LocalizationService.instance;
    return [
      // Step 0: Introduction
      _LessonStep(
        textParts: [
          l10n.tr('dori_harmonics_intro_1'),
          l10n.tr('dori_harmonics_intro_2'),
        ],
        mood: AvatarMood.curious,
        showAnimation: false,
      ),
      // Step 1: Grundschwingung
      _LessonStep(
        textParts: [
          l10n.tr('dori_harmonics_fundamental_1'),
          l10n.tr('dori_harmonics_fundamental_2'),
          l10n.tr('dori_harmonics_fundamental_3'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _AnimationType.stringVibration,
      ),
      // Step 2: Oberschwingungen concept
      _LessonStep(
        textParts: [
          l10n.tr('dori_harmonics_overtones_1'),
          l10n.tr('dori_harmonics_overtones_2'),
          l10n.tr('dori_harmonics_overtones_3'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _AnimationType.harmonicModes,
      ),
      // Step 3: Frequency & Intensity explanation (IMPROVED - no dB)
      _LessonStep(
        textParts: [
          l10n.tr('dori_harmonics_spectrum_1_new'),
          l10n.tr('dori_harmonics_spectrum_2_new'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _AnimationType.spectrumExplain,
      ),
      // Step 4: Instrument comparison with REAL data
      _LessonStep(
        textParts: [
          l10n.tr('dori_harmonics_instruments_1'),
          l10n.tr('dori_harmonics_instruments_2_new'),
          l10n.tr('dori_harmonics_instruments_3'),
        ],
        mood: AvatarMood.excited,
        showAnimation: true,
        animationType: _AnimationType.instrumentCompare,
      ),
      // Step 5: Effects introduction (NEW)
      _LessonStep(
        textParts: [
          l10n.tr('dori_harmonics_effects_1'),
          l10n.tr('dori_harmonics_effects_2'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _AnimationType.effectsPreview,
      ),
      // Step 6: Mixer intro
      _LessonStep(
        textParts: [
          l10n.tr('dori_harmonics_mixer_1'),
          l10n.tr('dori_harmonics_mixer_2'),
        ],
        mood: AvatarMood.proud,
        showAnimation: true,
        animationType: _AnimationType.mixerPreview,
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
    _initAudio();
    _initAnimations();
    _setupScrollListener();
    _parseInitialSlide();
    _setupBleListeners();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _avatarKey.currentState?.startWaving();
      _triggerDoriSpeech();
      _updateScrollIndicators();
    });
  }

  /// Setup BLE listeners for STEAMflow mode
  void _setupBleListeners() {
    _isDeviceConnected = BleController.I.status == AppBleStatus.connected;

    _bleStatusSub = BleController.I.statusStream.listen((status) {
      if (mounted) {
        final wasConnected = _isDeviceConnected;
        setState(() {
          _isDeviceConnected = status == AppBleStatus.connected;
        });
        // Disable steamflow mode if device disconnects
        if (wasConnected && !_isDeviceConnected && _steamflowModeEnabled) {
          _toggleSteamflowMode();
        }
      }
    });
  }

  /// Toggle STEAMflow try-out mode
  void _toggleSteamflowMode() {
    AppHaptics.medium();
    setState(() {
      _steamflowModeEnabled = !_steamflowModeEnabled;
      if (!_steamflowModeEnabled) {
        // Stop any playing tones when disabling
        _audioEngine?.stopCustomHarmonics();
        _currentPlayingTone = null;
      }
    });
  }

  /// Play a tone with current harmonic settings (called by TonePlayerWidget)
  void _playHarmonicTone(String tone) {
    final frequency = _getToneFrequency(tone);
    if (frequency == null) return;

    setState(() {
      _currentPlayingTone = tone;
    });

    // Build effect options from current toggle states
    final effects = AudioEffectOptions(
      beating: _effectBeating,
      inharmonicity: _effectInharmonicity,
      attackSweep: _effectAttackSweep,
      breathNoise: _effectBreathNoise,
    );

    // Play with user's harmonic settings in sustained mode
    _audioEngine?.playCustomHarmonicsWithEffects(
      frequency,
      _harmonicLevels,
      effects: effects,
      volume: 0.7,
      durationMs: 0,
      sustained: true,
    );
  }

  /// Stop a harmonic tone (called by TonePlayerWidget)
  void _stopHarmonicTone(String tone) {
    _audioEngine?.stopCustomHarmonics();
    if (_currentPlayingTone == tone) {
      setState(() {
        _currentPlayingTone = null;
      });
    }
  }

  /// Get frequency for a tone name
  double? _getToneFrequency(String tone) {
    const frequencies = {
      'C3': 130.81,
      'D3': 146.83,
      'E3': 164.81,
      'F3': 174.61,
      'G3': 196.00,
      'A3': 220.00,
      'H3': 246.94,
      'C4': 261.63,
      'D4': 293.66,
      'E4': 329.63,
      'F4': 349.23,
      'G4': 392.00,
      'A4': 440.00,
      'H4': 493.88,
    };
    return frequencies[tone];
  }

  /// Parse the initialSlide parameter and set appropriate state
  void _parseInitialSlide() {
    final slide = widget.initialSlide;
    if (slide == null || slide.isEmpty) return;

    // Check for exercise (single URL for all exercise stages)
    if (slide == 'exercise') {
      _showExercise = true;
      _exerciseStage = 0;
      _currentStep = _lessonSteps.length - 1;
      _currentTextPart = _lessonSteps[_currentStep].textParts.length - 1;
      return;
    }

    // Try to parse as lesson step number (1-indexed)
    final stepNum = int.tryParse(slide);
    if (stepNum != null && stepNum >= 1 && stepNum <= _lessonSteps.length) {
      _currentStep = stepNum - 1; // Convert to 0-indexed
      _currentTextPart = 0;
      _showExercise = false;
    }
  }

  /// Update URL to reflect current slide state
  void _updateUrl() {
    if (!mounted) return;

    String slideParam;
    if (_showExercise) {
      // Exercise - single URL for all stages
      slideParam = 'exercise';
    } else {
      // Lesson step (1-indexed for URL)
      slideParam = '${_currentStep + 1}';
    }

    // Update URL without triggering navigation
    context.go('/learn/intermediate/harmonics/$slideParam');
  }

  void _setupScrollListener() {
    _scrollController.addListener(_updateScrollIndicators);
  }

  void _updateScrollIndicators() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final canUp = position.pixels > 10;
    final canDown = position.pixels < position.maxScrollExtent - 10;
    if (canUp != _canScrollUp || canDown != _canScrollDown) {
      setState(() {
        _canScrollUp = canUp;
        _canScrollDown = canDown;
      });
    }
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

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();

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

    _waveAnimation = Tween<double>(begin: 0, end: 2 * math.pi).animate(
      CurvedAnimation(parent: _waveController, curve: Curves.linear),
    );

    _fadeController.forward();
    _slideController.forward();
  }

  Future<void> _initAudio() async {
    _audioEngine = audio_engine.createAudioEngine();
    await AudioService.instance.ensureInitialized();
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
        _updateUrl(); // Update URL for new step
        Future.delayed(
            const Duration(milliseconds: 100), _updateScrollIndicators);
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
        _updateUrl(); // Update URL for previous step
        Future.delayed(
            const Duration(milliseconds: 100), _updateScrollIndicators);
      });

      _slideController.forward(from: 0);
    }
  }

  void _goBackFromExercise() {
    AppHaptics.light();
    setState(() {
      _showExercise = false;
      // Go to the last step (mixer intro)
      _currentStep = _lessonSteps.length - 1;
      _currentTextPart = _lessonSteps[_currentStep].textParts.length - 1;
    });
    _triggerDoriSpeech();
    _updateUrl(); // Update URL to lesson step
  }

  void _startExercise() {
    AppHaptics.medium();
    setState(() {
      _showExercise = true;
      _exerciseStage = 0;
      _pianoChallengePassed = false;
      _fluteChallengePassed = false;
      _currentMood = AvatarMood.encouraging;
    });
    _avatarKey.currentState?.startSpeaking(
      LocalizationService.instance.tr('dori_harmonics_exercise_start'),
    );
    _updateUrl(); // Update URL to freeplay

    LearningProgressService.instance.startExercise(
      exerciseId: 'harmonics',
      levelId: 'mittelstufe',
    );
  }

  void _completeExercise() {
    AppHaptics.success();
    setState(() {
      _exerciseCompleted = true;
      _currentMood = AvatarMood.celebrating;
    });
    _avatarKey.currentState?.startWaving();

    LearningProgressService.instance.completeExercise(
      exerciseId: 'harmonics',
      levelId: 'mittelstufe',
    );
  }

  // Load presets with real instrument data
  void _loadPianoPreset() {
    setState(() {
      _harmonicLevels = List.from(_pianoHarmonicProfile);
      _effectBeating = true;
      _effectInharmonicity = true;
      _effectAttackSweep = true;
      _effectBreathNoise = false;
      _selectedInstrument = 'piano';
      _fundamentalFrequency = 261.0;
    });
  }

  void _loadFlutePreset() {
    setState(() {
      _harmonicLevels = List.from(_fluteHarmonicProfile);
      _effectBeating = false;
      _effectInharmonicity = false;
      _effectAttackSweep = false;
      _effectBreathNoise = true;
      _selectedInstrument = 'flute';
      _fundamentalFrequency = 440.0;
    });
  }

  // Get frequencies for a given fundamental (uses real piano data when available)
  // ignore: unused_element
  List<double> _getFrequenciesForFundamental(double f0, {String? noteName}) {
    // If a specific note is requested and we have piano data, use it
    if (noteName != null && _pianoToneFreqs.containsKey(noteName)) {
      return _pianoToneFreqs[noteName]!.map((f) => f.toDouble()).toList();
    }
    // Otherwise, use standard harmonic series
    return List.generate(8, (i) => f0 * (i + 1));
  }

  Future<void> _playHarmonicSound() async {
    if (_isPlayingSound) return;

    AppHaptics.light();
    setState(() => _isPlayingSound = true);

    // Build effect options from current toggle states
    final effects = AudioEffectOptions(
      beating: _effectBeating,
      inharmonicity: _effectInharmonicity,
      attackSweep: _effectAttackSweep,
      breathNoise: _effectBreathNoise,
    );

    // Play custom harmonics with user-defined levels AND effects
    await _audioEngine?.playCustomHarmonicsWithEffects(
      _fundamentalFrequency,
      _harmonicLevels,
      effects: effects,
      volume: 0.7,
      durationMs: 1500,
    );

    await Future.delayed(const Duration(milliseconds: 1600));

    setState(() => _isPlayingSound = false);
  }

  Future<void> _playInstrument(String instrument) async {
    if (_isPlayingSound) return;

    AppHaptics.light();
    setState(() {
      _selectedInstrument = instrument;
      _isPlayingSound = true;
    });

    // Use REAL instrument profiles from HTML files
    final profile =
        instrument == 'piano' ? _pianoHarmonicProfile : _fluteHarmonicProfile;

    _fundamentalFrequency = instrument == 'piano' ? 261.0 : 440.0;

    // Use the EXACT effects from the HTML files
    // Piano: beating (+0.5 Hz), inharmonicity, attack sweep
    // Flute: breath noise, no beating/inharmonicity
    final effects = instrument == 'piano'
        ? AudioEffectOptions.piano
        : AudioEffectOptions.flute;

    await _audioEngine?.playCustomHarmonicsWithEffects(
      _fundamentalFrequency,
      profile,
      effects: effects,
      volume: 0.7,
      durationMs: 1500,
    );

    await Future.delayed(const Duration(milliseconds: 1600));

    setState(() => _isPlayingSound = false);
  }

  // Calculate how close user's harmonics are to target (0.0 = perfect, 1.0 = completely off)
  // ignore: unused_element
  double _calculateHarmonicDistance(List<double> target) {
    double totalDistance = 0;
    for (int i = 0; i < _harmonicLevels.length && i < target.length; i++) {
      totalDistance += (_harmonicLevels[i] - target[i]).abs();
    }
    return totalDistance / _harmonicLevels.length;
  }

  // Get accuracy for a specific harmonic (0.0 = perfect match, 1.0 = completely off)
  double _getHarmonicAccuracy(int index, List<double> target) {
    if (index >= target.length) return 1.0;
    return (_harmonicLevels[index] - target[index]).abs();
  }

  // Check if effects match target
  bool _checkEffectsMatch(Map<String, bool> targetEffects) {
    return _effectBeating == targetEffects['beating'] &&
        _effectInharmonicity == targetEffects['inharmonicity'] &&
        _effectAttackSweep == targetEffects['attackSweep'] &&
        _effectBreathNoise == targetEffects['breathNoise'];
  }

  // Check if piano challenge is passed (all harmonics + effects correct)
  bool _checkPianoChallenge() {
    final target = _pianoHarmonicProfile;
    const threshold = 0.15; // 15% tolerance
    // Check harmonics
    for (int i = 0; i < _harmonicLevels.length && i < target.length; i++) {
      if ((_harmonicLevels[i] - target[i]).abs() > threshold) {
        return false;
      }
    }
    // Check effects
    return _checkEffectsMatch(_pianoTargetEffects);
  }

  // Check if flute challenge is passed (all harmonics + effects correct)
  bool _checkFluteChallenge() {
    final target = _fluteHarmonicProfile;
    const threshold = 0.15; // 15% tolerance
    // Check harmonics
    for (int i = 0; i < _harmonicLevels.length && i < target.length; i++) {
      if ((_harmonicLevels[i] - target[i]).abs() > threshold) {
        return false;
      }
    }
    // Check effects
    return _checkEffectsMatch(_fluteTargetEffects);
  }

  // Get color for slider based on accuracy (green = good, yellow = close, red = off)
  // Using 3% tolerance for green (perfect)
  Color _getAccuracyColor(int index, List<double> target) {
    final accuracy = _getHarmonicAccuracy(index, target);
    if (accuracy <= 0.06) {
      return const Color(0xFF4CAF50); // Perfect - green (within 6%)
    } else if (accuracy <= 0.15) {
      return const Color(0xFFFFEB3B); // Close - yellow
    } else if (accuracy <= 0.30) {
      return const Color(0xFFFF9800); // Getting there - orange
    } else {
      return const Color(0xFFF44336); // Off - red
    }
  }

  // Get direction for slider when in yellow/orange state
  // Returns: 1 = needs to go up, -1 = needs to go down, 0 = no direction needed
  int _getAccuracyDirection(int index, List<double> target) {
    if (index >= target.length) return 0;
    final diff = target[index] - _harmonicLevels[index];
    if (diff > 0.06) return 1;  // Target is higher, need to go up
    if (diff < -0.06) return -1; // Target is lower, need to go down
    return 0; // Close enough
  }

  // Continue to next stage
  void _continueToNextStage() {
    AppHaptics.success();
    setState(() {
      if (_exerciseStage == 0) {
        // From free play to piano challenge
        _exerciseStage = 1;
        // Reset sliders for the challenge
        _harmonicLevels = [0.5, 0.3, 0.2, 0.15, 0.1, 0.08, 0.05, 0.03];
        // Reset effects to OFF for piano challenge
        _effectBeating = false;
        _effectInharmonicity = false;
        _effectAttackSweep = false;
        _effectBreathNoise = false;
        // Reset challenge results visibility
        _showChallengeResults = false;
      } else if (_exerciseStage == 1 && _pianoChallengePassed) {
        // From piano to flute challenge
        _exerciseStage = 2;
        // Reset sliders for flute challenge
        _harmonicLevels = [0.5, 0.3, 0.2, 0.15, 0.1, 0.08, 0.05, 0.03];
        // Reset effects to OFF for flute challenge
        _effectBeating = false;
        _effectInharmonicity = false;
        _effectAttackSweep = false;
        _effectBreathNoise = false;
        _fluteChallengePassed = false;
        // Reset challenge results visibility
        _showChallengeResults = false;
      } else if (_exerciseStage == 2 && _fluteChallengePassed) {
        // Complete!
        _completeExercise();
      }
    });
    // Note: URL stays as /exercise for all stages
  }

  // Back to previous stage
  void _goBackToPreviousStage() {
    AppHaptics.light();
    setState(() {
      if (_exerciseStage > 0) {
        _exerciseStage--;
        // Reset challenge results visibility
        _showChallengeResults = false;
      }
    });
    // Note: URL stays as /exercise for all stages
  }

  // Helper for effect toggle chips
  Widget _buildEffectToggle(
      String label, bool value, ValueChanged<bool> onChanged, IconData icon) {
    return FilterChip(
      selected: value,
      onSelected: (v) {
        AppHaptics.light();
        onChanged(v);
      },
      avatar: Icon(
        icon,
        size: 16,
        color: value ? const Color(0xFF9F6BFF) : Colors.white54,
      ),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: value ? const Color(0xFF9F6BFF) : Colors.white70,
        ),
      ),
      backgroundColor: Colors.white.withValues(alpha: 0.06),
      selectedColor: const Color(0xFF9F6BFF).withValues(alpha: 0.2),
      checkmarkColor: const Color(0xFF9F6BFF),
      side: BorderSide(
        color: value
            ? const Color(0xFF9F6BFF).withValues(alpha: 0.5)
            : Colors.white.withValues(alpha: 0.1),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    );
  }

  // Helper for challenge effect toggle with accuracy coloring
  Widget _buildChallengeEffectToggle(
    String label,
    bool value,
    bool targetValue,
    ValueChanged<bool> onChanged,
    IconData icon,
  ) {
    final isCorrect = value == targetValue;
    final Color accentColor =
        isCorrect ? const Color(0xFF4CAF50) : const Color(0xFFF44336);

    return FilterChip(
      selected: value,
      onSelected: (v) {
        AppHaptics.light();
        onChanged(v);
      },
      avatar: Icon(
        icon,
        size: 16,
        color: value ? accentColor : Colors.white54,
      ),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: value ? accentColor : Colors.white70,
        ),
      ),
      backgroundColor: Colors.white.withValues(alpha: 0.06),
      selectedColor: accentColor.withValues(alpha: 0.2),
      checkmarkColor: accentColor,
      side: BorderSide(
        color: isCorrect
            ? accentColor.withValues(alpha: 0.5)
            : (value
                ? const Color(0xFFF44336).withValues(alpha: 0.5)
                : Colors.white.withValues(alpha: 0.1)),
        width: isCorrect ? 2 : 1,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    );
  }

  // Build explanation popup for an effect (German only) - Speech bubble style
  Widget _buildEffectExplanationPopup(String effectId) {
    final description = _effectExplanationsDE[effectId] ?? '';
    if (description.isEmpty) return const SizedBox.shrink();

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          // Speech bubble pointer (triangle pointing up)
          Padding(
            padding: EdgeInsets.only(
              left: _getPointerOffset(effectId),
            ),
            child: CustomPaint(
              size: const Size(16, 8),
              painter: _SpeechBubblePointerPainter(
                color: AppTheme.accentPurple.withValues(alpha: 0.12),
                borderColor: AppTheme.accentPurple.withValues(alpha: 0.3),
              ),
            ),
          ),
          // Speech bubble body
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.accentPurple.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppTheme.accentPurple.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Small Dóri avatar
                ClipOval(
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppTheme.accentPurple.withValues(alpha: 0.2),
                    ),
                    child: AppAvatar(
                      mood: AvatarMood.happy,
                      size: 32,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Explanation text
                Expanded(
                  child: Text(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.85),
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Close button
                GestureDetector(
                  onTap: () {
                    AppHaptics.light();
                    setState(() => _openEffectExplanation = null);
                  },
                  child: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Calculate pointer offset based on which effect button is selected
  double _getPointerOffset(String effectId) {
    switch (effectId) {
      case 'beating':
        return 40.0;
      case 'inharmonicity':
        return 130.0;
      case 'attack':
        return 230.0;
      case 'breath':
        return 320.0;
      default:
        return 40.0;
    }
  }

  // Get exercise instruction based on stage
  String _getExerciseInstruction(LocalizationService l10n) {
    switch (_exerciseStage) {
      case 1:
        return 'Stelle die Regler so ein, dass der Klang wie ein Klavier klingt. Höre dir den Klang an und überprüfe dein Ergebnis.';
      case 2:
        return 'Stelle die Regler so ein, dass der Klang wie eine Flöte klingt. Höre dir den Klang an und überprüfe dein Ergebnis.';
      default:
        return l10n.tr('free_play_description');
    }
  }

  @override
  void dispose() {
    _bleStatusSub?.cancel();
    _scrollController.removeListener(_updateScrollIndicators);
    _scrollController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _waveController.dispose();
    _audioEngine?.dispose();
    super.dispose();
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
                        : _buildExerciseView())
                    : _buildLessonView(),
              ),
              if (_showExercise && !_exerciseCompleted) _buildExerciseBottomBar(),
              if (!_showExercise) _buildBottomNavigation(hasBottomNavbar),
            ],
          ),
        ),
      ),
    );
  }

  /// Persistent BLE + tone player bar during exercise (always visible, plays real-time current settings).
  Widget _buildExerciseBottomBar() {
    final l10n = LocalizationService.instance;
    final accentColor = const Color(0xFF00D9FF);
    final isConnected = _isDeviceConnected;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0A0A),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // BLE status row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isConnected
                      ? accentColor.withValues(alpha: 0.12)
                      : Colors.orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isConnected
                      ? Icons.bluetooth_connected_rounded
                      : Icons.bluetooth_disabled_rounded,
                  size: 18,
                  color: isConnected ? accentColor : Colors.orange,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.tr('try_on_steamflow'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isConnected ? accentColor : Colors.white,
                      ),
                    ),
                    Text(
                      isConnected
                          ? l10n.tr('steamflow_mode_description')
                          : l10n.tr('connect_to_try_steamflow'),
                      style: TextStyle(
                        fontSize: 11,
                        color: isConnected
                            ? Colors.white.withValues(alpha: 0.5)
                            : Colors.orange.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              if (isConnected)
                Transform.scale(
                  scale: 0.85,
                  child: Switch(
                    value: _steamflowModeEnabled,
                    onChanged: (value) => _toggleSteamflowMode(),
                    activeThumbColor: accentColor,
                    activeTrackColor: accentColor.withValues(alpha: 0.3),
                  ),
                )
              else
                TextButton(
                  onPressed: () => context.go('/control'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.orange,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  child: Text(
                    l10n.tr('connect'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Tone player: always visible during exercise, plays current harmonic settings in real time
          TonePlayerWidget(
            isVisible: widget.isVisible,
            showLabels: true,
            showWaveform: false,
            showLiveDistances: true,
            enhancedMode: false,
            useCustomAudio: true,
            customOnTonePlay: _playHarmonicTone,
            customOnToneStop: _stopHarmonicTone,
          ),
        ],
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
                  l10n.tr('harmonics_title'),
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
                      color: Colors.white.withValues(alpha: 0.5),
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
                  ? const Color(0xFF9F6BFF)
                  : isPast
                      ? const Color(0xFF9F6BFF).withValues(alpha: 0.6)
                      : Colors.white.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(5),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: const Color(0xFF9F6BFF).withValues(alpha: 0.4),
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

        // Calculate EXACT space needed for side-by-side layout
        // Left panel: 400px min, Right panel: 450px min when animation, Gap: 50px, Padding: 48px
        final minLeftPanel = 380.0;
        final minRightPanel = hasAnimation ? 420.0 : 0.0;
        final gapAndPadding = hasAnimation ? 100.0 : 48.0;
        final totalMinWidth = minLeftPanel + minRightPanel + gapAndPadding;
        final minHeight = 480.0;

        // STRICT check: only use side-by-side if we have PLENTY of space
        final canUseSideBySide =
            availableWidth >= totalMinWidth && availableHeight >= minHeight;

        // Make the entire content scrollable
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
                    height: availableHeight - 80, // Account for progress dots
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

  // Wide screen layout: Speech bubble above avatar on left, animation on right
  // Uses Flexible widgets to NEVER overflow
  Widget _buildWideScreenLayout(_LessonStep step, BoxConstraints constraints) {
    final hasAnimation = step.showAnimation;
    final availableHeight = constraints.maxHeight;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left side: Speech bubble ABOVE avatar - uses Flexible to never overflow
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
                        // Speech bubble ABOVE avatar with tail pointing down
                        _buildSpeechBubbleWithTailDown(),
                        const SizedBox(height: 8),
                        // Avatar below speech bubble
                        AppAvatar(
                          key: _avatarKey,
                          size: 110,
                          mood: _currentMood,
                          showSpeechBubble: false,
                          enableInteractions: true,
                          currentPage: 'Learn - Mittelstufe',
                          currentExercise: 'Harmonics',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Divider/spacer when animation present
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
                    Colors.white.withValues(alpha: 0.0),
                    Colors.white.withValues(alpha: 0.1),
                    Colors.white.withValues(alpha: 0.1),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                  stops: const [0.0, 0.2, 0.8, 1.0],
                ),
              ),
            ),
            const SizedBox(width: 16),
            // Right side: Animation area - uses Flexible to never overflow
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

  // Mobile layout content: Returns content for scrollable parent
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
                currentExercise: 'Harmonics',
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

  // Mobile layout: Original vertical layout (kept for compatibility)
  // ignore: unused_element
  Widget _buildMobileLayout(_LessonStep step) {
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification is ScrollUpdateNotification) {
              _updateScrollIndicators();
            }
            return false;
          },
          child: SingleChildScrollView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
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
                      currentExercise: 'Harmonics',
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
          ),
        ),
        if (_canScrollUp)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppTheme.surfaceColor,
                      AppTheme.surfaceColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (_canScrollDown)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      AppTheme.surfaceColor,
                      AppTheme.surfaceColor.withValues(alpha: 0.0),
                    ],
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Colors.white.withValues(alpha: 0.4),
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // Compact speech bubble for wide screen (no tail, positioned next to avatar)
  // ignore: unused_element
  Widget _buildSpeechBubbleCompact() {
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
                begin: const Offset(0.03, 0.015),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: const Cubic(0.0, 0.0, 0.2, 1.0),
              )),
              child: child,
            ),
          );
        },
        child: Container(
          key: ValueKey('step_compact_$_currentStep'),
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF242424),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.accentPurple.withValues(alpha: 0.15),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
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
                      'text_compact_${_currentStep}_$_currentTextPart'),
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
                          color: const Color(0xFF9F6BFF).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${_currentTextPart + 1}/$totalParts',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.5),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.touch_app_rounded,
                              size: 12,
                              color: Colors.white.withValues(alpha: 0.5),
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
      ),
    );
  }

  // Speech bubble with tail pointing DOWN (for wide screen - bubble above avatar)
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
            // Main bubble
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12), // Space for tail
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF242424),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppTheme.accentPurple.withValues(alpha: 0.15),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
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
                              color: const Color(0xFF9F6BFF).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_currentTextPart + 1}/$totalParts',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white.withValues(alpha: 0.5),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.touch_app_rounded,
                                  size: 12,
                                  color: Colors.white.withValues(alpha: 0.5),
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
            // Tail pointing down (towards avatar's mouth)
            Positioned(
              bottom: 0,
              child: CustomPaint(
                size: const Size(20, 14),
                painter: _BubbleTailDownPainter(
                  fillColor: const Color(0xFF242424),
                  borderColor: AppTheme.accentPurple.withValues(alpha: 0.15),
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
                begin: const Offset(0.03, 0.015),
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
                  color: AppTheme.accentPurple.withValues(alpha: 0.15),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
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
                                      ? const Color(0xFF9F6BFF).withValues(alpha: 0.5)
                                      : Colors.white.withValues(alpha: 0.15),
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
                            color: const Color(0xFF9F6BFF).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                LocalizationService.instance.tr('tap_continue'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF9F6BFF),
                                  fontWeight: FontWeight.w500,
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
            Positioned(
              bottom: -14,
              left: 0,
              right: 0,
              child: Center(
                child: CustomPaint(
                  size: const Size(28, 16),
                  painter: _BubbleTailPainter(
                    fillColor: const Color(0xFF242424),
                    borderColor: AppTheme.accentPurple.withValues(alpha: 0.15),
                  ),
                ),
              ),
            ),
          ],
        ),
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
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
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

  Widget _buildAnimationArea(_LessonStep step) {
    switch (step.animationType) {
      case _AnimationType.stringVibration:
        return _buildStringVibrationAnimation();
      case _AnimationType.harmonicModes:
        return _buildHarmonicModesAnimation();
      case _AnimationType.spectrumExplain:
        return _buildSpectrumExplanation();
      case _AnimationType.instrumentCompare:
        return _buildInstrumentComparison();
      case _AnimationType.effectsPreview:
        return _buildEffectsPreview();
      case _AnimationType.mixerPreview:
        return _buildMixerPreview();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildStringVibrationAnimation() {
    final l10n = LocalizationService.instance;
    return AnimatedBuilder(
      animation: _waveAnimation,
      builder: (context, child) {
        return Container(
          height: 200,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF9F6BFF).withValues(alpha: 0.2),
              width: 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                l10n.tr('fundamental_frequency'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.9),
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: CustomPaint(
                  size: const Size(double.infinity, 100),
                  painter: _StringVibrationPainter(
                    animation: _waveAnimation.value,
                    mode: 1,
                    color: const Color(0xFF9F6BFF),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: _playHarmonicSound,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF9F6BFF).withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF9F6BFF).withValues(alpha: 0.4),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isPlayingSound
                            ? Icons.volume_up_rounded
                            : Icons.play_arrow_rounded,
                        color: const Color(0xFF9F6BFF),
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _isPlayingSound
                            ? l10n.tr('playing')
                            : l10n.tr('listen'),
                        style: const TextStyle(
                          color: Color(0xFF9F6BFF),
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHarmonicModesAnimation() {
    final l10n = LocalizationService.instance;
    // Labels: Grundfrequenz, 1. Oberschwingung, 2. Oberschwingung, etc.
    final labels = [
      l10n.tr('fundamental'),
      '1. ${l10n.tr('overtone')}',
      '2. ${l10n.tr('overtone')}',
      '3. ${l10n.tr('overtone')}',
    ];
    // Example frequencies (multiples of 100 Hz for clarity)
    final exampleFreqs = [100, 200, 300, 400];

    return AnimatedBuilder(
      animation: _waveAnimation,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF9F6BFF).withValues(alpha: 0.2),
              width: 1,
            ),
          ),
          child: Column(
            children: [
              for (int i = 0; i < 4; i++) ...[
                Row(
                  children: [
                    SizedBox(
                      width: 140,
                      child: Text(
                        labels[i],
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withValues(alpha: 0.85),
                          fontWeight:
                              i == 0 ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: CustomPaint(
                          size: const Size(double.infinity, 50),
                          painter: _StringVibrationPainter(
                            animation: _waveAnimation.value,
                            mode: i + 1,
                            color: _getIntensityColor(1.0 - (i * 0.2)),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 75,
                      child: Text(
                        '${exampleFreqs[i]} Hz',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
                if (i < 3) const SizedBox(height: 12),
              ],
            ],
          ),
        );
      },
    );
  }

  // Color that gets more intense with higher values
  Color _getIntensityColor(double intensity) {
    // From soft purple to bright pink based on intensity
    final hue = 280 - (intensity * 50); // 280 (purple) to 230 (pink-purple)
    final saturation = 0.4 + (intensity * 0.5); // 0.4 to 0.9
    final lightness = 0.3 + (intensity * 0.4); // 0.3 to 0.7
    return HSLColor.fromAHSL(1.0, hue, saturation, lightness).toColor();
  }

  Widget _buildSpectrumExplanation() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF9F6BFF).withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          // IMPROVED spectrum with full labels and intensity-based colors
          SizedBox(
            height: 240,
            child: CustomPaint(
              size: const Size(double.infinity, 240),
              painter: _ImprovedSpectrumPainter(
                harmonicLevels: const [
                  1.0,
                  0.5,
                  0.3,
                  0.2,
                  0.15,
                  0.1,
                  0.08,
                  0.05
                ],
                fundamentalHz: 100.0, // Example frequency
                showFullLabels: true,
              ),
            ),
          ),
          const SizedBox(height: 20),
          // Axis explanations
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.1),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.arrow_forward,
                        size: 20, color: Colors.white.withValues(alpha: 0.7)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.tr('frequency_axis_explanation'),
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withValues(alpha: 0.85),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.arrow_upward,
                        size: 20, color: Colors.white.withValues(alpha: 0.7)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.tr('intensity_axis_explanation'),
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withValues(alpha: 0.85),
                          height: 1.4,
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
    );
  }

  Widget _buildInstrumentComparison() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF9F6BFF).withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildInstrumentButton('piano', '🎹', l10n.tr('piano')),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildInstrumentButton('flute', '🎵', l10n.tr('flute')),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // Real spectrum with actual instrument values
          SizedBox(
            height: 220,
            child: CustomPaint(
              size: const Size(double.infinity, 220),
              painter: _ImprovedSpectrumPainter(
                harmonicLevels: _instrumentProfiles[_selectedInstrument]!,
                fundamentalHz: _selectedInstrument == 'piano' ? 261.0 : 440.0,
                showFullLabels: true,
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Info about effects used
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF9F6BFF).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF9F6BFF).withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline,
                    size: 20, color: Color(0xFF9F6BFF)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _selectedInstrument == 'piano'
                        ? l10n.tr('piano_effects_hint')
                        : l10n.tr('flute_effects_hint'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF9F6BFF),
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

  Widget _buildInstrumentButton(String id, String emoji, String label) {
    final isSelected = _selectedInstrument == id;
    return GestureDetector(
      onTap: () => _playInstrument(id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF9F6BFF).withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF9F6BFF)
                : Colors.white.withValues(alpha: 0.15),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF9F6BFF).withValues(alpha: 0.2),
                    blurRadius: 12,
                    spreadRadius: 0,
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 40)),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected
                    ? const Color(0xFF9F6BFF)
                    : Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Effects preview (NEW step)
  Widget _buildEffectsPreview() {
    final l10n = LocalizationService.instance;
    final effects = [
      _EffectInfo(
        id: 'beating',
        name: l10n.tr('effect_beating'),
        description: l10n.tr('effect_beating_desc'),
        icon: Icons.waves,
      ),
      _EffectInfo(
        id: 'inharmonicity',
        name: l10n.tr('effect_inharmonicity'),
        description: l10n.tr('effect_inharmonicity_desc'),
        icon: Icons.music_note,
      ),
      _EffectInfo(
        id: 'attack',
        name: l10n.tr('effect_attack'),
        description: l10n.tr('effect_attack_desc'),
        icon: Icons.flash_on,
      ),
      _EffectInfo(
        id: 'breath',
        name: l10n.tr('effect_breath'),
        description: l10n.tr('effect_breath_desc'),
        icon: Icons.air,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF9F6BFF).withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.tr('audio_effects'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children:
                effects.map((effect) => _buildEffectChip(effect)).toList(),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.tr('effects_later_explanation'),
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.6),
              fontStyle: FontStyle.italic,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEffectChip(_EffectInfo effect) {
    return Tooltip(
      message: effect.description,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF9F6BFF).withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: const Color(0xFF9F6BFF).withValues(alpha: 0.4),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(effect.icon, size: 20, color: const Color(0xFF9F6BFF)),
            const SizedBox(width: 8),
            Text(
              effect.name,
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF9F6BFF),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMixerPreview() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF9F6BFF).withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            l10n.tr('harmonic_mixer'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 170,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(8, (index) {
                final intensity = _harmonicLevels[index];
                // Intensity-based color
                final baseHue = 270.0 + (index / 7) * 50;
                final saturation = 0.5 + (intensity * 0.5);
                final lightness = 0.35 + (intensity * 0.3);
                final color =
                    HSLColor.fromAHSL(1.0, baseHue % 360, saturation, lightness)
                        .toColor();

                // Full label
                String label;
                if (index == 0) {
                  label = l10n.tr('fundamental_short');
                } else {
                  label = '$index. ${l10n.tr('overtone_short')}';
                }

                return Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          width: 28,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.bottomCenter,
                            heightFactor: intensity,
                            child: Container(
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: color
                                        .withValues(alpha: 0.3 + intensity * 0.3),
                                    blurRadius: 10,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.75),
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseView() {
    final l10n = LocalizationService.instance;

    // Determine target profile and challenge state for current stage
    List<double>? targetProfile;
    bool showAccuracyColors = false;
    bool challengePassed = false;

    if (_exerciseStage == 1) {
      targetProfile = _pianoHarmonicProfile;
      // Only show accuracy colors after "Überprüfen" button is clicked
      showAccuracyColors = _showChallengeResults;
      _pianoChallengePassed = _checkPianoChallenge();
      challengePassed = _pianoChallengePassed;
    } else if (_exerciseStage == 2) {
      targetProfile = _fluteHarmonicProfile;
      // Only show accuracy colors after "Überprüfen" button is clicked
      showAccuracyColors = _showChallengeResults;
      _fluteChallengePassed = _checkFluteChallenge();
      challengePassed = _fluteChallengePassed;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.maxHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
              child: Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 700),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Clean header with back button and stage info
                      _buildExerciseHeader(l10n),
                      const SizedBox(height: 20),

                      // Elegant stage progress indicator
                      _buildModernStageProgress(l10n),
                      const SizedBox(height: 24),

                      // Stage-specific content in clean cards
                      if (_exerciseStage == 0) ...[
                        // FREE PLAY STAGE
                        _buildModernFreePlayContent(l10n),
                      ] else if (_exerciseStage == 1) ...[
                        // PIANO CHALLENGE STAGE
                        _buildModernChallengeContent(
                          l10n,
                          instrumentName: l10n.tr('piano'),
                          icon: Icons.piano,
                          targetProfile: targetProfile!,
                          targetEffects: _pianoTargetEffects,
                          challengePassed: challengePassed,
                        ),
                      ] else if (_exerciseStage == 2) ...[
                        // FLUTE CHALLENGE STAGE
                        _buildModernChallengeContent(
                          l10n,
                          instrumentName: l10n.tr('flute'),
                          icon: Icons.music_note,
                          targetProfile: targetProfile!,
                          targetEffects: _fluteTargetEffects,
                          challengePassed: challengePassed,
                        ),
                      ],

                      const SizedBox(height: 28),

                      // Section: Harmonic Mixer with Überprüfen button
                      Row(
                        children: [
                          Expanded(
                            child: _buildSectionHeader(
                              l10n.tr('harmonic_mixer'),
                              Icons.tune_rounded,
                            ),
                          ),
                          // Überprüfen button inline - only in challenge mode before checking
                          if ((_exerciseStage == 1 || _exerciseStage == 2) && !_showChallengeResults)
                            _buildInlineCheckButton(),
                          // Nochmal versuchen button inline - after checking if not passed
                          if (_showChallengeResults && !challengePassed)
                            _buildInlineTryAgainButton(),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildModernHarmonicSliders(
                        l10n,
                        targetProfile: targetProfile,
                        showAccuracyColors: showAccuracyColors,
                      ),
                      const SizedBox(height: 28),

                      // Section: Spectrum Visualization
                      _buildSectionHeader(
                        l10n.tr('spectrum_view'),
                        Icons.equalizer_rounded,
                      ),
                      const SizedBox(height: 12),
                      _buildModernSpectrumCard(),
                      const SizedBox(height: 28),

                      // Play & Action buttons in a clean footer
                      _buildExerciseFooter(l10n, challengePassed),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ===================== REDESIGNED EXERCISE UI COMPONENTS =====================

  // Clean exercise header with back navigation
  Widget _buildExerciseHeader(LocalizationService l10n) {
    return Row(
      children: [
        // Back button - subtle and clean
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: _exerciseStage > 0 ? _goBackToPreviousStage : _goBackFromExercise,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.arrow_back_rounded,
                    size: 18,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _exerciseStage > 0 ? l10n.tr('back') : l10n.tr('lesson'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Spacer(),
        // Stage indicator badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.accentPurple.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${_exerciseStage + 1} / 3',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.accentPurple.withValues(alpha: 0.9),
            ),
          ),
        ),
      ],
    );
  }

  // Modern stage progress with elegant design
  Widget _buildModernStageProgress(LocalizationService l10n) {
    final stages = [
      _StageInfo(0, l10n.tr('free_play'), Icons.explore_rounded, AppTheme.accentPurple),
      _StageInfo(1, l10n.tr('piano'), Icons.piano_rounded, const Color(0xFFFF9800)),
      _StageInfo(2, l10n.tr('flute'), Icons.music_note_rounded, const Color(0xFF4CAF50)),
    ];

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: stages.asMap().entries.expand((entry) {
          final index = entry.key;
          final stage = entry.value;
          final isActive = _exerciseStage == stage.index;
          final isCompleted = _exerciseStage > stage.index ||
              (stage.index == 1 && _pianoChallengePassed && _exerciseStage == 1) ||
              (stage.index == 2 && _fluteChallengePassed && _exerciseStage == 2);

          return [
            Expanded(
              flex: 2,
              child: _buildModernStageItem(stage, isActive, isCompleted),
            ),
            if (index < stages.length - 1)
              Expanded(
                flex: 1,
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        isCompleted || _exerciseStage > index
                            ? const Color(0xFF4CAF50).withValues(alpha: 0.6)
                            : Colors.white.withValues(alpha: 0.1),
                        _exerciseStage > index
                            ? const Color(0xFF4CAF50).withValues(alpha: 0.6)
                            : Colors.white.withValues(alpha: 0.1),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
          ];
        }).toList(),
      ),
    );
  }

  Widget _buildModernStageItem(_StageInfo stage, bool isActive, bool isCompleted) {
    final color = isCompleted
        ? const Color(0xFF4CAF50)
        : isActive
            ? stage.color
            : Colors.white.withValues(alpha: 0.4);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: isActive ? color.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isActive ? color.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.05),
              shape: BoxShape.circle,
              border: Border.all(
                color: color.withValues(alpha: isActive ? 0.5 : 0.2),
                width: isActive ? 2 : 1,
              ),
            ),
            child: Icon(
              isCompleted && !isActive ? Icons.check_rounded : stage.icon,
              size: 18,
              color: color,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            stage.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // Section header helper
  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.accentPurple.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 18,
            color: AppTheme.accentPurple.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }

  // Modern spectrum card
  Widget _buildModernSpectrumCard() {
    return Container(
      height: 240,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: CustomPaint(
        size: const Size(double.infinity, 200),
        painter: _ModernSpectrumPainter(
          harmonicLevels: _harmonicLevels,
          fundamentalHz: 200.0,
        ),
      ),
    );
  }

  // Exercise footer with action buttons (tone player is in persistent bottom bar; play there)
  Widget _buildExerciseFooter(LocalizationService l10n, bool challengePassed) {
    return Column(
      children: [
        // Action button - clean design (only show when results are shown or in free play)
        if (_exerciseStage == 0 || (_showChallengeResults && challengePassed))
          _buildModernActionButton(l10n, challengePassed),
      ],
    );
  }
  
  // "Überprüfen" button for checking challenge answers (full width version)
  // ignore: unused_element
  Widget _buildCheckButton(LocalizationService l10n) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF2196F3).withValues(alpha: 0.15),
            const Color(0xFF2196F3).withValues(alpha: 0.08),
          ],
        ),
        border: Border.all(
          color: const Color(0xFF2196F3).withValues(alpha: 0.3),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            AppHaptics.medium();
            setState(() {
              _showChallengeResults = true;
            });
          },
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2196F3).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_outline_rounded,
                    color: Color(0xFF2196F3),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                const Text(
                  'Überprüfen',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2196F3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  
  // "Nochmal versuchen" button for retrying the challenge (full width version)
  // ignore: unused_element
  Widget _buildTryAgainButton(LocalizationService l10n) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [
            const Color(0xFFFF9800).withValues(alpha: 0.15),
            const Color(0xFFFF9800).withValues(alpha: 0.08),
          ],
        ),
        border: Border.all(
          color: const Color(0xFFFF9800).withValues(alpha: 0.3),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            AppHaptics.light();
            setState(() {
              _showChallengeResults = false;
            });
          },
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF9800).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.refresh_rounded,
                    color: Color(0xFFFF9800),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                const Text(
                  'Nochmal versuchen',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFFF9800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Inline compact "Überprüfen" button for placement next to section header
  Widget _buildInlineCheckButton() {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () {
          AppHaptics.medium();
          setState(() {
            _showChallengeResults = true;
          });
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF2196F3).withValues(alpha: 0.2),
                const Color(0xFF2196F3).withValues(alpha: 0.1),
              ],
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: const Color(0xFF2196F3).withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.check_circle_outline_rounded,
                color: Color(0xFF2196F3),
                size: 18,
              ),
              const SizedBox(width: 6),
              const Text(
                'Überprüfen',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF2196F3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  // Inline compact "Nochmal versuchen" button
  Widget _buildInlineTryAgainButton() {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () {
          AppHaptics.light();
          setState(() {
            _showChallengeResults = false;
          });
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFFFF9800).withValues(alpha: 0.2),
                const Color(0xFFFF9800).withValues(alpha: 0.1),
              ],
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: const Color(0xFFFF9800).withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.refresh_rounded,
                color: Color(0xFFFF9800),
                size: 18,
              ),
              const SizedBox(width: 6),
              const Text(
                'Nochmal',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFFF9800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Stage progress indicator
  // ignore: unused_element
  Widget _buildStageProgress(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _buildStageIndicator(0, l10n.tr('free_play'), Icons.tune),
          _buildStageConnector(0),
          _buildStageIndicator(1, l10n.tr('piano'), Icons.piano),
          _buildStageConnector(1),
          _buildStageIndicator(2, l10n.tr('flute'), Icons.music_note),
        ],
      ),
    );
  }

  Widget _buildStageIndicator(int stage, String label, IconData icon) {
    final isActive = _exerciseStage == stage;
    final isCompleted = _exerciseStage > stage ||
        (stage == 1 && _pianoChallengePassed && _exerciseStage == 1) ||
        (stage == 2 && _fluteChallengePassed && _exerciseStage == 2);

    final color = isCompleted
        ? const Color(0xFF4CAF50)
        : isActive
            ? const Color(0xFF9F6BFF)
            : Colors.white38;

    return Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isActive ? 0.2 : 0.1),
              shape: BoxShape.circle,
              border: Border.all(color: color, width: isActive ? 2 : 1),
            ),
            child: Icon(
              isCompleted && !isActive ? Icons.check : icon,
              size: 20,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              color: color,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStageConnector(int beforeStage) {
    final isCompleted = _exerciseStage > beforeStage;
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 20),
        decoration: BoxDecoration(
          color: isCompleted
              ? const Color(0xFF4CAF50)
              : Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
  }

  // ===================== MODERN FREE PLAY CONTENT =====================
  Widget _buildModernFreePlayContent(LocalizationService l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Clean instruction card with glassmorphism effect
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.accentPurple.withValues(alpha: 0.08),
                AppTheme.accentPurple.withValues(alpha: 0.04),
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.accentPurple.withValues(alpha: 0.15),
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
                      color: AppTheme.accentPurple.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.lightbulb_outline_rounded,
                      color: AppTheme.accentPurple,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.tr('explore_mode'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _getExerciseInstruction(l10n),
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withValues(alpha: 0.65),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Quick presets section - cleaner card design
        _buildSectionHeader(l10n.tr('study_presets'), Icons.library_music_rounded),
        const SizedBox(height: 12),
        _buildModernPresetButtons(l10n),
        const SizedBox(height: 20),

        // Audio effects section
        _buildSectionHeader(l10n.tr('audio_effects'), Icons.graphic_eq_rounded),
        const SizedBox(height: 12),
        _buildModernEffectToggles(l10n),
        const SizedBox(height: 20),

        // Save preset section - compact (BLE + tone player are at bottom bar)
        _buildModernSavePresetButton(l10n),
      ],
    );
  }

  // Modern preset buttons
  Widget _buildModernPresetButtons(LocalizationService l10n) {
    return Row(
      children: [
        Expanded(
          child: _buildModernPresetCard(
            label: l10n.tr('piano'),
            icon: Icons.piano_rounded,
            color: const Color(0xFFFF9800),
            onTap: _loadPianoPreset,
            l10n: l10n,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildModernPresetCard(
            label: l10n.tr('flute'),
            icon: Icons.music_note_rounded,
            color: const Color(0xFF4CAF50),
            onTap: _loadFlutePreset,
            l10n: l10n,
          ),
        ),
      ],
    );
  }

  Widget _buildModernPresetCard({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    required LocalizationService l10n,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          AppHaptics.light();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: color.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  Text(
                    l10n.tr('load_preset'),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Modern effect toggles - cleaner pill design
  Widget _buildModernEffectToggles(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _buildModernEffectChip(
                'beating',
                l10n.tr('effect_beating'),
                Icons.waves_rounded,
                _effectBeating,
                (v) => setState(() => _effectBeating = v),
              ),
              _buildModernEffectChip(
                'inharmonicity',
                l10n.tr('effect_inharmonicity'),
                Icons.music_note_rounded,
                _effectInharmonicity,
                (v) => setState(() => _effectInharmonicity = v),
              ),
              _buildModernEffectChip(
                'attack',
                l10n.tr('effect_attack'),
                Icons.flash_on_rounded,
                _effectAttackSweep,
                (v) => setState(() => _effectAttackSweep = v),
              ),
              _buildModernEffectChip(
                'breath',
                l10n.tr('effect_breath'),
                Icons.air_rounded,
                _effectBreathNoise,
                (v) => setState(() => _effectBreathNoise = v),
              ),
            ],
          ),
          if (_openEffectExplanation != null)
            _buildEffectExplanationPopup(_openEffectExplanation!),
        ],
      ),
    );
  }

  Widget _buildModernEffectChip(
    String effectId,
    String label,
    IconData icon,
    bool isActive,
    ValueChanged<bool> onChanged,
  ) {
    final isExplanationOpen = _openEffectExplanation == effectId;
    
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: () {
          AppHaptics.light();
          onChanged(!isActive);
        },
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isActive
                ? AppTheme.accentPurple.withValues(alpha: 0.15)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isExplanationOpen
                  ? AppTheme.accentPurple.withValues(alpha: 0.6)
                  : (isActive
                      ? AppTheme.accentPurple.withValues(alpha: 0.4)
                      : Colors.white.withValues(alpha: 0.1)),
              width: isExplanationOpen ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: isActive
                    ? AppTheme.accentPurple
                    : Colors.white.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive
                      ? AppTheme.accentPurple
                      : Colors.white.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(width: 6),
              // Info button
              GestureDetector(
                onTap: () {
                  AppHaptics.light();
                  setState(() {
                    if (_openEffectExplanation == effectId) {
                      _openEffectExplanation = null;
                    } else {
                      _openEffectExplanation = effectId;
                    }
                  });
                },
                child: Icon(
                  isExplanationOpen ? Icons.info : Icons.info_outline_rounded,
                  size: 16,
                  color: isExplanationOpen
                      ? AppTheme.accentPurple
                      : Colors.white.withValues(alpha: 0.4),
                ),
              ),
              if (isActive) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.check_rounded,
                  size: 14,
                  color: AppTheme.accentPurple,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Modern STEAMflow section (reserved for future use)
  // ignore: unused_element
  Widget _buildModernSteamflowSection(LocalizationService l10n) {
    final accentColor = const Color(0xFF00D9FF);
    final isConnected = _isDeviceConnected;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (_steamflowModeEnabled && isConnected)
                ? accentColor.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.02),
            (_steamflowModeEnabled && isConnected)
                ? accentColor.withValues(alpha: 0.04)
                : Colors.white.withValues(alpha: 0.01),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (_steamflowModeEnabled && isConnected)
              ? accentColor.withValues(alpha: 0.3)
              : Colors.white.withValues(alpha: 0.06),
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
                  color: isConnected
                      ? accentColor.withValues(alpha: 0.12)
                      : Colors.orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isConnected
                      ? Icons.bluetooth_connected_rounded
                      : Icons.bluetooth_disabled_rounded,
                  size: 20,
                  color: isConnected ? accentColor : Colors.orange,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('try_on_steamflow'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: (_steamflowModeEnabled && isConnected)
                            ? accentColor
                            : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isConnected
                          ? l10n.tr('steamflow_mode_description')
                          : l10n.tr('connect_to_try_steamflow'),
                      style: TextStyle(
                        fontSize: 12,
                        color: isConnected
                            ? Colors.white.withValues(alpha: 0.5)
                            : Colors.orange.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              if (isConnected)
                Transform.scale(
                  scale: 0.85,
                  child: Switch(
                    value: _steamflowModeEnabled,
                    onChanged: (value) => _toggleSteamflowMode(),
                    activeThumbColor: accentColor,
                    activeTrackColor: accentColor.withValues(alpha: 0.3),
                  ),
                )
              else
                TextButton(
                  onPressed: () => context.go('/control'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.orange,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  child: Text(
                    l10n.tr('connect'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          if (_steamflowModeEnabled && isConnected) ...[
            const SizedBox(height: 16),
            TonePlayerWidget(
              isVisible: widget.isVisible && _steamflowModeEnabled,
              showLabels: true,
              showWaveform: false,
              showLiveDistances: true,
              enhancedMode: false,
              useCustomAudio: true,
              customOnTonePlay: _playHarmonicTone,
              customOnToneStop: _stopHarmonicTone,
            ),
          ],
        ],
      ),
    );
  }

  // Compact save preset button
  Widget _buildModernSavePresetButton(LocalizationService l10n) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: _saveCurrentAsPreset,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFFFF9800).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFF9800).withValues(alpha: 0.2)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.bookmark_add_rounded,
                size: 20,
                color: const Color(0xFFFF9800),
              ),
              const SizedBox(width: 10),
              Text(
                l10n.tr('save_as_preset'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFFF9800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===================== MODERN CHALLENGE CONTENT =====================
  Widget _buildModernChallengeContent(
    LocalizationService l10n, {
    required String instrumentName,
    required IconData icon,
    required List<double> targetProfile,
    required Map<String, bool> targetEffects,
    required bool challengePassed,
  }) {
    final successColor = const Color(0xFF4CAF50);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Challenge status card
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: challengePassed
                  ? [successColor.withValues(alpha: 0.12), successColor.withValues(alpha: 0.06)]
                  : [AppTheme.accentPurple.withValues(alpha: 0.08), AppTheme.accentPurple.withValues(alpha: 0.04)],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: challengePassed
                  ? successColor.withValues(alpha: 0.3)
                  : AppTheme.accentPurple.withValues(alpha: 0.15),
              width: challengePassed ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: challengePassed
                      ? successColor.withValues(alpha: 0.15)
                      : Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: challengePassed
                        ? successColor.withValues(alpha: 0.4)
                        : Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Icon(
                  challengePassed ? Icons.check_rounded : icon,
                  color: challengePassed ? successColor : AppTheme.accentPurple,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      challengePassed
                          ? l10n.tr('challenge_passed')
                          : '$instrumentName ${l10n.tr('challenge')}',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: challengePassed ? successColor : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      challengePassed
                          ? l10n.tr('well_done')
                          : _getExerciseInstruction(l10n),
                      style: TextStyle(
                        fontSize: 13,
                        color: challengePassed
                            ? successColor.withValues(alpha: 0.8)
                            : Colors.white.withValues(alpha: 0.6),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Effect toggles with accuracy
        _buildSectionHeader(l10n.tr('audio_effects'), Icons.graphic_eq_rounded),
        const SizedBox(height: 12),
        _buildModernChallengeEffectToggles(l10n, targetEffects),
        const SizedBox(height: 16),

        // Accuracy legend - cleaner design
        _buildModernAccuracyLegend(l10n),
      ],
    );
  }

  Widget _buildModernChallengeEffectToggles(
      LocalizationService l10n, Map<String, bool> targetEffects) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _buildChallengeEffectChip(
                'beating',
                l10n.tr('effect_beating'),
                Icons.waves_rounded,
                _effectBeating,
                targetEffects['beating']!,
                (v) => setState(() => _effectBeating = v),
              ),
              _buildChallengeEffectChip(
                'inharmonicity',
                l10n.tr('effect_inharmonicity'),
                Icons.music_note_rounded,
                _effectInharmonicity,
                targetEffects['inharmonicity']!,
                (v) => setState(() => _effectInharmonicity = v),
              ),
              _buildChallengeEffectChip(
                'attack',
                l10n.tr('effect_attack'),
                Icons.flash_on_rounded,
                _effectAttackSweep,
                targetEffects['attackSweep']!,
                (v) => setState(() => _effectAttackSweep = v),
              ),
              _buildChallengeEffectChip(
                'breath',
                l10n.tr('effect_breath'),
                Icons.air_rounded,
                _effectBreathNoise,
                targetEffects['breathNoise']!,
                (v) => setState(() => _effectBreathNoise = v),
              ),
            ],
          ),
          if (_openEffectExplanation != null)
            _buildEffectExplanationPopup(_openEffectExplanation!),
        ],
      ),
    );
  }

  Widget _buildChallengeEffectChip(
    String effectId,
    String label,
    IconData icon,
    bool isActive,
    bool targetValue,
    ValueChanged<bool> onChanged,
  ) {
    final isCorrect = isActive == targetValue;
    final color = isCorrect ? const Color(0xFF4CAF50) : const Color(0xFFF44336);
    final isExplanationOpen = _openEffectExplanation == effectId;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: () {
          AppHaptics.light();
          onChanged(!isActive);
        },
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? color.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isExplanationOpen
                  ? AppTheme.accentPurple.withValues(alpha: 0.6)
                  : (isActive ? color.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.1)),
              width: isExplanationOpen ? 2 : (isCorrect && isActive ? 2 : 1),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: isActive ? color : Colors.white.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive ? color : Colors.white.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(width: 6),
              // Info button
              GestureDetector(
                onTap: () {
                  AppHaptics.light();
                  setState(() {
                    if (_openEffectExplanation == effectId) {
                      _openEffectExplanation = null;
                    } else {
                      _openEffectExplanation = effectId;
                    }
                  });
                },
                child: Icon(
                  isExplanationOpen ? Icons.info : Icons.info_outline_rounded,
                  size: 16,
                  color: isExplanationOpen
                      ? AppTheme.accentPurple
                      : Colors.white.withValues(alpha: 0.4),
                ),
              ),
              if (isActive) ...[
                const SizedBox(width: 4),
                Icon(
                  isCorrect ? Icons.check_rounded : Icons.close_rounded,
                  size: 14,
                  color: color,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModernAccuracyLegend(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildLegendDot(const Color(0xFF4CAF50), l10n.tr('perfect')),
          _buildLegendDot(const Color(0xFFFFEB3B), l10n.tr('accuracy_close')),
          _buildLegendDot(const Color(0xFFFF9800), l10n.tr('getting_there')),
          _buildLegendDot(const Color(0xFFF44336), l10n.tr('adjust')),
        ],
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: Colors.white.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }

  // ===================== MODERN HARMONIC SLIDERS =====================
  Widget _buildModernHarmonicSliders(
    LocalizationService l10n, {
    List<double>? targetProfile,
    bool showAccuracyColors = false,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 250, // Increased height for direction arrows
            child: Row(
              children: List.generate(8, (index) {
                final intensity = _harmonicLevels[index];

                // Color based on accuracy or intensity
                Color color;
                int direction = 0; // 0 = no arrow, 1 = up, -1 = down
                bool showDirection = false;
                
                if (showAccuracyColors && targetProfile != null) {
                  color = _getAccuracyColor(index, targetProfile);
                  // Show direction arrow for yellow and orange colors
                  final accuracy = _getHarmonicAccuracy(index, targetProfile);
                  if (accuracy > 0.06 && accuracy <= 0.30) {
                    // Yellow or orange - show direction
                    direction = _getAccuracyDirection(index, targetProfile);
                    showDirection = true;
                  }
                } else {
                  final hue = 260 + (index * 12.0);
                  color = HSLColor.fromAHSL(
                    1.0,
                    hue % 360,
                    0.6 + intensity * 0.3,
                    0.45 + intensity * 0.2,
                  ).toColor();
                }

                final hz = 200 * (index + 1);
                final label = index == 0
                    ? l10n.tr('fundamental_short')
                    : '$index. ${l10n.tr('overtone_short')}';

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      children: [
                        // Label
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: color.withValues(alpha: 0.9),
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        // Hz value
                        Text(
                          '$hz Hz',
                          style: TextStyle(
                            fontSize: 8,
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Slider
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: SliderTheme(
                              data: SliderThemeData(
                                activeTrackColor: color,
                                inactiveTrackColor: color.withValues(alpha: 0.2),
                                thumbColor: color,
                                overlayColor: color.withValues(alpha: 0.15),
                                trackHeight: 6,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 8,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 16,
                                ),
                              ),
                              child: Slider(
                                value: intensity,
                                onChanged: (value) {
                                  setState(() {
                                    _harmonicLevels[index] = value;
                                    // Reset results when slider changes
                                    if (_showChallengeResults) {
                                      _showChallengeResults = false;
                                    }
                                  });
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Percentage
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${(intensity * 100).toInt()}%',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                        // Direction arrow for yellow/orange states
                        if (showDirection && direction != 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Icon(
                              direction > 0 
                                  ? Icons.arrow_upward_rounded 
                                  : Icons.arrow_downward_rounded,
                              size: 16,
                              color: color,
                            ),
                          )
                        else
                          const SizedBox(height: 20), // Placeholder for alignment
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  // ===================== MODERN ACTION BUTTON =====================
  Widget _buildModernActionButton(LocalizationService l10n, bool challengePassed) {
    final Color buttonColor;
    final String buttonText;
    final IconData buttonIcon;
    final bool isEnabled;

    if (_exerciseStage == 0) {
      buttonColor = AppTheme.accentPurple;
      buttonText = l10n.tr('continue_to_piano_challenge');
      buttonIcon = Icons.arrow_forward_rounded;
      isEnabled = true;
    } else if (_exerciseStage == 1) {
      buttonColor = challengePassed ? const Color(0xFF4CAF50) : Colors.white24;
      buttonText = challengePassed
          ? l10n.tr('continue_to_flute_challenge')
          : l10n.tr('match_piano_to_continue');
      buttonIcon = challengePassed ? Icons.arrow_forward_rounded : Icons.lock_rounded;
      isEnabled = challengePassed;
    } else {
      buttonColor = challengePassed ? const Color(0xFF4CAF50) : Colors.white24;
      buttonText = challengePassed
          ? l10n.tr('complete_exercise')
          : l10n.tr('match_flute_to_complete');
      buttonIcon = challengePassed ? Icons.celebration_rounded : Icons.lock_rounded;
      isEnabled = challengePassed;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: isEnabled
              ? (_exerciseStage == 2 && challengePassed
                  ? _completeExercise
                  : _continueToNextStage)
              : null,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: buttonColor.withValues(alpha: isEnabled ? 1.0 : 0.5),
              borderRadius: BorderRadius.circular(16),
              boxShadow: isEnabled && challengePassed
                  ? [
                      BoxShadow(
                        color: buttonColor.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  buttonIcon,
                  color: Colors.white.withValues(alpha: isEnabled ? 1.0 : 0.6),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Text(
                  buttonText,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: isEnabled ? 1.0 : 0.6),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Free play content (legacy - keep for reference)
  // ignore: unused_element
  Widget _buildFreePlayContent(LocalizationService l10n) {
    return Column(
      children: [
        // Instruction card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF9F6BFF).withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF9F6BFF).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.explore,
                  color: Color(0xFF9F6BFF),
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  _getExerciseInstruction(l10n),
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.white.withValues(alpha: 0.8),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // STEAMflow device mode - always show (with connect prompt when not connected)
        _buildSteamflowModeSection(l10n),
        const SizedBox(height: 16),

        // Preset buttons to study
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.tr('study_presets'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildPresetStudyButton(
                      l10n.tr('piano'),
                      Icons.piano,
                      _loadPianoPreset,
                      const Color(0xFFFF9800),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildPresetStudyButton(
                      l10n.tr('flute'),
                      Icons.music_note,
                      _loadFlutePreset,
                      const Color(0xFF4CAF50),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Effect toggles
        _buildEffectToggles(l10n),

        const SizedBox(height: 16),

        // Save as Preset button
        _buildSaveAsPresetButton(l10n),
      ],
    );
  }

  /// Build the "Save as Preset" button
  Widget _buildSaveAsPresetButton(LocalizationService l10n) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFF9800).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFFF9800).withValues(alpha: 0.3),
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
                  color: const Color(0xFFFF9800).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.save_rounded,
                  color: Color(0xFFFF9800),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('save_as_preset'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.tr('save_as_preset_desc'),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _saveCurrentAsPreset,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(l10n.tr('save_my_sound')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF9800),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Save current harmonics and effects as a preset
  Future<void> _saveCurrentAsPreset() async {
    AppHaptics.light();

    // Convert current effect states to PresetEffectOptions
    final effects = PresetEffectOptions(
      beating: _effectBeating,
      inharmonicity: _effectInharmonicity,
      attackSweep: _effectAttackSweep,
      breathNoise: _effectBreathNoise,
    );

    // Show the preset editor dialog with current settings
    final result = await showDialog<SoundPreset>(
      context: context,
      builder: (context) => PresetEditorDialog(
        initialHarmonicLevels: List<double>.from(_harmonicLevels),
        initialEffects: effects,
      ),
    );

    if (result != null && mounted) {
      // Show success feedback
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            LocalizationService.instance
                .tr('preset_saved')
                .replaceAll('{name}', result.name),
          ),
          backgroundColor: const Color(0xFF4CAF50),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  /// Builds the STEAMflow device mode section
  Widget _buildSteamflowModeSection(LocalizationService l10n) {
    final accentColor = const Color(0xFF00D9FF);
    final isConnected = _isDeviceConnected;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _steamflowModeEnabled && isConnected
            ? accentColor.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _steamflowModeEnabled && isConnected
              ? accentColor.withValues(alpha: 0.4)
              : Colors.white.withValues(alpha: 0.1),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with toggle or connect prompt
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _steamflowModeEnabled && isConnected
                      ? accentColor.withValues(alpha: 0.2)
                      : isConnected
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isConnected
                      ? Icons.bluetooth_connected
                      : Icons.bluetooth_disabled,
                  color: _steamflowModeEnabled && isConnected
                      ? accentColor
                      : isConnected
                          ? Colors.white60
                          : Colors.orange,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('try_on_steamflow'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _steamflowModeEnabled && isConnected
                            ? accentColor
                            : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isConnected
                          ? l10n.tr('steamflow_mode_description')
                          : l10n.tr('connect_to_try_steamflow'),
                      style: TextStyle(
                        fontSize: 12,
                        color: isConnected
                            ? Colors.white.withValues(alpha: 0.6)
                            : Colors.orange.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
              if (isConnected)
                Switch(
                  value: _steamflowModeEnabled,
                  onChanged: (value) => _toggleSteamflowMode(),
                  activeThumbColor: accentColor,
                  activeTrackColor: accentColor.withValues(alpha: 0.4),
                )
              else
                TextButton(
                  onPressed: () {
                    // Navigate to control page or open device picker
                    context.go('/control');
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.orange,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  child: Text(
                    l10n.tr('connect'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),

          // Tone player display when mode is enabled
          if (_steamflowModeEnabled && isConnected) ...[
            const SizedBox(height: 16),
            TonePlayerWidget(
              isVisible: widget.isVisible && _steamflowModeEnabled,
              showLabels: true,
              showWaveform: false,
              showLiveDistances: true,
              enhancedMode: false,
              useCustomAudio: true,
              customOnTonePlay: _playHarmonicTone,
              customOnToneStop: _stopHarmonicTone,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPresetStudyButton(
      String label, IconData icon, VoidCallback onPressed, Color color) {
    return OutlinedButton.icon(
      onPressed: () {
        AppHaptics.light();
        onPressed();
      },
      icon: Icon(icon, size: 20, color: color),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        side: BorderSide(color: color.withValues(alpha: 0.5)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // Challenge content (piano or flute)
  // ignore: unused_element
  Widget _buildChallengeContent(
    LocalizationService l10n, {
    required String instrumentName,
    required IconData icon,
    required List<double> targetProfile,
    required Map<String, bool> targetEffects,
    required bool challengePassed,
  }) {
    return Column(
      children: [
        // Challenge instruction card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: challengePassed
                ? const Color(0xFF4CAF50).withValues(alpha: 0.1)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: challengePassed
                  ? const Color(0xFF4CAF50).withValues(alpha: 0.5)
                  : const Color(0xFF9F6BFF).withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: challengePassed
                      ? const Color(0xFF4CAF50).withValues(alpha: 0.15)
                      : const Color(0xFF9F6BFF).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  challengePassed ? Icons.check_circle : icon,
                  color: challengePassed
                      ? const Color(0xFF4CAF50)
                      : const Color(0xFF9F6BFF),
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      challengePassed
                          ? l10n.tr('challenge_passed')
                          : _getExerciseInstruction(l10n),
                      style: TextStyle(
                        fontSize: 15,
                        color: Colors.white.withValues(alpha: 0.8),
                        height: 1.5,
                      ),
                    ),
                    if (challengePassed) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.tr('well_done'),
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF4CAF50),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Challenge Effect toggles with accuracy colors
        _buildChallengeEffectToggles(l10n, targetEffects),
        const SizedBox(height: 16),

        // Accuracy legend
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildLegendItem(const Color(0xFF4CAF50), l10n.tr('perfect')),
              _buildLegendItem(
                  const Color(0xFFFFEB3B), l10n.tr('accuracy_close')),
              _buildLegendItem(
                  const Color(0xFFFF9800), l10n.tr('getting_there')),
              _buildLegendItem(const Color(0xFFF44336), l10n.tr('adjust')),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }

  // Challenge effect toggles with accuracy colors (green = correct, red = wrong)
  Widget _buildChallengeEffectToggles(
      LocalizationService l10n, Map<String, bool> targetEffects) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.tr('audio_effects'),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildChallengeEffectToggle(
                l10n.tr('effect_beating'),
                _effectBeating,
                targetEffects['beating']!,
                (v) => setState(() => _effectBeating = v),
                Icons.waves,
              ),
              _buildChallengeEffectToggle(
                l10n.tr('effect_inharmonicity'),
                _effectInharmonicity,
                targetEffects['inharmonicity']!,
                (v) => setState(() => _effectInharmonicity = v),
                Icons.music_note,
              ),
              _buildChallengeEffectToggle(
                l10n.tr('effect_attack'),
                _effectAttackSweep,
                targetEffects['attackSweep']!,
                (v) => setState(() => _effectAttackSweep = v),
                Icons.flash_on,
              ),
              _buildChallengeEffectToggle(
                l10n.tr('effect_breath'),
                _effectBreathNoise,
                targetEffects['breathNoise']!,
                (v) => setState(() => _effectBreathNoise = v),
                Icons.air,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Effect toggles container (free play)
  Widget _buildEffectToggles(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.tr('audio_effects'),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildEffectToggle(
                l10n.tr('effect_beating'),
                _effectBeating,
                (v) => setState(() => _effectBeating = v),
                Icons.waves,
              ),
              _buildEffectToggle(
                l10n.tr('effect_inharmonicity'),
                _effectInharmonicity,
                (v) => setState(() => _effectInharmonicity = v),
                Icons.music_note,
              ),
              _buildEffectToggle(
                l10n.tr('effect_attack'),
                _effectAttackSweep,
                (v) => setState(() => _effectAttackSweep = v),
                Icons.flash_on,
              ),
              _buildEffectToggle(
                l10n.tr('effect_breath'),
                _effectBreathNoise,
                (v) => setState(() => _effectBreathNoise = v),
                Icons.air,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Harmonic sliders with optional accuracy colors
  // ignore: unused_element
  Widget _buildHarmonicSliders(
    LocalizationService l10n, {
    List<double>? targetProfile,
    bool showAccuracyColors = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Text(
            l10n.tr('harmonic_mixer'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 220,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(8, (index) {
                final intensity = _harmonicLevels[index];

                // Color based on accuracy (challenge mode) or intensity (free play)
                Color color;
                if (showAccuracyColors && targetProfile != null) {
                  color = _getAccuracyColor(index, targetProfile);
                } else {
                  final baseHue = 270.0 + (index / 7) * 50;
                  final saturation = 0.5 + (intensity * 0.5);
                  final lightness = 0.3 + (intensity * 0.35);
                  color = HSLColor.fromAHSL(
                          1.0, baseHue % 360, saturation, lightness)
                      .toColor();
                }

                // Full label
                String label;
                if (index == 0) {
                  label = l10n.tr('fundamental_short');
                } else {
                  label = '$index. ${l10n.tr('overtone_short')}';
                }

                // Hz value at 200 Hz fundamental
                final hz = 200 * (index + 1);

                return Expanded(
                  child: Column(
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        '$hz Hz',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              activeTrackColor: color,
                              inactiveTrackColor: color.withValues(alpha: 0.25),
                              thumbColor: color,
                              overlayColor: color.withValues(alpha: 0.15),
                              trackHeight: 8,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 10,
                              ),
                            ),
                            child: Slider(
                              value: _harmonicLevels[index],
                              onChanged: (value) {
                                setState(() {
                                  _harmonicLevels[index] = value;
                                });
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${(intensity * 100).toInt()}%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  // Action button (Continue or Complete)
  // ignore: unused_element
  Widget _buildActionButton(LocalizationService l10n, bool challengePassed) {
    if (_exerciseStage == 0) {
      // Free play - Continue button
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _continueToNextStage,
          icon: const Icon(Icons.arrow_forward_rounded, size: 20),
          label: Text(
            l10n.tr('continue_to_piano_challenge'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor: const Color(0xFF9F6BFF),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      );
    } else if (_exerciseStage == 1) {
      // Piano challenge
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: challengePassed ? _continueToNextStage : null,
          icon: Icon(
            challengePassed ? Icons.arrow_forward_rounded : Icons.lock,
            size: 20,
          ),
          label: Text(
            challengePassed
                ? l10n.tr('continue_to_flute_challenge')
                : l10n.tr('match_piano_to_continue'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor:
                challengePassed ? const Color(0xFF4CAF50) : Colors.white24,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      );
    } else {
      // Flute challenge
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: challengePassed ? _completeExercise : null,
          icon: Icon(
            challengePassed ? Icons.check_rounded : Icons.lock,
            size: 20,
          ),
          label: Text(
            challengePassed
                ? l10n.tr('complete_exercise')
                : l10n.tr('match_flute_to_complete'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor:
                challengePassed ? const Color(0xFF4CAF50) : Colors.white24,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      );
    }
  }

  Widget _buildCompletionView() {
    final l10n = LocalizationService.instance;
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 500),
        padding: const EdgeInsets.all(32),
        margin: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: const Color(0xFF4CAF50).withValues(alpha: 0.3),
            width: 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF4CAF50).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.emoji_events_rounded,
                size: 56,
                color: Color(0xFF4CAF50),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              l10n.tr('dori_completion_title'),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.tr('harmonics_completion_message'),
              style: TextStyle(
                fontSize: 16,
                height: 1.6,
                color: Colors.white.withValues(alpha: 0.8),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded),
                label: Text(l10n.tr('back_to_exercises')),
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
    );
  }
}

// Helper classes
class _LessonStep {
  final List<String> textParts;
  final AvatarMood mood;
  final bool showAnimation;
  final _AnimationType? animationType;

  _LessonStep({
    required this.textParts,
    required this.mood,
    this.showAnimation = false,
    this.animationType,
  });
}

// Stage info for modern progress indicator
class _StageInfo {
  final int index;
  final String label;
  final IconData icon;
  final Color color;

  _StageInfo(this.index, this.label, this.icon, this.color);
}

enum _AnimationType {
  stringVibration,
  harmonicModes,
  spectrumExplain,
  instrumentCompare,
  effectsPreview,
  mixerPreview,
}

// Helper class for effect info
class _EffectInfo {
  final String id;
  final String name;
  final String description;
  final IconData icon;

  _EffectInfo({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
  });
}

// Modern spectrum painter - cleaner, minimal design
class _ModernSpectrumPainter extends CustomPainter {
  final List<double> harmonicLevels;
  final double fundamentalHz;

  _ModernSpectrumPainter({
    required this.harmonicLevels,
    this.fundamentalHz = 200.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final l10n = LocalizationService.instance;
    final barCount = harmonicLevels.length;
    final spacing = size.width / (barCount * 2.2);
    final barWidth = spacing * 1.2;
    final maxHeight = size.height - 50;

    // Subtle grid lines
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;

    for (int i = 1; i <= 4; i++) {
      final y = size.height - 45 - (maxHeight * i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Draw bars
    for (int i = 0; i < harmonicLevels.length; i++) {
      final x = (i * 2 + 1) * spacing;
      final height = harmonicLevels[i] * maxHeight;

      // Gradient color based on position and intensity
      final hue = 260 + (i * 12.0);
      final intensity = harmonicLevels[i];
      final color = HSLColor.fromAHSL(
        1.0,
        hue % 360,
        0.55 + intensity * 0.35,
        0.4 + intensity * 0.25,
      ).toColor();

      // Bar with rounded top
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, size.height - 45 - height, barWidth, height),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );

      // Subtle glow
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.2 + intensity * 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawRRect(rect, glowPaint);

      // Main bar
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      canvas.drawRRect(rect, paint);

      // Labels
      final hz = fundamentalHz * (i + 1);
      final labelText = i == 0 ? l10n.tr('fundamental_short') : '$i. ${l10n.tr('overtone_short')}';

      final labelPainter = TextPainter(
        text: TextSpan(
          text: labelText,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: spacing * 2);

      labelPainter.paint(
        canvas,
        Offset(x + barWidth / 2 - labelPainter.width / 2, size.height - 40),
      );

      // Hz label
      final hzPainter = TextPainter(
        text: TextSpan(
          text: '${hz.toInt()} Hz',
          style: TextStyle(
            fontSize: 8,
            color: Colors.white.withValues(alpha: 0.45),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      hzPainter.paint(
        canvas,
        Offset(x + barWidth / 2 - hzPainter.width / 2, size.height - 26),
      );

      // Percentage on top
      if (harmonicLevels[i] > 0.08) {
        final percentPainter = TextPainter(
          text: TextSpan(
            text: '${(harmonicLevels[i] * 100).toInt()}%',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        percentPainter.paint(
          canvas,
          Offset(
            x + barWidth / 2 - percentPainter.width / 2,
            size.height - 45 - height - 14,
          ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ModernSpectrumPainter oldDelegate) {
    return oldDelegate.harmonicLevels != harmonicLevels ||
        oldDelegate.fundamentalHz != fundamentalHz;
  }
}

// Bubble tail painter (pointing up - tail at top)
class _BubbleTailPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;

  _BubbleTailPainter({required this.fillColor, required this.borderColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();

    canvas.drawPath(path, paint);

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// Bubble tail painter (pointing DOWN - for bubble above avatar)
class _BubbleTailDownPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;

  _BubbleTailDownPainter({required this.fillColor, required this.borderColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    // Triangle pointing down
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();

    canvas.drawPath(path, paint);

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // Only draw border on the two angled sides (not the top)
    final borderPath = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0);

    canvas.drawPath(borderPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// String vibration painter
class _StringVibrationPainter extends CustomPainter {
  final double animation;
  final int mode;
  final Color color;

  _StringVibrationPainter({
    required this.animation,
    required this.mode,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    final path = Path();
    const segments = 100;

    for (int i = 0; i <= segments; i++) {
      final x = (i / segments) * size.width;
      final normalizedX = i / segments;

      // Standing wave: sin(n * pi * x) * cos(omega * t)
      final amplitude =
          (size.height / 2 - 12) * math.sin(mode * math.pi * normalizedX);
      final y = size.height / 2 + amplitude * math.cos(animation * mode);

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    // Draw glow effect for better visibility
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawPath(path, glowPaint);

    canvas.drawPath(path, paint);

    // Draw fixed endpoints with glow
    final dotGlowPaint = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(Offset(0, size.height / 2), 8, dotGlowPaint);
    canvas.drawCircle(Offset(size.width, size.height / 2), 8, dotGlowPaint);

    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(0, size.height / 2), 5, dotPaint);
    canvas.drawCircle(Offset(size.width, size.height / 2), 5, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _StringVibrationPainter oldDelegate) {
    return oldDelegate.animation != animation ||
        oldDelegate.mode != mode ||
        oldDelegate.color != color;
  }
}

// Improved spectrum painter with full labels and intensity-based colors
class _ImprovedSpectrumPainter extends CustomPainter {
  final List<double> harmonicLevels;
  final double fundamentalHz;
  final bool showFullLabels;

  _ImprovedSpectrumPainter({
    required this.harmonicLevels,
    this.fundamentalHz = 200.0,
    this.showFullLabels = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final l10n = LocalizationService.instance;
    final barWidth = size.width / (harmonicLevels.length * 2 + 1);
    final maxHeight = size.height - 65; // More space for larger labels

    // Draw subtle grid lines for better readability
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (int i = 1; i <= 4; i++) {
      final y = size.height - 55 - (maxHeight * i / 4);
      canvas.drawLine(Offset(20, y), Offset(size.width - 10, y), gridPaint);
    }

    // Draw axis with better visibility
    final axisPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    // X-axis
    canvas.drawLine(
      Offset(0, size.height - 55),
      Offset(size.width, size.height - 55),
      axisPaint,
    );
    // Y-axis
    canvas.drawLine(
      Offset(15, 5),
      Offset(15, size.height - 55),
      axisPaint,
    );

    // Y-axis label (Intensity) - larger font
    final intensityLabel = TextPainter(
      text: TextSpan(
        text: l10n.tr('intensity_label'),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white.withValues(alpha: 0.7),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    canvas.save();
    canvas.translate(8, size.height / 2);
    canvas.rotate(-math.pi / 2);
    intensityLabel.paint(canvas, Offset(-intensityLabel.width / 2, 0));
    canvas.restore();

    // Draw bars with intensity-based colors
    for (int i = 0; i < harmonicLevels.length; i++) {
      final x = barWidth + (i * 2 + 0.5) * barWidth;
      final height = harmonicLevels[i] * maxHeight;

      // Intensity-based color: higher value = more vibrant
      final intensity = harmonicLevels[i];
      final baseHue =
          270.0 + (i / (harmonicLevels.length - 1)) * 50; // Purple to pink
      final saturation = 0.5 + (intensity * 0.5); // 50% to 100%
      final lightness = 0.35 + (intensity * 0.3); // 35% to 65%
      final color = HSLColor.fromAHSL(1.0, baseHue % 360, saturation, lightness)
          .toColor();

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, size.height - 55 - height, barWidth, height),
        const Radius.circular(5),
      );

      // Glow effect for all bars (stronger for high intensity)
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.25 + intensity * 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
      canvas.drawRRect(rect, glowPaint);

      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;

      canvas.drawRRect(rect, paint);

      // First line: Label (Grundfrequenz, 1. Oberschwingung, etc.) - LARGER
      String label;
      if (showFullLabels) {
        if (i == 0) {
          label = l10n.tr('fundamental_short');
        } else {
          label = '$i. ${l10n.tr('overtone_short')}';
        }
      } else {
        label = i == 0 ? 'f₀' : '${i + 1}f';
      }

      final labelPainter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: showFullLabels ? 10 : 12,
            color: Colors.white.withValues(alpha: 0.85),
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      labelPainter.paint(
        canvas,
        Offset(x + barWidth / 2 - labelPainter.width / 2, size.height - 50),
      );

      // Second line: Hz value - LARGER
      final hz = fundamentalHz * (i + 1);
      final hzLabel = '${hz.toInt()} Hz';
      final hzPainter = TextPainter(
        text: TextSpan(
          text: hzLabel,
          style: TextStyle(
            fontSize: 10,
            color: Colors.white.withValues(alpha: 0.6),
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      hzPainter.paint(
        canvas,
        Offset(x + barWidth / 2 - hzPainter.width / 2, size.height - 36),
      );

      // Percentage on top of bar - LARGER
      if (harmonicLevels[i] > 0.05) {
        final percentLabel = '${(harmonicLevels[i] * 100).toInt()}%';
        final percentPainter = TextPainter(
          text: TextSpan(
            text: percentLabel,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.95),
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        percentPainter.paint(
          canvas,
          Offset(
            x + barWidth / 2 - percentPainter.width / 2,
            size.height - 55 - height - 16,
          ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ImprovedSpectrumPainter oldDelegate) {
    return oldDelegate.harmonicLevels != harmonicLevels ||
        oldDelegate.fundamentalHz != fundamentalHz ||
        oldDelegate.showFullLabels != showFullLabels;
  }
}

// Custom painter for the speech bubble pointer (triangle pointing up)
class _SpeechBubblePointerPainter extends CustomPainter {
  final Color color;
  final Color borderColor;

  _SpeechBubblePointerPainter({
    required this.color,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(path, paint);
    
    // Draw border on the visible edges (left and right sides of triangle)
    final borderPath = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height);
    canvas.drawPath(borderPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _SpeechBubblePointerPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.borderColor != borderColor;
  }
}
