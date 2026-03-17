// lib/services/playback_service.dart
import 'dart:async';
import '../models/recording.dart';
import '../instruments/unified_audio_engine.dart' as engine;

enum PlaybackState { stopped, playing, paused }

class PlaybackService {
  final engine.AudioEngine _audioEngine;

  PlaybackService(this._audioEngine);

  PlaybackState _state = PlaybackState.stopped;
  PlaybackState get state => _state;

  Recording? _currentRecording;
  Recording? get currentRecording => _currentRecording;

  int _currentEventIndex = 0;
  Timer? _playbackTimer;
  DateTime? _playbackStartTime;
  int _pausedAtMs = 0;

  final Set<String> _activeTones = {};
  // Track all active custom preset tones (the audio engine is a singleton so only one can play at a time)
  final Set<String> _activeCustomPresetTones = {};

  final _stateController = StreamController<PlaybackState>.broadcast();
  Stream<PlaybackState> get stateStream => _stateController.stream;

  final _progressController = StreamController<double>.broadcast();
  Stream<double> get progressStream => _progressController.stream;

  double _leftVolume = 1.0;
  double _rightVolume = 1.0;

  // Start playing a recording
  Future<void> play(Recording recording,
      {double? leftVolume, double? rightVolume}) async {
    if (_state == PlaybackState.playing) {
      await stop();
    }

    _currentRecording = recording;
    _currentEventIndex = 0;
    _playbackStartTime = DateTime.now();
    _pausedAtMs = 0;
    _state = PlaybackState.playing;
    _stateController.add(_state);

    // Use recording's stored volumes if available, otherwise use provided or default
    _leftVolume = recording.leftVolume ?? leftVolume ?? 1.0;
    _rightVolume = recording.rightVolume ?? rightVolume ?? 1.0;

    _scheduleNextEvent();
  }

  // Resume from pause
  void resume() {
    if (_state != PlaybackState.paused || _currentRecording == null) return;

    _state = PlaybackState.playing;
    _stateController.add(_state);
    _playbackStartTime =
        DateTime.now().subtract(Duration(milliseconds: _pausedAtMs));
    _scheduleNextEvent();
  }

  // Pause playback
  void pause() {
    if (_state != PlaybackState.playing) return;

    _state = PlaybackState.paused;
    _stateController.add(_state);
    _playbackTimer?.cancel();

    if (_playbackStartTime != null) {
      _pausedAtMs =
          DateTime.now().difference(_playbackStartTime!).inMilliseconds;
    }

    // Release all active regular tones
    for (final tone in _activeTones) {
      _audioEngine.onRelease(tone);
    }
    _activeTones.clear();
    
    // Stop all custom preset tones
    if (_activeCustomPresetTones.isNotEmpty) {
      _audioEngine.stopCustomHarmonics();
      _activeCustomPresetTones.clear();
    }
  }

  // Stop playback
  Future<void> stop() async {
    _state = PlaybackState.stopped;
    _stateController.add(_state);
    _playbackTimer?.cancel();
    _currentEventIndex = 0;
    _pausedAtMs = 0;

    // Release all active regular tones
    for (final tone in _activeTones) {
      _audioEngine.onRelease(tone);
    }
    _activeTones.clear();
    
    // Stop all custom preset tones
    if (_activeCustomPresetTones.isNotEmpty) {
      _audioEngine.stopCustomHarmonics();
      _activeCustomPresetTones.clear();
    }

    _currentRecording = null;
    _progressController.add(0.0);
  }

  void _scheduleNextEvent() {
    if (_state != PlaybackState.playing ||
        _currentRecording == null ||
        _playbackStartTime == null) {
      return;
    }

    final events = _currentRecording!.events;
    if (_currentEventIndex >= events.length) {
      // Playback complete
      stop();
      return;
    }

    final event = events[_currentEventIndex];
    final elapsed =
        DateTime.now().difference(_playbackStartTime!).inMilliseconds;
    final delay = event.timestampMs - elapsed;

    if (delay <= 0) {
      // Event should have already happened, play immediately
      _playEvent(event);
      _currentEventIndex++;
      _scheduleNextEvent();
    } else {
      // Schedule event
      _playbackTimer = Timer(Duration(milliseconds: delay), () {
        if (_state == PlaybackState.playing) {
          _playEvent(event);
          _currentEventIndex++;
          _scheduleNextEvent();
        }
      });
    }

    // Update progress
    final progress = elapsed / _currentRecording!.durationMs;
    _progressController.add(progress.clamp(0.0, 1.0));
  }

