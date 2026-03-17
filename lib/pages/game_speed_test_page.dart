// lib/pages/game_speed_test_page.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../ble/ble_controller.dart';
import '../models/game_progress.dart';
import '../services/game_service.dart';
import '../services/audio_service.dart';
import '../services/tone_range_service.dart';
import '../services/localization_service.dart';
import '../utils/haptics.dart';
import '../widgets/tone_player_widget.dart';
import '../instruments/unified_audio_engine.dart' as engine;

class GameSpeedTestPage extends StatefulWidget {
  final VoidCallback? onBack;
  final bool isVisible;

  const GameSpeedTestPage({
    super.key,
    this.onBack,
    this.isVisible = true,
  });

  @override
  State<GameSpeedTestPage> createState() => _GameSpeedTestPageState();
}

class _GameSpeedTestPageState extends State<GameSpeedTestPage>
    with TickerProviderStateMixin {
  static const List<String> _allTones = [
    'C3', 'D3', 'E3', 'F3', 'G3', 'A3', 'H3',
    'C4', 'D4', 'E4', 'F4', 'G4', 'A4', 'H4',
  ];

  static const Color _accentColor = Color(0xFF9C27B0);
  static const int _gameDuration = 30;

  String? _targetTone;
  int _score = 0;
  int _correctHits = 0;
  int _wrongHits = 0;
  int _timeRemaining = _gameDuration;
  int _streak = 0;
  int _maxStreak = 0;
  double _fastestReaction = double.infinity;
  double _totalReactionTime = 0;

  GameState _state = GameState.ready;
  Timer? _gameTimer;
  DateTime? _targetShownTime;

  String? _currentTone;
  String? _prevLeftTone;
  String? _prevRightTone;
  StreamSubscription<BleReading>? _readingSub;
  StreamSubscription<AppBleStatus>? _bleStatusSub;

  // Release debounce
  DateTime? _leftReleaseTime;
  DateTime? _rightReleaseTime;
  double? _prevLeftCm;
  double? _prevRightCm;
  static const Duration _releaseDebounce = Duration(milliseconds: 150);
  static const double _releaseVelocityThreshold = 15.0;

  late final engine.AudioEngine _audio;
  late final AnimationController _pulseController;
  late final AnimationController _targetPulseController;

  Future<void>? _pendingSaveFuture;

  @override
  void initState() {
    super.initState();
    _audio = engine.createAudioEngine();
    
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    
    _targetPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);

    AudioService.instance.ensureInitialized().then((_) {
      if (mounted) setState(() {});
    });
    _listenToTones();
    _listenToBleStatus();
  }

  @override
  void dispose() {
    _gameTimer?.cancel();
    _readingSub?.cancel();
    _bleStatusSub?.cancel();
    _pulseController.dispose();
    _targetPulseController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(GameSpeedTestPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible && !widget.isVisible) {
      _stopAllAudio();
    }
  }

  void _stopAllAudio() {
    _gameTimer?.cancel();
    if (_currentTone != null) {
      _audio.onRelease(_currentTone!);
    }
    if (_state == GameState.playing) {
      setState(() {
        _state = GameState.ready;
        _currentTone = null;
        _targetTone = null;
        _timeRemaining = _gameDuration;
      });
    }
  }

  void _listenToBleStatus() {
    _bleStatusSub = BleController.I.statusStream.listen((status) {
      if (status != AppBleStatus.connected && _state == GameState.playing) {
        if (mounted) {
          setState(() {
            _state = GameState.ready;
            _gameTimer?.cancel();
          });
        }
      }
    });
  }

  void _listenToTones() {
    _readingSub = BleController.I.readings.listen((reading) {
      if (_state != GameState.playing) return;

      final now = DateTime.now();
      String? leftTone;
      String? rightTone;

      if (reading.leftCm != null) {
        final leftCm = reading.leftCm!;
        final newLeftTone = _mapDistanceToTone(leftCm, isLeft: true);
        final isReleasingLeft = _prevLeftCm != null &&
            leftCm - _prevLeftCm! > _releaseVelocityThreshold;

        if (isReleasingLeft || (_prevLeftTone != null && newLeftTone == null)) {
          _leftReleaseTime = now;
        }

        final inLeftDebounce = _leftReleaseTime != null &&
            now.difference(_leftReleaseTime!) < _releaseDebounce;

        if (!inLeftDebounce || newLeftTone == null) {
          leftTone = newLeftTone;
          if (newLeftTone != null) _leftReleaseTime = null;
        } else {
          leftTone = _prevLeftTone;
        }
        _prevLeftCm = leftCm;
      }

      if (reading.rightCm != null) {
        final rightCm = reading.rightCm!;
        final newRightTone = _mapDistanceToTone(rightCm, isLeft: false);
        final isReleasingRight = _prevRightCm != null &&
            rightCm - _prevRightCm! > _releaseVelocityThreshold;

        if (isReleasingRight ||
            (_prevRightTone != null && newRightTone == null)) {
          _rightReleaseTime = now;
        }

        final inRightDebounce = _rightReleaseTime != null &&
            now.difference(_rightReleaseTime!) < _releaseDebounce;

        if (!inRightDebounce || newRightTone == null) {
          rightTone = newRightTone;
          if (newRightTone != null) _rightReleaseTime = null;
        } else {
          rightTone = _prevRightTone;
        }
        _prevRightCm = rightCm;
      }

      String? newTone;
      if (leftTone != null && leftTone != _prevLeftTone) {
        newTone = leftTone;
      } else if (rightTone != null && rightTone != _prevRightTone) {
        newTone = rightTone;
      }

      if (newTone != null && _currentTone != newTone) {
        _onToneHit(newTone);
      }

      _prevLeftTone = leftTone;
      _prevRightTone = rightTone;
    });
  }

  String? _mapDistanceToTone(double? cm, {required bool isLeft}) {
    if (cm == null) return null;
    return ToneRangeService.instance.mapDistanceToTone(cm, isLeft: isLeft);
  }

  void _startGame() {
    setState(() {
      _score = 0;
      _correctHits = 0;
      _wrongHits = 0;
      _timeRemaining = _gameDuration;
      _streak = 0;
      _maxStreak = 0;
      _fastestReaction = double.infinity;
      _totalReactionTime = 0;
      _state = GameState.playing;
      _targetTone = null;
    });

    _startCountdown();
    _showNextTarget();
  }

  void _startCountdown() {
    _gameTimer?.cancel();
    _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_timeRemaining > 0) {
        setState(() => _timeRemaining--);
      } else {
        timer.cancel();
        _endGame();
      }
    });
  }

  void _showNextTarget() {
    if (_state != GameState.playing) return;

    // Avoid same tone twice in a row
    String newTone;
    do {
      newTone = _allTones[Random().nextInt(_allTones.length)];
    } while (newTone == _targetTone && _allTones.length > 1);

    setState(() {
      _targetTone = newTone;
      _targetShownTime = DateTime.now();
    });
  }

  void _onToneHit(String tone) {
    if (_targetTone == null) return;

    AppHaptics.light();

    if (widget.isVisible) {
      _audio.onPress(tone, volume: 1.0);
    }

    setState(() {
      _currentTone = tone;
    });

    Timer(const Duration(milliseconds: 200), () {
      if (mounted) {
        setState(() => _currentTone = null);
        if (widget.isVisible) {
          _audio.onRelease(tone);
        }
      }
    });

    if (tone == _targetTone) {
      // Correct!
      _correctHits++;
      _streak++;
      if (_streak > _maxStreak) _maxStreak = _streak;

      // Calculate reaction time
      final reactionTime =
          DateTime.now().difference(_targetShownTime!).inMilliseconds;
      _totalReactionTime += reactionTime;
      if (reactionTime < _fastestReaction) {
        _fastestReaction = reactionTime.toDouble();
      }

      // Score with streak bonus and reaction bonus
      final reactionBonus = max(0, (1000 - reactionTime) ~/ 10);
      final streakBonus = _streak * 10;
      _score += 50 + reactionBonus + streakBonus;

      AppHaptics.success();
      _showNextTarget();
    } else {
      // Wrong!
      _wrongHits++;
      _streak = 0;
      _score = max(0, _score - 25);
      AppHaptics.error();
    }
  }

  void _endGame() {
    setState(() {
      _state = GameState.finished;
    });
    _gameTimer?.cancel();
    _pendingSaveFuture = _saveGameAndFinish();
  }

  Future<void> _handleBack() async {
    await (_pendingSaveFuture ?? Future.value());
    if (!mounted) return;
    GameService.instance.notifyReturnToGamesPage();
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _saveGameAndFinish() async {
    final totalAttempts = _correctHits + _wrongHits;
    final accuracy =
        totalAttempts > 0 ? ((_correctHits / totalAttempts) * 100).round() : 0;

    final session = GameSession(
      id: const Uuid().v4(),
      userId: '',
      gameType: GameType.speedTest,
      score: _score,
      accuracy: accuracy,
      level: 1,
      completedAt: DateTime.now(),
      details: {
        'correctHits': _correctHits,
        'wrongHits': _wrongHits,
        'totalAttempts': totalAttempts,
        'maxStreak': _maxStreak,
        'fastestReaction': _fastestReaction == double.infinity
            ? 0
            : _fastestReaction.round(),
        'avgReaction': _correctHits > 0
            ? (_totalReactionTime / _correctHits).round()
            : 0,
      },
    );

    try {
      await GameService.instance.saveGameSession(session);
    } catch (e) {
      debugPrint('Error saving game: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = BleController.I.status == AppBleStatus.connected;
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0F),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              children: [
                // Premium Header
                _buildHeader(l10n),

                // Main Content
                Expanded(
                  child: _state == GameState.ready
                      ? _buildReadyScreen(isConnected, l10n)
                      : _state == GameState.finished
                          ? _buildResultsScreen(l10n)
                          : _buildGameScreen(l10n),
                ),

                // TonePlayerWidget at the bottom (like control page)
                if (_state == GameState.playing)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: TonePlayerWidget(
                      isVisible: widget.isVisible,
                      leftVolume: 1.0,
                      rightVolume: 1.0,
                      showLabels: true,
                      showWaveform: false,
                      enhancedMode: true,
                      targetTone: _targetTone,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _accentColor.withValues(alpha:0.15),
            Colors.transparent,
          ],
        ),
      ),
      child: Row(
        children: [
          // Back button
          _GlassButton(
            onTap: () {
              _stopAllAudio();
              _handleBack();
            },
            child: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
          const SizedBox(width: 16),

          // Title
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tr('speed_test'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  l10n.tr('reaction_game'),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha:0.5),
                  ),
                ),
              ],
            ),
          ),

          // Timer badge (during game)
          if (_state == GameState.playing)
            _TimerBadge(
              timeRemaining: _timeRemaining,
              totalTime: _gameDuration,
              color: _accentColor,
            ),
        ],
      ),
    );
  }

  Widget _buildReadyScreen(bool isConnected, LocalizationService l10n) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Game icon with glow
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: _accentColor.withValues(alpha:0.1),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: _accentColor.withValues(alpha:0.2 + _pulseController.value * 0.1),
                        blurRadius: 40 + _pulseController.value * 20,
                        spreadRadius: 0,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.speed_rounded,
                    size: 64,
                    color: _accentColor,
                  ),
                );
              },
            ),
            const SizedBox(height: 32),

            // Title
            Text(
              l10n.tr('speed_test'),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),

            // Description
            Text(
              l10n.tr('hit_tones_fast'),
              style: TextStyle(
                fontSize: 16,
                color: Colors.white.withValues(alpha:0.6),
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '${_gameDuration}s',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: _accentColor,
              ),
            ),
            const SizedBox(height: 32),

            if (!isConnected) ...[
              _DisconnectedWarning(l10n: l10n),
              const SizedBox(height: 24),
              _GlassButton(
                onTap: _handleBack,
                large: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_back_rounded, size: 20),
                    const SizedBox(width: 8),
                    Text(l10n.tr('go_back')),
                  ],
                ),
              ),
            ] else ...[
              // How to play
              _HowToPlayCard(
                steps: [
                  l10n.tr('hit_shown_tone_fast'),
                  l10n.tr('faster_reaction_more_points'),
                  l10n.tr('build_streak_for_bonus'),
                ],
                color: _accentColor,
              ),
              const SizedBox(height: 32),

              // Start button
              _StartButton(
                onTap: _startGame,
                color: _accentColor,
                label: l10n.tr('start_test'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResultsScreen(LocalizationService l10n) {
    final totalAttempts = _correctHits + _wrongHits;
    final accuracy =
        totalAttempts > 0 ? ((_correctHits / totalAttempts) * 100).round() : 0;
    final avgReaction = _correctHits > 0
        ? (_totalReactionTime / _correctHits).round()
        : 0;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Results icon
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: _accentColor.withValues(alpha:0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.flag_rounded,
                size: 56,
                color: _accentColor,
              ),
            ),
            const SizedBox(height: 24),

            Text(
              l10n.tr('times_up'),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${l10n.tr('final_score')}: $_score',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: _accentColor,
              ),
            ),
            const SizedBox(height: 32),

            // Main stats
            _StatsGrid(
              stats: [
                _StatData(l10n.tr('correct'), _correctHits.toString(), Colors.green),
                _StatData(l10n.tr('wrong'), _wrongHits.toString(), Colors.red),
                _StatData(l10n.tr('accuracy'), '$accuracy%', Colors.orange),
                _StatData(l10n.tr('max_streak'), _maxStreak.toString(), Colors.purple),
              ],
            ),
            const SizedBox(height: 16),

            // Reaction time stats
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha:0.03),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha:0.08)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ReactionStat(
                    label: l10n.tr('fastest'),
                    value: _fastestReaction == double.infinity
                        ? '-'
                        : '${_fastestReaction.round()}ms',
                    icon: Icons.bolt_rounded,
                    color: Colors.amber,
                  ),
                  Container(
                    width: 1,
                    height: 40,
                    color: Colors.white.withValues(alpha:0.1),
                  ),
                  _ReactionStat(
                    label: l10n.tr('average'),
                    value: avgReaction > 0 ? '${avgReaction}ms' : '-',
                    icon: Icons.av_timer_rounded,
                    color: _accentColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Action buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _GlassButton(
                  onTap: _handleBack,
                  large: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.arrow_back_rounded, size: 20),
                      const SizedBox(width: 8),
                      Text(l10n.tr('back')),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                _StartButton(
                  onTap: _startGame,
                  color: _accentColor,
                  label: l10n.tr('play_again'),
                  icon: Icons.refresh_rounded,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGameScreen(LocalizationService l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Game stats row
          Row(
            children: [
              Expanded(
                child: _GameStatCard(
                  label: l10n.tr('score'),
                  value: _score.toString(),
                  icon: Icons.stars_rounded,
                  color: Colors.amber,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _GameStatCard(
                  label: l10n.tr('correct'),
                  value: _correctHits.toString(),
                  icon: Icons.check_circle_rounded,
                  color: Colors.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _GameStatCard(
                  label: l10n.tr('streak'),
                  value: '${_streak}x',
                  icon: Icons.local_fire_department_rounded,
                  color: _streak > 2 ? Colors.orange : Colors.grey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),

          // Target tone display
          if (_targetTone != null) _buildTargetDisplay(l10n),
        ],
      ),
    );
  }

  Widget _buildTargetDisplay(LocalizationService l10n) {
    final isCorrect = _currentTone == _targetTone;

    return Column(
      children: [
        Text(
          l10n.tr('hit_this_tone'),
          style: TextStyle(
            fontSize: 16,
            color: Colors.white.withValues(alpha:0.6),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 24),
        AnimatedBuilder(
          animation: _targetPulseController,
          builder: (context, child) {
            return Transform.scale(
              scale: isCorrect ? 1.1 : 1.0 + _targetPulseController.value * 0.05,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 64,
                  vertical: 32,
                ),
                decoration: BoxDecoration(
                  color: isCorrect
                      ? Colors.green.withValues(alpha:0.2)
                      : _accentColor.withValues(alpha:0.15),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isCorrect ? Colors.green : _accentColor,
                    width: 4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isCorrect ? Colors.green : _accentColor)
                          .withValues(alpha:0.3),
                      blurRadius: 24,
                      spreadRadius: 0,
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Text(
                      _targetTone!,
                      style: TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.w900,
                        color: isCorrect ? Colors.green : _accentColor,
                        letterSpacing: -1,
                      ),
                    ),
                    if (isCorrect) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Colors.green,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            l10n.tr('correct'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 24),

        // Quick stats
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _QuickStat(
              icon: Icons.check_rounded,
              value: _correctHits.toString(),
              color: Colors.green,
            ),
            const SizedBox(width: 24),
            _QuickStat(
              icon: Icons.close_rounded,
              value: _wrongHits.toString(),
              color: Colors.red,
            ),
          ],
        ),
      ],
    );
  }
}

// ============================================
// Reusable UI Components
// ============================================

class _GlassButton extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;
  final bool large;

  const _GlassButton({
    required this.onTap,
    required this.child,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: large ? 24 : 12,
            vertical: large ? 14 : 10,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha:0.1)),
          ),
          child: DefaultTextStyle(
            style: TextStyle(
              fontSize: large ? 15 : 14,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
            child: IconTheme(
              data: IconThemeData(color: Colors.white.withValues(alpha:0.9), size: 20),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _TimerBadge extends StatelessWidget {
  final int timeRemaining;
  final int totalTime;
  final Color color;

  const _TimerBadge({
    required this.timeRemaining,
    required this.totalTime,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final progress = timeRemaining / totalTime;
    final isUrgent = timeRemaining <= 10;
    final displayColor = isUrgent ? Colors.red : color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: displayColor.withValues(alpha:0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: displayColor.withValues(alpha:0.5),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 2.5,
              backgroundColor: Colors.white.withValues(alpha:0.1),
              valueColor: AlwaysStoppedAnimation<Color>(displayColor),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${timeRemaining}s',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: displayColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _DisconnectedWarning extends StatelessWidget {
  final LocalizationService l10n;

  const _DisconnectedWarning({required this.l10n});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.withValues(alpha:0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha:0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bluetooth_disabled_rounded,
              color: Colors.red,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tr('device_not_connected'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.tr('connect_to_play_game'),
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha:0.6),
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

class _HowToPlayCard extends StatelessWidget {
  final List<String> steps;
  final Color color;

  const _HowToPlayCard({required this.steps, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha:0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lightbulb_rounded, size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                LocalizationService.instance.tr('how_to_play'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...steps.asMap().entries.map((entry) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha:0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${entry.key + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      entry.value,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha:0.7),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _StartButton extends StatelessWidget {
  final VoidCallback onTap;
  final Color color;
  final String label;
  final IconData icon;

  const _StartButton({
    required this.onTap,
    required this.color,
    required this.label,
    this.icon = Icons.play_arrow_rounded,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [color, color.withValues(alpha:0.8)]),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha:0.4),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  final List<_StatData> stats;

  const _StatsGrid({required this.stats});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha:0.08)),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 20,
        alignment: WrapAlignment.center,
        children: stats.map((stat) {
          return SizedBox(
            width: 100,
            child: Column(
              children: [
                Text(
                  stat.value,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: stat.color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  stat.label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha:0.5),
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _StatData {
  final String label;
  final String value;
  final Color color;

  const _StatData(this.label, this.value, this.color);
}

class _GameStatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _GameStatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha:0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 8),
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
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha:0.5),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReactionStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _ReactionStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 24, color: color),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha:0.5),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _QuickStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final Color color;

  const _QuickStat({
    required this.icon,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha:0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

enum GameState {
  ready,
  playing,
  finished,
}
