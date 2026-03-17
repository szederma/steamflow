// lib/pages/song_tutorial_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import '../ble/ble_controller.dart';
import '../models/song.dart';
import '../utils/haptics.dart';
import '../services/audio_service.dart';
import '../services/localization_service.dart';
import '../services/tone_range_service.dart';
import '../instruments/unified_audio_engine.dart' as engine;

enum TutorialState {
  ready,
  playing,
  waitingForUser,
  correct,
  completed,
}

class SongTutorialPage extends StatefulWidget {
  final Song song;
  final VoidCallback? onBack;
  final bool isVisible;

  const SongTutorialPage({
    super.key,
    required this.song,
    this.onBack,
    this.isVisible = true,
  });

  @override
  State<SongTutorialPage> createState() => _SongTutorialPageState();
}

class _SongTutorialPageState extends State<SongTutorialPage> {
  late final engine.AudioEngine _audio;
  TutorialState _state = TutorialState.ready;
  int _currentNoteIndex = 0;
  bool _showingCorrect = false;
  bool _slowMode = false;
  bool _isConnected = false;

  StreamSubscription<BleReading>? _readingSub;
  StreamSubscription<AppBleStatus>? _bleStatusSub;

  // For tone visualization
  final Set<String> _activeTones = {};
  String? _leftTone;
  String? _rightTone;

  // Release debounce: prevent spurious tones during fast release motion
  DateTime? _leftReleaseTime;
  DateTime? _rightReleaseTime;
  double? _prevLeftCm;
  double? _prevRightCm;
  static const Duration _releaseDebounce = Duration(milliseconds: 150);
  static const double _releaseVelocityThreshold = 15.0; // cm per reading

  static const List<String> _leftRowOrder = [
    'C3',
    'D3',
    'E3',
    'F3',
    'G3',
    'A3',
    'H3'
  ];
  static const List<String> _rightRowOrder = [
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
    _audio = engine.createAudioEngine();
    // Use AudioService to ensure proper initialization
    AudioService.instance.ensureInitialized().then((_) {
      if (mounted) setState(() {});
    });
    _isConnected = BleController.I.status == AppBleStatus.connected;
    _listenToTones();
    _listenToBleStatus();
  }

  @override
  void dispose() {
    _readingSub?.cancel();
    _bleStatusSub?.cancel();
    // Don't dispose the singleton engine - it's shared across the app
    super.dispose();
  }

  @override
  void didUpdateWidget(SongTutorialPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    // If page becomes invisible, stop all audio and reset to ready state
    if (oldWidget.isVisible && !widget.isVisible) {
      _stopAllAudio();
    }
  }

  void _stopAllAudio() {
    // Stop any currently playing tones
    for (final tone in _activeTones) {
      _audio.onRelease(tone);
    }
    _activeTones.clear();

    // If we were playing, reset to ready state
    if (_state == TutorialState.playing ||
        _state == TutorialState.waitingForUser) {
      setState(() {
        _state = TutorialState.ready;
      });
    }
  }

  void _listenToBleStatus() {
    _bleStatusSub = BleController.I.statusStream.listen((status) {
      final wasConnected = _isConnected;
      _isConnected = status == AppBleStatus.connected;

      if (!wasConnected && _isConnected && _state == TutorialState.ready) {
        if (mounted) setState(() {});
      }

      if (!_isConnected &&
          _state != TutorialState.ready &&
          _state != TutorialState.completed) {
        if (mounted) {
          setState(() {
            _state = TutorialState.ready;
          });
        }
      }
    });
  }

