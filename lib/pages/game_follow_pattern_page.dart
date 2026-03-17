// lib/pages/game_follow_pattern_page.dart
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

class GameFollowPatternPage extends StatefulWidget {
  final VoidCallback? onBack;
  final bool isVisible;

  const GameFollowPatternPage({
    super.key,
    this.onBack,
    this.isVisible = true,
  });

  @override
  State<GameFollowPatternPage> createState() => _GameFollowPatternPageState();
}

class _GameFollowPatternPageState extends State<GameFollowPatternPage>
    with SingleTickerProviderStateMixin {
  static const List<String> _allTones = [
    'C3', 'D3', 'E3', 'F3', 'G3', 'A3', 'H3',
    'C4', 'D4', 'E4', 'F4', 'G4', 'A4', 'H4',
  ];

  static const Color _accentColor = Color(0xFF4A90FF);

  List<String> _pattern = [];
  List<String> _userInput = [];
  int _level = 1;
  int _score = 0;
  int _mistakes = 0;
  int _streak = 0;
  int _bestStreak = 0;

  GameState _state = GameState.ready;
  int _currentDisplayIndex = 0;
  Timer? _displayTimer;

  String? _currentTone;
  String? _displayingTone;
  StreamSubscription<BleReading>? _readingSub;
  StreamSubscription<AppBleStatus>? _bleStatusSub;

  // Release debounce
  String? _prevLeftTone;
  String? _prevRightTone;
  DateTime? _leftReleaseTime;
  DateTime? _rightReleaseTime;
  double? _prevLeftCm;
  double? _prevRightCm;
  static const Duration _releaseDebounce = Duration(milliseconds: 150);
  static const double _releaseVelocityThreshold = 15.0;

  late final engine.AudioEngine _audio;
  late final AnimationController _pulseController;

  /// Tracks the in-flight save so we can await it when user taps Back.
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
    _displayTimer?.cancel();
    _readingSub?.cancel();
    _bleStatusSub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(GameFollowPatternPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible && !widget.isVisible) {
      _stopAllAudio();
    }
  }

  void _stopAllAudio() {
    _displayTimer?.cancel();
    if (_currentTone != null) {
      _audio.onRelease(_currentTone!);
    }
    if (_displayingTone != null) {
      _audio.onRelease(_displayingTone!);
    }
    if (_state == GameState.displaying || _state == GameState.userTurn) {
      setState(() {
        _state = GameState.ready;
        _currentTone = null;
        _displayingTone = null;
        _pattern.clear();
        _userInput.clear();
        _currentDisplayIndex = 0;
      });
    }
  }

  void _listenToBleStatus() {
    _bleStatusSub = BleController.I.statusStream.listen((status) {
      if (status != AppBleStatus.connected &&
          _state != GameState.ready &&
          _state != GameState.failed) {
        if (mounted) {
          setState(() {
            _state = GameState.ready;
            _displayTimer?.cancel();
          });
        }
      }
    });
  }

  void _listenToTones() {
    _readingSub = BleController.I.readings.listen((reading) {
      if (_state != GameState.userTurn) return;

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
        _onTonePressed(newTone);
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
      _mistakes = 0;
      _streak = 0;
      _bestStreak = 0;
      _pattern = [];
      _userInput = [];
    });
    _startLevel();
  }

  void _startLevel() {
    String newTone;
    final random = Random();
    do {
      newTone = _allTones[random.nextInt(_allTones.length)];
    } while (_pattern.isNotEmpty &&
        newTone == _pattern.last &&
        _allTones.length > 1);

    _pattern.add(newTone);
    setState(() {
      _state = GameState.displaying;
      _currentDisplayIndex = 0;
      _userInput = [];
    });
    _displayPattern();
  }

  void _displayPattern() {
    _displayTimer?.cancel();
    final delay = max(350, 900 - (_level * 40));

    _displayTimer = Timer.periodic(Duration(milliseconds: delay), (timer) {
      if (_currentDisplayIndex < _pattern.length) {
        final tone = _pattern[_currentDisplayIndex];
        setState(() => _displayingTone = tone);
        AppHaptics.light();

        if (widget.isVisible) {
          _audio.onPress(tone, volume: 1.0);
        }

        Timer(Duration(milliseconds: delay ~/ 2), () {
          if (mounted) {
            setState(() => _displayingTone = null);
            if (widget.isVisible) {
              _audio.onRelease(tone);
            }
          }
        });

        _currentDisplayIndex++;
      } else {
        timer.cancel();
        setState(() {
          _state = GameState.userTurn;
          _displayingTone = null;
        });
      }
    });
  }

  void _onTonePressed(String tone) {
    AppHaptics.light();

    if (widget.isVisible) {
      _audio.onPress(tone, volume: 1.0);
    }

    setState(() {
      _currentTone = tone;
      _userInput.add(tone);
    });

    Timer(const Duration(milliseconds: 200), () {
      if (mounted) {
        setState(() => _currentTone = null);
        if (widget.isVisible) {
          _audio.onRelease(tone);
        }
      }
    });

    final index = _userInput.length - 1;
    if (_pattern[index] == tone) {
      _streak++;
      if (_streak > _bestStreak) _bestStreak = _streak;
      _score += (10 * _level) + (_streak * 2);

      if (_userInput.length == _pattern.length) {
        _onLevelComplete();
      }
    } else {
      _streak = 0;
      _onMistake();
    }
  }

  void _onLevelComplete() {
    AppHaptics.success();
    setState(() {
      _level++;
      _state = GameState.levelComplete;
    });

    Timer(const Duration(seconds: 2), () {
      if (mounted) _startLevel();
    });
  }

  void _onMistake() {
    AppHaptics.error();
    setState(() {
      _mistakes++;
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
    final accuracy = _pattern.isNotEmpty
        ? (((_pattern.length - 1) / _pattern.length) * 100).round()
        : 0;

    final session = GameSession(
      id: const Uuid().v4(),
      userId: '',
      gameType: GameType.followPattern,
      score: _score,
      accuracy: accuracy,
      level: _level,
      completedAt: DateTime.now(),
      details: {
        'mistakes': _mistakes,
        'patternLength': _pattern.length,
        'bestStreak': _bestStreak,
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
                      targetTone: _state == GameState.userTurn &&
                              _userInput.length < _pattern.length
                          ? _pattern[_userInput.length]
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
                  l10n.tr('follow_pattern'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  l10n.tr('memory_game'),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha:0.5),
                  ),
                ),
              ],
            ),
          ),

          // Score badge (only during game)
          if (_state != GameState.ready && _state != GameState.failed)
            _ScoreBadge(score: _score, color: _accentColor),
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
                    Icons.psychology_rounded,
                    size: 64,
                    color: _accentColor,
                  ),
                );
              },
            ),
            const SizedBox(height: 32),

            // Title
            Text(
              l10n.tr('follow_pattern'),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),

            // Description
            Text(
              l10n.tr('watch_repeat_pattern'),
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
                  l10n.tr('watch_the_pattern'),
                  l10n.tr('repeat_with_sensor'),
                  l10n.tr('pattern_grows_each_level'),
                ],
                color: _accentColor,
              ),
              const SizedBox(height: 32),

              // Start button
              _StartButton(
                onTap: _startGame,
                color: _accentColor,
                label: l10n.tr('start_game'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGameOverScreen(LocalizationService l10n) {
    final accuracy = _pattern.isNotEmpty
        ? (((_pattern.length - 1) / _pattern.length) * 100).round()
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
              l10n.tr('game_over'),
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
                _StatData(l10n.tr('best_streak'), _bestStreak.toString(), Colors.purple),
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
                  label: l10n.tr('level'),
                  value: _level.toString(),
                  icon: Icons.trending_up_rounded,
                  color: _accentColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _GameStatCard(
                  label: l10n.tr('progress'),
                  value: '${_userInput.length}/${_pattern.length}',
                  icon: Icons.linear_scale_rounded,
                  color: Colors.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _GameStatCard(
                  label: l10n.tr('streak'),
                  value: _streak.toString(),
                  icon: Icons.local_fire_department_rounded,
                  color: Colors.orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Status message
          _StatusBanner(
            message: _state == GameState.displaying
                ? l10n.tr('watch_the_pattern')
                : _state == GameState.userTurn
                    ? l10n.tr('your_turn')
                    : l10n.tr('level_complete'),
            isActive: _state == GameState.userTurn,
            color: _state == GameState.levelComplete ? Colors.green : _accentColor,
          ),
          const SizedBox(height: 24),

          // Pattern visualization
          _PatternDisplay(
            pattern: _pattern,
            userInput: _userInput,
            currentDisplayIndex: _currentDisplayIndex,
            displayingTone: _displayingTone,
            currentTone: _currentTone,
            state: _state,
            accentColor: _accentColor,
          ),
        ],
      ),
    );
  }
}