  void _playEvent(ToneEvent event) {
    // Determine if this is a left or right tone
    final isLeftTone = event.tone.endsWith('3');
    
    // Use the recorded volume if available, otherwise fall back to left/right volume
    double eventVolume;
    if (event.volume != null) {
      eventVolume = event.volume!;
    } else {
      // Fallback: determine volume based on which side the tone is on
      eventVolume = isLeftTone ? _leftVolume : _rightVolume;
    }

    // Check if this is a custom preset with embedded data
    if (event.presetData != null) {
      if (event.isPress) {
        // Play using embedded preset data (works even if original preset is deleted)
        // Note: The audio engine is a singleton, so playing a new custom harmonic
        // will replace the previous one. This matches live playing behavior.
        final presetData = event.presetData!;
        final frequency = _getToneFrequency(event.tone);
        final effects = engine.AudioEffectOptions(
          beating: presetData.beating,
          inharmonicity: presetData.inharmonicity,
          attackSweep: presetData.attackSweep,
          breathNoise: presetData.breathNoise,
          inharmonicityB: presetData.inharmonicityB,
          beatingOffset: presetData.beatingOffset,
          attackSweepStart: presetData.attackSweepStart,
          attackSweepEnd: presetData.attackSweepEnd,
          attackSweepMs: presetData.attackSweepMs,
          breathNoiseLevel: presetData.breathNoiseLevel,
        );
        
        _audioEngine.playCustomHarmonicsWithEffects(
          frequency,
          presetData.harmonicLevels,
          effects: effects,
          volume: eventVolume,
          durationMs: 0, // Sustained until release
          sustained: true,
        );
        _activeCustomPresetTones.add(event.tone);
      } else {
        // Release custom preset tone
        _activeCustomPresetTones.remove(event.tone);
        
        // Stop custom harmonics - this stops ALL playing custom harmonics
        // which matches the live playing behavior (singleton audio engine)
        _audioEngine.stopCustomHarmonics();
      }
    } else {
      // Determine instrument mode based on the recorded instrument
      bool useSimpleMode = false;
      bool useFluteMode = false;
      if (event.instrument != null) {
        useSimpleMode = event.instrument == 'Simple';
        useFluteMode = event.instrument == 'Flute';
      }

      if (event.isPress) {
        _audioEngine.onPress(event.tone,
            volume: eventVolume,
            useSimpleMode: useSimpleMode,
            useFluteMode: useFluteMode);
        _activeTones.add(event.tone);
      } else {
        _audioEngine.onRelease(event.tone);
        _activeTones.remove(event.tone);
      }
    }
  }

  // Get frequency for a tone
  double _getToneFrequency(String tone) {
    const frequencies = {
      'C3': 132.0, 'D3': 149.0, 'E3': 168.0, 'F3': 177.0,
      'G3': 198.0, 'A3': 227.0, 'H3': 253.0,
      'C4': 261.0, 'D4': 293.0, 'E4': 334.0, 'F4': 350.0,
      'G4': 392.0, 'A4': 438.0, 'H4': 492.0,
    };
    return frequencies[tone] ?? 440.0;
  }

  // Seek to position (0.0 to 1.0)
  void seek(double position) {
    if (_currentRecording == null) return;

    final targetMs = (position * _currentRecording!.durationMs).round();

    // Stop all active regular tones
    for (final tone in _activeTones) {
      _audioEngine.onRelease(tone);
    }
    _activeTones.clear();
    
    // Stop all custom preset tones
    if (_activeCustomPresetTones.isNotEmpty) {
      _audioEngine.stopCustomHarmonics();
      _activeCustomPresetTones.clear();
    }

    // Find the event index for this position
    _currentEventIndex = 0;
    while (_currentEventIndex < _currentRecording!.events.length &&
        _currentRecording!.events[_currentEventIndex].timestampMs <= targetMs) {
      final event = _currentRecording!.events[_currentEventIndex];
      // Update active tones state without playing
      if (event.isPress) {
        if (event.presetData != null) {
          _activeCustomPresetTones.add(event.tone);
        } else {
          _activeTones.add(event.tone);
        }
      } else {
        if (event.presetData != null) {
          _activeCustomPresetTones.remove(event.tone);
        } else {
          _activeTones.remove(event.tone);
        }
      }
      _currentEventIndex++;
    }

    if (_state == PlaybackState.playing) {
      _playbackStartTime =
          DateTime.now().subtract(Duration(milliseconds: targetMs));
      _playbackTimer?.cancel();
      _scheduleNextEvent();
    } else {
      _pausedAtMs = targetMs;
    }

    _progressController.add(position);
  }

  void dispose() {
    _playbackTimer?.cancel();
    // Ensure all sounds are stopped
    for (final tone in _activeTones) {
      _audioEngine.onRelease(tone);
    }
    // Stop custom preset sounds
    if (_activeCustomPresetTones.isNotEmpty) {
      _audioEngine.stopCustomHarmonics();
    }
    _stateController.close();
    _progressController.close();
  }
}