  void _listenToTones() {
    String? prevLeftTone;
    String? prevRightTone;

    _readingSub = BleController.I.readings.listen((reading) {
      bool changed = false;
      final now = DateTime.now();

      if (reading.leftCm != null) {
        final leftCm = reading.leftCm!;
        final newLeftTone = _mapDistanceToTone(leftCm, isLeft: true);

        // Detect fast release motion (hand moving away quickly)
        final isReleasingLeft = _prevLeftCm != null &&
            leftCm - _prevLeftCm! > _releaseVelocityThreshold;

        // If releasing, start debounce timer
        if (isReleasingLeft || (prevLeftTone != null && newLeftTone == null)) {
          _leftReleaseTime = now;
        }

        // Check if we're in debounce period after a release
        final inLeftDebounce = _leftReleaseTime != null &&
            now.difference(_leftReleaseTime!) < _releaseDebounce;

        // Only process new tone if not in debounce period (or same/null tone)
        final shouldProcessLeft = newLeftTone == prevLeftTone ||
            newLeftTone == null ||
            !inLeftDebounce;

        if (shouldProcessLeft && newLeftTone != prevLeftTone) {
          if (prevLeftTone != null) {
            _activeTones.remove(prevLeftTone);
            if (widget.isVisible) {
              _audio.onRelease(prevLeftTone!);
            }
          }
          if (newLeftTone != null) {
            _activeTones.add(newLeftTone);
            if (widget.isVisible) {
              _audio.onPress(newLeftTone, volume: 1.0);
            }
            _leftReleaseTime = null; // Clear debounce on successful new tone

            if (_state == TutorialState.waitingForUser) {
              _onTonePressed(newLeftTone);
            }
          }
          _leftTone = newLeftTone;
          prevLeftTone = newLeftTone;
          changed = true;
        }
        _prevLeftCm = leftCm;
      }

      if (reading.rightCm != null) {
        final rightCm = reading.rightCm!;
        final newRightTone = _mapDistanceToTone(rightCm, isLeft: false);

        // Detect fast release motion (hand moving away quickly)
        final isReleasingRight = _prevRightCm != null &&
            rightCm - _prevRightCm! > _releaseVelocityThreshold;

        // If releasing, start debounce timer
        if (isReleasingRight ||
            (prevRightTone != null && newRightTone == null)) {
          _rightReleaseTime = now;
        }

        // Check if we're in debounce period after a release
        final inRightDebounce = _rightReleaseTime != null &&
            now.difference(_rightReleaseTime!) < _releaseDebounce;

        // Only process new tone if not in debounce period (or same/null tone)
        final shouldProcessRight = newRightTone == prevRightTone ||
            newRightTone == null ||
            !inRightDebounce;

        if (shouldProcessRight && newRightTone != prevRightTone) {
          if (prevRightTone != null) {
            _activeTones.remove(prevRightTone);
            if (widget.isVisible) {
              _audio.onRelease(prevRightTone!);
            }
          }
          if (newRightTone != null) {
            _activeTones.add(newRightTone);
            if (widget.isVisible) {
              _audio.onPress(newRightTone, volume: 1.0);
            }
            _rightReleaseTime = null; // Clear debounce on successful new tone

            if (_state == TutorialState.waitingForUser) {
              _onTonePressed(newRightTone);
            }
          }
          _rightTone = newRightTone;
          prevRightTone = newRightTone;
          changed = true;
        }
        _prevRightCm = rightCm;
      }

      if (changed && mounted) {
        setState(() {});
      }
    });
  }

  String? _mapDistanceToTone(double? cm, {required bool isLeft}) {
    if (cm == null) return null;
    // Use centralized ToneRangeService for distance-to-tone mapping
    return ToneRangeService.instance.mapDistanceToTone(cm, isLeft: isLeft);
  }

  void _startTutorial() {
    setState(() {
      _currentNoteIndex = 0;
      _state = TutorialState.playing;
    });
    _playCurrentNote();
  }

  Future<void> _playCurrentNote() async {
    // Don't play if page is not visible
    if (!widget.isVisible) {
      return;
    }

    if (_currentNoteIndex >= widget.song.notes.length) {
      _completeTutorial();
      return;
    }

    final note = widget.song.notes[_currentNoteIndex];
    setState(() {
      _state = TutorialState.playing;
    });

    AppHaptics.light();

    // Play the primary tone
    _audio.onPress(note.tone, volume: 1.0);

    // If it's a chord, play the second tone too
    if (note.isChord && note.secondTone != null) {
      _audio.onPress(note.secondTone!, volume: 1.0);
    }

    final duration = _slowMode ? (note.duration * 1.5).round() : note.duration;

    await Future.delayed(Duration(milliseconds: duration));

    // Release both tones
    _audio.onRelease(note.tone);
    if (note.isChord && note.secondTone != null) {
      _audio.onRelease(note.secondTone!);
    }

    if (mounted) {
      setState(() {
        _state = TutorialState.waitingForUser;
      });
    }
  }

