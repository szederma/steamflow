// lib/pages/learn/exercises/beat_exercise_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'dart:math' as math;
import '../../../ble/ble_controller.dart';
import '../../../utils/haptics.dart';
import '../../../widgets/app_avatar.dart';
import '../../../widgets/device_picker.dart';
import '../../../widgets/tone_player_widget.dart';
import '../../../services/learning_progress_service.dart';
import '../../../services/localization_service.dart';
import '../../../services/tone_range_service.dart';

/// Beat Frequency (Schwebung) Exercise - Multilingual
/// Visual and hands-on focused exercise about beat frequency phenomenon
///
/// Frequencies for each tone position (same on both sides):
/// 1: 436 Hz, 2: 438 Hz, 3: 439 Hz, 4: 440 Hz, 5: 441 Hz, 6: 442 Hz, 7: 444 Hz
class BeatExercisePage extends StatefulWidget {
  final VoidCallback onBack;
  final BleController bleController;
  final bool isVisible;
  final String? initialSlide;

  const BeatExercisePage({
    super.key,
    required this.onBack,
    required this.bleController,
    this.isVisible = true,
    this.initialSlide,
  });

  @override
  State<BeatExercisePage> createState() => _BeatExercisePageState();
}

class _BeatExercisePageState extends State<BeatExercisePage>
    with TickerProviderStateMixin {
  // Exercise phases: 0=intro+try, 1=experiment, 2=quiz, 3=explanation, 4=graphs+math, 5=complete
  int _currentPhase = 0;
  bool _exerciseCompleted = false;

  // Quiz state (slide 3)
  int? _selectedAnswer;
  bool _quizAnswered = false;
  List<int>? _quizOptionOrder; // shuffled indices 0..3 for slide 3 quiz

  // Avatar
  final GlobalKey<AppAvatarState> _avatarKey = GlobalKey();
  AvatarMood _currentMood = AvatarMood.happy;

  // BLE connection tracking - exercise requires connection at all times
  StreamSubscription<AppBleStatus>? _bleStatusSub;
  bool _isDeviceConnected = false;

  // Live graph (slide 5 / phase 4): current playing frequencies from BLE for wave visualization
  StreamSubscription<BleReading>? _graphReadingSub;
  double? _liveGraphLeftFreq;
  double? _liveGraphRightFreq;

  // Beat exercise tone → frequency (same mapping as TonePlayerWidget)
  static const List<String> _leftToneOrder = ['C3', 'D3', 'E3', 'F3', 'G3', 'A3', 'H3'];
  static const List<String> _rightToneOrder = ['C4', 'D4', 'E4', 'F4', 'G4', 'A4', 'H4'];
  static const List<double> _beatFreqLeft = [444, 442, 441, 440, 439, 438, 436];
  static const List<double> _beatFreqRight = [436, 438, 439, 440, 441, 442, 444];

  // Animation controllers
  late AnimationController _waveController;
  late AnimationController _handAnimController;
  late Animation<double> _handAnimation;

  // Scroll controller
  final ScrollController _scrollController = ScrollController();

  // Frequencies for each tone position (1-7) - used by demonstration slides
  static const List<double> _frequencies = [
    436.0, // Position 1
    438.0, // Position 2
    439.0, // Position 3
    440.0, // Position 4
    441.0, // Position 5
    442.0, // Position 6
    444.0, // Position 7
  ];

  // Phase titles (9 phases) - localized
  List<String> get _phaseTitles {
    final l10n = LocalizationService.instance;
    return [
      l10n.tr('beat_phase_try'),
      l10n.tr('beat_phase_experiment'),
      l10n.tr('beat_phase_quiz'),
      l10n.tr('beat_phase_explanation'),
      l10n.tr('beat_phase_analysis'),
      l10n.tr('beat_phase_physics'),
      l10n.tr('beat_phase_math'),
      l10n.tr('beat_phase_applications'),
      l10n.tr('beat_phase_summary'),
    ];
  }

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _parseInitialSlide();
    _setupBleListener();
    _setupGraphListener();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _avatarKey.currentState?.startWaving();
    });
  }

  double? _toneToBeatFreq(String? tone, bool isLeft) {
    if (tone == null) return null;
    final order = isLeft ? _leftToneOrder : _rightToneOrder;
    final freqs = isLeft ? _beatFreqLeft : _beatFreqRight;
    final i = order.indexOf(tone);
    if (i < 0 || i >= freqs.length) return null;
    return freqs[i];
  }

  void _setupGraphListener() {
    _graphReadingSub = widget.bleController.readings.listen((r) {
      if (!mounted || (_currentPhase != 4 && _currentPhase != 6)) return;
      double? leftFreq;
      double? rightFreq;
      if (r.leftCm != null) {
        final tone = ToneRangeService.instance.mapDistanceToTone(r.leftCm!, isLeft: true);
        leftFreq = _toneToBeatFreq(tone, true);
      }
      if (r.rightCm != null) {
        final tone = ToneRangeService.instance.mapDistanceToTone(r.rightCm!, isLeft: false);
        rightFreq = _toneToBeatFreq(tone, false);
      }
      setState(() {
        if (r.leftCm != null) _liveGraphLeftFreq = leftFreq;
        if (r.rightCm != null) _liveGraphRightFreq = rightFreq;
      });
    });
  }

  void _setupBleListener() {
    _isDeviceConnected = BleController.I.status == AppBleStatus.connected;
    _bleStatusSub = BleController.I.statusStream.listen((status) {
      if (!mounted) return;
      setState(() {
        _isDeviceConnected = status == AppBleStatus.connected;
        if (!_isDeviceConnected) {
          _liveGraphLeftFreq = null;
          _liveGraphRightFreq = null;
        }
      });
    });
  }

  void _parseInitialSlide() {
    final slide = widget.initialSlide;
    if (slide == null || slide.isEmpty) return;
    final stepNum = int.tryParse(slide);
    if (stepNum != null && stepNum >= 1 && stepNum <= 9) {
      _currentPhase = stepNum - 1;
    }
  }

  void _updateUrl() {
    if (!mounted) return;
    context.go('/learn/advanced/beat/${_currentPhase + 1}');
  }

  void _initAnimations() {
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 50),
    )..repeat();

    _handAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _handAnimation = Tween<double>(begin: -0.15, end: 0.15).animate(
      CurvedAnimation(parent: _handAnimController, curve: Curves.easeInOut),
    );
  }

  void _goToNextPhase() {
    // Slide 3: must have selected the correct answer
    if (_currentPhase == 2) {
      final order = _quizOptionOrder;
      if (!_quizAnswered ||
          _selectedAnswer == null ||
          order == null ||
          _selectedAnswer! >= order.length ||
          order[_selectedAnswer!] != _quizCorrectIndex) {
        return;
      }
    }

    AppHaptics.light();
    if (_currentPhase < 8) {
      setState(() {
        if (_currentPhase == 2) _quizOptionOrder = null;
        _currentPhase++;
        _selectedAnswer = null;
        _quizAnswered = false;
      });
      _scrollController.animateTo(0,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      _updateUrl();
    } else {
      _completeExercise();
    }
  }

  void _goToPreviousPhase() {
    if (_currentPhase > 0) {
      AppHaptics.light();
      setState(() {
        if (_currentPhase == 2) _quizOptionOrder = null;
        _currentPhase--;
        _selectedAnswer = null;
        _quizAnswered = false;
      });
      _scrollController.animateTo(0,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      _updateUrl();
    }
  }

  void _selectAnswer(int index) {
    // On slide 3 allow reselecting until correct; on other phases lock after first answer
    if (_quizAnswered && _currentPhase != 2) return;
    AppHaptics.light();
    setState(() {
      _selectedAnswer = index;
      _quizAnswered = true;
    });
  }

  void _completeExercise() {
    AppHaptics.success();
    setState(() {
      _exerciseCompleted = true;
      _currentMood = AvatarMood.celebrating;
    });
    _avatarKey.currentState?.startWaving();
    LearningProgressService.instance.completeExercise(
      exerciseId: 'beat',
      levelId: 'oberstufe',
    );
  }

  @override
  void dispose() {
    _bleStatusSub?.cancel();
    _graphReadingSub?.cancel();
    _scrollController.dispose();
    _waveController.dispose();
    _handAnimController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Detection for bottom navbar - matches shell_scaffold.dart logic
    // Shell shows bottom navbar when width <= 800px (otherwise shows side nav)
    final screenWidth = MediaQuery.of(context).size.width;
    final hasBottomNavbar = screenWidth <= 800;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: AvatarEyeTrackingRegion(
        avatarKey: _avatarKey,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildHeader(),
              if (!_isDeviceConnected && !_exerciseCompleted)
                Expanded(child: _buildConnectionRequiredOverlay())
              else ...[
                Expanded(
                  child: _exerciseCompleted
                      ? _buildCompletionView()
                      : _buildPhaseContent(),
                ),
                _buildBottomNavigation(hasBottomNavbar),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConnectionRequiredOverlay() {
    final l10n = LocalizationService.instance;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.orange.withValues(alpha: 0.15),
              ),
              child: const Icon(
                Icons.bluetooth_disabled_rounded,
                color: Colors.orange,
                size: 64,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              l10n.tr('beat_ble_required_title'),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tr('beat_ble_required_desc'),
              style: TextStyle(
                fontSize: 15,
                color: Colors.white.withValues(alpha: 0.6),
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: () {
                AppHaptics.light();
                showDevicePicker(context);
              },
              icon: const Icon(Icons.bluetooth_searching_rounded),
              label: Text(l10n.tr('beat_ble_connect_btn')),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF6BCF),
                padding: const EdgeInsets.symmetric(
                    horizontal: 32, vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.info_outline_rounded,
                      color: Colors.white.withValues(alpha: 0.4),
                      size: 18),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      l10n.tr('beat_ble_required_hint'),
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.5),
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
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: widget.onBack,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  LocalizationService.instance.tr('beat_title'),
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.white),
                ),
                Text(
                  '${_currentPhase + 1} / 9 • ${_phaseTitles[_currentPhase]}',
                  style: TextStyle(
                      fontSize: 13, color: Colors.white.withValues(alpha: 0.5)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressDots() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(9, (index) {
        final isActive = index == _currentPhase;
        final isPast = index < _currentPhase;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: isActive ? 24 : 10,
          height: 10,
          decoration: BoxDecoration(
            color: isActive
                ? const Color(0xFFFF6BCF)
                : isPast
                    ? const Color(0xFFFF6BCF).withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(5),
          ),
        );
      }),
    );
  }

  Widget _buildPhaseContent() {
    // Phases that show the live instrument: 0, 1, 3, 4
    final showLiveInstrument = _currentPhase == 0 ||
        _currentPhase == 1 ||
        _currentPhase == 3 ||
        _currentPhase == 4;

    return SingleChildScrollView(
      controller: _scrollController,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Column(
            children: [
              const SizedBox(height: 12),
              _buildProgressDots(),
              const SizedBox(height: 24),

              _buildDoriSection(),

              const SizedBox(height: 24),

              // Fresh TonePlayerWidget per phase - each phase gets its own clean instance.
              // Using ValueKey(_currentPhase) ensures Flutter disposes the old widget
              // (stopping all audio) and creates a brand new one when the phase changes.
              if (showLiveInstrument) ...[
                _buildLiveInstrument(),
                const SizedBox(height: 20),
              ],

              if (_currentPhase == 0) _buildIntroPhaseContent(),
              if (_currentPhase == 1) _buildExperimentPhaseContent(),
              if (_currentPhase == 2) _buildQuizPhase(),
              if (_currentPhase == 3) _buildExplanationPhaseContent(),
              if (_currentPhase == 4) _buildAnalysisPhaseContent(),
              if (_currentPhase == 5) _buildPhysicsPhase(),
              if (_currentPhase == 6) _buildMathPhase(),
              if (_currentPhase == 7) _buildApplicationsPhase(),
              if (_currentPhase == 8) _buildSummaryPhase(),

              const SizedBox(height: 100),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDoriSection() {
    final l10n = LocalizationService.instance;
    String instruction;
    switch (_currentPhase) {
      case 0:
        instruction = l10n.tr('beat_dori_phase0');
        break;
      case 1:
        instruction = l10n.tr('beat_dori_phase1');
        break;
      case 2:
        instruction = l10n.tr('beat_dori_phase2');
        break;
      case 3:
        instruction = l10n.tr('beat_dori_phase3');
        break;
      case 4:
        instruction = l10n.tr('beat_dori_phase4');
        break;
      case 5:
        instruction = l10n.tr('beat_dori_phase5');
        break;
      case 6:
        instruction = l10n.tr('beat_dori_phase6');
        break;
      case 7:
        instruction = l10n.tr('beat_dori_phase7');
        break;
      case 8:
        instruction = l10n.tr('beat_dori_phase8');
        break;
      default:
        instruction = '';
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppAvatar(
          key: _avatarKey,
          size: 70,
          mood: _currentMood,
          showSpeechBubble: false,
          enableInteractions: true,
          currentPage: 'Learn - Oberstufe',
          currentExercise: l10n.tr('beat_title'),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              instruction,
              style: const TextStyle(
                  fontSize: 15, color: Colors.white, height: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  // ==================== PHASE 0: INTRO + TRY ====================
  Widget _buildIntroPhaseContent() {
    return Column(
      children: [
        // Visual instrument with animated hands
        _buildInstrumentVisualization(showHandAnimation: true),
      ],
    );
  }

  // ==================== PHASE 1: EXPERIMENT ====================
  Widget _buildExperimentPhaseContent() {
    final l10n = LocalizationService.instance;
    return Column(
      children: [
        // Simple tips (live instrument is shown above by _buildPhaseContent)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFF6BCF).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: const Color(0xFFFF6BCF).withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              _buildTipRow('🎯', l10n.tr('beat_tip_same_freq')),
              const SizedBox(height: 8),
              _buildTipRow('🔀', l10n.tr('beat_tip_diff_freq')),
              const SizedBox(height: 8),
              _buildTipRow('👂', l10n.tr('beat_tip_listen')),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTipRow(String emoji, String text) {
    return Row(
      children: [
        Text(emoji, style: const TextStyle(fontSize: 18)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: 14, color: Colors.white.withValues(alpha: 0.9))),
        ),
      ],
    );
  }

  // ==================== PHASE 2: QUIZ ====================
  static const int _quizCorrectIndex = 1; // option B is correct

  Widget _buildQuizPhase() {
    final l10n = LocalizationService.instance;
    final quizOptions = [
      l10n.tr('beat_quiz_option_a'),
      l10n.tr('beat_quiz_option_b'),
      l10n.tr('beat_quiz_option_c'),
      l10n.tr('beat_quiz_option_d'),
    ];

    // Randomize order once per visit to this slide
    if (_quizOptionOrder == null && _currentPhase == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _currentPhase != 2) return;
        setState(() {
          _quizOptionOrder = [0, 1, 2, 3]..shuffle();
        });
      });
    }
    final order = _quizOptionOrder ?? [0, 1, 2, 3];
    final orderedOptions = order.map((i) => quizOptions[i]).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Question
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF9F6BFF).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tr('beat_quiz_intro'),
                  style: const TextStyle(
                      fontSize: 15, color: Colors.white, height: 1.6),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildFreqBadge('f₁ = 440 Hz', const Color(0xFFFF6BCF)),
                    const SizedBox(width: 12),
                    _buildFreqBadge('f₂ = 442 Hz', const Color(0xFF9F6BFF)),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.tr('beat_quiz_question'),
                  style: const TextStyle(
                      fontSize: 15, color: Colors.white, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Options (shuffled)
          ...orderedOptions.asMap().entries.map((entry) {
            final displayIndex = entry.key;
            final option = entry.value;
            final originalIndex = order[displayIndex];
            final isSelected = _selectedAnswer == displayIndex;
            final isCorrect = originalIndex == _quizCorrectIndex;

            Color bgColor = Colors.white.withValues(alpha: 0.04);
            Color borderColor = Colors.white.withValues(alpha: 0.1);

            if (_quizAnswered) {
              if (isCorrect && isSelected) {
                bgColor = const Color(0xFF4CAF50).withValues(alpha: 0.2);
                borderColor = const Color(0xFF4CAF50);
              } else if (isSelected && !isCorrect) {
                bgColor = const Color(0xFFF44336).withValues(alpha: 0.2);
                borderColor = const Color(0xFFF44336);
              }
            } else if (isSelected) {
              bgColor = const Color(0xFFFF6BCF).withValues(alpha: 0.2);
              borderColor = const Color(0xFFFF6BCF);
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: GestureDetector(
                onTap: () => _selectAnswer(displayIndex),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor, width: 2),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(option,
                            style: TextStyle(
                                fontSize: 14,
                                color: Colors.white.withValues(alpha: 0.9),
                                height: 1.5)),
                      ),
                      if (_quizAnswered && isCorrect && isSelected)
                        const Icon(Icons.check_circle_rounded,
                            color: Color(0xFF4CAF50), size: 22),
                      if (_quizAnswered && isSelected && !isCorrect)
                        const Icon(Icons.cancel_rounded,
                            color: Color(0xFFF44336), size: 22),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildFreqBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 14,
              color: color,
              fontWeight: FontWeight.w600,
              fontFamily: 'monospace')),
    );
  }

  // ==================== PHASE 3: EXPLANATION ====================
  Widget _buildExplanationPhaseContent() {
    final l10n = LocalizationService.instance;
    return Column(
      children: [
        // Main explanation (live instrument is shown above by _buildPhaseContent)
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            children: [
              // Big title
              Text(
                l10n.tr('beat_title').toUpperCase(),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFFF6BCF),
                  letterSpacing: 4,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                l10n.tr('beat_explanation_main'),
                style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withValues(alpha: 0.9),
                    height: 1.6),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                      child: _buildFactCard(l10n.tr('beat_pitch'),
                          l10n.tr('beat_pitch_stays'), Icons.music_note_rounded)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: _buildFactCard(l10n.tr('beat_loudness'),
                          l10n.tr('beat_loudness_pulses'), Icons.volume_up_rounded)),
                ],
              ),
              const SizedBox(height: 20),
              // Formula
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF9F6BFF).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(l10n.tr('beat_frequency_label'),
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white54)),
                    const SizedBox(height: 8),
                    const Text(
                      'f_beat = |f₂ − f₁|',
                      style: TextStyle(
                          fontSize: 20,
                          color: Colors.white,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFactCard(String title, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: const Color(0xFFFF6BCF), size: 28),
          const SizedBox(height: 8),
          Text(title,
              style: TextStyle(
                  fontSize: 12, color: Colors.white.withValues(alpha: 0.6))),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontSize: 16,
                  color: Colors.white,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // ==================== PHASE 4: ANALYSIS WITH GRAPHS ====================
  Widget _buildAnalysisPhaseContent() {
    return Column(
      children: [
        // Live instrument is shown above by _buildPhaseContent
        _buildLiveGraphs(),
        const SizedBox(height: 20),
        // Math formulas
        _buildMathSection(),
      ],
    );
  }

  Widget _buildLiveGraphs() {
    // Use live BLE frequencies when playing (slide 5 / phase 4); fallback to demo when no hands
    final leftFreq = _liveGraphLeftFreq ?? 440.0;
    final rightFreq = _liveGraphRightFreq ?? 442.0;
    final hasLeft = _liveGraphLeftFreq != null;
    final hasRight = _liveGraphRightFreq != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Graph 1: Left (live when playing)
          _buildSingleGraph(
            label: 'y₁(t) = A·sin(2π·f₁·t)',
            frequency: hasLeft ? leftFreq : null,
            color: const Color(0xFFFF6BCF),
            freqLabel: hasLeft ? '${leftFreq.toInt()} Hz' : '—',
          ),
          const SizedBox(height: 16),

          // Graph 2: Right (live when playing)
          _buildSingleGraph(
            label: 'y₂(t) = A·sin(2π·f₂·t)',
            frequency: hasRight ? rightFreq : null,
            color: const Color(0xFF9F6BFF),
            freqLabel: hasRight ? '${rightFreq.toInt()} Hz' : '—',
          ),
          const SizedBox(height: 16),

          // Graph 3: Combined (live; no white envelope)
          _buildCombinedGraph(
            hasLeft ? leftFreq : null,
            hasRight ? rightFreq : null,
          ),
        ],
      ),
    );
  }

  Widget _buildSingleGraph({
    required String label,
    required double? frequency,
    required Color color,
    required String freqLabel,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: color, fontFamily: 'monospace')),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(freqLabel,
                  style: TextStyle(
                      fontSize: 12, color: color, fontFamily: 'monospace')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AnimatedBuilder(
          animation: _waveController,
          builder: (context, _) {
            return CustomPaint(
              size: const Size(double.infinity, 50),
              painter: _SineWavePainter(
                frequency: frequency ?? 440,
                color: color,
                time: DateTime.now().millisecondsSinceEpoch / 1000.0,
                isActive: frequency != null,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildCombinedGraph(double? leftFreq, double? rightFreq) {
    final l10n = LocalizationService.instance;
    final beatFreq = (leftFreq != null && rightFreq != null)
        ? (rightFreq - leftFreq).abs()
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'y_res(t) = y₁ + y₂',
              style: TextStyle(
                  fontSize: 12, color: Colors.white, fontFamily: 'monospace'),
            ),
            if (beatFreq > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${l10n.tr('beat_title')}: ${beatFreq.toInt()} Hz',
                  style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                      fontFamily: 'monospace'),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        AnimatedBuilder(
          animation: _waveController,
          builder: (context, _) {
            return CustomPaint(
              size: const Size(double.infinity, 70),
              painter: _BeatWavePainter(
                freq1: leftFreq,
                freq2: rightFreq,
                time: DateTime.now().millisecondsSinceEpoch / 1000.0,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMathSection() {
    final l10n = LocalizationService.instance;
    // Use live BLE data when available (slide 5); fallback to — when no hands
    final leftFreq = _liveGraphLeftFreq;
    final rightFreq = _liveGraphRightFreq;
    final hasBoth = leftFreq != null && rightFreq != null;
    final avgFreq = hasBoth ? (leftFreq + rightFreq) / 2 : null;
    final beatFreq = hasBoth ? (rightFreq - leftFreq).abs() : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFF6BCF).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: const Color(0xFFFF6BCF).withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text(l10n.tr('beat_pitch'),
                        style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.6))),
                    const SizedBox(height: 4),
                    Text(
                      avgFreq != null ? '${avgFreq.toStringAsFixed(1)} Hz' : '—',
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                    Text('(f₁+f₂)/2',
                        style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.5),
                            fontFamily: 'monospace')),
                  ],
                ),
              ),
              Container(
                  width: 1,
                  height: 50,
                  color: Colors.white.withValues(alpha: 0.1)),
              Expanded(
                child: Column(
                  children: [
                    Text(l10n.tr('beat_title'),
                        style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.6))),
                    const SizedBox(height: 4),
                    Text(
                      beatFreq != null ? '${beatFreq.toInt()} Hz' : '—',
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFF6BCF)),
                    ),
                    Text('|f₂−f₁|',
                        style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.5),
                            fontFamily: 'monospace')),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==================== PHASE 5: PHYSICS ====================
  Widget _buildPhysicsPhase() {
    final l10n = LocalizationService.instance;
    return Column(
      children: [
        // Title
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.science_rounded,
                      color: Color(0xFF9F6BFF), size: 28),
                  const SizedBox(width: 12),
                  Text(
                    l10n.tr('beat_physics_title'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // What is a beat?
              _buildPhysicsSection(
                title: l10n.tr('beat_what_is'),
                content: l10n.tr('beat_what_is_desc'),
              ),
              const SizedBox(height: 16),

              // Superposition principle
              _buildPhysicsSection(
                title: l10n.tr('beat_superposition'),
                content: l10n.tr('beat_superposition_desc'),
              ),
              const SizedBox(height: 16),

              // Visualization
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF9F6BFF).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      l10n.tr('beat_interference_intro'),
                      style: const TextStyle(
                          fontSize: 14, color: Colors.white70, height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInterferenceCard(
                            l10n.tr('beat_constructive'),
                            l10n.tr('beat_constructive_desc'),
                            const Color(0xFF4CAF50),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildInterferenceCard(
                            l10n.tr('beat_destructive'),
                            l10n.tr('beat_destructive_desc'),
                            const Color(0xFFF44336),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Beat frequency
              _buildPhysicsSection(
                title: l10n.tr('beat_frequency_label'),
                content: l10n.tr('beat_freq_formula_desc'),
              ),
              const SizedBox(height: 16),

              // Example
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF6BCF).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: const Color(0xFFFF6BCF).withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '📌 ${l10n.tr('beat_example')}',
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFF6BCF)),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.tr('beat_example_calc'),
                      style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withValues(alpha: 0.9),
                          height: 1.6,
                          fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPhysicsSection(
      {required String title, required String content}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(0xFF9F6BFF),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          content,
          style: TextStyle(
            fontSize: 14,
            color: Colors.white.withValues(alpha: 0.85),
            height: 1.6,
          ),
        ),
      ],
    );
  }

  Widget _buildInterferenceCard(String title, String content, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: color),
          ),
          const SizedBox(height: 6),
          Text(
            content,
            style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.8),
                height: 1.4),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ==================== PHASE 6: MATHEMATICS ====================
  // Quiz state für Mini-Aufgaben
  int? _mathQuizAnswer1;
  int? _mathQuizAnswer2;

  Widget _buildMathPhase() {
    final l10n = LocalizationService.instance;
    return Column(
      children: [
        // Part 1: Visual introduction with animation
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.functions_rounded,
                      color: Color(0xFFFF6BCF), size: 28),
                  const SizedBox(width: 12),
                  Text(
                    l10n.tr('beat_math_title'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Step 1: Two waves - ANIMATED
              Text(
                l10n.tr('beat_math_step1'),
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.9)),
              ),
              const SizedBox(height: 12),

              // Animated graphs (live from BLE when playing, same as slide 5)
              _buildAnimatedWaveGraph(
                'y₁ = sin(2π · f₁ · t)',
                const Color(0xFFFF6BCF),
                _liveGraphLeftFreq,
              ),
              const SizedBox(height: 8),
              _buildAnimatedWaveGraph(
                'y₂ = sin(2π · f₂ · t)',
                const Color(0xFF9F6BFF),
                _liveGraphRightFreq,
              ),
              const SizedBox(height: 16),

              // Mini quiz 1 with instruction
              _buildMiniQuizWithInstruction(
                instruction: l10n.tr('beat_math_quiz1_instruction'),
                question: l10n.tr('beat_math_quiz1_question'),
                options: [
                  l10n.tr('beat_math_quiz1_opt1'),
                  l10n.tr('beat_math_quiz1_opt2'),
                  l10n.tr('beat_math_quiz1_opt3')
                ],
                correctIndex: 1,
                selectedAnswer: _mathQuizAnswer1,
                onSelect: (i) => setState(() => _mathQuizAnswer1 = i),
                feedbackCorrect: l10n.tr('beat_math_quiz1_correct'),
                allowReselect: true,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Part 2: Result - Animated beat
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.tr('beat_math_step2'),
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.9)),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.tr('beat_math_step2_observe'),
                style: TextStyle(
                    fontSize: 12, color: Colors.white.withValues(alpha: 0.6)),
              ),
              const SizedBox(height: 12),

              // Animated beat graph (live from BLE when playing)
              _buildAnimatedBeatGraph(
                'y = y₁ + y₂',
                _liveGraphLeftFreq,
                _liveGraphRightFreq,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Part 3: Formula - visually highlighted
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFFFF6BCF).withValues(alpha: 0.15),
                const Color(0xFF9F6BFF).withValues(alpha: 0.15),
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: const Color(0xFFFF6BCF).withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              Text(
                l10n.tr('beat_formula_title'),
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white),
              ),
              const SizedBox(height: 16),

              // Main formula with animation
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: const Color(0xFFFF6BCF).withValues(alpha: 0.5)),
                ),
                child: const Column(
                  children: [
                    Text(
                      'f_beat = |f₂ − f₁|',
                      style: TextStyle(
                        fontSize: 22,
                        color: Color(0xFFFF6BCF),
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Formula visualization
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Text('📌 ${l10n.tr('beat_example')}',
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white)),
                    const SizedBox(height: 12),

                    // Visual formula calculation
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildFreqBadgeSmall(
                            'f₁ = 440 Hz', const Color(0xFFFF6BCF)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildFreqBadgeSmall(
                            'f₂ = 442 Hz', const Color(0xFF9F6BFF)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '|442 − 440| = 2 Hz',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.9),
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.arrow_downward_rounded,
                            color: Colors.white54, size: 20),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '2 ${l10n.tr('beat_pulses_per_second')}',
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4CAF50)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Mini quiz 2: Calculation
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.calculate_rounded,
                      color: Color(0xFF4CAF50), size: 22),
                  const SizedBox(width: 10),
                  Text(
                    l10n.tr('beat_calc_your_turn'),
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildMiniQuizWithInstruction(
                instruction: l10n.tr('beat_calc_instruction'),
                question: l10n.tr('beat_calc_question'),
                options: ['4 Hz', '8 Hz', '440 Hz'],
                correctIndex: 1,
                selectedAnswer: _mathQuizAnswer2,
                onSelect: (i) => setState(() => _mathQuizAnswer2 = i),
                feedbackCorrect: l10n.tr('beat_calc_correct'),
                allowReselect: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Visual frequency for wave graph (same scale as slide 5): 12 + (hz - 436) * 0.8
  static double _hzToVisualFreq(double hz) =>
      12.0 + (hz - 436.0) * 0.8;

  // Animierter Wellen-Graph (live from BLE when freqHz != null)
  Widget _buildAnimatedWaveGraph(String label, Color color, double? freqHz) {
    final visualFreq = freqHz != null ? _hzToVisualFreq(freqHz) : null;
    final isActive = visualFreq != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 11, color: color, fontFamily: 'monospace')),
            if (freqHz != null)
              Text('${freqHz.toInt()} Hz',
                  style: TextStyle(
                      fontSize: 11,
                      color: color.withValues(alpha: 0.8),
                      fontFamily: 'monospace')),
            if (freqHz == null)
              Text('—',
                  style: TextStyle(
                      fontSize: 11,
                      color: color.withValues(alpha: 0.5),
                      fontFamily: 'monospace')),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedBuilder(
          animation: _waveController,
          builder: (context, _) {
            return CustomPaint(
              size: const Size(double.infinity, 45),
              painter: _AnimatedSinePainter(
                frequency: visualFreq ?? 12.0,
                color: color,
                time: DateTime.now().millisecondsSinceEpoch / 1000.0,
                isActive: isActive,
              ),
            );
          },
        ),
      ],
    );
  }

  // Animierter Schwebungs-Graph (live from BLE when playing)
  Widget _buildAnimatedBeatGraph(
      String label, double? leftHz, double? rightHz) {
    final f1 = leftHz != null ? _hzToVisualFreq(leftHz) : null;
    final f2 = rightHz != null ? _hzToVisualFreq(rightHz) : null;
    final beatFreq = (leftHz != null && rightHz != null)
        ? (rightHz - leftHz).abs()
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 11, color: Colors.white, fontFamily: 'monospace')),
            if (beatFreq > 0)
              Text(
                '${LocalizationService.instance.tr('beat_title')}: ${beatFreq.toInt()} Hz',
                style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.8),
                    fontFamily: 'monospace'),
              ),
            if (beatFreq == 0)
              Text('—',
                  style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.5),
                      fontFamily: 'monospace')),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedBuilder(
          animation: _waveController,
          builder: (context, _) {
            return CustomPaint(
              size: const Size(double.infinity, 70),
              painter: _AnimatedBeatPainter(
                time: DateTime.now().millisecondsSinceEpoch / 1000.0,
                f1: f1,
                f2: f2,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMiniQuizWithInstruction({
    required String instruction,
    required String question,
    required List<String> options,
    required int correctIndex,
    required int? selectedAnswer,
    required Function(int) onSelect,
    required String feedbackCorrect,
    bool allowReselect = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Klare Anweisung
        if (selectedAnswer == null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFFF6BCF).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              instruction,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFFFF6BCF),
              ),
            ),
          ),
        if (selectedAnswer == null) const SizedBox(height: 10),

        // Frage
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF9F6BFF).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            question,
            style: TextStyle(
                fontSize: 13, color: Colors.white.withValues(alpha: 0.9)),
          ),
        ),
        const SizedBox(height: 10),

        // Antwort-Optionen
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.asMap().entries.map((entry) {
            final i = entry.key;
            final option = entry.value;
            final isSelected = selectedAnswer == i;
            final isCorrect = i == correctIndex;
            final showResult = selectedAnswer != null;

            Color bgColor = Colors.white.withValues(alpha: 0.06);
            Color borderColor = Colors.white.withValues(alpha: 0.15);

            if (showResult && isCorrect && isSelected) {
              bgColor = const Color(0xFF4CAF50).withValues(alpha: 0.2);
              borderColor = const Color(0xFF4CAF50);
            } else if (showResult && isSelected && !isCorrect) {
              bgColor = const Color(0xFFF44336).withValues(alpha: 0.2);
              borderColor = const Color(0xFFF44336);
            } else if (isSelected) {
              bgColor = const Color(0xFFFF6BCF).withValues(alpha: 0.2);
              borderColor = const Color(0xFFFF6BCF);
            }

            return GestureDetector(
              onTap: (selectedAnswer == null || allowReselect) ? () => onSelect(i) : null,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showResult && isCorrect && isSelected)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.check_circle_rounded,
                            color: Color(0xFF4CAF50), size: 16),
                      ),
                    if (showResult && isSelected && !isCorrect)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.cancel_rounded,
                            color: Color(0xFFF44336), size: 16),
                      ),
                    Text(
                      option,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.9),
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),

        // Feedback bei korrekter Antwort
        if (selectedAnswer == correctIndex) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF4CAF50).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: const Color(0xFF4CAF50).withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check_circle_rounded,
                    color: Color(0xFF4CAF50), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    feedbackCorrect,
                    style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.9),
                        height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFreqBadgeSmall(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 12,
            color: color,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace'),
      ),
    );
  }

  // ==================== PHASE 7: APPLICATIONS ====================
  Widget _buildApplicationsPhase() {
    final l10n = LocalizationService.instance;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.build_rounded,
                      color: Color(0xFF4CAF50), size: 28),
                  const SizedBox(width: 12),
                  Text(
                    l10n.tr('beat_applications_title'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Application 1: Tuning instruments
              _buildApplicationCard(
                icon: Icons.piano_rounded,
                title: l10n.tr('beat_app_tuning_title'),
                description: l10n.tr('beat_app_tuning_desc'),
                example: l10n.tr('beat_app_tuning_example'),
                color: const Color(0xFFFF6BCF),
              ),
              const SizedBox(height: 16),

              // Application 2: Digital tuners
              _buildApplicationCard(
                icon: Icons.tune_rounded,
                title: l10n.tr('beat_app_digital_title'),
                description: l10n.tr('beat_app_digital_desc'),
                example: l10n.tr('beat_app_digital_example'),
                color: const Color(0xFF9F6BFF),
              ),
              const SizedBox(height: 16),

              // Application 3: Theremin
              _buildApplicationCard(
                icon: Icons.radio_rounded,
                title: l10n.tr('beat_app_theremin_title'),
                description: l10n.tr('beat_app_theremin_desc'),
                example: l10n.tr('beat_app_theremin_example'),
                color: const Color(0xFF4CAF50),
              ),
              const SizedBox(height: 16),

              // Application 4: Medicine
              _buildApplicationCard(
                icon: Icons.medical_services_rounded,
                title: l10n.tr('beat_app_medical_title'),
                description: l10n.tr('beat_app_medical_desc'),
                example: l10n.tr('beat_app_medical_example'),
                color: const Color(0xFFFF9800),
              ),
              const SizedBox(height: 16),

              // Application 5: Binaural beats
              _buildApplicationCard(
                icon: Icons.hearing_rounded,
                title: l10n.tr('beat_app_binaural_title'),
                description: l10n.tr('beat_app_binaural_desc'),
                example: l10n.tr('beat_app_binaural_example'),
                color: const Color(0xFF2196F3),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryPhase() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFFFF6BCF).withValues(alpha: 0.2),
            const Color(0xFF9F6BFF).withValues(alpha: 0.2),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: const Color(0xFFFF6BCF).withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          const Icon(Icons.star_rounded,
              color: Color(0xFFFFD700), size: 40),
          const SizedBox(height: 12),
          Text(
            l10n.tr('beat_summary_title'),
            style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.tr('beat_summary_content'),
            style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: 0.9),
                height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _buildApplicationCard({
    required IconData icon,
    required String title,
    required String description,
    required String example,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            description,
            style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.85),
                height: 1.5),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    color: color.withValues(alpha: 0.7), size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    example,
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.7),
                        fontStyle: FontStyle.italic),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== INSTRUMENT VISUALIZATION ====================
  Widget _buildInstrumentVisualization({bool showHandAnimation = false}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          // Animated hands above instrument
          if (showHandAnimation)
            AnimatedBuilder(
              animation: _handAnimation,
              builder: (context, child) {
                return SizedBox(
                  height: 60,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Transform.translate(
                        offset: Offset(_handAnimation.value * 30, 0),
                        child: const Text('🤚', style: TextStyle(fontSize: 36)),
                      ),
                      const SizedBox(width: 80),
                      Transform.translate(
                        offset: Offset(-_handAnimation.value * 30, 0),
                        child: const Text('🤚', style: TextStyle(fontSize: 36)),
                      ),
                    ],
                  ),
                );
              },
            ),

          // Instrument visualization
          Container(
            height: 80,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Row(
              children: [
                // Left side - 7 tones (reversed: higher frequencies outside)
                Expanded(
                  child: Row(
                    children: List.generate(7, (i) {
                      final reversedIndex =
                          6 - i; // Umgekehrt: höhere Frequenzen außen
                      return Expanded(
                        child: Container(
                          margin: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFFFF6BCF).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: const Color(0xFFFF6BCF)
                                    .withValues(alpha: 0.3)),
                          ),
                          child: Center(
                            child: Text(
                              '${_frequencies[reversedIndex].toInt()}',
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFFFF6BCF),
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                // Center - sensors
                Container(
                  width: 50,
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Center(
                    child: Icon(Icons.sensors_rounded,
                        color: Colors.white38, size: 20),
                  ),
                ),
                // Right side - 7 tones (higher frequencies outside)
                Expanded(
                  child: Row(
                    children: List.generate(
                        7,
                        (i) => Expanded(
                              child: Container(
                                margin: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF9F6BFF)
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                      color: const Color(0xFF9F6BFF)
                                          .withValues(alpha: 0.3)),
                                ),
                                child: Center(
                                  child: Text(
                                    '${_frequencies[i].toInt()}',
                                    style: const TextStyle(
                                        fontSize: 10,
                                        color: Color(0xFF9F6BFF),
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                            )),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('← ${LocalizationService.instance.tr('beat_left')}',
                  style: TextStyle(
                      fontSize: 12,
                      color: const Color(0xFFFF6BCF).withValues(alpha: 0.8))),
              Text('${LocalizationService.instance.tr('beat_right')} →',
                  style: TextStyle(
                      fontSize: 12,
                      color: const Color(0xFF9F6BFF).withValues(alpha: 0.8))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLiveInstrument() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: TonePlayerWidget(
        key: ValueKey('beat_instrument_phase_$_currentPhase'),
        isVisible: widget.isVisible && _isDeviceConnected,
        showLabels: true,
        showWaveform: false,
        showLiveDistances: true,
        enhancedMode: true,
        showFrequencies: true,
        simpleFrequencyMode: true,
        beatExerciseMode: true,
      ),
    );
  }

  // ==================== COMPLETION ====================
  Widget _buildCompletionView() {
    final l10n = LocalizationService.instance;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppAvatar(
              key: _avatarKey,
              size: 120,
              mood: AvatarMood.celebrating,
              showSpeechBubble: false,
              enableInteractions: true,
              currentPage: 'Learn - Oberstufe',
              currentExercise: 'Schwebung - Abgeschlossen',
            ),
            const SizedBox(height: 24),
            Text(l10n.tr('beat_excellent'),
                style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
            const SizedBox(height: 12),
            Text(
              l10n.tr('beat_you_understand'),
              style: TextStyle(
                  fontSize: 16, color: Colors.white.withValues(alpha: 0.7)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back_rounded),
              label: Text(l10n.tr('beat_back')),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF6BCF),
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNavigation(bool hasBottomNavbar) {
    final l10n = LocalizationService.instance;
    // Slide 3: must select the correct answer (can reselect until correct). Slide 7: must get both math mini-quizzes correct.
    final bool canContinue;
    if (_currentPhase == 2) {
      final order = _quizOptionOrder;
      canContinue = _quizAnswered &&
          _selectedAnswer != null &&
          order != null &&
          _selectedAnswer! < order.length &&
          order[_selectedAnswer!] == _quizCorrectIndex;
    } else if (_currentPhase == 6) {
      canContinue = _mathQuizAnswer1 == 1 && _mathQuizAnswer2 == 1;
    } else {
      canContinue = true;
    }
    final canGoBack = _currentPhase > 0;

    // Position buttons well above the bottom navigation bar
    // The app's overlay navbar is 68px + 8px padding = 76px, plus safe area on devices with it
    // We need to account for both the navbar AND the safe area since navbar sits inside safe area
    final safeAreaBottom = MediaQuery.of(context).padding.bottom;
    final safeBottomPadding = hasBottomNavbar
        ? 90.0 + safeAreaBottom // 90px above navbar baseline + safe area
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
                    onPressed: _goToPreviousPhase,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: Text(l10n.tr('beat_back'),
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
                  onPressed: canContinue ? _goToNextPhase : null,
                  icon: Icon(
                      _currentPhase == 8
                          ? Icons.check_rounded
                          : Icons.arrow_forward_rounded,
                      size: 22),
                  label: Text(
                    _currentPhase == 8 ? l10n.tr('beat_finish') : l10n.tr('beat_continue'),
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor:
                        canContinue ? const Color(0xFFFF6BCF) : Colors.grey,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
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

// ==================== PAINTERS ====================
class _SineWavePainter extends CustomPainter {
  final double frequency;
  final Color color;
  final double time;
  final bool isActive;

  _SineWavePainter(
      {required this.frequency,
      required this.color,
      required this.time,
      required this.isActive});

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;

    // Center line immer zeichnen
    canvas.drawLine(
      Offset(0, centerY),
      Offset(size.width, centerY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.1)
        ..strokeWidth = 1,
    );

    // Keine Sinuswelle wenn nicht aktiv
    if (!isActive) return;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final path = Path();
    final amplitude = size.height * 0.35;
    // Realistischere Darstellung: mehr Zyklen für die Schwebungsvisualisierung
    final visualFreq =
        12 + (frequency - 436) * 0.8; // 12-18 Zyklen je nach Frequenz

    for (double x = 0; x <= size.width; x += 0.5) {
      final normalizedX = x / size.width;
      final y = centerY +
          amplitude *
              math.sin(2 * math.pi * visualFreq * normalizedX + time * 6);
      if (x == 0)
        path.moveTo(x, y);
      else
        path.lineTo(x, y);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_SineWavePainter oldDelegate) => true;
}

class _BeatWavePainter extends CustomPainter {
  final double? freq1;
  final double? freq2;
  final double time;

  _BeatWavePainter(
      {required this.freq1, required this.freq2, required this.time});

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final amplitude = size.height * 0.35;

    // Center line immer zeichnen
    canvas.drawLine(
      Offset(0, centerY),
      Offset(size.width, centerY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.1)
        ..strokeWidth = 1,
    );

    // Keine Welle wenn beide Frequenzen null sind
    if (freq1 == null && freq2 == null) return;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..shader = const LinearGradient(
              colors: [Color(0xFFFF6BCF), Color(0xFF9F6BFF), Color(0xFFFF6BCF)])
          .createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final path = Path();
    // Realistischere Darstellung - passend zu den Einzelgraphen
    final f1 = freq1 != null ? 12 + (freq1! - 436) * 0.8 : 0.0;
    final f2 = freq2 != null ? 12 + (freq2! - 436) * 0.8 : 0.0;
    final hasBeats = freq1 != null && freq2 != null;

    for (double x = 0; x <= size.width; x += 0.5) {
      final normalizedX = x / size.width;
      double y;
      if (hasBeats) {
        // Korrekte Schwebung: Überlagerung beider Sinuswellen
        // y = A·sin(2π·f₁·t) + A·sin(2π·f₂·t)
        final wave1 = math.sin(2 * math.pi * f1 * normalizedX + time * 6);
        final wave2 = math.sin(2 * math.pi * f2 * normalizedX + time * 6);
        // Die Summe der beiden Wellen ergibt die Schwebung
        y = centerY + amplitude * (wave1 + wave2) / 2;
      } else if (freq1 != null) {
        y = centerY +
            amplitude * math.sin(2 * math.pi * f1 * normalizedX + time * 6);
      } else {
        y = centerY +
            amplitude * math.sin(2 * math.pi * f2 * normalizedX + time * 6);
      }
      if (x == 0)
        path.moveTo(x, y);
      else
        path.lineTo(x, y);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BeatWavePainter oldDelegate) => true;
}

// Animierter Sinus-Painter für die Mathematik-Erklärung
class _AnimatedSinePainter extends CustomPainter {
  final double frequency;
  final Color color;
  final double time;
  final bool isActive;

  _AnimatedSinePainter({
    required this.frequency,
    required this.color,
    required this.time,
    this.isActive = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final amplitude = size.height * 0.38;

    // Center line
    canvas.drawLine(
      Offset(0, centerY),
      Offset(size.width, centerY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.1)
        ..strokeWidth = 1,
    );

    if (!isActive) return;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final path = Path();
    for (double x = 0; x <= size.width; x += 0.5) {
      final normalizedX = x / size.width;
      final y = centerY +
          amplitude *
              math.sin(2 * math.pi * frequency * normalizedX + time * 5);
      if (x == 0)
        path.moveTo(x, y);
      else
        path.lineTo(x, y);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_AnimatedSinePainter oldDelegate) => true;
}

// Animierter Schwebungs-Painter für die Mathematik-Erklärung (live from BLE; no white envelope)
class _AnimatedBeatPainter extends CustomPainter {
  final double time;
  final double? f1;
  final double? f2;

  _AnimatedBeatPainter({
    required this.time,
    this.f1,
    this.f2,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final amplitude = size.height * 0.38;
    final v1 = f1 ?? 12.0;
    final v2 = f2 ?? 14.0;
    final hasBeats = f1 != null && f2 != null;

    // Center line
    canvas.drawLine(
      Offset(0, centerY),
      Offset(size.width, centerY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.1)
        ..strokeWidth = 1,
    );

    if (f1 == null && f2 == null) return;

    // Schwebungswelle (no white envelope)
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..shader = const LinearGradient(
        colors: [Color(0xFFFF6BCF), Color(0xFF9F6BFF), Color(0xFFFF6BCF)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final path = Path();
    for (double x = 0; x <= size.width; x += 0.5) {
      final normalizedX = x / size.width;
      double y;
      if (hasBeats) {
        final wave1 = math.sin(2 * math.pi * v1 * normalizedX + time * 5);
        final wave2 = math.sin(2 * math.pi * v2 * normalizedX + time * 5);
        y = centerY + amplitude * (wave1 + wave2) / 2;
      } else if (f1 != null) {
        y = centerY +
            amplitude * math.sin(2 * math.pi * v1 * normalizedX + time * 5);
      } else {
        y = centerY +
            amplitude * math.sin(2 * math.pi * v2 * normalizedX + time * 5);
      }
      if (x == 0)
        path.moveTo(x, y);
      else
        path.lineTo(x, y);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_AnimatedBeatPainter oldDelegate) => true;
}
