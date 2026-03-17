// lib/widgets/tone_player_widget.dart
import 'dart:async';
import 'package:flutter/material.dart';
import '../ble/ble_controller.dart';
import '../widgets/waveform_display.dart';
import '../services/recording_service.dart';
import '../services/audio_service.dart';
import '../services/tone_range_service.dart';
import '../services/localization_service.dart';
import '../services/sound_preset_service.dart';
import '../models/sound_preset.dart';
import '../models/recording.dart';
import '../instruments/unified_audio_engine.dart' as audio_engine;

/// A fully reusable widget that displays tone grid and handles audio playback
/// Can be used on any page - control, games, learning exercises
class TonePlayerWidget extends StatefulWidget {
  final bool isVisible;
  final double leftVolume;
  final double rightVolume;
  final bool leftMuted;
  final bool rightMuted;
  final bool showLabels;
  final bool showWaveform;
  final bool
      showLiveDistances; // Show animated vertical lines indicating distances
  final String? targetTone; // For learning mode - tone to find
  final bool hideTargetTone; // Hide the target tone display in learning
  final String? currentPlayedTone; // Currently played tone for direction hints
  final ValueChanged<String>?
      onToneMatched; // Callback when correct tone is played
  final ValueChanged<String>?
      onTonePlayed; // Callback when any tone is played (for range/±1 games)
  final VoidCallback? onWrongTone; // Callback when wrong tone is played
  final ValueChanged<String>?
      onToneReleased; // Callback when any tone is released
  final String
      instrumentMode; // 'Piano' or 'Simple' (used when both sides are same)
  final String? leftInstrumentMode; // Left side instrument mode
  final String? rightInstrumentMode; // Right side instrument mode
  final bool
      enhancedMode; // Enhanced mode for control page - bigger and better visuals

  // Custom audio callbacks - when provided, internal audio is disabled
  final ValueChanged<String>?
      customOnTonePlay; // Custom callback for playing a tone
  final ValueChanged<String>?
      customOnToneStop; // Custom callback for stopping a tone
  final bool
      useCustomAudio; // When true, uses customOnTonePlay/Stop instead of internal audio

  // Display and audio options for exercises
  final bool showFrequencies; // Show frequency (Hz) under tone name
  final bool
      simpleFrequencyMode; // Use pure sine waves only (no piano/instrument sounds)
  final bool
      beatExerciseMode; // Use beat exercise frequencies (436-444 Hz) instead of standard tones

  const TonePlayerWidget({
    super.key,
    this.isVisible = true,
    this.leftVolume = 1.0,
    this.rightVolume = 1.0,
    this.leftMuted = false,
    this.rightMuted = false,
    this.showLabels = true,
    this.showWaveform = false,
    this.showLiveDistances = false,
    this.targetTone,
    this.hideTargetTone = false,
    this.currentPlayedTone,
    this.onToneMatched,
    this.onTonePlayed,
    this.onWrongTone,
    this.onToneReleased,
    this.instrumentMode = 'Piano',
    this.leftInstrumentMode,
    this.rightInstrumentMode,
    this.enhancedMode = false,
    this.customOnTonePlay,
    this.customOnToneStop,
    this.useCustomAudio = false,
    this.showFrequencies = false,
    this.simpleFrequencyMode = false,
    this.beatExerciseMode = false,
  });

  @override
  State<TonePlayerWidget> createState() => _TonePlayerWidgetState();
}

class _TonePlayerWidgetState extends State<TonePlayerWidget> {
  StreamSubscription<AppBleStatus>? _statusSub;
  StreamSubscription<BleReading>? _readingSub;

  double? _leftCm;
  double? _rightCm;
  String? _leftTone;
  String? _rightTone;
  String? _prevLeftTone;
  String? _prevRightTone;

  // ============================================================
  // PRECISION + REAL-TIME TONE DETECTION
  // Supports: real-time play, titi patterns, clean release
  // ============================================================

  // Position history for velocity analysis
  final List<double> _leftHistory = [];
  final List<double> _rightHistory = [];
  static const int _historySize = 4;

  // Track last played tone (for titi - same tone repeat)
  String? _lastLeftTonePlayed;
  String? _lastRightTonePlayed;

  // Release state tracking
  bool _leftIsReleasing = false;
  bool _rightIsReleasing = false;
  int _leftReleaseReadings = 0; // Count readings since release started
  int _rightReleaseReadings = 0;

  // For fast approach filtering
  String? _leftConfirmedTone;
  String? _rightConfirmedTone;
  int _leftStableCount = 0;
  int _rightStableCount = 0;

  // Null reading counters: if a side has no data for several consecutive readings
  // while a tone is playing, stop it (sensor lost the hand)
  int _leftNullReadings = 0;
  int _rightNullReadings = 0;
  static const int _nullReadingsToStop = 3;

  // Thresholds - tuned for REAL-TIME + PRECISION
  static const double _slowMovement = 1.5; // cm/reading - play immediately
  static const double _releaseVelocity = 4.0; // cm/reading - detect release
  static const double _fastApproachVelocity =
      3.5; // cm/reading - need confirmation
  static const int _releaseBlockReadings =
      3; // Block other tones for N readings after release

  dynamic _leftAudio; // Audio engine for left side
  dynamic _rightAudio; // Audio engine for right side
  final Set<String> _activeTones = {};
  final Set<String> _releasedTones = {};

