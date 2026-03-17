// lib/pages/interactive_learn_page.dart
import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:math' as math;
import '../ble/ble_controller.dart';
import '../widgets/tone_player_widget.dart';
import '../utils/haptics.dart';
import '../services/audio_service.dart';
import '../services/localization_service.dart';
import '../instruments/unified_audio_engine.dart';

enum AnimationType {
  instrumentOverview,
  listeningAnimation,
  handInteraction,
}

class InteractiveLearningPage extends StatefulWidget {
  final VoidCallback onBack;
  final BleController bleController;
  final bool isVisible;

  const InteractiveLearningPage({
    super.key,
    required this.onBack,
    required this.bleController,
    this.isVisible = true,
  });

  @override
  State<InteractiveLearningPage> createState() =>
      _InteractiveLearningPageState();
}

class _InteractiveLearningPageState extends State<InteractiveLearningPage>
    with AutomaticKeepAliveClientMixin {
  PageController? _infoPageController;
  int _currentInfoPage = 0;
  bool _showExercise = false;

  @override
  bool get wantKeepAlive => true;

  List<InfoCard> get _infoCards {
    final l10n = LocalizationService.instance;
    return [
      InfoCard(
        icon: Icons.hearing_rounded,
        title: l10n.tr('understand_tones_title'),
        description: l10n.tr('understand_tones_desc'),
        animationType: AnimationType.listeningAnimation,
      ),
      InfoCard(
        icon: Icons.device_hub_rounded,
        title: l10n.tr('your_steamflow_title'),
        description: l10n.tr('your_steamflow_desc'),
        animationType: AnimationType.instrumentOverview,
      ),
      InfoCard(
        icon: Icons.play_circle_outline_rounded,
        title: l10n.tr('how_it_works_title'),
        description: l10n.tr('how_it_works_desc'),
        animationType: AnimationType.handInteraction,
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _infoPageController = PageController();
  }

  @override
  void dispose() {
    _infoPageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: SafeArea(
        child: Column(
          children: [
            // Header
            _buildHeader(),
            // Content
            Expanded(
              child: _showExercise
                  ? ToneMatchingExercise(
                      bleController: widget.bleController,
                      isVisible: widget.isVisible,
                    )
                  : _buildInfoCards(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: widget.onBack,
            tooltip: l10n.tr('back'),
          ),
          Expanded(
            child: Text(
              l10n.tr('learn_tones'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCards() {
    return Column(
      children: [
        // Page indicator
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_infoCards.length, (index) {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: _currentInfoPage == index ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _currentInfoPage == index
                      ? const Color(0xFF4A90FF)
                      : Colors.white.withValues(alpha:0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),
        ),

        // Cards with max width
        Expanded(
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 600),
              child: PageView.builder(
                controller: _infoPageController,
                onPageChanged: (index) {
                  setState(() => _currentInfoPage = index);
                },
                itemCount: _infoCards.length,
                itemBuilder: (context, index) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: _buildInfoCardWidget(_infoCards[index]),
                  );
                },
              ),
            ),
          ),
        ),

        // Navigation buttons with max width and better padding
        Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 600),
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
            child: Row(
              children: [
                if (_currentInfoPage > 0)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        _infoPageController?.previousPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha:0.2),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(LocalizationService.instance.tr('back')),
                    ),
                  ),
                if (_currentInfoPage > 0) const SizedBox(width: 12),
                Expanded(
                  flex: _currentInfoPage == 0 ? 1 : 1,
                  child: FilledButton(
                    onPressed: () {
                      if (_currentInfoPage < _infoCards.length - 1) {
                        _infoPageController?.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      } else {
                        setState(() => _showExercise = true);
                      }
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: const Color(0xFF4A90FF),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _currentInfoPage < _infoCards.length - 1
                          ? LocalizationService.instance.tr('next')
                          : LocalizationService.instance.tr('lets_go'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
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

  Widget _buildInfoCardWidget(InfoCard card) {
    return Center(
      child: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.all(32),
          margin: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.04),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withValues(alpha:0.1),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Animation Widget
              SizedBox(
                height: 280,
                child: _buildAnimationWidget(card.animationType),
              ),
              const SizedBox(height: 32),
              Text(
                card.title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                card.description,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.6,
                  color: Colors.white.withValues(alpha:0.8),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnimationWidget(AnimationType type) {
    switch (type) {
      case AnimationType.instrumentOverview:
        return const InstrumentOverviewAnimation();
      case AnimationType.listeningAnimation:
        return const ListeningAnimation();
      case AnimationType.handInteraction:
        return const HandInteractionAnimation();
    }
  }
}

class InfoCard {
  final IconData icon;
  final String title;
  final String description;
  final AnimationType animationType;

  InfoCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.animationType,
  });
}

// =============================================================================
// Tone Matching Exercise
// =============================================================================

class ToneMatchingExercise extends StatefulWidget {
  final BleController bleController;
  final bool isVisible;

  const ToneMatchingExercise({
    super.key,
    required this.bleController,
    this.isVisible = true,
  });

  @override
  State<ToneMatchingExercise> createState() => _ToneMatchingExerciseState();
}

class _ToneMatchingExerciseState extends State<ToneMatchingExercise>
    with SingleTickerProviderStateMixin {
  // Audio
  AudioEngine? _audioEngine;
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

  String? _targetTone;
  int _totalPlayed = 0;
  int _correctCount = 0;
  int _wrongCount = 0;
  bool _isPlayingTargetTone = false;
  bool _waitingForRelease = false;
  bool _hasStarted = false; // Track if exercise has started
  Timer? _muteTimer;

  // Animation
  late AnimationController _successController;
  late Animation<double> _successScale;

  @override
  void initState() {
    super.initState();
    _initAudio();
    _successController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _successScale = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _successController, curve: Curves.easeOut),
    );
    // Don't play tone immediately - wait for first build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_hasStarted) {
        _hasStarted = true;
        _playNextTone();
      }
    });
  }

  Future<void> _initAudio() async {
    _audioEngine = createAudioEngine();
    // Use AudioService to ensure proper initialization
    await AudioService.instance.ensureInitialized();
  }

  @override
  void dispose() {
    _muteTimer?.cancel();
    _successController.dispose();
    // Stop any playing tones before disposing
    if (_targetTone != null) {
      _audioEngine?.onRelease(_targetTone!);
    }
    // Don't dispose the singleton engine - it's shared across the app
    super.dispose();
  }

  void _playNextTone() async {
    // Pick random tone
    final randomTone = _allTones[math.Random().nextInt(_allTones.length)];

    setState(() {
      _targetTone = randomTone;
      _isPlayingTargetTone = true;
      _waitingForRelease = false;
    });

    // Only play audio if connected
    if (widget.bleController.status == AppBleStatus.connected) {
      // Play target tone
      await _audioEngine?.onPress(randomTone, volume: 0.7);
      await Future.delayed(const Duration(milliseconds: 1500));
      _audioEngine?.onRelease(randomTone);
    } else {
      // Simulate the delay even when not connected
      await Future.delayed(const Duration(milliseconds: 1500));
    }

    // Unmute after playing
    setState(() => _isPlayingTargetTone = false);
  }

  void _onToneMatched(String tone) {
    AppHaptics.medium();
    setState(() {
      _totalPlayed++;
      _correctCount++;
      _waitingForRelease = true;
    });

    // Success animation
    _successController.forward().then((_) => _successController.reverse());
  }

  void _onToneReleased() {
    if (!_waitingForRelease) return;

    // Play next tone after release
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        _playNextTone();
      }
    });
  }

  void _onWrongTone() {
    AppHaptics.light();
    setState(() {
      _totalPlayed++;
      _wrongCount++;
    });
  }

  void _replayTargetTone() async {
    if (_isPlayingTargetTone || _targetTone == null) return;

    AppHaptics.light();
    setState(() => _isPlayingTargetTone = true);

    // Only play audio if connected
    if (widget.bleController.status == AppBleStatus.connected) {
      await _audioEngine?.onPress(_targetTone!, volume: 0.7);
      await Future.delayed(const Duration(milliseconds: 1500));
      _audioEngine?.onRelease(_targetTone!);
    } else {
      // Simulate the delay even when not connected
      await Future.delayed(const Duration(milliseconds: 1500));
    }

    setState(() => _isPlayingTargetTone = false);
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = widget.bleController.status == AppBleStatus.connected;
    final accuracy = _totalPlayed > 0
        ? (_correctCount / _totalPlayed * 100).toStringAsFixed(0)
        : '0';

    // Show not connected message
    if (!isConnected) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 600),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.04),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withValues(alpha:0.1),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF5252).withValues(alpha:0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.bluetooth_disabled_rounded,
                  size: 48,
                  color: Color(0xFFFF5252),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                LocalizationService.instance.tr('steamflow_not_connected'),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                LocalizationService.instance.tr('need_bluetooth_connection'),
                style: TextStyle(
                  fontSize: 16,
                  height: 1.6,
                  color: Colors.white.withValues(alpha:0.8),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 800),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 150),
                child: Column(
                  children: [
                    // Stats
                    Row(
                      children: [
                        Expanded(
                          child: _buildStatCard(
                            label: LocalizationService.instance.tr('played'),
                            value: _totalPlayed.toString(),
                            color: const Color(0xFF4A90FF),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildStatCard(
                            label: LocalizationService.instance.tr('correct'),
                            value: _correctCount.toString(),
                            color: const Color(0xFF4CAF50),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildStatCard(
                            label: LocalizationService.instance.tr('wrong'),
                            value: _wrongCount.toString(),
                            color: const Color(0xFFFF5252),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildStatCard(
                            label: LocalizationService.instance.tr('accuracy'),
                            value: '$accuracy%',
                            color: const Color(0xFF9F6BFF),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Instruction
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha:0.04),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha:0.1),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isPlayingTargetTone
                                ? Icons.volume_up_rounded
                                : _waitingForRelease
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.hearing_rounded,
                            color: _waitingForRelease
                                ? const Color(0xFF4CAF50)
                                : const Color(0xFF4A90FF),
                            size: 24,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _isPlayingTargetTone
                                  ? LocalizationService.instance.tr('listen_carefully')
                                  : _waitingForRelease
                                      ? LocalizationService.instance.tr('waiting_release')
                                      : LocalizationService.instance.tr('play_matching_tone'),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: _waitingForRelease
                                    ? const Color(0xFF4CAF50)
                                    : Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Tone player widget
                    TonePlayerWidget(
                      showLabels: true,
                      showWaveform: false,
                      targetTone: _targetTone,
                      hideTargetTone: true,
                      isVisible: widget.isVisible &&
                          !_isPlayingTargetTone, // Only visible if page is visible AND not playing target
                      onToneMatched: _onToneMatched,
                      onWrongTone: _onWrongTone,
                      onToneReleased: (tone) {
                        if (tone == _targetTone) {
                          _onToneReleased();
                        }
                      },
                    ),

                    const SizedBox(height: 24),

                    // Replay button
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed:
                            _isPlayingTargetTone ? null : _replayTargetTone,
                        icon: Icon(
                          _isPlayingTargetTone
                              ? Icons.hourglass_empty_rounded
                              : Icons.replay_rounded,
                          size: 20,
                        ),
                        label: Text(
                          _isPlayingTargetTone
                              ? LocalizationService.instance.tr('playing_dots')
                              : LocalizationService.instance.tr('replay_tone_btn'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          side: BorderSide(
                            color: _isPlayingTargetTone
                                ? Colors.white.withValues(alpha:0.1)
                                : const Color(0xFF4A90FF).withValues(alpha:0.5),
                            width: 2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Success indicator (animated)
                    if (_successController.isAnimating)
                      ScaleTransition(
                        scale: _successScale,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4CAF50).withValues(alpha:0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFF4CAF50),
                              width: 2,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF4CAF50),
                                size: 24,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Richtig! 🎉',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF4CAF50),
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
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha:0.3),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha:0.6),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Animation Widgets
// =============================================================================

// 1. Instrument Overview Animation - Shows STEAMflow with 14 tones
class InstrumentOverviewAnimation extends StatefulWidget {
  const InstrumentOverviewAnimation({super.key});

  @override
  State<InstrumentOverviewAnimation> createState() =>
      _InstrumentOverviewAnimationState();
}

class _InstrumentOverviewAnimationState
    extends State<InstrumentOverviewAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<String> _tones = [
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

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            size: const Size(350, 350),
            painter: InstrumentOverviewPainter(
              _controller.value,
              _tones,
              titleLabel: LocalizationService.instance.tr('steamflow_from_above'),
            ),
          );
        },
      ),
    );
  }
}

class InstrumentOverviewPainter extends CustomPainter {
  final double animationValue;
  final List<String> tones;
  final String titleLabel;

  InstrumentOverviewPainter(this.animationValue, this.tones, {required this.titleLabel});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Draw device body (minimal curves, lower height - representing the actual instrument better)
    final deviceRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: size.width * 0.9,
        height: 70,
      ),
      const Radius.circular(16),
    );

    final devicePaint = Paint()
      ..color = Colors.white.withValues(alpha:0.08)
      ..style = PaintingStyle.fill;

    canvas.drawRRect(deviceRect, devicePaint);

    // Draw device outline
    final outlinePaint = Paint()
      ..color = Colors.white.withValues(alpha:0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRRect(deviceRect, outlinePaint);

    // Draw title "STEAMflow" above the device
    final titlePainter = TextPainter(
      text: TextSpan(
        text: titleLabel,
        style: const TextStyle(
          color: Color(0xFF4A90FF),
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    titlePainter.paint(
      canvas,
      Offset(center.dx - titlePainter.width / 2, center.dy - 80),
    );

    // Calculate smooth highlight with interpolation
    final rawIndex = animationValue * tones.length;
    final highlightIndex = rawIndex.floor() % tones.length;
    final interpolation = rawIndex - rawIndex.floor();

    // Draw all 14 tones in a horizontal line
    final startX = center.dx - (size.width * 0.85) / 2;
    final spacing = (size.width * 0.85) / (tones.length - 1);

    // Draw middle divider line between H3 (index 6) and C4 (index 7)
    final h3X = startX + (6 * spacing);
    final c4X = startX + (7 * spacing);
    final middleX = (h3X + c4X) / 2;

    final dividerPaint = Paint()
      ..color = Colors.white.withValues(alpha:0.4)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(middleX, center.dy - 32),
      Offset(middleX, center.dy + 32),
      dividerPaint,
    );

    for (int i = 0; i < tones.length; i++) {
      final x = startX + (i * spacing);
      final y = center.dy;
      final toneCenter = Offset(x, y);

      // Calculate brightness with smooth transitions
      double brightness;
      if (i == highlightIndex) {
        brightness = 1.0 - interpolation * 0.5;
      } else if (i == (highlightIndex + 1) % tones.length) {
        brightness = interpolation;
      } else {
        brightness = 0.0;
      }

      // Draw tone pad (oval shape like actual sensors)
      final toneRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: toneCenter,
          width: 14,
          height: 45,
        ),
        const Radius.circular(7),
      );

      final tonePaint = Paint()
        ..color = Color.lerp(
          Colors.white.withValues(alpha:0.15),
          const Color(0xFF4A90FF),
          brightness,
        )!
        ..style = PaintingStyle.fill;

      canvas.drawRRect(toneRect, tonePaint);

      // Draw tone outline
      final toneOutlinePaint = Paint()
        ..color = Color.lerp(
          Colors.white.withValues(alpha:0.3),
          Colors.white,
          brightness,
        )!
        ..style = PaintingStyle.stroke
        ..strokeWidth = brightness > 0.3 ? 2 : 1;

      canvas.drawRRect(toneRect, toneOutlinePaint);

      // Draw tone label inside the instrument background
      final textPainter = TextPainter(
        text: TextSpan(
          text: tones[i],
          style: TextStyle(
            color: Color.lerp(
              Colors.white.withValues(alpha:0.6),
              Colors.white,
              brightness,
            )!,
            fontSize: 9,
            fontWeight: brightness > 0.5 ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, y - 31),
      );
    }
  }

  @override
  bool shouldRepaint(InstrumentOverviewPainter oldDelegate) => true;
}

// 2. Listening Animation - Shows ear listening to tones
class ListeningAnimation extends StatefulWidget {
  const ListeningAnimation({super.key});

  @override
  State<ListeningAnimation> createState() => _ListeningAnimationState();
}

class _ListeningAnimationState extends State<ListeningAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            size: const Size(350, 350),
            painter: ListeningPainter(
              _controller.value,
              tonesLabel: LocalizationService.instance.tr('tones'),
              earLabel: LocalizationService.instance.tr('ear_label'),
            ),
          );
        },
      ),
    );
  }
}

