// lib/pages/game_distance_challenge_page.dart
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

class GameDistanceChallengePage extends StatefulWidget {
  final VoidCallback? onBack;
  final bool isVisible;

  const GameDistanceChallengePage({
    super.key,
    this.onBack,
    this.isVisible = true,
  });

  @override
  State<GameDistanceChallengePage> createState() =>
      _GameDistanceChallengePageState();
}

class _GameDistanceChallengePageState extends State<GameDistanceChallengePage>
    with SingleTickerProviderStateMixin {
  static const List<String> _allTones = [
    'C3', 'D3', 'E3', 'F3', 'G3', 'A3', 'H3',
    'C4', 'D4', 'E4', 'F4', 'G4', 'A4', 'H4',
  ];

  static const Color _accentColor = Color(0xFF3A9FFF);

  List<String> _targetSequence = [];
  List<String> _hitSequence = [];
  int _level = 1;
  int _score = 0;
  int _totalHits = 0;
  int _totalMisses = 0;
  int _combo = 0;
  int _maxCombo = 0;

  GameState _state = GameState.ready;
  DateTime? _levelStartTime;
  Timer? _levelTimer;
  int _timeRemaining = 0;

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

  Future<void>? _pendingSaveFuture;

  @override
  void initState() {
    super.initState();
    _audio = engine.createAudioEngine();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);

    AudioService.instance.ensureInitialized().then((_) {
      if (mounted) setState(() {});
    });
    _listenToTones();
    _listenToBleStatus();
  }

  @override
  void dispose() {
    _levelTimer?.cancel();
    _readingSub?.cancel();
    _bleStatusSub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(GameDistanceChallengePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible && !widget.isVisible) {
      _stopAllAudio();
    }
  }

  void _stopAllAudio() {
    _levelTimer?.cancel();
    if (_currentTone != null) {
      _audio.onRelease(_currentTone!);
    }
    if (_state == GameState.playing) {
      setState(() {
        _state = GameState.ready;
        _currentTone = null;
        _targetSequence.clear();
        _hitSequence.clear();
        _levelStartTime = null;
      });
    }
  }

  void _listenToBleStatus() {
    _bleStatusSub = BleController.I.statusStream.listen((status) {
      if (status != AppBleStatus.connected && _state == GameState.playing) {
        if (mounted) {
          setState(() {
            _state = GameState.ready;
            _levelTimer?.cancel();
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
      _level = 1;
      _score = 0;
      _totalHits = 0;
      _totalMisses = 0;
      _combo = 0;
      _maxCombo = 0;
      _targetSequence = [];
      _hitSequence = [];
    });
    _startLevel();
  }

  void _startLevel() {
    final sequenceLength = min(3 + (_level ~/ 2), 8);
    final timeLimit = max(20, 40 - (_level * 2));
    
    _targetSequence = List.generate(
      sequenceLength,
      (_) => _allTones[Random().nextInt(_allTones.length)],
    );

    setState(() {
      _state = GameState.playing;
      _hitSequence = [];
      _levelStartTime = DateTime.now();
      _timeRemaining = timeLimit;
    });

    _levelTimer?.cancel();
    _levelTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_timeRemaining > 0) {
        setState(() => _timeRemaining--);
      } else {
        timer.cancel();
        _onLevelFailed();
      }
    });
  }

  void _onToneHit(String tone) {
    AppHaptics.light();

    if (widget.isVisible) {
      _audio.onPress(tone, volume: 1.0);
    }

    setState(() {
      _currentTone = tone;
    });

    Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() => _currentTone = null);
        if (widget.isVisible) {
          _audio.onRelease(tone);
        }
      }
    });

    if (_hitSequence.length < _targetSequence.length) {
      final expectedTone = _targetSequence[_hitSequence.length];

      if (tone == expectedTone) {
        _totalHits++;
        _combo++;
        if (_combo > _maxCombo) _maxCombo = _combo;
        
        final timeBonus = _calculateTimeBonus();
        final comboBonus = _combo * 5;
        _score += (20 * _level) + timeBonus + comboBonus;

        setState(() {
          _hitSequence.add(tone);
        });

        AppHaptics.success();

        if (_hitSequence.length == _targetSequence.length) {
          _onLevelComplete();
        }
      } else {
        _totalMisses++;
        _combo = 0;
        AppHaptics.error();
        _onLevelFailed();
      }
    }
  }

  int _calculateTimeBonus() {
    if (_levelStartTime == null) return 0;
    final elapsed = DateTime.now().difference(_levelStartTime!).inSeconds;
    final targetTime = _targetSequence.length * 2;
    if (elapsed < targetTime) {
      return max(0, (targetTime - elapsed) * 5);
    }
    return 0;
  }

  void _onLevelComplete() {
    _levelTimer?.cancel();
    setState(() {
      _level++;
      _state = GameState.levelComplete;
    });

    Timer(const Duration(seconds: 2), () {
      if (mounted) _startLevel();
    });
  }

  void _onLevelFailed() {
    _levelTimer?.cancel();
    setState(() {
      _state = GameState.failed;
    });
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
    final accuracy = _totalHits + _totalMisses > 0
        ? ((_totalHits / (_totalHits + _totalMisses)) * 100).round()
        : 0;

    final session = GameSession(
      id: const Uuid().v4(),
      userId: '',
      gameType: GameType.distanceChallenge,
      score: _score,
      accuracy: accuracy,
      level: _level,
      completedAt: DateTime.now(),
      details: {
        'totalHits': _totalHits,
        'totalMisses': _totalMisses,
        'maxCombo': _maxCombo,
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
                      : _state == GameState.failed
                          ? _buildGameOverScreen(l10n)
                          : _buildGameScreen(l10n),
                ),

                // TonePlayerWidget at the bottom (like control page)
                if (_state != GameState.ready && _state != GameState.failed)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: TonePlayerWidget(
                      isVisible: widget.isVisible,
                      leftVolume: 1.0,
                      rightVolume: 1.0,
                      showLabels: true,
                      showWaveform: false,
                      enhancedMode: true,
                      targetTone: _hitSequence.length < _targetSequence.length
                          ? _targetSequence[_hitSequence.length]
                          : null,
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
                  l10n.tr('distance_challenge'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  l10n.tr('precision_game'),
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
            _TimerBadge(timeRemaining: _timeRemaining, color: _accentColor),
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
                    Icons.straighten_rounded,
                    size: 64,
                    color: _accentColor,
                  ),
                );
              },
            ),
            const SizedBox(height: 32),

            // Title
            Text(
              l10n.tr('distance_challenge'),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),

            // Description
            Text(
              l10n.tr('hit_target_tones'),
              style: TextStyle(
                fontSize: 16,
                color: Colors.white.withValues(alpha:0.6),
                height: 1.5,
              ),
              textAlign: TextAlign.center,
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
                  l10n.tr('hit_tones_in_order'),
                  l10n.tr('build_combo_for_bonus'),
                  l10n.tr('beat_the_timer'),
                ],
                color: _accentColor,
              ),
              const SizedBox(height: 32),

              // Start button
              _StartButton(
                onTap: _startGame,
                color: _accentColor,
                label: l10n.tr('start_challenge'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGameOverScreen(LocalizationService l10n) {
    final accuracy = _totalHits + _totalMisses > 0
        ? ((_totalHits / (_totalHits + _totalMisses)) * 100).round()
        : 0;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Game over icon
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha:0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 56,
                color: Colors.red,
              ),
            ),
            const SizedBox(height: 24),

            Text(
              l10n.tr('challenge_failed'),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 32),

            // Stats grid
            _StatsGrid(
              stats: [
                _StatData(l10n.tr('final_score'), _score.toString(), _accentColor),
                _StatData(l10n.tr('level'), _level.toString(), Colors.green),
                _StatData(l10n.tr('accuracy'), '$accuracy%', Colors.orange),
                _StatData(l10n.tr('max_combo'), _maxCombo.toString(), Colors.purple),
              ],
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
                  label: l10n.tr('try_again'),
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
                  label: l10n.tr('level'),
                  value: _level.toString(),
                  icon: Icons.trending_up_rounded,
                  color: _accentColor,
                ),
              ),
              const SizedBox(width: 12),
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
                  label: l10n.tr('combo'),
                  value: '${_combo}x',
                  icon: Icons.local_fire_department_rounded,
                  color: _combo > 2 ? Colors.orange : Colors.grey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Progress indicator
          _ProgressBar(
            current: _hitSequence.length,
            total: _targetSequence.length,
            color: _accentColor,
          ),
          const SizedBox(height: 24),

          // Status message
          _StatusBanner(
            message: _state == GameState.levelComplete
                ? l10n.tr('level_complete')
                : l10n.tr('hit_next_tone'),
            isActive: _state == GameState.playing,
            color: _state == GameState.levelComplete ? Colors.green : _accentColor,
          ),
          const SizedBox(height: 24),

          // Sequence visualization
          _SequenceDisplay(
            sequence: _targetSequence,
            hitSequence: _hitSequence,
            currentTone: _currentTone,
            accentColor: _accentColor,
          ),
        ],
      ),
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
  final Color color;

  const _TimerBadge({required this.timeRemaining, required this.color});

  @override
  Widget build(BuildContext context) {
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
          Icon(Icons.timer_rounded, size: 18, color: displayColor),
          const SizedBox(width: 6),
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

class _ProgressBar extends StatelessWidget {
  final int current;
  final int total;
  final Color color;

  const _ProgressBar({
    required this.current,
    required this.total,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final progress = total > 0 ? current / total : 0.0;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              LocalizationService.instance.tr('progress'),
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha:0.5),
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '$current / $total',
              style: TextStyle(
                fontSize: 14,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 8,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.1),
            borderRadius: BorderRadius.circular(4),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: progress,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color, color.withValues(alpha:0.7)],
                ),
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha:0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final String message;
  final bool isActive;
  final Color color;

  const _StatusBanner({
    required this.message,
    required this.isActive,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha:isActive ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha:isActive ? 0.5 : 0.2),
          width: isActive ? 2 : 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isActive ? Icons.sensors_rounded : Icons.check_circle_rounded,
            size: 20,
            color: color,
          ),
          const SizedBox(width: 10),
          Text(
            message,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _SequenceDisplay extends StatelessWidget {
  final List<String> sequence;
  final List<String> hitSequence;
  final String? currentTone;
  final Color accentColor;

  const _SequenceDisplay({
    required this.sequence,
    required this.hitSequence,
    required this.currentTone,
    required this.accentColor,
  });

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
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: sequence.asMap().entries.map((entry) {
          final index = entry.key;
          final tone = entry.value;
          final isHit = hitSequence.length > index;
          final isNext = hitSequence.length == index;
          final isActive = currentTone == tone && isNext;

          Color bgColor;
          Color borderColor;
          Color textColor;

          if (isActive) {
            bgColor = accentColor.withValues(alpha:0.3);
            borderColor = accentColor;
            textColor = accentColor;
          } else if (isHit) {
            bgColor = Colors.green.withValues(alpha:0.15);
            borderColor = Colors.green;
            textColor = Colors.green;
          } else if (isNext) {
            bgColor = accentColor.withValues(alpha:0.1);
            borderColor = accentColor.withValues(alpha:0.6);
            textColor = accentColor;
          } else {
            bgColor = Colors.white.withValues(alpha:0.05);
            borderColor = Colors.white.withValues(alpha:0.15);
            textColor = Colors.white.withValues(alpha:0.4);
          }

          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: borderColor,
                width: isNext ? 2.5 : 1.5,
              ),
              boxShadow: isNext
                  ? [
                      BoxShadow(
                        color: accentColor.withValues(alpha:0.3),
                        blurRadius: 12,
                        spreadRadius: 0,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isHit)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: Colors.green,
                    ),
                  ),
                Text(
                  tone,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

enum GameState {
  ready,
  playing,
  levelComplete,
  failed,
}