  // Tone row order for UI display (static, not affected by width configuration)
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
    _initAudioEngine();
    _setupBleListeners();
  }

  void _initAudioEngine() {
    // Use unified audio engine that supports both Piano and Simple modes simultaneously
    // The flutter_pcm_sound package can only have one active instance at a time
    // The unified engine handles both modes through a single PCM instance
    _leftAudio = audio_engine.createAudioEngine();
    _rightAudio = audio_engine.createAudioEngine(); // Same singleton instance

    // Ensure audio is initialized via the global AudioService
    // This guarantees the singleton is ready before we try to play tones
    AudioService.instance.ensureInitialized().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _setupBleListeners() {
    _readingSub = BleController.I.readings.listen((r) {
      // If widget is not visible, stop any playing tones and don't process new readings
      if (!widget.isVisible) {
        if (_prevLeftTone != null ||
            _prevRightTone != null ||
            _activeTones.isNotEmpty) {
          _stopAllTones();
        }
        return;
      }

      bool changed = false;

      if (r.leftCm != null) {
        _leftNullReadings = 0;
        _leftCm = r.leftCm;
        _processHandMovement(cm: _leftCm!, isLeft: true);
        changed = true;
      } else if (_prevLeftTone != null) {
        _leftNullReadings++;
        if (_leftNullReadings >= _nullReadingsToStop) {
          _leftNullReadings = 0;
          _onUpOrCancel(_prevLeftTone!);
          _prevLeftTone = null;
          _leftTone = null;
          _leftHistory.clear();
          _leftIsReleasing = false;
          _leftStableCount = 0;
          _leftConfirmedTone = null;
          changed = true;
        }
      }

      if (r.rightCm != null) {
        _rightNullReadings = 0;
        _rightCm = r.rightCm;
        _processHandMovement(cm: _rightCm!, isLeft: false);
        changed = true;
      } else if (_prevRightTone != null) {
        _rightNullReadings++;
        if (_rightNullReadings >= _nullReadingsToStop) {
          _rightNullReadings = 0;
          _onUpOrCancel(_prevRightTone!);
          _prevRightTone = null;
          _rightTone = null;
          _rightHistory.clear();
          _rightIsReleasing = false;
          _rightStableCount = 0;
          _rightConfirmedTone = null;
          changed = true;
        }
      }

      if (changed && mounted) setState(() {});
    });

    _statusSub = BleController.I.statusStream.listen((s) {
      if (s != AppBleStatus.connected) {
        _resetAllState();
        if (mounted) setState(() {});
      }
    });
  }

  /// PRECISION + REAL-TIME tone detection with titi support
  void _processHandMovement({required double cm, required bool isLeft}) {
    // Safety check - don't process if not visible
    if (!widget.isVisible) {
      return;
    }

    final history = isLeft ? _leftHistory : _rightHistory;
    final newTone = _mapDistanceToTone(cm, isLeft: isLeft);

    // Add to history
    history.add(cm);
    if (history.length > _historySize) {
      history.removeAt(0);
    }

    // Calculate velocity (positive = away, negative = approaching)
    final velocity = _calculateVelocity(history);
    final absVelocity = velocity.abs();
    final isReleasingFast = velocity > _releaseVelocity;
    final isApproachingFast = velocity < -_fastApproachVelocity;
    final isMovingSlow = absVelocity < _slowMovement;

    if (isLeft) {
      _handleLeftTone(
          newTone, velocity, isReleasingFast, isApproachingFast, isMovingSlow);
    } else {
      _handleRightTone(
          newTone, velocity, isReleasingFast, isApproachingFast, isMovingSlow);
    }
  }

  void _handleLeftTone(String? newTone, double velocity, bool isReleasingFast,
      bool isApproachingFast, bool isMovingSlow) {
    // === RELEASE: Fast outward motion - stop tone, start release mode ===
    if (isReleasingFast && _prevLeftTone != null) {
      _lastLeftTonePlayed = _prevLeftTone; // Remember for titi
      _leftIsReleasing = true;
      _leftReleaseReadings = 0;
      _leftStableCount = 0;
      _leftConfirmedTone = null;
      // Directly stop the audio (belt and suspenders approach)
      if (widget.beatExerciseMode) {
        _leftAudio?.stopKeyedCustomHarmonic(_prevLeftTone!);
        _rightAudio?.stopKeyedCustomHarmonic(_prevLeftTone!);
      }
      _onUpOrCancel(_prevLeftTone!);
      _prevLeftTone = null;
      _leftTone = null;
      return;
    }

    // === RELEASE MODE ===
    if (_leftIsReleasing) {
      _leftReleaseReadings++;

      // TITI: Allow same tone to retrigger immediately (quick tap pattern)
      if (newTone != null && newTone == _lastLeftTonePlayed && velocity < 0) {
        // Coming back to same tone - play it (titi support)
        _leftIsReleasing = false;
        _playLeftToneNow(newTone);
        return;
      }

      // Exit release mode after brief period OR when truly slow on a NEW tone
      if (_leftReleaseReadings > _releaseBlockReadings &&
          isMovingSlow &&
          newTone != null) {
        _leftIsReleasing = false;
        _playLeftToneNow(newTone);
        return;
      }

      // Still in release mode - don't play other tones
      _leftTone = null;
      return;
    }

    // === OUT OF RANGE: Stop immediately ===
    if (newTone == null) {
      if (_prevLeftTone != null) {
        _lastLeftTonePlayed = _prevLeftTone;
        if (widget.beatExerciseMode) {
          _leftAudio?.stopKeyedCustomHarmonic(_prevLeftTone!);
          _rightAudio?.stopKeyedCustomHarmonic(_prevLeftTone!);
        }
        _onUpOrCancel(_prevLeftTone!);
        _prevLeftTone = null;
      }
      // Nuclear stop only when the OTHER side is also truly idle (using _prev which
      // tracks actively-playing tones, not _rightTone which can be null during release)
      if (widget.beatExerciseMode && _prevRightTone == null) {
        _leftAudio?.stopAllAudio();
      }
      _leftTone = null;
      _leftStableCount = 0;
      _leftConfirmedTone = null;
      return;
    }

    // === SAME TONE: Already playing ===
    if (newTone == _prevLeftTone) {
      _leftTone = newTone;
      _leftConfirmedTone = newTone;
      _leftStableCount = 2;
      return;
    }

    // === NEW TONE ===

    // SLOW MOVEMENT: Play immediately
    if (isMovingSlow) {
      _playLeftToneNow(newTone);
      return;
    }

    // FAST APPROACH: Need 2 readings confirmation
    if (isApproachingFast) {
      if (newTone == _leftConfirmedTone) {
        _leftStableCount++;
        if (_leftStableCount >= 2) {
          _playLeftToneNow(newTone);
        }
      } else {
        _leftConfirmedTone = newTone;
        _leftStableCount = 1;
      }
      _leftTone = _prevLeftTone;
      return;
    }

    // MODERATE SPEED: Play immediately
    _playLeftToneNow(newTone);
  }

  void _handleRightTone(String? newTone, double velocity, bool isReleasingFast,
      bool isApproachingFast, bool isMovingSlow) {
    // === RELEASE ===
    if (isReleasingFast && _prevRightTone != null) {
      _lastRightTonePlayed = _prevRightTone;
      _rightIsReleasing = true;
      _rightReleaseReadings = 0;
      _rightStableCount = 0;
      _rightConfirmedTone = null;
      // Directly stop the audio (belt and suspenders approach)
      if (widget.beatExerciseMode) {
        _leftAudio?.stopKeyedCustomHarmonic(_prevRightTone!);
        _rightAudio?.stopKeyedCustomHarmonic(_prevRightTone!);
      }
      _onUpOrCancel(_prevRightTone!);
      _prevRightTone = null;
      _rightTone = null;
      return;
    }

    // === RELEASE MODE ===
    if (_rightIsReleasing) {
      _rightReleaseReadings++;

      // TITI: Same tone retrigger
      if (newTone != null && newTone == _lastRightTonePlayed && velocity < 0) {
        _rightIsReleasing = false;
        _playRightToneNow(newTone);
        return;
      }

      // Exit after brief period when slow on new tone
      if (_rightReleaseReadings > _releaseBlockReadings &&
          isMovingSlow &&
          newTone != null) {
        _rightIsReleasing = false;
        _playRightToneNow(newTone);
        return;
      }

      _rightTone = null;
      return;
    }

    // === OUT OF RANGE ===
    if (newTone == null) {
      if (_prevRightTone != null) {
        _lastRightTonePlayed = _prevRightTone;
        if (widget.beatExerciseMode) {
          _leftAudio?.stopKeyedCustomHarmonic(_prevRightTone!);
          _rightAudio?.stopKeyedCustomHarmonic(_prevRightTone!);
        }
        _onUpOrCancel(_prevRightTone!);
        _prevRightTone = null;
      }
      // Nuclear stop only when the OTHER side is also truly idle
      if (widget.beatExerciseMode && _prevLeftTone == null) {
        _rightAudio?.stopAllAudio();
      }
      _rightTone = null;
      _rightStableCount = 0;
      _rightConfirmedTone = null;
      return;
    }

    // === SAME TONE ===
    if (newTone == _prevRightTone) {
      _rightTone = newTone;
      _rightConfirmedTone = newTone;
      _rightStableCount = 2;
      return;
    }

    // === NEW TONE ===

    // SLOW: Play immediately
    if (isMovingSlow) {
      _playRightToneNow(newTone);
      return;
    }

    // FAST APPROACH: Need confirmation
    if (isApproachingFast) {
      if (newTone == _rightConfirmedTone) {
        _rightStableCount++;
        if (_rightStableCount >= 2) {
          _playRightToneNow(newTone);
        }
      } else {
        _rightConfirmedTone = newTone;
        _rightStableCount = 1;
      }
      _rightTone = _prevRightTone;
      return;
    }

    // MODERATE: Play immediately
    _playRightToneNow(newTone);
  }

  /// Play left tone immediately
  void _playLeftToneNow(String tone) {
    if (_prevLeftTone != null && _prevLeftTone != tone) {
      // Directly stop the previous tone first (belt and suspenders)
      if (widget.beatExerciseMode) {
        _leftAudio?.stopKeyedCustomHarmonic(_prevLeftTone!);
        _rightAudio?.stopKeyedCustomHarmonic(_prevLeftTone!);
      }
      _onUpOrCancel(_prevLeftTone!);
    }
    _onDown(tone);
    _prevLeftTone = tone;
    _leftTone = tone;
    _leftConfirmedTone = tone;
    _leftStableCount = 2;
    _lastLeftTonePlayed = tone;
  }

  /// Play right tone immediately
  void _playRightToneNow(String tone) {
    if (_prevRightTone != null && _prevRightTone != tone) {
      // Directly stop the previous tone first (belt and suspenders)
      if (widget.beatExerciseMode) {
        _leftAudio?.stopKeyedCustomHarmonic(_prevRightTone!);
        _rightAudio?.stopKeyedCustomHarmonic(_prevRightTone!);
      }
      _onUpOrCancel(_prevRightTone!);
    }
    _onDown(tone);
    _prevRightTone = tone;
    _rightTone = tone;
    _rightConfirmedTone = tone;
    _rightStableCount = 2;
    _lastRightTonePlayed = tone;
  }

  /// Calculate velocity from position history
  double _calculateVelocity(List<double> history) {
    if (history.length < 2) return 0.0;
    // Average velocity over recent readings
    double total = 0.0;
    for (int i = 1; i < history.length; i++) {
      total += history[i] - history[i - 1];
    }
    return total / (history.length - 1);
  }

  /// Reset all state (called on disconnect)
  void _resetAllState() {
    _leftHistory.clear();
    _rightHistory.clear();
    _leftIsReleasing = false;
    _rightIsReleasing = false;
    _leftReleaseReadings = 0;
    _rightReleaseReadings = 0;
    _leftStableCount = 0;
    _rightStableCount = 0;
    _leftConfirmedTone = null;
    _rightConfirmedTone = null;
    _lastLeftTonePlayed = null;
    _lastRightTonePlayed = null;
    _leftNullReadings = 0;
    _rightNullReadings = 0;

    if (_prevLeftTone != null) {
      _onUpOrCancel(_prevLeftTone!);
      _prevLeftTone = null;
    }
    if (_prevRightTone != null) {
      _onUpOrCancel(_prevRightTone!);
      _prevRightTone = null;
    }

    _activeTones.clear();
    _releasedTones.clear();

    // Nuclear stop to catch any orphaned oscillators from tracking desync
    _leftAudio?.stopAllAudio();
    _rightAudio?.stopAllAudio();

    _leftCm = null;
    _rightCm = null;
    _leftTone = null;
    _rightTone = null;
  }

  @override
  void didUpdateWidget(TonePlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Check if instrument modes changed
    final oldLeftMode =
        oldWidget.leftInstrumentMode ?? oldWidget.instrumentMode;
    final newLeftMode = widget.leftInstrumentMode ?? widget.instrumentMode;
    final oldRightMode =
        oldWidget.rightInstrumentMode ?? oldWidget.instrumentMode;
    final newRightMode = widget.rightInstrumentMode ?? widget.instrumentMode;

    final leftModeChanged = oldLeftMode != newLeftMode;
    final rightModeChanged = oldRightMode != newRightMode;

    // Check if beat exercise mode changed
    final beatModeChanged =
        oldWidget.beatExerciseMode != widget.beatExerciseMode;

    if (leftModeChanged || rightModeChanged || beatModeChanged) {
      // Stop all tones when mode changes
      _stopAllTones();

      // On mobile, instrument mode changes don't affect the engine
      // We always use Piano engine for stability (avoids PCM conflicts)
      // Just ensure the singleton is clean
      if (mounted) setState(() {});
    }

    // Stop all tones when widget becomes invisible
    if (oldWidget.isVisible && !widget.isVisible) {
      _stopAllTones();
    }

    // Also stop when becoming visible again to ensure clean state
    if (!oldWidget.isVisible && widget.isVisible) {
      _stopAllTones();
    }
  }

  void _stopAllTones() {
    // Reset all tracking state
    _leftStableCount = 0;
    _rightStableCount = 0;
    _leftConfirmedTone = null;
    _rightConfirmedTone = null;
    _leftHistory.clear();
    _rightHistory.clear();
    _leftIsReleasing = false;
    _rightIsReleasing = false;
    _leftReleaseReadings = 0;
    _rightReleaseReadings = 0;
    _lastLeftTonePlayed = null;
    _lastRightTonePlayed = null;
    _leftNullReadings = 0;
    _rightNullReadings = 0;

    // Stop all active tones through normal release mechanism
    for (final t in List.from(_activeTones)) {
      _releaseTone(t);
    }
    _activeTones.clear();
    _releasedTones.clear();
    if (_prevLeftTone != null) {
      _releaseTone(_prevLeftTone!);
      _prevLeftTone = null;
    }
    if (_prevRightTone != null) {
      _releaseTone(_prevRightTone!);
      _prevRightTone = null;
    }
    _leftTone = null;
    _rightTone = null;

    // Catch any orphaned keyed harmonics that individual _releaseTone calls might have missed
    _leftAudio?.stopAllKeyedCustomHarmonics();
    _rightAudio?.stopAllKeyedCustomHarmonics();

    // Final nuclear stop - ensures absolutely nothing keeps playing
    _leftAudio?.stopAllAudio();
    _rightAudio?.stopAllAudio();
  }

  // Helper to release a tone using the appropriate engine
  void _releaseTone(String tone) {
    // Always try to stop keyed custom harmonic on BOTH engines (they're the same singleton)
    // This ensures the tone stops regardless of any tracking issues
    _leftAudio?.stopKeyedCustomHarmonic(tone);
    _rightAudio?.stopKeyedCustomHarmonic(tone);

    // Also try standard release (for non-beat-exercise modes)
    if (!widget.beatExerciseMode) {
      final isLeft = _isLeftTone(tone);
      if (isLeft) {
        _leftAudio?.onRelease(tone);
      } else {
        _rightAudio?.onRelease(tone);
      }
    }
  }

  // Check if a tone is from the left side
  bool _isLeftTone(String tone) {
    return _leftRowOrder.contains(tone);
  }

  String? _mapDistanceToTone(double cm, {required bool isLeft}) {
    // Use the centralized ToneRangeService for distance-to-tone mapping
    // This ensures user's custom tone width settings are applied consistently
    return ToneRangeService.instance.mapDistanceToTone(cm, isLeft: isLeft);
  }

  // Beat exercise frequencies (436-444 Hz range for beat demonstration)
  // Left side: 444, 442, 441, 440, 439, 438, 436 (reversed - high to low)
  // Right side: 436, 438, 439, 440, 441, 442, 444 (normal - low to high)
  static const List<double> _beatFrequenciesLeft = [
    444,
    442,
    441,
    440,
    439,
    438,
    436
  ];
  static const List<double> _beatFrequenciesRight = [
    436,
    438,
    439,
    440,
    441,
    442,
    444
  ];

  double _getToneFrequency(String tone) {
    // If beat exercise mode, map tone to beat exercise frequency
    // Use side-specific frequencies for symmetric display
    if (widget.beatExerciseMode) {
      // Check which side this tone belongs to
      final isLeft = _leftRowOrder.contains(tone);
      int index =
          isLeft ? _leftRowOrder.indexOf(tone) : _rightRowOrder.indexOf(tone);

      if (index >= 0 && index < _beatFrequenciesRight.length) {
        // Left side uses reversed frequencies (444 to 436)
        // Right side uses normal frequencies (436 to 444)
        return isLeft
            ? _beatFrequenciesLeft[index]
            : _beatFrequenciesRight[index];
      }
    }

    // Standard piano frequencies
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
    return frequencies[tone] ?? 440.0;
  }

  /// Get a custom preset by ID, returns null if not a custom preset
  SoundPreset? _getCustomPreset(String instrumentMode) {
    // Check if this is a custom preset ID (not built-in instruments)
    if (instrumentMode == 'Piano' ||
        instrumentMode == 'Flute' ||
        instrumentMode == 'Simple') {
      return null;
    }

    // Extract preset ID from 'preset:{id}' format
    String presetId = instrumentMode;
    if (instrumentMode.startsWith('preset:')) {
      presetId = instrumentMode.substring(7);
    }

    return SoundPresetService.instance.getPreset(presetId);
  }

  /// Convert a SoundPreset to EmbeddedPresetData for recording
  EmbeddedPresetData? _createEmbeddedPresetData(SoundPreset? preset) {
    if (preset == null) return null;
    return EmbeddedPresetData(
      harmonicLevels: List.from(preset.harmonicLevels),
      beating: preset.effects.beating,
      inharmonicity: preset.effects.inharmonicity,
      attackSweep: preset.effects.attackSweep,
      breathNoise: preset.effects.breathNoise,
      inharmonicityB: preset.effects.inharmonicityB,
      beatingOffset: preset.effects.beatingOffset,
      attackSweepStart: preset.effects.attackSweepStart,
      attackSweepEnd: preset.effects.attackSweepEnd,
      attackSweepMs: preset.effects.attackSweepMs,
      breathNoiseLevel: preset.effects.breathNoiseLevel,
    );
  }

  Future<void> _onDown(String tone) async {
    // Don't play audio if widget is not visible
    if (!widget.isVisible) {
      return;
    }

    // If tone is already tracked as active, handle appropriately:
    // In beat exercise mode, force-stop and replay to recover from tracking desync.
    // In other modes, skip to avoid double-play.
    if (_activeTones.contains(tone)) {
      if (widget.beatExerciseMode) {
        _leftAudio?.stopKeyedCustomHarmonic(tone);
        _rightAudio?.stopKeyedCustomHarmonic(tone);
        _activeTones.remove(tone);
      } else {
        return;
      }
    }

    final isLeftTone = _leftRowOrder.contains(tone);
    final isRightTone = _rightRowOrder.contains(tone);

    if ((isLeftTone && widget.leftMuted) ||
        (isRightTone && widget.rightMuted)) {
      return;
    }

    _activeTones.add(tone);
    _releasedTones.remove(tone);

    // Use custom audio callback if provided
    if (widget.useCustomAudio && widget.customOnTonePlay != null) {
      widget.customOnTonePlay!(tone);
    } else {
      // Use internal audio engine
      final volume = isLeftTone
          ? widget.leftVolume
          : (isRightTone ? widget.rightVolume : 1.0);

      // Determine which mode to use for this tone
      final leftMode = widget.leftInstrumentMode ?? widget.instrumentMode;
      final rightMode = widget.rightInstrumentMode ?? widget.instrumentMode;
      final currentMode = isLeftTone ? leftMode : rightMode;

      // Check if this is a custom preset
      final preset = _getCustomPreset(currentMode);

      if (preset != null) {
        // Play using custom preset harmonics
        final frequency = _getToneFrequency(tone);
        final effects = audio_engine.AudioEffectOptions(
          beating: preset.effects.beating,
          inharmonicity: preset.effects.inharmonicity,
          attackSweep: preset.effects.attackSweep,
          breathNoise: preset.effects.breathNoise,
          inharmonicityB: preset.effects.inharmonicityB,
          beatingOffset: preset.effects.beatingOffset,
          attackSweepStart: preset.effects.attackSweepStart,
          attackSweepEnd: preset.effects.attackSweepEnd,
          attackSweepMs: preset.effects.attackSweepMs,
          breathNoiseLevel: preset.effects.breathNoiseLevel,
        );

        if (isLeftTone) {
          await _leftAudio?.playCustomHarmonicsWithEffects(
            frequency,
            preset.harmonicLevels,
            effects: effects,
            volume: volume,
            durationMs: 0, // Sustained until release
            sustained: true,
          );
        } else {
          await _rightAudio?.playCustomHarmonicsWithEffects(
            frequency,
            preset.harmonicLevels,
            effects: effects,
            volume: volume,
            durationMs: 0,
            sustained: true,
          );
        }
      } else if (widget.beatExerciseMode) {
        // Beat exercise mode: play the exact beat frequency as a pure sine wave
        // Uses keyed custom harmonics so both left and right can play simultaneously
        // This ensures we play 436-444 Hz frequencies, not standard piano frequencies
        final frequency = _getToneFrequency(tone);
        // Pure sine wave: only fundamental harmonic at full level
        final pureHarmonics = [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0];

        // Use the tone name as the key so each tone can play independently
        if (isLeftTone) {
          await _leftAudio?.playKeyedCustomHarmonic(
            tone, // Use tone name as key
            frequency,
            pureHarmonics,
            volume: volume,
          );
        } else {
          await _rightAudio?.playKeyedCustomHarmonic(
            tone, // Use tone name as key
            frequency,
            pureHarmonics,
            volume: volume,
          );
        }
      } else {
        // Standard built-in instrument mode
        // If simpleFrequencyMode is enabled, always use simple sine waves
        final useSimpleMode =
            widget.simpleFrequencyMode || currentMode == 'Simple';
        final useFluteMode =
            !widget.simpleFrequencyMode && currentMode == 'Flute';

        // Play on the unified audio engine with the appropriate mode
        // The audio engine will handle waking up the AudioContext if needed
        if (isLeftTone) {
          await _leftAudio?.onPress(tone,
              volume: volume,
              useSimpleMode: useSimpleMode,
              useFluteMode: useFluteMode);
        } else {
          await _rightAudio?.onPress(tone,
              volume: volume,
              useSimpleMode: useSimpleMode,
              useFluteMode: useFluteMode);
        }
      }

      // Determine which instrument to record (use preset name if custom)
      final instrument = preset != null
          ? 'preset:${preset.id}:${preset.name}'
          : (isLeftTone
              ? leftMode
              : (isRightTone ? rightMode : widget.instrumentMode));

      // Create embedded preset data for custom presets (so recording can play even if preset is deleted)
      final embeddedPresetData = _createEmbeddedPresetData(preset);

      // Record tone press for recordings
      RecordingService.instance.recordTonePress(
        tone,
        leftCm: _leftCm,
        rightCm: _rightCm,
        volume: volume,
        instrument: instrument,
        presetData: embeddedPresetData,
      );
    }

    // Notify when any tone is played (for games that check range/±1)
    widget.onTonePlayed?.call(tone);

    // Check if this matches the target tone
    if (widget.targetTone != null && tone == widget.targetTone) {
      widget.onToneMatched?.call(tone);
    } else if (widget.targetTone != null && tone != widget.targetTone) {
      // Wrong tone played
      widget.onWrongTone?.call();
    }
  }

  void _onUpOrCancel(String tone) {
    // In beat exercise mode, ALWAYS try to stop the keyed harmonic on BOTH engines
    // Since they're the same singleton, this ensures the tone stops regardless of which side played it
    if (widget.beatExerciseMode) {
      _leftAudio?.stopKeyedCustomHarmonic(tone);
      _rightAudio?.stopKeyedCustomHarmonic(tone);
    }

    if (!_activeTones.contains(tone)) return;

    final isLeftTone = _leftRowOrder.contains(tone);
    final isRightTone = _rightRowOrder.contains(tone);

    // Determine which mode to use for this tone to check if it's a custom preset
    final leftMode = widget.leftInstrumentMode ?? widget.instrumentMode;
    final rightMode = widget.rightInstrumentMode ?? widget.instrumentMode;
    final currentMode = isLeftTone ? leftMode : rightMode;
    final preset = _getCustomPreset(currentMode);

    // Use custom audio callback if provided
    if (widget.useCustomAudio && widget.customOnToneStop != null) {
      widget.customOnToneStop!(tone);
    } else if (preset != null) {
      // Stop custom preset harmonics playback
      if (isLeftTone) {
        _leftAudio?.stopCustomHarmonics();
      } else {
        _rightAudio?.stopCustomHarmonics();
      }
    } else if (!widget.beatExerciseMode) {
      // Standard mode (beat exercise already handled above)
      _releaseTone(tone);
    }

    _activeTones.remove(tone);
    _releasedTones.add(tone);

    final volume = isLeftTone
        ? widget.leftVolume
        : (isRightTone ? widget.rightVolume : 1.0);

    // Determine which instrument to record (use preset name if custom)
    final instrument = preset != null
        ? 'preset:${preset.id}:${preset.name}'
        : (isLeftTone
            ? leftMode
            : (isRightTone ? rightMode : widget.instrumentMode));

    // Create embedded preset data for custom presets
    final embeddedPresetData = _createEmbeddedPresetData(preset);

    // Record tone release for recordings
    RecordingService.instance.recordToneRelease(
      tone,
      volume: volume,
      instrument: instrument,
      presetData: embeddedPresetData,
    );

    // Notify callback if tone released
    widget.onToneReleased?.call(tone);

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _releasedTones.remove(tone);
        });
      }
    });
  }

  @override
  void dispose() {
    // Cancel subscriptions first to prevent any new tone events
    _statusSub?.cancel();
    _readingSub?.cancel();
    // Stop all tones
    _stopAllTones();
    // Dispose audio engines
    _leftAudio?.dispose();
    _rightAudio?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enhanced = widget.enhancedMode;

    // Add vertical padding around the tone visualizer in enhanced mode
    final topPadding = enhanced ? 24.0 : 0.0;
    final bottomPadding = enhanced ? 16.0 : 0.0;

    return Padding(
      padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // Enhanced mode uses larger badges - calculate based on showFrequencies
              final int badgeWidth = widget.showFrequencies
                  ? (enhanced ? 72 : 64)
                  : (enhanced ? 64 : 56);
              final int badgeHorizontalMargin = enhanced ? 10 : 8;
              final perBadge = badgeWidth + badgeHorizontalMargin;
              final leftCount = _leftRowOrder.length;
              final rightCount = _rightRowOrder.length;
              final leftWidth = leftCount * perBadge;
              final rightWidth = rightCount * perBadge;
              final int dividerTotal = enhanced ? (3 + 32) : (2 + 24);
              final requiredWidth = leftWidth + rightWidth + dividerTotal;
              final useSideBySide = constraints.maxWidth >= requiredWidth;
              final l10n = LocalizationService.instance;

              if (useSideBySide) {
                // Badge row height to align divider with just the tones (not labels)
                // Increase height when showing frequencies
                final badgeRowHeight = widget.showFrequencies
                    ? (enhanced ? 96.0 : 86.0)
                    : (enhanced ? 76.0 : 68.0);

                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment:
                      CrossAxisAlignment.end, // Align to bottom (badge row)
                  children: [
                    _ToneGridRow(
                      order: _leftRowOrder,
                      active: _leftTone,
                      label: widget.showLabels ? l10n.tr('left_side') : '',
                      activeTones: _activeTones,
                      releasedTones: _releasedTones,
                      targetTone: widget.targetTone,
                      hideTargetTone: widget.hideTargetTone,
                      currentPlayedTone: widget.currentPlayedTone,
                      allTones: [..._leftRowOrder, ..._rightRowOrder],
                      showLiveDistance: widget.showLiveDistances,
                      currentDistanceCm: _leftCm,
                      isLeft: true,
                      enhanced: enhanced,
                      showFrequencies: widget.showFrequencies,
                      beatExerciseMode: widget.beatExerciseMode,
                    ),
                    // Divider - aligned with badge row only (not labels)
                    Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: enhanced ? 16 : 10),
                      child: Container(
                        width: enhanced ? 2 : 2,
                        height: badgeRowHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(1),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(alpha:0.05),
                              Colors.white.withValues(alpha:enhanced ? 0.20 : 0.15),
                              Colors.white.withValues(alpha:0.05),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _ToneGridRow(
                      order: _rightRowOrder,
                      active: _rightTone,
                      label: widget.showLabels ? l10n.tr('right_side') : '',
                      activeTones: _activeTones,
                      releasedTones: _releasedTones,
                      targetTone: widget.targetTone,
                      hideTargetTone: widget.hideTargetTone,
                      currentPlayedTone: widget.currentPlayedTone,
                      allTones: [..._leftRowOrder, ..._rightRowOrder],
                      showLiveDistance: widget.showLiveDistances,
                      currentDistanceCm: _rightCm,
                      isLeft: false,
                      enhanced: enhanced,
                      showFrequencies: widget.showFrequencies,
                      beatExerciseMode: widget.beatExerciseMode,
                    ),
                  ],
                );
              } else {
                return Column(
                  children: [
                    _ToneGridRow(
                      order: _leftRowOrder,
                      active: _leftTone,
                      label: widget.showLabels ? l10n.tr('left_side') : '',
                      activeTones: _activeTones,
                      releasedTones: _releasedTones,
                      targetTone: widget.targetTone,
                      hideTargetTone: widget.hideTargetTone,
                      currentPlayedTone: widget.currentPlayedTone,
                      allTones: [..._leftRowOrder, ..._rightRowOrder],
                      showLiveDistance: widget.showLiveDistances,
                      currentDistanceCm: _leftCm,
                      isLeft: true,
                      enhanced: enhanced,
                      showFrequencies: widget.showFrequencies,
                      beatExerciseMode: widget.beatExerciseMode,
                    ),
                    SizedBox(height: enhanced ? 20 : 14),
                    _ToneGridRow(
                      order: _rightRowOrder,
                      active: _rightTone,
                      label: widget.showLabels ? l10n.tr('right_side') : '',
                      activeTones: _activeTones,
                      releasedTones: _releasedTones,
                      targetTone: widget.targetTone,
                      hideTargetTone: widget.hideTargetTone,
                      currentPlayedTone: widget.currentPlayedTone,
                      allTones: [..._leftRowOrder, ..._rightRowOrder],
                      showLiveDistance: widget.showLiveDistances,
                      currentDistanceCm: _rightCm,
                      isLeft: false,
                      enhanced: enhanced,
                      showFrequencies: widget.showFrequencies,
                      beatExerciseMode: widget.beatExerciseMode,
                    ),
                  ],
                );
              }
            },
          ),
          if (widget.showWaveform) ...[
            SizedBox(height: enhanced ? 28 : 20),
            WaveformDisplay(
              isLeftActive:
                  _leftTone != null && _activeTones.contains(_leftTone),
              isRightActive:
                  _rightTone != null && _activeTones.contains(_rightTone),
              leftFrequency:
                  _leftTone != null ? _getToneFrequency(_leftTone!) : 0,
              rightFrequency:
                  _rightTone != null ? _getToneFrequency(_rightTone!) : 0,
              leftVolume: widget.leftVolume,
              rightVolume: widget.rightVolume,
              leftMuted: widget.leftMuted,
              rightMuted: widget.rightMuted,
              enhanced: enhanced,
            ),
          ],
        ],
      ),
    );
  }
}

