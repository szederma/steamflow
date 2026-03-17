// lib/pages/learn/exercises/high_low_tones_exercise_page.dart
// ignore_for_file: unused_field, prefer_unused_optional_named_parameters_with_default_value
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import '../../../ble/ble_controller.dart';
import '../../../utils/haptics.dart';
import '../../../widgets/tone_player_widget.dart';
import '../../../widgets/app_avatar.dart';
import '../../../services/audio_service.dart';
import '../../../services/tone_range_service.dart';
import '../../../services/learning_progress_service.dart';
import '../../../instruments/unified_audio_engine.dart' as audio_engine;
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';

/// Interactive high-low tones lesson with Dori as the guide
/// Features step-by-step learning with multi-part text messages
///
/// URL structure:
/// - /learn/elementary/high_low_tones - starts at intro (step 1)
/// - /learn/elementary/high_low_tones/1 to /8 - lesson steps (1-indexed)
/// - /learn/elementary/high_low_tones/exercise - exercise mode
class HighLowTonesExercisePage extends StatefulWidget {
  final VoidCallback onBack;
  final BleController bleController;
  final bool isVisible;

  /// Initial slide to show. Can be:
  /// - "1" to "8" for lesson steps (1-indexed for URL friendliness)
  /// - "exercise" for the exercise mode
  final String? initialSlide;

  const HighLowTonesExercisePage({
    super.key,
    required this.onBack,
    required this.bleController,
    this.isVisible = true,
    this.initialSlide,
  });

  @override
  State<HighLowTonesExercisePage> createState() =>
      _HighLowTonesExercisePageState();
}

