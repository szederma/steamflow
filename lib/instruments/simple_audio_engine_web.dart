// lib/instruments/simple_audio_engine_web.dart
//
// Simple single-frequency audio engine for web
// Plays pure sine waves at piano frequencies without harmonics

import 'package:web/web.dart' as web;

// Public API
abstract class AudioEngine {
  Future<void> init();
  bool isReady(String tone);
  int get preparedCount;
  Future<void> onPress(String tone, {double volume});
  Future<void> onRelease(String tone);
  void dispose();
}

// Factory (web version)
AudioEngine createAudioEngine() => _SimpleWebAudioEngine();

class _SimpleWebAudioEngine implements AudioEngine {
  // Piano fundamental frequencies
  static const Map<String, double> _toneFrequencies = {
    "C3": 132.0,
    "D3": 149.0,
    "E3": 168.0,
    "F3": 177.0,
    "G3": 198.0,
    "A3": 227.0,
    "H3": 253.0,
    "C4": 261.0,
    "D4": 293.0,
    "E4": 334.0,
    "F4": 350.0,
    "G4": 392.0,
    "A4": 438.0,
    "H4": 492.0,
  };

  web.AudioContext? _ctx;
  final Map<String, _ToneNodes> _activeTones = {};
  bool _initialized = false;

  @override
  Future<void> init() async {
    if (_initialized) return;

    try {
      _ctx = web.AudioContext();
      _initialized = true;
    } catch (e) {
      print('Simple web audio engine init error: $e');
      _initialized = false;
    }
  }

  @override
  bool isReady(String tone) =>
      _initialized && _toneFrequencies.containsKey(tone);

  @override
  int get preparedCount => _toneFrequencies.length;

  @override
  Future<void> onPress(String tone, {double volume = 1.0}) async {
    if (!_initialized || _ctx == null) return;

    final frequency = _toneFrequencies[tone];
    if (frequency == null) return;

    // Stop if already playing
    if (_activeTones.containsKey(tone)) {
      await onRelease(tone);
    }

    try {
      // Create oscillator for sine wave
      final osc = _ctx!.createOscillator();
      osc.type = 'sine';
      osc.frequency.value = frequency;

      // Create gain node for volume control
      final gain = _ctx!.createGain();
      gain.gain.value = volume * 0.3; // Scale down to prevent clipping

      // Connect: oscillator -> gain -> destination
      osc.connect(gain);
      gain.connect(_ctx!.destination);

      // Start immediately
      osc.start();

      _activeTones[tone] = _ToneNodes(osc, gain);
    } catch (e) {
      print('Error starting tone $tone: $e');
    }
  }

  @override
  Future<void> onRelease(String tone) async {
    final nodes = _activeTones.remove(tone);
    if (nodes == null) return;

    try {
      // Stop oscillator
      nodes.oscillator.stop();
      nodes.oscillator.disconnect();
      nodes.gain.disconnect();
    } catch (e) {
      // Ignore errors on stop
    }
  }

  @override
  void dispose() {
    for (final tone in _activeTones.keys.toList()) {
      onRelease(tone);
    }
    _activeTones.clear();
    _ctx?.close();
  }
}

class _ToneNodes {
  final web.OscillatorNode oscillator;
  final web.GainNode gain;

  _ToneNodes(this.oscillator, this.gain);
}