class ListeningPainter extends CustomPainter {
  final double animationValue;
  final String tonesLabel;
  final String earLabel;

  ListeningPainter(this.animationValue, {required this.tonesLabel, required this.earLabel});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Draw ear exactly like the reference image
    // Using normalized coordinates relative to a scale factor
    final scale = size.width * 0.55;
    final earCenter = center +
        const Offset(20, 0); // Shift slightly right to make room for waves

    // Helper to map 0..1 coordinates to canvas
    Offset p(double x, double y) => Offset(
          earCenter.dx + (x - 0.5) * scale,
          earCenter.dy + (y - 0.5) * scale,
        );

    final earPaint = Paint()
      ..color = const Color(0xFF5A5A5A) // Dark grey like reference
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 1. Outer Ear Path (Helix + Lobe)
    // Matches the standard ear icon shape: 'C' shape with a flat start
    final outerPath = Path();
    // Start at the tragus notch (left side, middle)
    outerPath.moveTo(p(0.35, 0.55).dx, p(0.35, 0.55).dy);

    // Curve up and right (Helix)
    outerPath.cubicTo(
      p(0.35, 0.15).dx, p(0.35, 0.15).dy, // Control 1: Top Left
      p(0.85, 0.15).dx, p(0.85, 0.15).dy, // Control 2: Top Right
      p(0.85, 0.5).dx, p(0.85, 0.5).dy, // End: Middle Right
    );