  void _replayCurrentNote() {
    if (_state == TutorialState.waitingForUser) {
      _playCurrentNote();
    }
  }

  void _onTonePressed(String tone) {
    if (_currentNoteIndex >= widget.song.notes.length) return;
    if (_state != TutorialState.waitingForUser) return;

    final expectedNote = widget.song.notes[_currentNoteIndex];

    // For chords, check if both tones are currently active
    if (expectedNote.isChord && expectedNote.secondTone != null) {
      final hasFirstTone = _activeTones.contains(expectedNote.tone);
      final hasSecondTone = _activeTones.contains(expectedNote.secondTone);

      if (hasFirstTone && hasSecondTone) {
        _onCorrectNote();
      }
    } else {
      // For single notes, check if the pressed tone matches
      final isCorrect = tone == expectedNote.tone;
      if (isCorrect) {
        _onCorrectNote();
      }
    }
  }

  void _onCorrectNote() {
    AppHaptics.success();
    setState(() {
      _showingCorrect = true;
      _state = TutorialState.correct;
    });

    Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() {
          _showingCorrect = false;
          _currentNoteIndex++;
        });

        if (_currentNoteIndex < widget.song.notes.length) {
          _playCurrentNote();
        } else {
          _completeTutorial();
        }
      }
    });
  }

  void _completeTutorial() {
    setState(() {
      _state = TutorialState.completed;
    });
    AppHaptics.success();
  }

  void _restart() {
    setState(() {
      _currentNoteIndex = 0;
      _state = TutorialState.ready;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Back button
                Row(
                  children: [
                    IconButton(
                      onPressed: () {
                        if (widget.onBack != null) {
                          widget.onBack!();
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: l10n.tr('back'),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha:0.1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Header
                _buildHeader(),
                const SizedBox(height: 32),

                // Main content based on state
                if (_state == TutorialState.ready) ...[
                  _buildReadyView(l10n),
                ] else if (_state == TutorialState.completed) ...[
                  _buildCompletedView(l10n),
                ] else ...[
                  _buildActiveView(l10n),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.song.title,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'by ${widget.song.composer}',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Colors.white.withValues(alpha:0.6),
                fontStyle: FontStyle.italic,
              ),
        ),
      ],
    );
  }

  Widget _buildReadyView(LocalizationService l10n) {
    return Column(
      children: [
        // Mode indicator banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF9C27B0).withValues(alpha:0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF9C27B0).withValues(alpha:0.3),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.school_rounded,
                color: Color(0xFF9C27B0),
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                l10n.tr('learn_mode_label'),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: 1.0,
                  color: Colors.white.withValues(alpha:0.6),
                ),
              ),
              const SizedBox(width: 12),
              TextButton(
                onPressed: () {
                  if (widget.onBack != null) {
                    widget.onBack!();
                  } else {
                    Navigator.pop(context);
                  }
                },
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  l10n.tr('change_mode'),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha:0.7),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Song info card
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha:0.1),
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
                    color: const Color(0xFF9C27B0),
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    l10n.tr('how_it_works'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildInfoRow(
                Icons.headphones_rounded,
                l10n.tr('listen_note'),
              ),
              const SizedBox(height: 12),
              _buildInfoRow(
                Icons.music_note_rounded,
                l10n.tr('play_back'),
              ),
              const SizedBox(height: 12),
              _buildInfoRow(
                Icons.repeat_rounded,
                l10n.tr('master_song'),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF9C27B0).withValues(alpha:0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF9C27B0).withValues(alpha:0.3),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      color: const Color(0xFF9C27B0),
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.tr('app_plays_waits'),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha:0.9),
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Slow mode toggle
        Card(
          elevation: 0,
          color: Colors.white.withValues(alpha:0.05),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Colors.white.withValues(alpha:0.1),
              width: 1,
            ),
          ),
          child: InkWell(
            onTap: () {
              setState(() {
                _slowMode = !_slowMode;
              });
              AppHaptics.light();
            },
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.speed_rounded,
                    color: _slowMode
                        ? const Color(0xFF9C27B0)
                        : Colors.white.withValues(alpha:0.5),
                    size: 24,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.tr('slow_mode'),
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.tr('slow_mode_desc'),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha:0.6),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _slowMode,
                    onChanged: (value) {
                      setState(() {
                        _slowMode = value;
                      });
                      AppHaptics.light();
                    },
                    activeThumbColor: const Color(0xFF9C27B0),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),

        // Start button or connection warning
        if (_isConnected)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF9C27B0),
                  Color(0xFFBA68C8),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF9C27B0).withValues(alpha:0.4),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ElevatedButton(
              onPressed: _startTutorial,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                padding: const EdgeInsets.symmetric(vertical: 20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha:0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.school_rounded,
                      size: 24,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    l10n.tr('start_tutorial'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFFF9800).withValues(alpha:0.15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFFF9800).withValues(alpha:0.3),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.bluetooth_disabled_rounded,
                  color: const Color(0xFFFF9800),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    l10n.tr('connect_device_to_start'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha:0.9),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildInfoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(
          icon,
          size: 20,
          color: Colors.white.withValues(alpha:0.7),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha:0.8),
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActiveView(LocalizationService l10n) {
    final progress = (_currentNoteIndex / widget.song.notes.length) * 100;
    final currentNote = _currentNoteIndex < widget.song.notes.length
        ? widget.song.notes[_currentNoteIndex]
        : null;
    final nextNote = _currentNoteIndex + 1 < widget.song.notes.length
        ? widget.song.notes[_currentNoteIndex + 1]
        : null;

    return Column(
      children: [
        // Mode indicator header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF9C27B0).withValues(alpha:0.15),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFF9C27B0).withValues(alpha:0.3),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.school_rounded,
                color: Color(0xFF9C27B0),
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                l10n.tr('learn_mode_label'),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: 1.0,
                  color: Colors.white.withValues(alpha:0.6),
                ),
              ),
              const SizedBox(width: 12),
              TextButton(
                onPressed: () {
                  if (widget.onBack != null) {
                    widget.onBack!();
                  } else {
                    Navigator.pop(context);
                  }
                },
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  l10n.tr('change_mode'),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha:0.7),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Tone visualization
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha:0.1),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.tr('active_tones'),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Colors.white.withValues(alpha:0.6),
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 12),
              _buildToneVisualization(
                currentNote?.tone,
                currentNote?.secondTone,
                l10n,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Progress
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha:0.1),
              width: 1,
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.tr('progress'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  Text(
                    '${_currentNoteIndex + 1}/${widget.song.notes.length}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF9C27B0),
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress / 100,
                  minHeight: 8,
                  backgroundColor: Colors.white.withValues(alpha:0.1),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF9C27B0),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),

        // Current note display
        Container(
          padding: const EdgeInsets.all(40),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF9C27B0).withValues(alpha:0.2),
                const Color(0xFFBA68C8).withValues(alpha:0.2),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: const Color(0xFF9C27B0).withValues(alpha:0.3),
              width: 2,
            ),
          ),
          child: Column(
            children: [
              if (_state == TutorialState.playing)
                Column(
                  children: [
                    Icon(
                      Icons.headphones_rounded,
                      size: 48,
                      color: const Color(0xFF9C27B0),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Listen...',
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF9C27B0),
                              ),
                    ),
                  ],
                )
              else if (_state == TutorialState.waitingForUser)
                Column(
                  children: [
                    Icon(
                      Icons.touch_app_rounded,
                      size: 48,
                      color: const Color(0xFF4CAF50),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Your turn!',
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF4CAF50),
                              ),
                    ),
                  ],
                )
              else if (_state == TutorialState.correct && _showingCorrect)
                Column(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 48,
                      color: const Color(0xFF4CAF50),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Correct!',
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF4CAF50),
                              ),
                    ),
                  ],
                ),
              const SizedBox(height: 24),
              if (currentNote != null)
                Column(
                  children: [
                    if (currentNote.isChord) ...[
                      // Show both tones for a chord
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            currentNote.tone,
                            style: Theme.of(context)
                                .textTheme
                                .displayLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 2,
                                ),
                          ),
                          const SizedBox(width: 16),
                          Text(
                            '+',
                            style: Theme.of(context)
                                .textTheme
                                .displayMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha:0.6),
                                ),
                          ),
                          const SizedBox(width: 16),
                          Text(
                            currentNote.secondTone!,
                            style: Theme.of(context)
                                .textTheme
                                .displayLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 2,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF9800).withValues(alpha:0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFFFF9800).withValues(alpha:0.4),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.warning_rounded,
                              color: Color(0xFFFF9800),
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Play both notes together!',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha:0.9),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else
                      // Show single tone
                      Text(
                        currentNote.tone,
                        style:
                            Theme.of(context).textTheme.displayLarge?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 2,
                                ),
                      ),
                  ],
                ),
              if (nextNote != null) ...[
                const SizedBox(height: 20),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha:0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Next: ',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha:0.6),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (nextNote.isChord) ...[
                        Text(
                          nextNote.tone,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          ' + ',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha:0.6),
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          nextNote.secondTone!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ] else
                        Text(
                          nextNote.tone,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Replay button
        if (_state == TutorialState.waitingForUser) ...[
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _replayCurrentNote,
            icon: const Icon(Icons.replay_rounded),
            label: Text(LocalizationService.instance.tr('replay_note')),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF9C27B0),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              side: BorderSide(
                color: const Color(0xFF9C27B0).withValues(alpha:0.5),
                width: 2,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildToneVisualization(String? targetTone,
      [String? secondTargetTone, LocalizationService? l10n]) {
    // Combine target tones into a set for easier checking
    final targetTones = <String>{
      if (targetTone != null) targetTone,
      if (secondTargetTone != null) secondTargetTone,
    };

    final leftLabel = l10n?.tr('left_row') ?? 'Left';
    final rightLabel = l10n?.tr('right_row') ?? 'Right';

    return LayoutBuilder(
      builder: (context, constraints) {
        const int badgeWidth = 44;
        const int badgeHorizontalMargin = 8;
        final perBadge = badgeWidth + badgeHorizontalMargin;
        final leftCount = _leftRowOrder.length;
        final rightCount = _rightRowOrder.length;
        final leftWidth = leftCount * perBadge;
        final rightWidth = rightCount * perBadge;
        const int dividerTotal = 22;
        final requiredWidth = leftWidth + rightWidth + dividerTotal;
        final useSideBySide = constraints.maxWidth >= requiredWidth;

        if (useSideBySide) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: _ToneGridRow(
                  order: _leftRowOrder,
                  active: _leftTone,
                  label: leftLabel,
                  activeTones: _activeTones,
                  targetTones: targetTones,
                ),
              ),
              Container(
                width: 2,
                height: 100,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha:0.06),
                      Colors.white.withValues(alpha:0.18),
                      Colors.white.withValues(alpha:0.06),
                    ],
                  ),
                ),
              ),
              Flexible(
                child: _ToneGridRow(
                  order: _rightRowOrder,
                  active: _rightTone,
                  label: rightLabel,
                  activeTones: _activeTones,
                  targetTones: targetTones,
                ),
              ),
            ],
          );
        } else {
          return Column(
            children: [
              _ToneGridRow(
                order: _leftRowOrder,
                active: _leftTone,
                label: leftLabel,
                activeTones: _activeTones,
                targetTones: targetTones,
              ),
              const SizedBox(height: 14),
              _ToneGridRow(
                order: _rightRowOrder,
                active: _rightTone,
                label: rightLabel,
                activeTones: _activeTones,
                targetTones: targetTones,
              ),
            ],
          );
        }
      },
    );
  }

  Widget _buildCompletedView(LocalizationService l10n) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(40),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF9C27B0).withValues(alpha:0.2),
                const Color(0xFFBA68C8).withValues(alpha:0.2),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: const Color(0xFF9C27B0).withValues(alpha:0.4),
              width: 2,
            ),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.celebration_rounded,
                size: 80,
                color: Color(0xFF9C27B0),
              ),
              const SizedBox(height: 24),
              Text(
                l10n.tr('song_complete'),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF9C27B0),
                    ),
              ),
              const SizedBox(height: 16),
              Text(
                '${l10n.tr('great_job')} ${widget.song.title}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha:0.8),
                  fontSize: 16,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _restart,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: const BorderSide(
                          color: Color(0xFF9C27B0),
                          width: 2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Practice Again',
                        style: TextStyle(
                          color: Color(0xFF9C27B0),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        if (widget.onBack != null) {
                          widget.onBack!();
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF9C27B0),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ToneGridRow extends StatelessWidget {
  final List<String> order;
  final String? active;
  final String label;
  final Set<String> activeTones;
  final Set<String> targetTones;

  const _ToneGridRow({
    required this.order,
    required this.active,
    required this.label,
    required this.activeTones,
    required this.targetTones,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor =
        label == 'Left' ? const Color(0xFF4A90FF) : const Color(0xFF3A9FFF);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: Colors.white.withValues(alpha:0.5),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: order.map((t) {
              final isActive = t == active;
              final isPlaying = activeTones.contains(t);
              final isTarget = targetTones.contains(t);
              final isCorrectPlay = isTarget && isPlaying;

              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _CircleToneBadge(
                  tone: t,
                  active: isActive,
                  isPlaying: isPlaying,
                  isTarget: isTarget,
                  isCorrectPlay: isCorrectPlay,
                  accentColor: accentColor,
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class _CircleToneBadge extends StatelessWidget {
  final String tone;
  final bool active;
  final bool isPlaying;
  final bool isTarget;
  final bool isCorrectPlay;
  final Color accentColor;

  const _CircleToneBadge({
    required this.tone,
    required this.active,
    required this.isPlaying,
    required this.isTarget,
    required this.isCorrectPlay,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color border;

    if (isCorrectPlay) {
      bg = const Color(0xFF4CAF50);
      border = const Color(0xFF4CAF50);
    } else if (isTarget) {
      bg = const Color(0xFF4CAF50).withValues(alpha:0.20);
      border = const Color(0xFF4CAF50);
    } else if (isPlaying) {
      bg = accentColor.withValues(alpha:0.20);
      border = accentColor;
    } else if (active) {
      bg = Colors.white.withValues(alpha:0.10);
      border = Colors.white.withValues(alpha:0.35);
    } else {
      bg = Colors.white.withValues(alpha:0.04);
      border = Colors.white.withValues(alpha:0.10);
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: 44,
      height: 64,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: isCorrectPlay
            ? const Color(0xFF4CAF50)
            : (isPlaying || isTarget
                ? (isTarget ? const Color(0xFF4CAF50) : accentColor)
                    .withValues(alpha:0.12)
                : (active ? accentColor.withValues(alpha:0.1) : bg)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isCorrectPlay || isTarget
              ? const Color(0xFF4CAF50)
              : (active ? accentColor : border),
          width: (isPlaying || isTarget || isCorrectPlay) ? 2.0 : 1.0,
        ),
        boxShadow: isCorrectPlay
            ? [
                BoxShadow(
                  color: const Color(0xFF4CAF50).withValues(alpha:0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                )
              ]
            : null,
      ),
      child: Center(
        child: Text(
          tone.toUpperCase(),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 13,
            letterSpacing: 0.6,
          ),
        ),
      ),
    );
  }
}