// ============================================
// Shared Premium UI Components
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
            border: Border.all(
              color: Colors.white.withValues(alpha:0.1),
            ),
          ),
          child: DefaultTextStyle(
            style: TextStyle(
              fontSize: large ? 15 : 14,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
            child: IconTheme(
              data: IconThemeData(
                color: Colors.white.withValues(alpha:0.9),
                size: 20,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreBadge extends StatelessWidget {
  final int score;
  final Color color;

  const _ScoreBadge({required this.score, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha:0.5), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.stars_rounded, size: 18, color: color),
          const SizedBox(width: 6),
          Text(
            score.toString(),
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
            gradient: LinearGradient(
              colors: [color, color.withValues(alpha:0.8)],
            ),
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
            isActive ? Icons.sensors_rounded : Icons.visibility_rounded,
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

class _PatternDisplay extends StatelessWidget {
  final List<String> pattern;
  final List<String> userInput;
  final int currentDisplayIndex;
  final String? displayingTone;
  final String? currentTone;
  final GameState state;
  final Color accentColor;

  const _PatternDisplay({
    required this.pattern,
    required this.userInput,
    required this.currentDisplayIndex,
    required this.displayingTone,
    required this.currentTone,
    required this.state,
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
        children: pattern.asMap().entries.map((entry) {
          final index = entry.key;
          final tone = entry.value;
          final isDisplaying = displayingTone == tone &&
              state == GameState.displaying &&
              index == currentDisplayIndex - 1;
          final isCompleted = userInput.length > index;
          final isCorrect = isCompleted && userInput[index] == tone;
          final isNext = state == GameState.userTurn && userInput.length == index;
          final isUserPlaying = currentTone == tone && isNext;

          Color bgColor;
          Color borderColor;
          Color textColor;

          if (isDisplaying) {
            bgColor = accentColor;
            borderColor = accentColor;
            textColor = Colors.white;
          } else if (isUserPlaying) {
            bgColor = accentColor.withValues(alpha:0.3);
            borderColor = accentColor;
            textColor = accentColor;
          } else if (isCompleted) {
            bgColor = (isCorrect ? Colors.green : Colors.red).withValues(alpha:0.15);
            borderColor = isCorrect ? Colors.green : Colors.red;
            textColor = isCorrect ? Colors.green : Colors.red;
          } else if (isNext) {
            bgColor = accentColor.withValues(alpha:0.1);
            borderColor = accentColor.withValues(alpha:0.5);
            textColor = accentColor;
          } else {
            bgColor = Colors.white.withValues(alpha:0.05);
            borderColor = Colors.white.withValues(alpha:0.15);
            textColor = Colors.white.withValues(alpha:0.4);
          }

          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: isNext || isDisplaying ? 2.5 : 1.5),
              boxShadow: isDisplaying
                  ? [
                      BoxShadow(
                        color: accentColor.withValues(alpha:0.4),
                        blurRadius: 16,
                        spreadRadius: 0,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isCompleted)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      isCorrect ? Icons.check_rounded : Icons.close_rounded,
                      size: 16,
                      color: textColor,
                    ),
                  ),
                Text(
                  tone,
                  style: TextStyle(
                    fontSize: 16,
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
  displaying,
  userTurn,
  levelComplete,
  failed,
}