    // Curve down and left (Lobe)
    outerPath.cubicTo(
      p(0.85, 0.85).dx, p(0.85, 0.85).dy, // Control 1: Bottom Right
      p(0.45, 0.85).dx, p(0.45, 0.85).dy, // Control 2: Bottom Left
      p(0.45, 0.75).dx, p(0.45, 0.75).dy, // End: Lobe tip
    );

    canvas.drawPath(outerPath, earPaint);

    // 2. Inner Ear Path (Antihelix + Concha)
    // Matches the '5' or hook shape inside
    final innerPath = Path();
    // Start inside top
    innerPath.moveTo(p(0.6, 0.35).dx, p(0.6, 0.35).dy);

    // Curve left and down
    innerPath.cubicTo(
      p(0.45, 0.35).dx, p(0.45, 0.35).dy, // Control 1
      p(0.45, 0.55).dx, p(0.45, 0.55).dy, // Control 2
      p(0.55, 0.6).dx, p(0.55, 0.6).dy, // End
    );

    // Small tail down
    innerPath.quadraticBezierTo(
      p(0.6, 0.62).dx,
      p(0.6, 0.62).dy,
      p(0.55, 0.68).dx,
      p(0.55, 0.68).dy,
    );

    canvas.drawPath(innerPath, earPaint);