class _ToneGridRow extends StatelessWidget {
  final List<String> order;
  final String? active;
  final String label;
  final Set<String> activeTones;
  final Set<String> releasedTones;
  final String? targetTone;
  final bool hideTargetTone;
  final String? currentPlayedTone;
  final List<String> allTones;
  final bool showLiveDistance;
  final double? currentDistanceCm;
  final bool isLeft;
  final bool enhanced;
  final bool showFrequencies;
  final bool beatExerciseMode;

  const _ToneGridRow({
    required this.order,
    required this.active,
    required this.label,
    required this.activeTones,
    required this.releasedTones,
    this.targetTone,
    this.hideTargetTone = false,
    this.currentPlayedTone,
    required this.allTones,
    this.showLiveDistance = false,
    this.currentDistanceCm,
    this.isLeft = true,
    this.enhanced = false,
    this.showFrequencies = false,
    this.beatExerciseMode = false,
  });

  @override
  Widget build(BuildContext context) {
    // Detect left side by checking if the order contains C3 (left row tones end in 3)
    final isLeftSide = order.isNotEmpty && order.first.endsWith('3');
    final accentColor =
        isLeftSide ? const Color(0xFF4A90FF) : const Color(0xFF9F6BFF);

    // Enhanced mode sizing - optimized to fit side by side on wide screens
    // Increase height when showing frequencies
    final rowHeight =
        showFrequencies ? (enhanced ? 96.0 : 86.0) : (enhanced ? 76.0 : 68.0);
    final labelFontSize = enhanced ? 15.0 : 14.0;
    final labelPadding = enhanced ? 14.0 : 12.0;
    final badgeSpacing = enhanced ? 6.0 : 5.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (label.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(bottom: labelPadding),
            child: Text(
              label,
              style: TextStyle(
                fontSize: labelFontSize,
                color: Colors.white.withValues(alpha:enhanced ? 0.85 : 0.7),
                fontWeight: FontWeight.w700,
                letterSpacing: enhanced ? 0.6 : 0.5,
              ),
            ),
          ),
        SizedBox(
          height: rowHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Tone badges row
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: order.asMap().entries.map((entry) {
                    final index = entry.key;
                    final t = entry.value;
                    final isActive = t == active;
                    final isPlaying =
                        activeTones.contains(t) && !releasedTones.contains(t);
                    final isReleased = releasedTones.contains(t);
                    final isTarget = t == targetTone && !hideTargetTone;
                    final isCorrectMatch = t == targetTone && isPlaying;

                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _CircleToneBadge(
                          tone: t,
                          toneIndex: index,
                          active: isActive,
                          isPlaying: isPlaying,
                          isReleased: isReleased,
                          isTarget: isTarget,
                          isCorrectMatch: isCorrectMatch,
                          accentColor: accentColor,
                          currentPlayedTone: currentPlayedTone,
                          targetTone: targetTone,
                          allTones: allTones,
                          enhanced: enhanced,
                          showFrequency: showFrequencies,
                          beatExerciseMode: beatExerciseMode,
                          isLeftSide: isLeft,
                        ),
                        SizedBox(width: badgeSpacing),
                      ],
                    );
                  }).toList(),
                ),
              ),
              // Distance indicator line - shows only when there's a valid reading in range
              if (showLiveDistance && currentDistanceCm != null)
                _DistanceIndicatorLine(
                  distanceCm: currentDistanceCm!,
                  isLeft: isLeft,
                  accentColor: accentColor,
                  toneCount: order.length,
                  enhanced: enhanced,
                  badgeWidth: beatExerciseMode
                      ? (enhanced ? 44.0 : 38.0)
                      : (showFrequencies
                          ? (enhanced ? 48.0 : 42.0)
                          : (enhanced ? 42.0 : 36.0)),
                  badgeSpacing: enhanced ? 6.0 : 5.0,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CircleToneBadge extends StatelessWidget {
  final String? tone;
  final int toneIndex;
  final bool active;
  final bool isPlaying;
  final bool isReleased;
  final bool isTarget;
  final bool isCorrectMatch;
  final Color accentColor;
  final String? currentPlayedTone;
  final String? targetTone;
  final List<String> allTones;
  final bool enhanced;
  final bool showFrequency;
  final bool beatExerciseMode;
  final bool
      isLeftSide; // For beat exercise: left side has reversed frequencies

  // Beat exercise frequencies (436-444 Hz range for beat demonstration)
  // Left side: 444, 442, 441, 440, 439, 438, 436 (reversed - high to low)
  // Right side: 436, 438, 439, 440, 441, 442, 444 (normal - low to high)
  static const List<double> _beatFrequenciesLeft = [
    444,
    442,
    441,
    440,
    439,
    438,
    436
  ];
  static const List<double> _beatFrequenciesRight = [
    436,
    438,
    439,
    440,
    441,
    442,
    444
  ];

  const _CircleToneBadge({
    required this.tone,
    this.toneIndex = 0,
    required this.active,
    this.isPlaying = false,
    this.isReleased = false,
    this.isTarget = false,
    this.isCorrectMatch = false,
    required this.accentColor,
    this.currentPlayedTone,
    this.targetTone,
    required this.allTones,
    this.enhanced = false,
    this.showFrequency = false,
    this.beatExerciseMode = false,
    this.isLeftSide = false,
  });

  // Get frequency for a tone (beat exercise uses side-specific frequencies)
  double _getFrequency(String? t, int index) {
    if (beatExerciseMode &&
        index >= 0 &&
        index < _beatFrequenciesRight.length) {
      // Left side: 444, 442, 441, 440, 439, 438, 436 (reversed)
      // Right side: 436, 438, 439, 440, 441, 442, 444 (normal)
      return isLeftSide
          ? _beatFrequenciesLeft[index]
          : _beatFrequenciesRight[index];
    }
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
    return frequencies[t] ?? 0.0;
  }

  // Get display label for a tone - original tone name for beat exercise
  String _getDisplayLabel(String? t, int index) {
    // In beat exercise mode, show original tone names (C3, D3, etc.)
    // The frequencies are shown separately and bigger
    return t ?? '?';
  }

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color border;
    Color text;

    if (isCorrectMatch) {
      // Green when correct tone is matched
      bg = const Color(0xFF4CAF50).withValues(alpha:0.25);
      border = const Color(0xFF4CAF50);
      text = const Color(0xFF4CAF50);
    } else if (isPlaying) {
      // Color-code based on distance from target tone
      if (tone != null && targetTone != null && currentPlayedTone != null) {
        final currentIndex = allTones.indexOf(tone!);
        final targetIndex = allTones.indexOf(targetTone!);

        if (currentIndex != -1 && targetIndex != -1) {
          final distance = (currentIndex - targetIndex).abs();

          if (distance == 0) {
            // Correct tone - Green
            bg = const Color(0xFF4CAF50).withValues(alpha:0.25);
            border = const Color(0xFF4CAF50);
            text = const Color(0xFF4CAF50);
          } else if (distance <= 2) {
            // Close (1-2 tones away) - Orange
            bg = const Color(0xFFFFA06B).withValues(alpha:0.25);
            border = const Color(0xFFFFA06B);
            text = const Color(0xFFFFA06B);
          } else {
            // Far (3+ tones away) - Red
            bg = const Color(0xFFFF5252).withValues(alpha:0.25);
            border = const Color(0xFFFF5252);
            text = const Color(0xFFFF5252);
          }
        } else {
          // Fallback to accent color
          bg = accentColor.withValues(alpha:0.20);
          border = accentColor;
          text = accentColor;
        }
      } else {
        // Fallback to accent color
        bg = accentColor.withValues(alpha:0.20);
        border = accentColor;
        text = accentColor;
      }
    } else if (isReleased) {
      bg = Colors.grey.withValues(alpha:0.12);
      border = Colors.grey.withValues(alpha:0.4);
      text = Colors.grey.withValues(alpha:0.8);
    } else if (isTarget) {
      // Target tone (if not hidden) - subtle highlight
      bg = Colors.amber.withValues(alpha:0.10);
      border = Colors.amber.withValues(alpha:0.4);
      text = Colors.amber;
    } else if (active) {
      bg = Colors.white.withValues(alpha:0.10);
      border = Colors.white.withValues(alpha:0.35);
      text = Colors.white;
    } else {
      bg = Colors.white.withValues(alpha:0.04);
      border = Colors.white.withValues(alpha:0.10);
      text = Colors.white.withValues(alpha:0.6);
    }

    // Calculate direction arrow if this is the currently played tone
    IconData? directionIcon;
    if (tone != null && tone == currentPlayedTone && targetTone != null) {
      final currentIndex = allTones.indexOf(tone!);
      final targetIndex = allTones.indexOf(targetTone!);

      if (currentIndex != -1 && targetIndex != -1) {
        if (targetIndex < currentIndex) {
          directionIcon = Icons.arrow_back_rounded; // Target is to the left
        } else if (targetIndex > currentIndex) {
          directionIcon = Icons.arrow_forward_rounded; // Target is to the right
        }
      }
    }

    // Enhanced mode sizing - optimized to fit side by side
    // For beat exercise: smaller badge width, show freq bigger
    // Normal mode: wider badges for better visibility
    final badgeWidth = beatExerciseMode
        ? (enhanced ? 44.0 : 38.0) // Narrower for beat exercise
        : (showFrequency ? (enhanced ? 48.0 : 42.0) : (enhanced ? 42.0 : 36.0));
    final badgeHeight = (showFrequency || beatExerciseMode)
        ? (enhanced ? 76.0 : 68.0)
        : (enhanced ? 64.0 : 56.0);

    // In beat exercise mode: frequencies are big (16px), tone names are small (10px)
    // In normal mode: tone names are big, frequencies are small
    final toneNameFontSize = beatExerciseMode
        ? (enhanced ? 10.0 : 9.0) // Smaller tone names in beat mode
        : (enhanced ? 16.0 : 14.0); // Normal big tone names
    final freqFontSize = beatExerciseMode
        ? (enhanced ? 15.0 : 13.0) // Bigger frequencies in beat mode
        : (enhanced ? 11.0 : 10.0); // Normal small frequencies
    final borderRadius = enhanced ? 12.0 : 10.0;
    final borderWidth = enhanced ? 2.0 : 1.5;
    final iconSize = enhanced ? 18.0 : 16.0;

    final frequency = _getFrequency(tone, toneIndex);
    final displayLabel = _getDisplayLabel(tone, toneIndex);

    return Container(
      width: badgeWidth,
      height: badgeHeight,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: border, width: borderWidth),
        // No glow effect - clean professional look
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // In beat exercise mode: show frequency first (bigger), then tone name (smaller)
          // In normal mode: show tone name first (bigger), then frequency (smaller)
          if (beatExerciseMode && frequency > 0) ...[
            // Frequency first, bigger
            Text(
              '${frequency.toInt()}',
              style: TextStyle(
                fontSize: freqFontSize,
                fontWeight: FontWeight.w700,
                color: text,
              ),
            ),
            const SizedBox(height: 1),
            // Tone name second, smaller
            Text(
              displayLabel,
              style: TextStyle(
                fontSize: toneNameFontSize,
                fontWeight: FontWeight.w500,
                color: text.withValues(alpha:0.6),
              ),
            ),
          ] else ...[
            // Normal mode: tone name first
            Text(
              displayLabel,
              style: TextStyle(
                fontSize: toneNameFontSize,
                fontWeight: FontWeight.w700,
                color: text,
              ),
            ),
            if (showFrequency && frequency > 0) ...[
              const SizedBox(height: 2),
              Text(
                '${frequency.toInt()}',
                style: TextStyle(
                  fontSize: freqFontSize,
                  fontWeight: FontWeight.w500,
                  color: text.withValues(alpha:0.7),
                ),
              ),
            ],
          ],
          if (directionIcon != null) ...[
            SizedBox(height: enhanced ? 3 : 2),
            Icon(
              directionIcon,
              size: iconSize,
              color: text,
            ),
          ],
        ],
      ),
    );
  }
}