class _HighLowTonesExercisePageState extends State<HighLowTonesExercisePage>
    with TickerProviderStateMixin {
  // Lesson state
  int _currentStep = 0;
  int _currentTextPart = 0; // Track which part of the text we're on
  bool _showExercise = false;

  // Avatar key for controlling Dori
  final GlobalKey<AppAvatarState> _avatarKey = GlobalKey();
  AvatarMood _currentMood = AvatarMood.happy;

  // Scroll state for fade indicators
  final ScrollController _scrollController = ScrollController();
  bool _canScrollUp = false;
  bool _canScrollDown = false;

  // Exercise state - Animal/Instrument sound finding
  int _currentLevel = 0;
  int _currentTaskIndex = 0;
  int _totalTasksInLevel = 0;
  List<int> _targetSoundIndices = []; // Indices in _soundMappings
  int _currentTargetIndex = 0; // For multi-target tasks
  int? _lastUsedTargetIndex; // Track last target to avoid repetition
  String? _currentPlayedTone;
  bool _isPlayingSound = false;
  double _holdProgress = 0.0;
  static const Duration _holdDuration = Duration(seconds: 5);
  Timer? _holdProgressTimer;
  bool _exerciseCompleted = false;
  bool _isHolding = false;
  StreamSubscription<BleReading>? _bleSubscription;
  StreamSubscription<AppBleStatus>? _bleStatusSubscription;

  // Feedback state - only shows result AFTER hold completes
  _SoundFeedbackState _soundFeedbackState = _SoundFeedbackState.searching;
  String? _directionHint;
  bool _showSelectionResult = false;
  bool _lastSelectionCorrect = false;
  bool _waitingForRelease = false; // Wait for tone release before continuing

  // Audio engine
  dynamic _audioEngine;

  // Sound effect player for animals/instruments
  final AudioPlayer _soundPlayer = AudioPlayer();
  String? _currentlyPlayingEmoji;
  String? _currentlyLoopingTone;
  double _soundProgress = 0.0;
  Timer? _soundProgressTimer;
  static const Duration _maxSoundDuration = Duration(seconds: 3);

  // Level definitions for exercise
  late List<_SoundExerciseLevel> _exerciseLevels;

  // Animation controllers
  late AnimationController _fadeController;
  late AnimationController _waveController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _waveAnimation;
  late Animation<Offset> _slideAnimation;

  // All available tones for exercise
  final List<String> _allTones = [
    'C3',
    'D3',
    'E3',
    'F3',
    'G3',
    'A3',
    'H3',
    'C4',
    'D4',
    'E4',
    'F4',
    'G4',
    'A4',
    'H4'
  ];

  // Emoji constants to avoid encoding issues
  static const String _whaleEmoji = '\u{1F40B}'; // 🐋
  static const String _lionEmoji = '\u{1F981}'; // 🦁
  static const String _bearEmoji = '\u{1F43B}'; // 🐻
  static const String _mouseEmoji = '\u{1F42D}'; // 🐭
  static const String _birdEmoji = '\u{1F426}'; // 🐦
  static const String _cricketEmoji = '\u{1F997}'; // 🦗
  static const String _violinEmoji =
      '\u{1F3BB}'; // 🎻 (used for contrabass - closest string instrument)
  static const String _drumEmoji = '\u{1F941}'; // 🥁
  static const String _triangleEmoji = '\u{1F53A}'; // 🔺 (Triangle instrument)
  static const String _whistleEmoji =
      '\u{1FA88}'; // 🪈 (Flute - represents whistle/piccolo)

  // Sound mappings (from lowest to highest pitch) - matches _allTones order
  static const List<_SoundMapping> _soundMappings = [
    _SoundMapping('sounds/highlowtones/contrabass.mp3', '🎻',
        'sound_contrabass', false), // C3
    _SoundMapping(
        'sounds/highlowtones/whale.mp3', '🐋', 'sound_whale', true), // D3
    _SoundMapping(
        'sounds/highlowtones/drum.mp3', '🥁', 'sound_drum', false), // E3
    _SoundMapping(
        'sounds/highlowtones/bear.mp3', '🐻', 'sound_bear', true), // F3
    _SoundMapping(
        'sounds/highlowtones/lion.mp3', '🦁', 'sound_lion', true), // G3
    _SoundMapping('sounds/highlowtones/owl.mp3', '🦉', 'sound_owl', true), // A3
    _SoundMapping('sounds/highlowtones/dog.mp3', '🐕', 'sound_dog', true), // H3
    _SoundMapping('sounds/highlowtones/cat.mp3', '🐱', 'sound_cat', true), // C4
    _SoundMapping(
        'sounds/highlowtones/bell.mp3', '🔔', 'sound_bell', false), // D4
    _SoundMapping(
        'sounds/highlowtones/mouse.mp3', '🐭', 'sound_mouse', true), // E4
    _SoundMapping(
        'sounds/highlowtones/cricket.mp3', '🦗', 'sound_cricket', true), // F4
    _SoundMapping(
        'sounds/highlowtones/bird.mp3', '🐦', 'sound_bird', true), // G4
    _SoundMapping('sounds/highlowtones/triangle.mp3', '🔺', 'sound_triangle',
        false), // A4
    _SoundMapping(
        'sounds/highlowtones/whistle.mp3', '🪈', 'sound_whistle', false), // H4
  ];

  // Lesson steps with Dori's dialogue (each step has multiple text parts)
  List<_LessonStep> get _lessonSteps {
    final l10n = LocalizationService.instance;
    return [
      // Step 0: Introduction
      _LessonStep(
        textParts: [
          l10n.tr('dori_intro_1'),
          l10n.tr('dori_intro_2'),
        ],
        mood: AvatarMood.curious,
        showAnimation: false,
      ),
      // Step 1: Explain tones
      _LessonStep(
        textParts: [
          l10n.tr('dori_explain_1'),
          l10n.tr('dori_explain_2'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _AnimationType.soundWaves,
      ),
      // Step 2: Big animals
      _LessonStep(
        textParts: [
          l10n.tr('dori_big_animals_1'),
          l10n.tr('dori_big_animals_2'),
          l10n.tr('dori_big_animals_3'),
        ],
        mood: AvatarMood.excited,
        showAnimation: true,
        animationType: _AnimationType.bigAnimals,
        interactiveElements: [_whaleEmoji, _lionEmoji, _bearEmoji],
      ),
      // Step 3: Small animals
      _LessonStep(
        textParts: [
          l10n.tr('dori_small_animals_1'),
          l10n.tr('dori_small_animals_2'),
          l10n.tr('dori_small_animals_3'),
        ],
        mood: AvatarMood.happy,
        showAnimation: true,
        animationType: _AnimationType.smallAnimals,
        interactiveElements: [_mouseEmoji, _birdEmoji, _cricketEmoji],
      ),
      // Step 4: The rule
      _LessonStep(
        textParts: [
          l10n.tr('dori_rule_1'),
          l10n.tr('dori_rule_2'),
        ],
        mood: AvatarMood.proud,
        showAnimation: true,
        animationType: _AnimationType.comparison,
      ),
      // Step 5: Instruments
      _LessonStep(
        textParts: [
          l10n.tr('dori_instruments_1'),
          l10n.tr('dori_instruments_2'),
          l10n.tr('dori_instruments_3'),
        ],
        mood: AvatarMood.explaining,
        showAnimation: true,
        animationType: _AnimationType.instruments,
        interactiveElements: [
          _violinEmoji,
          _triangleEmoji,
          _drumEmoji,
          _whistleEmoji
        ],
      ),
      // Step 6: Xylophone
      _LessonStep(
        textParts: [
          l10n.tr('dori_xylophone_1'),
          l10n.tr('dori_xylophone_2'),
          l10n.tr('dori_xylophone_3'),
        ],
        mood: AvatarMood.excited,
        showAnimation: true,
        animationType: _AnimationType.xylophone,
      ),
      // Step 7: Exercise intro
      _LessonStep(
        textParts: [
          l10n.tr('dori_exercise_intro_1'),
          l10n.tr('dori_exercise_intro_2'),
        ],
        mood: AvatarMood.excited,
        showAnimation: true,
        animationType: _AnimationType.exercisePreview,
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
    _initExerciseLevels();
    _initAudio();
    _initSoundPlayer();
    _setupBleListener();
    _initAnimations();
    _setupScrollListener();
    _parseInitialSlide();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _avatarKey.currentState?.startWaving();
      _triggerDoriSpeech();
      _updateScrollIndicators();
    });
  }

  void _initExerciseLevels() {
    _exerciseLevels = [
      // Single level: Find 5 different sounds to complete
      _SoundExerciseLevel(
        titleKey: 'find_the_sounds',
        descriptionKey: 'find_sounds_desc',
        taskCount: 1, // Just one task with multiple targets
        targetCount: 5, // 5 different tones to find
        filterType: _SoundFilterType.all,
        findExtreme: null,
      ),
    ];
  }

  /// Parse the initialSlide parameter and set appropriate state
  void _parseInitialSlide() {
    final slide = widget.initialSlide;
    if (slide == null || slide.isEmpty) return;

    // Check for exercise
    if (slide == 'exercise') {
      _showExercise = true;
      _exerciseCompleted = false;
      _currentLevel = 0;
      _currentStep = _lessonSteps.length - 1;
      _currentTextPart = _lessonSteps[_currentStep].textParts.length - 1;
      
      // Initialize the exercise level after frame is built
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _startExerciseLevel(0);
        }
      });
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
      slideParam = 'exercise';
    } else {
      // Lesson step (1-indexed for URL)
      slideParam = '${_currentStep + 1}';
    }

    // Update URL without triggering navigation
    context.go('/learn/elementary/high_low_tones/$slideParam');
  }

  void _initSoundPlayer() {
    // Configure sound player for short sound effects
    _soundPlayer.setReleaseMode(ReleaseMode.stop);
    // Only use low latency on mobile (not supported well on web)
    if (!kIsWeb) {
      _soundPlayer.setPlayerMode(PlayerMode.lowLatency);
    }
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
    // Main fade controller for animation area transitions - ultra smooth
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    // Slide controller for horizontal transitions - smooth and professional
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    // Continuous wave animation
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();

    // Ultra smooth fade with custom curve
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: const Cubic(0.25, 0.1, 0.25, 1.0), // CSS ease equivalent
    );

    // Smooth slide with deceleration curve
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.08, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: const Cubic(0.0, 0.0, 0.2, 1.0), // Material decelerate curve
    ));

    _waveAnimation = Tween<double>(begin: 0, end: 2 * math.pi).animate(
      CurvedAnimation(parent: _waveController, curve: Curves.linear),
    );

    // Start entrance animations
    _fadeController.forward();
    _slideController.forward();
  }

  Future<void> _initAudio() async {
    _audioEngine = audio_engine.createAudioEngine();
    await AudioService.instance.ensureInitialized();
  }

  void _setupBleListener() {
    // Listen to BLE readings for tone detection
    _bleSubscription = widget.bleController.readings.listen((reading) {
      if (_isPlayingSound || _exerciseCompleted || !_showExercise) return;

      // Support both left and right hand - check both sensors
      String? playedTone;
      if (reading.leftCm != null) {
        playedTone = _mapDistanceToTone(reading.leftCm!, isLeft: true);
      }
      // Also check right hand - use it if left hand didn't provide a tone
      if (playedTone == null && reading.rightCm != null) {
        playedTone = _mapDistanceToTone(reading.rightCm!, isLeft: false);
      }

      if (playedTone != null && playedTone != _currentPlayedTone) {
        _onExerciseToneChanged(playedTone);
      } else if (playedTone == null && _currentPlayedTone != null) {
        _onExerciseToneReleased();
      }
    });

    // Listen to BLE connection status changes for auto-detection
    _bleStatusSubscription = widget.bleController.statusStream.listen((status) {
      if (!mounted) return;
      // Refresh UI when connection status changes
      setState(() {
        // If disconnected during exercise, stop any ongoing holding
        if (status != AppBleStatus.connected && _showExercise) {
          _stopHolding();
          _currentPlayedTone = null;
        }
      });
    });
  }

  String? _mapDistanceToTone(double cm, {required bool isLeft}) {
    return ToneRangeService.instance.mapDistanceToTone(cm, isLeft: isLeft);
  }

  void _triggerDoriSpeech() {
    if (_currentStep < _lessonSteps.length) {
      final step = _lessonSteps[_currentStep];
      setState(() => _currentMood = step.mood);
      _avatarKey.currentState?.startSpeaking(_currentText);
    }
  }

  /// Builds text with highlighted keywords for better visibility
  /// Only highlights core concept words: high/low, big/small, deep
  Widget _buildHighlightedText(String text) {
    // Bright purple for LOW/DEEP/BIG, bright pink for HIGH/SMALL
    final highlightWords = {
      // === PURPLE (LOW/DEEP/BIG) ===
      // English
      'BIG': const Color(0xFFB388FF),
      'DEEP': const Color(0xFFB388FF),
      'LOW': const Color(0xFFB388FF),
      'SLOWLY': const Color(0xFFB388FF),
      // German
      'GROSSE': const Color(0xFFB388FF),
      'GROSSEN': const Color(0xFFB388FF),
      'GROSSER': const Color(0xFFB388FF),
      'GROSS': const Color(0xFFB388FF),
      'GROß': const Color(0xFFB388FF),
      'GROßE': const Color(0xFFB388FF),
      'GROßEN': const Color(0xFFB388FF),
      'GROßER': const Color(0xFFB388FF),
      'TIEFE': const Color(0xFFB388FF),
      'TIEFEN': const Color(0xFFB388FF),
      'TIEF': const Color(0xFFB388FF),
      'TIEFER': const Color(0xFFB388FF),
      'TIEFEREN': const Color(0xFFB388FF),
      'LANGSAM': const Color(0xFFB388FF),
      // Hungarian
      'NAGY': const Color(0xFFB388FF),
      'NAGYOK': const Color(0xFFB388FF),
      'MÉLY': const Color(0xFFB388FF),
      'MÉLYEN': const Color(0xFFB388FF),
      'MÉLYEBB': const Color(0xFFB388FF),
      'LASSAN': const Color(0xFFB388FF),

      // === PINK (HIGH/SMALL) ===
      // English
      'SMALL': const Color(0xFFFF80AB),
      'TINY': const Color(0xFFFF80AB),
      'HIGH': const Color(0xFFFF80AB),
      'HIGHER': const Color(0xFFFF80AB),
      'FAST': const Color(0xFFFF80AB),
      // German
      'KLEINE': const Color(0xFFFF80AB),
      'KLEINEN': const Color(0xFFFF80AB),
      'KLEINER': const Color(0xFFFF80AB),
      'KLEINES': const Color(0xFFFF80AB),
      'KLEIN': const Color(0xFFFF80AB),
      'WINZIGE': const Color(0xFFFF80AB),
      'WINZIGEN': const Color(0xFFFF80AB),
      'WINZIG': const Color(0xFFFF80AB),
      'HOHE': const Color(0xFFFF80AB),
      'HOHEN': const Color(0xFFFF80AB),
      'HOCH': const Color(0xFFFF80AB),
      'HÖHER': const Color(0xFFFF80AB),
      'HÖHEREN': const Color(0xFFFF80AB),
      'SCHNELL': const Color(0xFFFF80AB),
      // Hungarian
      'KIS': const Color(0xFFFF80AB),
      'KICSI': const Color(0xFFFF80AB),
      'KICSIK': const Color(0xFFFF80AB),
      'APRÓ': const Color(0xFFFF80AB),
      'MAGAS': const Color(0xFFFF80AB),
      'MAGASABB': const Color(0xFFFF80AB),
      'GYORSAN': const Color(0xFFFF80AB),
    };

    final List<InlineSpan> spans = [];
    final words = text.split(' ');

    for (int i = 0; i < words.length; i++) {
      final word = words[i];
      final upperWord =
          word.toUpperCase().replaceAll(RegExp(r'[^A-ZÄÖÜÉÁÍÓÚŐŰß]'), '');

      if (highlightWords.containsKey(upperWord)) {
        // This is a keyword to highlight
        spans.add(TextSpan(
          text: word,
          style: TextStyle(
            fontSize: 19,
            height: 1.6,
            color: highlightWords[upperWord],
            fontWeight: FontWeight.w700,
          ),
        ));
      } else {
        // Regular text
        spans.add(TextSpan(
          text: word,
          style: const TextStyle(
            fontSize: 19,
            height: 1.6,
            color: Colors.white,
            fontWeight: FontWeight.w500,
          ),
        ));
      }

      // Add space after word (except for last word)
      if (i < words.length - 1) {
        spans.add(const TextSpan(text: ' '));
      }
    }

    return RichText(
      text: TextSpan(children: spans),
    );
  }

  void _advanceText() {
    AppHaptics.light();

    if (!_isLastTextPart) {
      // Just update state - AnimatedSwitcher handles the animation
      setState(() => _currentTextPart++);
      _triggerDoriSpeech();
    }
  }

  void _goToNextStep() {
    AppHaptics.light();

    if (!_isLastStep) {
      // Ultra smooth exit animation - slides left with slight fade
      _slideAnimation = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(-0.12, 0),
      ).animate(CurvedAnimation(
        parent: _slideController,
        curve: const Cubic(0.4, 0.0, 1.0, 1.0), // Material accelerate
      ));

      _fadeController.reverse().then((_) {
        setState(() {
          _currentStep++;
          _currentTextPart = 0;
        });

        // Scroll to top smoothly on new step
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 400),
            curve: const Cubic(0.0, 0.0, 0.2, 1.0),
          );
        }

        // Ultra smooth enter from right
        _slideAnimation = Tween<Offset>(
          begin: const Offset(0.12, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: _slideController,
          curve: const Cubic(0.0, 0.0, 0.2, 1.0), // Material decelerate
        ));

        _slideController.forward(from: 0);
        _fadeController.forward();
        _triggerDoriSpeech();
        _updateUrl(); // Update URL for new step

        // Update scroll indicators after content settles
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
      // Just update state - AnimatedSwitcher handles the animation
      AppHaptics.light();
      setState(() => _currentTextPart--);
      _triggerDoriSpeech();
    } else if (_currentStep > 0) {
      // Ultra smooth exit animation - slides right
      AppHaptics.light();
      _slideAnimation = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.12, 0),
      ).animate(CurvedAnimation(
        parent: _slideController,
        curve: const Cubic(0.4, 0.0, 1.0, 1.0), // Material accelerate
      ));

      _fadeController.reverse().then((_) {
        setState(() {
          _currentStep--;
          _currentTextPart = _lessonSteps[_currentStep].textParts.length - 1;
        });

        // Scroll to top smoothly
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 400),
            curve: const Cubic(0.0, 0.0, 0.2, 1.0),
          );
        }

        // Ultra smooth enter from left
        _slideAnimation = Tween<Offset>(
          begin: const Offset(-0.12, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: _slideController,
          curve: const Cubic(0.0, 0.0, 0.2, 1.0), // Material decelerate
        ));

        _slideController.forward(from: 0);
        _fadeController.forward();
        _triggerDoriSpeech();
        _updateUrl(); // Update URL for previous step

        // Update scroll indicators after content settles
        Future.delayed(
            const Duration(milliseconds: 100), _updateScrollIndicators);
      });

      _slideController.forward(from: 0);
    }
  }

  void _startExercise() {
    AppHaptics.medium();
    setState(() {
      _showExercise = true;
      _exerciseCompleted = false;
      _currentMood = AvatarMood.encouraging;
      _currentLevel = 0;
    });
    _avatarKey.currentState?.startSpeaking(
      LocalizationService.instance.tr('dori_exercise_start'),
    );
    _updateUrl(); // Update URL to exercise

    // Mark exercise as started
    LearningProgressService.instance.startExercise(
      exerciseId: 'high_low_tones',
      levelId: 'grundschule',
    );

    _startExerciseLevel(0);
  }

  void _goBackFromExercise() {
    AppHaptics.light();
    _stopSoundLoop();
    _cancelHoldTimer();
    setState(() {
      _showExercise = false;
      // Go to the last step (exercise preview)
      _currentStep = _lessonSteps.length - 1;
      _currentTextPart = _lessonSteps[_currentStep].textParts.length - 1;
    });
    _triggerDoriSpeech();
    _updateUrl(); // Update URL to lesson step
  }

  void _startExerciseLevel(int levelIndex) {
    if (levelIndex >= _exerciseLevels.length) return;

    setState(() {
      _currentLevel = levelIndex;
      _currentTaskIndex = 0;
      _totalTasksInLevel = _exerciseLevels[levelIndex].taskCount;
      _currentMood = AvatarMood.explaining;
    });

    _startNextTask();
  }

  void _startNextTask() {
    final level = _exerciseLevels[_currentLevel];

    // Generate targets based on level configuration, avoiding last used target
    _targetSoundIndices =
        _generateTargets(level, avoidIndex: _lastUsedTargetIndex);
    _currentTargetIndex = 0;

    // Update last used target for next time
    if (_targetSoundIndices.isNotEmpty) {
      _lastUsedTargetIndex = _targetSoundIndices.last;
    }

    setState(() {
      _soundFeedbackState = _SoundFeedbackState.searching;
      _directionHint = null;
      _holdProgress = 0.0;
      _showSelectionResult = false;
      _currentMood = AvatarMood.curious;
    });

    // Target is shown visually - no auto-play sound
  }

  List<int> _generateTargets(_SoundExerciseLevel level, {int? avoidIndex}) {
    final random = math.Random();
    final List<int> availableIndices = [];

    // Filter indices based on level requirements
    for (int i = 0; i < _soundMappings.length; i++) {
      final mapping = _soundMappings[i];
      bool include = false;

      switch (level.filterType) {
        case _SoundFilterType.all:
          include = true;
          break;
        case _SoundFilterType.animalsOnly:
          include = mapping.isAnimal;
          break;
        case _SoundFilterType.instrumentsOnly:
          include = !mapping.isAnimal;
          break;
      }

      if (include) {
        availableIndices.add(i);
      }
    }

    // Handle extreme finding (lowest/highest)
    if (level.findExtreme != null) {
      if (level.findExtreme == _SoundExtremeType.lowest) {
        return [availableIndices.first];
      } else {
        return [availableIndices.last];
      }
    }

    // Select random targets, avoiding the last used index for first pick
    final targets = <int>[];
    final tempAvailable = List<int>.from(availableIndices);

    // Remove the avoidIndex from first pick if available and we have alternatives
    List<int> firstPickPool = List<int>.from(tempAvailable);
    if (avoidIndex != null &&
        firstPickPool.contains(avoidIndex) &&
        firstPickPool.length > 1) {
      firstPickPool.remove(avoidIndex);
    }

    for (int i = 0; i < level.targetCount && tempAvailable.isNotEmpty; i++) {
      // Use restricted pool only for first pick
      final pool = (i == 0) ? firstPickPool : tempAvailable;
      if (pool.isEmpty) break;

      final index = random.nextInt(pool.length);
      final chosen = pool[index];
      targets.add(chosen);

      // Remove from both pools
      tempAvailable.remove(chosen);
      firstPickPool.remove(chosen);
    }

    return targets;
  }

  void _onExerciseToneChanged(String tone) {
    final previousTone = _currentPlayedTone;

    // If same tone, just ensure sound is still playing
    if (previousTone == tone) {
      // Ensure sound is still looping (reliability fix)
      if (_currentlyLoopingTone != tone) {
        _playSoundForTone(tone);
      }
      return;
    }

    // If tone changed, cancel any hold timer and reset selection result
    if (previousTone != null) {
      _cancelHoldTimer();
      _stopSoundLoop();
    }

    setState(() {
      _currentPlayedTone = tone;
      _showSelectionResult = false;
      _soundFeedbackState = _SoundFeedbackState.searching;
      _holdProgress = 0.0;
      _isHolding = false;
    });

    // Start playing the sound for this tone
    _playSoundForTone(tone);

    // Start hold timer for selection
    _startHoldTimer();
  }

  void _onExerciseToneReleased() {
    _stopSoundLoop();
    _cancelHoldTimer();

    // If waiting for release after correct answer, continue to next
    final shouldContinue = _waitingForRelease;

    setState(() {
      _currentPlayedTone = null;
      _soundFeedbackState = _SoundFeedbackState.searching;
      _showSelectionResult = false;
      _holdProgress = 0.0;
      _isHolding = false;
      _waitingForRelease = false;
    });

    // Continue to next target after release
    if (shouldContinue) {
      _onTargetFound();
    }
  }

  Future<void> _playSoundForTone(String tone) async {
    final toneIndex = _allTones.indexOf(tone);
    if (toneIndex < 0 || toneIndex >= _soundMappings.length) return;

    final mapping = _soundMappings[toneIndex];

    // Don't restart if already playing this tone
    if (_currentlyLoopingTone == tone) return;

    _stopSoundLoop();
    _currentlyLoopingTone = tone;

    try {
      // Play sound on loop - ensure loop mode is set
      _soundPlayer.setReleaseMode(ReleaseMode.loop);

      if (kIsWeb) {
        final webUrl = 'assets/assets/${mapping.soundFile}';
        await _soundPlayer.play(UrlSource(webUrl));
      } else {
        await _soundPlayer.play(AssetSource(mapping.soundFile));
      }
    } catch (e) {
      debugPrint('Error playing sound: $e');
    }
  }

  void _stopSoundLoop() {
    _soundPlayer.stop();
    _currentlyLoopingTone = null;
  }

  void _startHoldTimer() {
    _cancelHoldTimer();

    setState(() {
      _isHolding = true;
      _holdProgress = 0.0;
    });

    final startTime = DateTime.now();
    final currentTone = _currentPlayedTone;

    _holdProgressTimer =
        Timer.periodic(const Duration(milliseconds: 50), (timer) {
      // If tone changed during hold, cancel
      if (_currentPlayedTone != currentTone) {
        timer.cancel();
        return;
      }

      final elapsed = DateTime.now().difference(startTime);
      final progress = elapsed.inMilliseconds / _holdDuration.inMilliseconds;

      if (progress >= 1.0) {
        timer.cancel();
        // Now evaluate if the selection was correct
        if (currentTone != null) {
          _evaluateSelection(currentTone);
        }
      } else {
        setState(() {
          _holdProgress = progress;
        });
      }
    });
  }

  void _cancelHoldTimer() {
    _holdProgressTimer?.cancel();
    _holdProgressTimer = null;
    setState(() {
      _holdProgress = 0.0;
      _isHolding = false;
    });
  }

  /// Stops all holding state when BLE disconnects or exercise ends
  void _stopHolding() {
    _stopSoundLoop();
    _cancelHoldTimer();
    _holdProgress = 0.0;
    _isHolding = false;
  }

  void _evaluateSelection(String tone) {
    if (_targetSoundIndices.isEmpty ||
        _currentTargetIndex >= _targetSoundIndices.length) return;

    final toneIndex = _allTones.indexOf(tone);
    final targetIndex = _targetSoundIndices[_currentTargetIndex];

    if (toneIndex == targetIndex) {
      // Correct! Wait for release to continue
      setState(() {
        _soundFeedbackState = _SoundFeedbackState.correct;
        _directionHint = null;
        _showSelectionResult = true;
        _lastSelectionCorrect = true;
        _waitingForRelease = true; // User must release to continue
        _currentMood = AvatarMood.celebrating;
      });
      // Don't auto-continue - wait for _onExerciseToneReleased
    } else {
      // Wrong - now show direction hint
      final direction = toneIndex < targetIndex ? 'higher' : 'lower';
      final distance = (toneIndex - targetIndex).abs();
      final isClose = distance <= 2;

      setState(() {
        _soundFeedbackState =
            isClose ? _SoundFeedbackState.close : _SoundFeedbackState.wrong;
        _directionHint = direction;
        _showSelectionResult = true;
        _lastSelectionCorrect = false;
        _holdProgress = 0.0;
        _currentMood = AvatarMood.encouraging;
      });

      // Reset after showing result
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && !_lastSelectionCorrect) {
          setState(() {
            _showSelectionResult = false;
            _soundFeedbackState = _SoundFeedbackState.searching;
          });
        }
      });
    }
  }

  void _onTargetFound() {
    AppHaptics.success();
    _stopSoundLoop();

    setState(() {
      _currentTargetIndex++;
      _holdProgress = 0.0;
      _soundFeedbackState = _SoundFeedbackState.searching;
      _showSelectionResult = false;
      _isHolding = false;
    });

    // Check if all targets in this task are found
    if (_currentTargetIndex >= _targetSoundIndices.length) {
      _onTaskCompleted();
    }
    // Next target will be shown visually - no auto-play sound
  }

  void _onTaskCompleted() {
    AppHaptics.medium();

    setState(() {
      _currentMood = AvatarMood.celebrating;
      _currentTaskIndex++;
    });

    // Check if level is complete
    if (_currentTaskIndex >= _totalTasksInLevel) {
      _onLevelCompleted();
    } else {
      // Start next task in this level
      Future.delayed(const Duration(seconds: 1), () {
        if (mounted) {
          _startNextTask();
        }
      });
    }
  }

  void _onLevelCompleted() {
    AppHaptics.success();
    // Exercise complete - all 5 tones found!
    _completeExercise();
  }

  void _completeExercise() {
    setState(() {
      _exerciseCompleted = true;
      _currentMood = AvatarMood.celebrating;
    });

    _avatarKey.currentState?.startWaving();

    // Mark exercise as completed
    LearningProgressService.instance.completeExercise(
      exerciseId: 'high_low_tones',
      levelId: 'grundschule',
      metadata: {
        'tonesFound': 5,
      },
    );
  }

  void _resetExercise() {
    setState(() {
      _currentLevel = 0;
      _exerciseCompleted = false;
      _currentPlayedTone = null;
      _currentMood = AvatarMood.encouraging;
    });
    _avatarKey.currentState?.startSpeaking(
      LocalizationService.instance.tr('dori_try_again'),
    );
    _startExerciseLevel(0);
  }

  Future<void> _playSound(String emoji) async {
    AppHaptics.light();

    // Map emoji to sound file - use constant comparison
    String? soundFile;
    if (emoji == _whaleEmoji || emoji.contains(_whaleEmoji)) {
      soundFile = 'sounds/highlowtones/whale.mp3';
    } else if (emoji == _lionEmoji || emoji.contains(_lionEmoji)) {
      soundFile = 'sounds/highlowtones/lion.mp3';
    } else if (emoji == _bearEmoji || emoji.contains(_bearEmoji)) {
      soundFile = 'sounds/highlowtones/bear.mp3';
    } else if (emoji == _mouseEmoji || emoji.contains(_mouseEmoji)) {
      soundFile = 'sounds/highlowtones/mouse.mp3';
    } else if (emoji == _birdEmoji || emoji.contains(_birdEmoji)) {
      soundFile = 'sounds/highlowtones/bird.mp3';
    } else if (emoji == _cricketEmoji || emoji.contains(_cricketEmoji)) {
      soundFile = 'sounds/highlowtones/cricket.mp3';
    } else if (emoji == _violinEmoji || emoji.contains(_violinEmoji)) {
      soundFile = 'sounds/highlowtones/contrabass.mp3';
    } else if (emoji == _drumEmoji || emoji.contains(_drumEmoji)) {
      soundFile = 'sounds/highlowtones/drum.mp3';
    } else if (emoji == _triangleEmoji || emoji.contains(_triangleEmoji)) {
      soundFile = 'sounds/highlowtones/triangle.mp3';
    } else if (emoji == _whistleEmoji || emoji.contains(_whistleEmoji)) {
      soundFile = 'sounds/highlowtones/whistle.mp3';
    }

    if (soundFile != null) {
      // Stop any currently playing sound
      await _soundPlayer.stop();
      _soundProgressTimer?.cancel();

      // Reset state
      setState(() {
        _currentlyPlayingEmoji = emoji;
        _soundProgress = 0.0;
      });

      try {
        // Play the sound file from assets
        // On web, use UrlSource with the asset path (relative to index.html)
        // On mobile, use AssetSource (relative to assets folder)

        debugPrint('🔊 Playing sound: $soundFile (kIsWeb: $kIsWeb)');

        if (kIsWeb) {
          // Web: Use UrlSource with path relative to web root
          // Flutter web puts assets at /assets/assets/sounds/...
          final webUrl = 'assets/assets/$soundFile';
          debugPrint('🔊 Web URL: $webUrl');
          await _soundPlayer.play(UrlSource(webUrl));
        } else {
          // Mobile: Use AssetSource (relative to pubspec assets)
          await _soundPlayer.play(AssetSource(soundFile));
        }

        // Start progress tracking timer - play max 3 seconds
        const progressInterval = Duration(milliseconds: 50);
        final maxDurationMs = _maxSoundDuration.inMilliseconds;
        int elapsedMs = 0;

        _soundProgressTimer = Timer.periodic(progressInterval, (timer) async {
          elapsedMs += progressInterval.inMilliseconds;

          if (elapsedMs >= maxDurationMs) {
            // Stop after max duration (3 seconds)
            await _soundPlayer.stop();
            timer.cancel();
            if (mounted) {
              setState(() {
                _currentlyPlayingEmoji = null;
                _soundProgress = 0.0;
              });
            }
          } else {
            // Update progress
            if (mounted) {
              setState(() {
                _soundProgress = elapsedMs / maxDurationMs;
              });
            }
          }
        });

        // Also listen for natural completion (if sound is shorter than 3 seconds)
        _soundPlayer.onPlayerComplete.first.then((_) {
          _soundProgressTimer?.cancel();
          if (mounted) {
            setState(() {
              _currentlyPlayingEmoji = null;
              _soundProgress = 0.0;
            });
          }
        });
      } catch (e) {
        // If sound file fails, reset state
        debugPrint('Error playing sound: $e');
        if (mounted) {
          setState(() {
            _currentlyPlayingEmoji = null;
            _soundProgress = 0.0;
          });
        }
      }
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateScrollIndicators);
    _scrollController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _waveController.dispose();
    _bleSubscription?.cancel();
    _bleStatusSubscription?.cancel();
    _holdProgressTimer?.cancel();
    _audioEngine?.dispose();
    _soundProgressTimer?.cancel();
    _soundPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Better detection for bottom navbar
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    // Assume bottom navbar exists on mobile-sized screens or when there's system padding
    // Most mobile screens with nav bars are under 900px height in portrait
    final hasBottomNavbar = bottomPadding > 0 ||
        screenHeight < 800 ||
        (screenWidth < 600 && screenHeight < 1000);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: AvatarEyeTrackingRegion(
        avatarKey: _avatarKey,
        child: SafeArea(
          bottom: false, // We handle bottom padding manually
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
                  l10n.tr('high_low_tones'),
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
                  ? const Color(0xFF4A90FF)
                  : isPast
                      ? const Color(0xFF4A90FF).withValues(alpha: 0.6)
                      : Colors.white.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(5),
              // Clean UI - no glow effects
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
        // Left panel: 380px min, Right panel: 420px min when animation, Gap: 100px, Padding: 48px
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
                          currentPage: 'Learn - Elementary School',
                          currentExercise: 'High and Low Tones',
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
                currentPage: 'Learn - Elementary School',
                currentExercise: 'High and Low Tones',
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
                  // Text content
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    switchInCurve: const Cubic(0.0, 0.0, 0.2, 1.0),
                    switchOutCurve: const Cubic(0.4, 0.0, 1.0, 1.0),
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: CurvedAnimation(
                          parent: animation,
                          curve:
                              const Interval(0.1, 1.0, curve: Curves.easeOut),
                        ),
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0.0, 0.03),
                            end: Offset.zero,
                          ).animate(CurvedAnimation(
                            parent: animation,
                            curve: const Cubic(0.0, 0.0, 0.2, 1.0),
                          )),
                          child: child,
                        ),
                      );
                    },
                    child: SizedBox(
                      key: ValueKey(
                          'text_down_${_currentStep}_$_currentTextPart'),
                      width: double.infinity,
                      child: _buildHighlightedText(_currentText),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Text progress indicator + tap hint
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Progress dots for text parts
                      Row(
                        children: List.generate(totalParts, (index) {
                          final isActive = index == _currentTextPart;
                          final isPast = index < _currentTextPart;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            curve: const Cubic(0.0, 0.0, 0.2, 1.0),
                            margin: const EdgeInsets.only(right: 6),
                            width: isActive ? 22 : 8,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? const Color(0xFF4A90FF)
                                  : isPast
                                      ? const Color(0xFF4A90FF)
                                          .withValues(alpha: 0.5)
                                      : Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          );
                        }),
                      ),
                      // Tap hint
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                        opacity: _isLastTextPart ? 0.0 : 1.0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF4A90FF).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                LocalizationService.instance.tr('tap_continue'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF4A90FF),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.touch_app_rounded,
                                size: 14,
                                color: Color(0xFF4A90FF),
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
            // Tail pointing DOWN (positioned at bottom center of bubble)
            Positioned(
              bottom: 0,
              child: CustomPaint(
                size: const Size(28, 16),
                painter: _BubbleTailPainter(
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
      // Only animate the whole bubble when changing slides (steps) - ultra smooth
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 550),
        switchInCurve: const Cubic(0.0, 0.0, 0.2, 1.0), // Material decelerate
        switchOutCurve: const Cubic(0.4, 0.0, 1.0, 1.0), // Material accelerate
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
                curve: const Cubic(0.0, 0.0, 0.2, 1.0), // Material decelerate
              )),
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.98, end: 1.0).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: const Cubic(0.0, 0.0, 0.2, 1.0),
                  ),
                ),
                child: child,
              ),
            ),
          );
        },
        // Key only changes with step, not text part
        child: Stack(
          key: ValueKey('step_$_currentStep'),
          clipBehavior: Clip.none,
          children: [
            // Main speech bubble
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
                  // Text content - ultra smooth within same slide
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    switchInCurve: const Cubic(0.0, 0.0, 0.2, 1.0),
                    switchOutCurve: const Cubic(0.4, 0.0, 1.0, 1.0),
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: CurvedAnimation(
                          parent: animation,
                          curve:
                              const Interval(0.1, 1.0, curve: Curves.easeOut),
                        ),
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0.0, 0.03),
                            end: Offset.zero,
                          ).animate(CurvedAnimation(
                            parent: animation,
                            curve: const Cubic(0.0, 0.0, 0.2, 1.0),
                          )),
                          child: child,
                        ),
                      );
                    },
                    child: SizedBox(
                      key: ValueKey('text_${_currentStep}_$_currentTextPart'),
                      width: double.infinity,
                      child: _buildHighlightedText(_currentText),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Text progress indicator + tap hint
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Progress dots for text parts - ultra smooth
                      Row(
                        children: List.generate(totalParts, (index) {
                          final isActive = index == _currentTextPart;
                          final isPast = index < _currentTextPart;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            curve: const Cubic(0.0, 0.0, 0.2, 1.0),
                            margin: const EdgeInsets.only(right: 6),
                            width: isActive ? 22 : 8,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? const Color(0xFF4A90FF)
                                  : isPast
                                      ? const Color(0xFF4A90FF)
                                          .withValues(alpha: 0.5)
                                      : Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          );
                        }),
                      ),
                      // Tap hint - animate visibility smoothly
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                        opacity: _isLastTextPart ? 0.0 : 1.0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF4A90FF).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                LocalizationService.instance.tr('tap_continue'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF4A90FF),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.touch_app_rounded,
                                size: 14,
                                color: Color(0xFF4A90FF),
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
            // Speech bubble tail pointing down to Dóri (centered)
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

    // Position buttons just above the bottom navigation bar
    // Bottom navbar is typically 56-80px, plus safe area padding
    final safeAreaBottom = MediaQuery.of(context).padding.bottom;
    final safeBottomPadding = hasBottomNavbar
        ? 90.0 + safeAreaBottom // Slightly higher above navbar for better look
        : math.max(24.0, safeAreaBottom + 16);

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, safeBottomPadding),
      decoration: BoxDecoration(
        // Gradient for smooth blend with content above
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
          constraints:
              const BoxConstraints(maxWidth: 400), // Max width for buttons
          child: Row(
            children: [
              // Back button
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
              // Next/Start button
              Expanded(
                flex: canGoBack ? 1 : 1,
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
                    backgroundColor: const Color(0xFF4A90FF),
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
      case _AnimationType.soundWaves:
        return _buildSoundWavesAnimation();
      case _AnimationType.bigAnimals:
        return _buildInteractiveAnimals(step.interactiveElements ?? [],
            isLow: true);
      case _AnimationType.smallAnimals:
        return _buildInteractiveAnimals(step.interactiveElements ?? [],
            isLow: false);
      case _AnimationType.comparison:
        return _buildComparisonAnimation();
      case _AnimationType.instruments:
        return _buildInteractiveInstruments(step.interactiveElements ?? []);
      case _AnimationType.xylophone:
        return _buildXylophone();
      case _AnimationType.exercisePreview:
        return _buildExercisePreview();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildSoundWavesAnimation() {
    return AnimatedBuilder(
      animation: _waveAnimation,
      builder: (context, child) {
        return Container(
          height: 140,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildWaveColumn(
                LocalizationService.instance.tr('deep'),
                const Color(0xFF6B4EE6),
                0.5,
                20,
              ),
              _buildWaveColumn(
                LocalizationService.instance.tr('high'),
                const Color(0xFFFF6B9D),
                3.0,
                12,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWaveColumn(
      String label, Color color, double frequency, double amplitude) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 80,
          height: 50,
          child: CustomPaint(
            painter: _WavePainter(
              animation: _waveAnimation.value,
              frequency: frequency,
              color: color,
              amplitude: amplitude,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInteractiveAnimals(List<String> animals, {required bool isLow}) {
    // Bright purple for LOW/DEEP, bright pink for HIGH - visible on dark background
    final color = isLow ? const Color(0xFFB388FF) : const Color(0xFFFF80AB);
    final label = isLow
        ? LocalizationService.instance.tr('deep_tone')
        : LocalizationService.instance.tr('high_tone');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: animals.map((emoji) {
              return _buildTappableItem(
                emoji: emoji,
                size: isLow ? 55 : 42,
                color: color,
                onTap: () => _playSound(emoji),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          AnimatedBuilder(
            animation: _waveAnimation,
            builder: (context, child) {
              return SizedBox(
                height: 40,
                child: CustomPaint(
                  size: const Size(180, 40),
                  painter: _WavePainter(
                    animation: _waveAnimation.value,
                    frequency: isLow ? 0.5 : 3.0,
                    color: color,
                    amplitude: isLow ? 16 : 10,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isLow
                      ? Icons.arrow_downward_rounded
                      : Icons.arrow_upward_rounded,
                  color: color,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTappableItem({
    required String emoji,
    required double size,
    required Color color,
    required VoidCallback onTap,
    String? label,
  }) {
    final isPlaying = _currentlyPlayingEmoji == emoji;

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isPlaying ? 0.25 : 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: color.withValues(alpha: isPlaying ? 0.6 : 0.25),
                width: 2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(emoji, style: TextStyle(fontSize: size)),
                if (label != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.white.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                // Progress bar when playing
                if (isPlaying) ...[
                  const SizedBox(height: 6),
                  SizedBox(
                    width: size + 20,
                    height: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: _soundProgress,
                        backgroundColor: color.withValues(alpha: 0.2),
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Pulsing ring animation when playing
          if (isPlaying)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 600),
              builder: (context, value, child) {
                return Container(
                  width: size + 40 + (value * 20),
                  height: size + 40 + (value * 20),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.4 * (1 - value)),
                      width: 2,
                    ),
                  ),
                );
              },
              onEnd: () {
                // Repeat the animation while playing
                if (mounted && _currentlyPlayingEmoji == emoji) {
                  setState(() {});
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _buildComparisonAnimation() {
    return AnimatedBuilder(
      animation: _waveAnimation,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildComparisonItem(
                _whaleEmoji,
                LocalizationService.instance.tr('deep'),
                const Color(0xFFB388FF),
                0.5,
                18,
              ),
              const Icon(Icons.compare_arrows_rounded,
                  color: Colors.white30, size: 24),
              _buildComparisonItem(
                _mouseEmoji,
                LocalizationService.instance.tr('high'),
                const Color(0xFFFF80AB),
                3.0,
                10,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildComparisonItem(
    String emoji,
    String label,
    Color color,
    double frequency,
    double amplitude,
  ) {
    final isPlaying = _currentlyPlayingEmoji == emoji;

    return GestureDetector(
      onTap: () => _playSound(emoji),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 45)),
              const SizedBox(height: 6),
              SizedBox(
                width: 60,
                height: 30,
                child: CustomPaint(
                  painter: _WavePainter(
                    animation: _waveAnimation.value,
                    frequency: frequency,
                    color: color,
                    amplitude: amplitude,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isPlaying ? 0.4 : 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    if (isPlaying) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 50,
                        height: 3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: _soundProgress,
                            backgroundColor: color.withValues(alpha: 0.3),
                            valueColor: AlwaysStoppedAnimation<Color>(color),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          // Pulsing ring animation when playing
          if (isPlaying)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 600),
              builder: (context, value, child) {
                return Container(
                  width: 70 + (value * 20),
                  height: 70 + (value * 20),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.4 * (1 - value)),
                      width: 2,
                    ),
                  ),
                );
              },
              onEnd: () {
                if (mounted && _currentlyPlayingEmoji == emoji) {
                  setState(() {});
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _buildInteractiveInstruments(List<String> instruments) {
    final l10n = LocalizationService.instance;
    final labels = {
      _violinEmoji: l10n.tr('contrabass'),
      _drumEmoji: l10n.tr('big_drum'),
      _triangleEmoji: l10n.tr('triangle'),
      _whistleEmoji: l10n.tr('whistle'),
    };

    final isLow = {
      _violinEmoji: true,
      _drumEmoji: true,
      _triangleEmoji: false,
      _whistleEmoji: false
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: instruments.map((emoji) {
          final low = isLow[emoji] ?? true;
          // Bright purple for LOW/DEEP, bright pink for HIGH
          final color = low ? const Color(0xFFB388FF) : const Color(0xFFFF80AB);
          return _buildTappableItem(
            emoji: emoji,
            size: 36,
            color: color,
            label: labels[emoji],
            onTap: () => _playSound(emoji),
          );
        }).toList(),
      ),
    );
  }

  // Xylophone keys data - big keys = low tones (purple), small keys = high tones (pink)
  static const List<_XylophoneKey> _xylophoneKeys = [
    // Low tones - Purple shades (bright, visible)
    _XylophoneKey(note: 'C3', height: 90, color: Color(0xFF9C5FFF)),
    _XylophoneKey(note: 'D3', height: 85, color: Color(0xFFA66FFF)),
    _XylophoneKey(note: 'E3', height: 80, color: Color(0xFFB07FFF)),
    _XylophoneKey(note: 'F3', height: 75, color: Color(0xFFBA8FFF)),
    _XylophoneKey(note: 'G3', height: 70, color: Color(0xFFC49FFF)),
    _XylophoneKey(note: 'A3', height: 65, color: Color(0xFFCEAFFF)),
    _XylophoneKey(note: 'H3', height: 60, color: Color(0xFFD8BFFF)),
    // High tones - Pink shades (bright, visible)
    _XylophoneKey(note: 'C4', height: 55, color: Color(0xFFFFB8D0)),
    _XylophoneKey(note: 'D4', height: 52, color: Color(0xFFFFA8C4)),
    _XylophoneKey(note: 'E4', height: 49, color: Color(0xFFFF98B8)),
    _XylophoneKey(note: 'F4', height: 46, color: Color(0xFFFF88AC)),
    _XylophoneKey(note: 'G4', height: 43, color: Color(0xFFFF78A0)),
    _XylophoneKey(note: 'A4', height: 40, color: Color(0xFFFF6894)),
    _XylophoneKey(note: 'H4', height: 37, color: Color(0xFFFF5888)),
  ];

  Widget _buildXylophone() {
    final l10n = LocalizationService.instance;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          // Xylophone title
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('🎹', style: TextStyle(fontSize: 24)),
              const SizedBox(width: 8),
              Text(
                l10n.tr('xylophone'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Xylophone keys
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children:
                  _xylophoneKeys.map((key) => _buildXylophoneKey(key)).toList(),
            ),
          ),
          const SizedBox(height: 16),
          // Labels with consistent purple/pink colors
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFB388FF).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_downward_rounded,
                        color: Color(0xFFB388FF), size: 16),
                    const SizedBox(width: 4),
                    Text(
                      '${l10n.tr("deep")} (${l10n.tr("big_body_deep_tone").split('→')[0].trim()})',
                      style: const TextStyle(
                        color: Color(0xFFB388FF),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF80AB).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_upward_rounded,
                        color: Color(0xFFFF80AB), size: 16),
                    const SizedBox(width: 4),
                    Text(
                      '${l10n.tr("high")} (${l10n.tr("small_body_high_tone").split('→')[0].trim()})',
                      style: const TextStyle(
                        color: Color(0xFFFF80AB),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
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

  Widget _buildXylophoneKey(_XylophoneKey key) {
    return GestureDetector(
      onTapDown: (_) async {
        AppHaptics.light();
        // Use xylophone mode for authentic metallic percussive sound
        await _audioEngine?.onPress(key.note,
            volume: 0.7, useXylophoneMode: true);
      },
      onTapUp: (_) async {
        // Xylophone auto-releases, but call release for safety
        await _audioEngine?.onRelease(key.note);
      },
      onTapCancel: () async {
        await _audioEngine?.onRelease(key.note);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        width: 28,
        height: key.height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              key.color.withValues(alpha: 0.9),
              key.color,
              key.color.withValues(alpha: 0.7),
            ],
          ),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.3),
            width: 1,
          ),
          // Clean UI - no glow effects
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                key.note,
                style: const TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExercisePreview() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildPreviewIcon(
                  Icons.volume_up_rounded, const Color(0xFF4A90FF)),
              const SizedBox(width: 12),
              const Icon(Icons.arrow_forward_rounded,
                  color: Colors.white30, size: 20),
              const SizedBox(width: 12),
              _buildPreviewIcon(
                  Icons.music_note_rounded, const Color(0xFF4CAF50)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildFeedbackChip(l10n.tr('go_higher'), const Color(0xFFFF5252),
                  Icons.arrow_upward_rounded),
              const SizedBox(width: 8),
              _buildFeedbackChip(l10n.tr('tone_close'), const Color(0xFFFFB74D),
                  Icons.remove_rounded),
              const SizedBox(width: 8),
              _buildFeedbackChip(l10n.tr('correct'), const Color(0xFF4CAF50),
                  Icons.check_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewIcon(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 28),
    );
  }

  Widget _buildFeedbackChip(String label, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
                color: color, fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  // ==================== EXERCISE VIEW ====================

  /// Get the current target sound mapping
  _SoundMapping? _getCurrentTargetMapping() {
    if (_targetSoundIndices.isEmpty ||
        _currentTargetIndex >= _targetSoundIndices.length) {
      return null;
    }
    return _soundMappings[_targetSoundIndices[_currentTargetIndex]];
  }

  Widget _buildExerciseView() {
    final isConnected = widget.bleController.status == AppBleStatus.connected;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final hasBottomNavbar = bottomPadding > 0 || screenHeight < 700;

    // If not connected, show friendly connection prompt
    if (!isConnected) {
      return _buildConnectionRequiredView(hasBottomNavbar);
    }

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, hasBottomNavbar ? 100 : 32),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Column(
            children: [
              // Compact header with progress
              _buildExerciseHeader(),
              const SizedBox(height: 20),

              // Main content card - unified design
              _buildMainExerciseCard(),
              const SizedBox(height: 16),

              // Tone player with visual indicator
              _buildEnhancedTonePlayer(),
              const SizedBox(height: 20),

              // Action buttons row
              _buildActionButtonsRow(),
            ],
          ),
        ),
      ),
    );
  }

  /// Build a friendly view when BLE device is not connected
  Widget _buildConnectionRequiredView(bool hasBottomNavbar) {
    final l10n = LocalizationService.instance;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 20, 24, hasBottomNavbar ? 100 : 40),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Back button aligned left
              Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: _goBackFromExercise,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.arrow_back_rounded,
                        size: 22,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),

              // Dori avatar with encouraging mood
              AppAvatar(
                key: _avatarKey,
                size: 100,
                mood: AvatarMood.curious,
                showSpeechBubble: false,
                currentPage: 'Learn - Exercise',
                currentExercise: 'High and Low Tones',
              ),
              const SizedBox(height: 24),

              // Connection required card
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFF4A90FF).withValues(alpha: 0.12),
                      const Color(0xFF6C63FF).withValues(alpha: 0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0xFF4A90FF).withValues(alpha: 0.25),
                    width: 2,
                  ),
                ),
                child: Column(
                  children: [
                    // Icon with animated ring
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4A90FF).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF4A90FF).withValues(alpha: 0.3),
                          width: 3,
                        ),
                      ),
                      child: const Icon(
                        Icons.bluetooth_rounded,
                        size: 48,
                        color: Color(0xFF4A90FF),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Title
                    Text(
                      l10n.tr('device_required_title'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),

                    // Description
                    Text(
                      l10n.tr('device_required_desc'),
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),

                    // Steps to connect
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          _buildConnectionStep(
                            '1',
                            l10n.tr('connection_step_1'),
                            Icons.power_settings_new_rounded,
                          ),
                          const SizedBox(height: 12),
                          _buildConnectionStep(
                            '2',
                            l10n.tr('connection_step_2'),
                            Icons.bluetooth_searching_rounded,
                          ),
                          const SizedBox(height: 12),
                          _buildConnectionStep(
                            '3',
                            l10n.tr('connection_step_3'),
                            Icons.check_circle_outline_rounded,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Connect button
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => context.go('/'),
                  icon: const Icon(Icons.bluetooth_connected_rounded, size: 20),
                  label: Text(
                    l10n.tr('go_to_connect'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: const Color(0xFF4A90FF),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Back to lesson button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _goBackFromExercise,
                  icon: const Icon(Icons.school_rounded, size: 18),
                  label: Text(
                    l10n.tr('back_to_lesson'),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side:
                        BorderSide(color: Colors.white.withValues(alpha: 0.2)),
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

  Widget _buildConnectionStep(String number, String text, IconData icon) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: const Color(0xFF4A90FF).withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Color(0xFF4A90FF),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Icon(icon, size: 20, color: Colors.white.withValues(alpha: 0.5)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExerciseHeader() {
    final l10n = LocalizationService.instance;
    // Simple progress: current target out of total targets
    final totalTargets = _targetSoundIndices.length;
    final completedTargets = _currentTargetIndex;
    final progress = totalTargets > 0 ? completedTargets / totalTargets : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Back button - more visible
              Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: _goBackFromExercise,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                    ),
                    child: Icon(
                      Icons.arrow_back_rounded,
                      size: 20,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Exercise title
              Expanded(
                child: Text(
                  l10n.tr('find_the_sounds'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),

              // Progress badge
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF4A90FF).withValues(alpha: 0.2),
                      const Color(0xFF6C63FF).withValues(alpha: 0.15),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFF4A90FF).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.music_note_rounded,
                      size: 16,
                      color: const Color(0xFF4A90FF),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$completedTargets/$totalTargets',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF4A90FF),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Progress bar - clean UI
          Container(
            height: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: Colors.white.withValues(alpha: 0.08),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Stack(
                children: [
                  // Progress fill
                  FractionallySizedBox(
                    widthFactor: progress,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF4A90FF), Color(0xFF6C63FF)],
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Main card combining target sound, feedback, and hints
  Widget _buildMainExerciseCard() {
    final l10n = LocalizationService.instance;
    final targetMapping = _getCurrentTargetMapping();

    if (targetMapping == null) {
      return const SizedBox.shrink();
    }

    // Determine card state colors - simplified
    Color primaryColor;
    if (_isPlayingSound) {
      primaryColor = const Color(0xFFFFB74D);
    } else if (_showSelectionResult && _lastSelectionCorrect) {
      primaryColor = const Color(0xFF4CAF50);
    } else if (_showSelectionResult && !_lastSelectionCorrect) {
      primaryColor = _soundFeedbackState == _SoundFeedbackState.close
          ? const Color(0xFFFFEB3B)
          : const Color(0xFFFF5252);
    } else {
      primaryColor = const Color(0xFF4A90FF);
    }

    return Container(
      // Fixed minimum height to prevent jumping when content changes
      constraints: const BoxConstraints(minHeight: 340),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Centered target display - always shown
          _buildCenteredTargetDisplay(targetMapping, primaryColor, l10n),

          // Multi-target progress dots
          if (_targetSoundIndices.length > 1) ...[
            const SizedBox(height: 20),
            _buildExerciseProgressDots(primaryColor),
          ],

          // Bottom section container with fixed height to prevent jumping
          const SizedBox(height: 24),
          SizedBox(
            height: 100,
            child: _buildBottomSection(primaryColor, l10n),
          ),
        ],
      ),
    );
  }

  /// Bottom section that shows either hold progress, feedback, or status hint
  Widget _buildBottomSection(Color primaryColor, LocalizationService l10n) {
    if (_holdProgress > 0 && !_showSelectionResult) {
      return _buildHoldProgressSection();
    } else if (_showSelectionResult) {
      return _buildFeedbackSection(primaryColor);
    } else {
      return Center(child: _buildStatusHint(primaryColor, l10n));
    }
  }

  /// Centered target display - clean and professional
  Widget _buildCenteredTargetDisplay(
      _SoundMapping mapping, Color primaryColor, LocalizationService l10n) {
    return Column(
      children: [
        // Category label
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: mapping.isAnimal
                ? const Color(0xFF81C784).withValues(alpha: 0.15)
                : const Color(0xFF64B5F6).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                mapping.isAnimal
                    ? Icons.pets_rounded
                    : Icons.music_note_rounded,
                size: 14,
                color: mapping.isAnimal
                    ? const Color(0xFF81C784)
                    : const Color(0xFF64B5F6),
              ),
              const SizedBox(width: 6),
              Text(
                mapping.isAnimal ? l10n.tr('category_animal') : l10n.tr('category_instrument'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: mapping.isAnimal
                      ? const Color(0xFF81C784)
                      : const Color(0xFF64B5F6),
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Large centered emoji
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: 0.1),
            shape: BoxShape.circle,
            border: Border.all(
              color: primaryColor.withValues(alpha: 0.3),
              width: 3,
            ),
          ),
          child: Center(
            child: Text(
              mapping.emoji,
              style: const TextStyle(fontSize: 52),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Sound name - large and clear
        Text(
          l10n.tr(mapping.nameKey),
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: -0.3,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),

        // Instruction text
        Text(
          l10n.tr('find_the_sound'),
          style: TextStyle(
            fontSize: 14,
            color: primaryColor,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  /// Progress dots for multi-target tasks
  Widget _buildExerciseProgressDots(Color primaryColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_targetSoundIndices.length, (index) {
        final isCompleted = index < _currentTargetIndex;
        final isCurrent = index == _currentTargetIndex;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: isCurrent ? 24 : 10,
          height: 10,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: isCompleted
                ? const Color(0xFF4CAF50)
                : isCurrent
                    ? primaryColor
                    : Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(5),
          ),
        );
      }),
    );
  }

  /// Status hint shown when idle
  Widget _buildStatusHint(Color primaryColor, LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.sensors_rounded,
            size: 18,
            color: primaryColor.withValues(alpha: 0.8),
          ),
          const SizedBox(width: 10),
          Text(
            l10n.tr('dori_find_hint'),
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHoldProgressSection() {
    final l10n = LocalizationService.instance;
    // Don't show emoji during hold - only show after selection completes
    // Use a generic music note icon instead

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF4A90FF).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF4A90FF).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Show question mark icon instead of emoji during hold
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF4A90FF).withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.music_note_rounded,
                    color: Color(0xFF4A90FF),
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tr('holding'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF4A90FF),
                    ),
                  ),
                  Text(
                    '${(_holdProgress * 5).toStringAsFixed(1)}s / 5s',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Progress bar - clean UI
          Container(
            height: 12,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: const Color(0xFF4A90FF).withValues(alpha: 0.15),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: FractionallySizedBox(
                widthFactor: _holdProgress,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF4A90FF), Color(0xFF6C63FF)],
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedbackSection(Color feedbackColor) {
    final l10n = LocalizationService.instance;

    // Get the emoji for what they selected (not the target)
    String? selectedEmoji;
    if (_currentPlayedTone != null) {
      final toneIndex = _allTones.indexOf(_currentPlayedTone!);
      if (toneIndex >= 0 && toneIndex < _soundMappings.length) {
        selectedEmoji = _soundMappings[toneIndex].emoji;
      }
    }

    String feedbackTitle;
    String feedbackSubtitle;

    if (_lastSelectionCorrect) {
      feedbackTitle = l10n.tr('correct');
      // Show release to continue message
      feedbackSubtitle = _waitingForRelease
          ? l10n.tr('release_to_continue')
          : l10n.tr('great_job');
    } else if (_soundFeedbackState == _SoundFeedbackState.close) {
      feedbackTitle = l10n.tr('almost_there');
      feedbackSubtitle = _directionHint == 'higher'
          ? l10n.tr('try_a_bit_higher')
          : l10n.tr('try_a_bit_lower');
    } else {
      feedbackTitle = _directionHint == 'higher'
          ? l10n.tr('go_higher')
          : l10n.tr('go_lower');
      feedbackSubtitle = _directionHint == 'higher'
          ? l10n.tr('move_hand_right')
          : l10n.tr('move_hand_left');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: feedbackColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: feedbackColor.withValues(alpha: 0.25),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          // Selected emoji display (what they chose)
          if (selectedEmoji != null)
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: feedbackColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(
                  color: feedbackColor.withValues(alpha: 0.3),
                  width: 2,
                ),
              ),
              child: Center(
                child: Text(
                  selectedEmoji,
                  style: const TextStyle(fontSize: 24),
                ),
              ),
            ),
          if (selectedEmoji != null) const SizedBox(width: 14),

          // Feedback text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      _lastSelectionCorrect
                          ? Icons.check_circle_rounded
                          : (_directionHint == 'higher'
                              ? Icons.arrow_upward_rounded
                              : Icons.arrow_downward_rounded),
                      color: feedbackColor,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        feedbackTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: feedbackColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  feedbackSubtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.6),
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Clean tone player section
  Widget _buildEnhancedTonePlayer() {
    return Column(
      children: [
        // Simple header with active indicator
        Row(
          children: [
            Icon(
              Icons.piano_rounded,
              size: 18,
              color: Colors.white.withValues(alpha: 0.5),
            ),
            const SizedBox(width: 8),
            Text(
              LocalizationService.instance.tr('tone_finder'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            const Spacer(),
            // Active tone indicator - minimal
            if (_currentPlayedTone != null)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF4CAF50).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF4CAF50),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _currentPlayedTone!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF4CAF50),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // Tone player widget - clean container
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.02),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.05),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: TonePlayerWidget(
              showLabels: true,
              showWaveform: false,
              targetTone: null,
              hideTargetTone: true,
              currentPlayedTone: _currentPlayedTone,
              isVisible: widget.isVisible && !_isPlayingSound,
              useCustomAudio: true,
              customOnTonePlay: (tone) {
                _onExerciseToneChanged(tone);
              },
              customOnToneStop: (tone) {
                _onExerciseToneReleased();
              },
              onToneMatched: (tone) {
                _onExerciseToneChanged(tone);
              },
              onWrongTone: () {},
              onToneReleased: (tone) {
                _onExerciseToneReleased();
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtonsRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Help button only - no replay since we show name/icon instead
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => _showHelpDialog(),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.help_outline_rounded,
                    size: 20,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    LocalizationService.instance.tr('help'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showHelpDialog() {
    final l10n = LocalizationService.instance;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.all(24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF4A90FF).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.help_outline_rounded,
                size: 40,
                color: Color(0xFF4A90FF),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              l10n.tr('how_to_play'),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),
            _buildHelpStep(
              '1',
              l10n.tr('help_step_1'),
              Icons.volume_up_rounded,
              const Color(0xFFFFB74D),
            ),
            const SizedBox(height: 12),
            _buildHelpStep(
              '2',
              l10n.tr('help_step_2'),
              Icons.pan_tool_rounded,
              const Color(0xFF4A90FF),
            ),
            const SizedBox(height: 12),
            _buildHelpStep(
              '3',
              l10n.tr('help_step_3'),
              Icons.timer_rounded,
              const Color(0xFF6C63FF),
            ),
            const SizedBox(height: 12),
            _buildHelpStep(
              '4',
              l10n.tr('help_step_4'),
              Icons.check_circle_rounded,
              const Color(0xFF4CAF50),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: const Color(0xFF4A90FF),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(l10n.tr('got_it')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpStep(
      String number, String text, IconData icon, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ),
      ],
    );
  }

  // ==================== COMPLETION VIEW ====================

  Widget _buildCompletionView() {
    final l10n = LocalizationService.instance;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final hasBottomNavbar =
        bottomPadding > 0 || MediaQuery.of(context).size.height < 700;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, hasBottomNavbar ? 100 : 32),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppAvatar(
                key: _avatarKey,
                size: 90,
                mood: AvatarMood.celebrating,
                action: AvatarAction.waving,
                showSpeechBubble: false,
                currentPage: 'Learn - Elementary School',
                currentExercise: 'High and Low Tones - Completed!',
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4CAF50).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.celebration_rounded,
                          size: 44, color: Color(0xFF4CAF50)),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.tr('dori_completion_title'),
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.tr('dori_completion_message'),
                      style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: Colors.white.withValues(alpha: 0.75)),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('what_you_learned'),
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    _buildLearningSummaryItem(
                        _whaleEmoji, l10n.tr('learned_big_deep')),
                    const SizedBox(height: 4),
                    _buildLearningSummaryItem(
                        _mouseEmoji, l10n.tr('learned_small_high')),
                    const SizedBox(height: 4),
                    _buildLearningSummaryItem(
                        _whistleEmoji, l10n.tr('learned_find_tones')),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // Practice again button - Main action
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _resetExercise,
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: Text(l10n.tr('practice_again'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: const Color(0xFF4CAF50),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 16),
                  label: Text(l10n.tr('back_to_exercises'),
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    foregroundColor: const Color(0xFF4A90FF),
                    side: const BorderSide(color: Color(0xFF4A90FF)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLearningSummaryItem(String emoji, String text) {
    return Row(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
                fontSize: 12, color: Colors.white.withValues(alpha: 0.65)),
          ),
        ),
      ],
    );
  }
}

// ==================== Helper Classes ====================

enum _AnimationType {
  soundWaves,
  bigAnimals,
  smallAnimals,
  comparison,
  instruments,
  xylophone,
  exercisePreview,
}

class _LessonStep {
  final List<String> textParts;
  final AvatarMood mood;
  final bool showAnimation;
  final _AnimationType? animationType;
  final List<String>? interactiveElements;

  _LessonStep({
    required this.textParts,
    required this.mood,
    this.showAnimation = false,
    this.animationType,
    this.interactiveElements,
  });
}

class _XylophoneKey {
  final String note;
  final double height;
  final Color color;

  const _XylophoneKey({
    required this.note,
    required this.height,
    required this.color,
  });
}

class _WavePainter extends CustomPainter {
  final double animation;
  final double frequency;
  final Color color;
  final double amplitude;

  _WavePainter({
    required this.animation,
    required this.frequency,
    required this.color,
    required this.amplitude,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final centerY = size.height / 2;

    for (double x = 0; x <= size.width; x++) {
      final y = centerY +
          amplitude *
              math.sin((x / size.width * frequency * 2 * math.pi) + animation);
      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) {
    return oldDelegate.animation != animation ||
        oldDelegate.frequency != frequency;
  }
}

/// Custom painter for speech bubble tail pointing down
class _BubbleTailPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;

  _BubbleTailPainter({
    required this.fillColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // Triangle pointing down
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();

    canvas.drawPath(path, fillPaint);

    // Draw only the two diagonal sides (not the top)
    final borderPath = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0);
    canvas.drawPath(borderPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) {
    return oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor;
  }
}

// ==================== Sound Exercise Helper Classes ====================

/// Sound mapping for animal/instrument sounds
class _SoundMapping {
  final String soundFile;
  final String emoji;
  final String nameKey;
  final bool isAnimal;

  const _SoundMapping(this.soundFile, this.emoji, this.nameKey, this.isAnimal);
}

/// Feedback state for the sound exercise
enum _SoundFeedbackState {
  searching,
  correct,
  close,
  wrong,
}

/// Filter type for exercise levels
enum _SoundFilterType {
  all,
  animalsOnly,
  instrumentsOnly,
}

/// Sound extreme type for special levels
enum _SoundExtremeType {
  lowest,
  highest, // Reserved for future levels
}

/// Exercise level configuration
class _SoundExerciseLevel {
  final String titleKey;
  final String descriptionKey;
  final int targetCount;
  final int taskCount;
  final _SoundFilterType filterType;
  final _SoundExtremeType? findExtreme;

  const _SoundExerciseLevel({
    required this.titleKey,
    required this.descriptionKey,
    required this.targetCount,
    required this.taskCount,
    required this.filterType,
    this.findExtreme,
  });
}