    // Draw "Ear" label
    final earLabelPainter = TextPainter(
      text: TextSpan(
        text: earLabel,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    earLabelPainter.paint(
      canvas,
      Offset(earCenter.dx - earLabelPainter.width / 2, earCenter.dy + scale * 0.5 + 5),
    );

    // Draw animated sound waves coming from the left (simplified)
    final wavePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 4; i++) {
      final progress = (animationValue + i * 0.25) % 1.0;
      final startX = center.dx - 110 + (progress * 70);
      final opacity = math.sin(progress * math.pi);

      if (opacity > 0.1) {
        // Create smooth sine wave
        final wavePath = Path();
        final waveY = center.dy;
        final amplitude = 12;
        final frequency = 2.5;
        final waveLength = 35;

        wavePath.moveTo(startX, waveY);

        for (double x = 0; x < waveLength; x += 2) {
          final y = waveY +
              amplitude *
                  math.sin((x / waveLength) * math.pi * frequency +
                      animationValue * math.pi * 4);
          wavePath.lineTo(startX + x, y);
        }

        wavePaint.color = const Color(0xFFFFD700).withValues(alpha:opacity * 0.7);
        canvas.drawPath(wavePath, wavePaint);
      }
    }

    // Draw simplified musical notes floating toward ear
    for (int i = 0; i < 2; i++) {
      final noteProgress = (animationValue + i * 0.5) % 1.0;
      final noteX = center.dx - 90 + (noteProgress * 80);
      final noteY =
          center.dy - 25 + (math.sin(noteProgress * math.pi * 2) * 15);
      final noteOpacity = math.sin(noteProgress * math.pi);

      if (noteOpacity > 0.2) {
        // Note head (filled circle)
        final notePaint = Paint()
          ..color = const Color(0xFFFFD700).withValues(alpha:noteOpacity * 0.9)
          ..style = PaintingStyle.fill;

        canvas.drawCircle(Offset(noteX, noteY + 4), 6, notePaint);

        // Note stem
        final stemPaint = Paint()
          ..color = const Color(0xFFFFD700).withValues(alpha:noteOpacity * 0.9)
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;

        canvas.drawLine(
          Offset(noteX + 5, noteY + 4),
          Offset(noteX + 5, noteY - 10),
          stemPaint,
        );
      }
    }

    // Draw "TONES" label on the left
    final soundLabel = TextPainter(
      text: TextSpan(
        text: tonesLabel,
        style: const TextStyle(
          color: Color(0xFFFFD700),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    soundLabel.paint(
      canvas,
      Offset(center.dx - 110, center.dy - 50),
    );

    // Add pulsing glow around ear when sound arrives
    final glowProgress = (animationValue * 2) % 1.0;
    if (glowProgress > 0.7) {
      final glowIntensity = (glowProgress - 0.7) / 0.3;
      final glowPaint = Paint()
        ..color = const Color(0xFFFFD700).withValues(alpha:glowIntensity * 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15);

      canvas.drawCircle(earCenter, 50, glowPaint);
    }

    // Draw arrow showing direction
    final arrowProgress = (animationValue * 1.5) % 1.0;
    if (arrowProgress < 0.7) {
      final arrowX = center.dx - 50 + (arrowProgress * 45);
      final arrowOpacity = math.sin(arrowProgress * math.pi);

      if (arrowOpacity > 0.2) {
        final arrowPaint = Paint()
          ..color = const Color(0xFFFFD700).withValues(alpha:arrowOpacity * 0.6)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;

        // Arrow line
        canvas.drawLine(
          Offset(arrowX - 8, center.dy + 35),
          Offset(arrowX + 8, center.dy + 35),
          arrowPaint,
        );

        // Arrow head
        canvas.drawLine(
          Offset(arrowX + 8, center.dy + 35),
          Offset(arrowX + 3, center.dy + 30),
          arrowPaint,
        );
        canvas.drawLine(
          Offset(arrowX + 8, center.dy + 35),
          Offset(arrowX + 3, center.dy + 40),
          arrowPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(ListeningPainter oldDelegate) => true;
}

// 3. Hand Interaction Animation - Shows hand placing on wrong then correct tone
class HandInteractionAnimation extends StatefulWidget {
  const HandInteractionAnimation({super.key});

  @override
  State<HandInteractionAnimation> createState() =>
      _HandInteractionAnimationState();
}

class _HandInteractionAnimationState extends State<HandInteractionAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5500),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            size: const Size(350, 350),
            painter: HandInteractionPainter(_controller.value),
          );
        },
      ),
    );
  }
}