/// Simple distance indicator line that shows where the current distance is.
/// Position is derived from configured tone ranges so the line aligns with
/// each tone's actual start/end (e.g. a tone's beginning and ending match
/// the configured distances).
class _DistanceIndicatorLine extends StatelessWidget {
  final double distanceCm;
  final bool isLeft;
  final Color accentColor;
  final int toneCount;
  final bool enhanced;
  final double badgeWidth;
  final double badgeSpacing;

  const _DistanceIndicatorLine({
    required this.distanceCm,
    required this.isLeft,
    required this.accentColor,
    required this.toneCount,
    this.enhanced = false,
    required this.badgeWidth,
    required this.badgeSpacing,
  });

  @override
  Widget build(BuildContext context) {
    // Get tone ranges from ToneRangeService (same source as distance-to-tone mapping)
    final ranges = isLeft
        ? ToneRangeService.instance.leftRanges
        : ToneRangeService.instance.rightRanges;

    if (ranges.isEmpty) {
      return const SizedBox.shrink();
    }

    final minCm = ranges.first.min;
    final maxCm = ranges.last.max;

    if (distanceCm < minCm || distanceCm > maxCm) {
      return const SizedBox.shrink();
    }

    // Find which tone range contains this distance and fraction within it
    int rangeIndex = 0;
    double fractionWithinTone = 0.0;
    for (int i = 0; i < ranges.length; i++) {
      if (ranges[i].contains(distanceCm)) {
        rangeIndex = i;
        final r = ranges[i];
        final span = r.max - r.min;
        fractionWithinTone = span > 0 ? (distanceCm - r.min) / span : 0.0;
        break;
      }
    }

    // Continuous position in [0, toneCount-1]: 0 = first badge (C3 left / C4 right), toneCount-1 = last badge
    // Left: ranges H3→C3 (H3 closest, C3 furthest). UI order C3→H3 so C3=left, H3=right.
    //   Small distance = H3 = right (high position). Large distance = C3 = left (low position).
    //   So position decreases as distance increases: use uiIndex - fractionWithinTone.
    // Right: ranges C4→H4, same as UI; position increases with distance.
    final double position;
    if (isLeft) {
      final uiIndex = toneCount - 1 - rangeIndex; // H3→6, C3→0
      position = (uiIndex - fractionWithinTone).clamp(0.0, (toneCount - 1).toDouble());
    } else {
      position = (rangeIndex + fractionWithinTone).clamp(0.0, (toneCount - 1).toDouble());
    }

    final perBadge = badgeWidth + badgeSpacing;
    final lineWidth = enhanced ? 3.0 : 3.0;
    final verticalExtend = enhanced ? 10.0 : 8.0;

    // x = center of first badge + position * perBadge (matches badge layout)
    final xPosition = (badgeWidth / 2) + position * perBadge;

    return Positioned(
      left: xPosition - (lineWidth / 2),
      top: -verticalExtend,
      bottom: -verticalExtend,
      child: IgnorePointer(
        child: Container(
          width: lineWidth,
          decoration: BoxDecoration(
            color: accentColor,
            borderRadius: BorderRadius.circular(lineWidth / 2),
          ),
        ),
      ),
    );
  }
}