class HandInteractionPainter extends CustomPainter {
  final double animationValue;

  HandInteractionPainter(this.animationValue);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Animation phases with smooth easing:
    // 0.0 - 0.2: Show target tone and device (setup)
    // 0.2 - 0.4: Hand appears and moves to wrong tone, turns red
    // 0.4 - 0.45: Pause on wrong tone
    // 0.45 - 0.7: Hand moves to correct tone, turns green
    // 0.7 - 1.0: Success celebration

    final tones = [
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

    // Draw device body from top view (minimal curves, lower height)
    final deviceRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: size.width * 0.85,
        height: 70,
      ),
      const Radius.circular(16),
    );

    final devicePaint = Paint()
      ..color = Colors.white.withValues(alpha:0.08)
      ..style = PaintingStyle.fill;

    canvas.drawRRect(deviceRect, devicePaint);

    final deviceOutlinePaint = Paint()
      ..color = Colors.white.withValues(alpha:0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRRect(deviceRect, deviceOutlinePaint);

    // Draw all 14 tone pads in a horizontal line
    final startX = center.dx - (size.width * 0.75) / 2;
    final spacing = (size.width * 0.75) / (tones.length - 1);

    // Draw middle divider line between H3 (index 6) and C4 (index 7)
    final h3X = startX + (6 * spacing);
    final c4X = startX + (7 * spacing);
    final middleX = (h3X + c4X) / 2;

    final dividerPaint = Paint()
      ..color = Colors.white.withValues(alpha:0.4)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(middleX, center.dy - 32),
      Offset(middleX, center.dy + 32),
      dividerPaint,
    );

    // Target is tone #5 (F3), wrong tone is #2 (E3)
    final targetIndex = 5;
    final wrongIndex = 2;

    List<Offset> tonePositions = [];

    for (int i = 0; i < tones.length; i++) {
      final x = startX + (i * spacing);
      final y = center.dy;
      final toneCenter = Offset(x, y);
      tonePositions.add(toneCenter);

      final isTarget = i == targetIndex;
      final isWrong = i == wrongIndex;

      // Draw tone pad
      final toneRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: toneCenter,
          width: 12,
          height: 40,
        ),
        const Radius.circular(6),
      );

      // Pulsing effect on target
      double targetPulse = 0;
      if (isTarget) {
        targetPulse = (math.sin(animationValue * math.pi * 4) + 1) / 2 * 0.5;
      }

      final tonePaint = Paint()
        ..color = isTarget
            ? Color.lerp(
                const Color(0xFFFFD700).withValues(alpha:0.3),
                const Color(0xFFFFD700).withValues(alpha:0.6),
                targetPulse,
              )!
            : Colors.white.withValues(alpha:0.15)
        ..style = PaintingStyle.fill;

      canvas.drawRRect(toneRect, tonePaint);

      final toneOutlinePaint = Paint()
        ..color =
            isTarget ? const Color(0xFFFFD700) : Colors.white.withValues(alpha:0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isTarget ? 2 : 1;

      canvas.drawRRect(toneRect, toneOutlinePaint);

      // Draw tone labels inside the instrument background
      if (i % 2 == 0 || isTarget || isWrong) {
        final textPainter = TextPainter(
          text: TextSpan(
            text: tones[i],
            style: TextStyle(
              color: isTarget
                  ? const Color(0xFFFFD700)
                  : Colors.white.withValues(alpha:0.6),
              fontSize: 8,
              fontWeight: isTarget ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        textPainter.paint(
          canvas,
          Offset(x - textPainter.width / 2, y - 31),
        );
      }
    }

    // Calculate hand position and state based on animation phase
    Offset? handPos;
    Color handColor = Colors.white;
    double handRotation = 0;
    bool showX = false;
    bool showCheck = false;
    bool showParticles = false;

    if (animationValue < 0.2) {
      // Phase 0: No hand yet
      handPos = null;
    } else if (animationValue < 0.4) {
      // Phase 1: Hand moves to wrong tone with easing
      final t = (animationValue - 0.2) / 0.2;
      final easedT = _easeInOutCubic(t);
      final startPos = Offset(center.dx, center.dy - 100);
      handPos = Offset(
        startPos.dx + (tonePositions[wrongIndex].dx - startPos.dx) * easedT,
        startPos.dy + (tonePositions[wrongIndex].dy - startPos.dy) * easedT,
      );
      handColor = const Color(0xFFFF5252);
      handRotation = -0.1;
    } else if (animationValue < 0.45) {
      // Phase 2: Pause on wrong tone, show X
      handPos = tonePositions[wrongIndex];
      handColor = const Color(0xFFFF5252);
      handRotation = -0.1;
      showX = true;
    } else if (animationValue < 0.7) {
      // Phase 3: Hand moves to correct tone with smooth easing
      final t = (animationValue - 0.45) / 0.25;
      final easedT = _easeInOutCubic(t);
      handPos = Offset(
        tonePositions[wrongIndex].dx +
            (tonePositions[targetIndex].dx - tonePositions[wrongIndex].dx) *
                easedT,
        tonePositions[wrongIndex].dy +
            (tonePositions[targetIndex].dy - tonePositions[wrongIndex].dy) *
                easedT,
      );
      handColor =
          Color.lerp(const Color(0xFFFF5252), const Color(0xFF4CAF50), easedT)!;
      handRotation = -0.1 + (0.2 * easedT);
    } else {
      // Phase 4: Success! Show checkmark and particles
      handPos = tonePositions[targetIndex];
      handColor = const Color(0xFF4CAF50);
      handRotation = 0.1;
      showCheck = true;
      showParticles = true;
    }

    // Draw hand if visible
    if (handPos != null) {
      canvas.save();
      canvas.translate(handPos.dx, handPos.dy);
      canvas.rotate(handRotation);

      // Draw hand shadow for depth
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha:0.3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      _drawHand(canvas, const Offset(2, 3), shadowPaint,
          Colors.black.withValues(alpha:0.3));

      // Draw actual hand
      _drawHand(canvas, Offset.zero, Paint()..color = handColor, Colors.white);

      canvas.restore();

      // Draw X or checkmark
      if (showX) {
        final xPaint = Paint()
          ..color = Colors.white
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;

        canvas.drawLine(
          tonePositions[wrongIndex] + const Offset(-12, -35),
          tonePositions[wrongIndex] + const Offset(12, -35),
          xPaint,
        );
        canvas.drawLine(
          tonePositions[wrongIndex] + const Offset(-12, -35),
          tonePositions[wrongIndex] + const Offset(12, -35),
          xPaint,
        );

        // Draw X lines
        canvas.drawLine(
          tonePositions[wrongIndex] + const Offset(-10, -45),
          tonePositions[wrongIndex] + const Offset(10, -25),
          xPaint,
        );
        canvas.drawLine(
          tonePositions[wrongIndex] + const Offset(10, -45),
          tonePositions[wrongIndex] + const Offset(-10, -25),
          xPaint,
        );
      }

      if (showCheck) {
        final checkPaint = Paint()
          ..color = Colors.white
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;

        final checkPath = Path()
          ..moveTo(tonePositions[targetIndex].dx - 10,
              tonePositions[targetIndex].dy - 35)
          ..lineTo(tonePositions[targetIndex].dx - 2,
              tonePositions[targetIndex].dy - 27)
          ..lineTo(tonePositions[targetIndex].dx + 12,
              tonePositions[targetIndex].dy - 43);

        canvas.drawPath(checkPath, checkPaint);
      }
    }

    // Success particles
    if (showParticles) {
      final particleProgress = (animationValue - 0.7) / 0.3;
      final particlePaint = Paint()..style = PaintingStyle.fill;

      for (int i = 0; i < 12; i++) {
        final angle = i * math.pi * 2 / 12;
        final distance = particleProgress * 50;
        final particlePos = Offset(
          tonePositions[targetIndex].dx + math.cos(angle) * distance,
          tonePositions[targetIndex].dy + math.sin(angle) * distance,
        );

        final size = 5 - (particleProgress * 3);
        particlePaint.color =
            const Color(0xFFFFD700).withValues(alpha:(1 - particleProgress) * 0.9);

        canvas.drawCircle(particlePos, size, particlePaint);
      }
    }
  }

  // Helper function to draw a realistic hand from top view
  void _drawHand(
      Canvas canvas, Offset offset, Paint basePaint, Color detailColor) {
    // Palm (rounded rectangle)
    final palmRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: offset,
        width: 28,
        height: 36,
      ),
      const Radius.circular(14),
    );

    canvas.drawRRect(palmRect, basePaint);

    // Draw palm outline
    final outlinePaint = Paint()
      ..color = detailColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRRect(palmRect, outlinePaint);

    // Fingers (4 rounded rectangles)
    final fingerPaint = Paint()..color = basePaint.color;

    for (int i = 0; i < 4; i++) {
      final fingerX = offset.dx - 12 + (i * 8);
      final fingerRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(fingerX, offset.dy - 22),
          width: 6,
          height: 16,
        ),
        const Radius.circular(3),
      );

      canvas.drawRRect(fingerRect, fingerPaint);
      canvas.drawRRect(fingerRect, outlinePaint);
    }

    // Thumb (on the side)
    final thumbRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(offset.dx + 18, offset.dy + 5),
        width: 12,
        height: 8,
      ),
      const Radius.circular(4),
    );

    canvas.drawRRect(thumbRect, fingerPaint);
    canvas.drawRRect(thumbRect, outlinePaint);
  }

  // Smooth easing function
  double _easeInOutCubic(double t) {
    if (t < 0.5) {
      return 4 * t * t * t;
    } else {
      return 1 - math.pow(-2 * t + 2, 3) / 2;
    }
  }

  @override
  bool shouldRepaint(HandInteractionPainter oldDelegate) => true;
}
