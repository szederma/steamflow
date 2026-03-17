// lib/instruments/simple_audio_engine_mobile.dart
//
// Simple single-frequency audio engine for mobile (Android/iOS)
// Plays pure sine waves at piano frequencies without harmonics
//
// Uses flutter_pcm_sound for real-time audio streaming

import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';

abstract class AudioEngine {
  Future<void> init();
  bool isReady(String tone);
  int get preparedCount;
  Future<void> onPress(String tone, {double volume});
  Future<void> onRelease(String tone);
  void dispose();
}

// Piano fundamental frequencies
const Map<String, double> _toneFrequencies = {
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

// Factory
AudioEngine createAudioEngine() => _SimpleAudioEngine();

class _SimpleAudioEngine implements AudioEngine {
  static const int _sampleRate = 48000;
  static const int _chunkFrames = 64;
  static const int _channels = 1; // Mono
  static const int _bytesPerSample = 2; // 16-bit

  final Map<String, _ToneState> _activeTones = {};
  bool _initialized = false;

  @override
  Future<void> init() async {
    if (_initialized) return;

    try {
      await FlutterPcmSound.setup(
        sampleRate: _sampleRate,
        channelCount: _channels,
      );
      await FlutterPcmSound.setFeedThreshold(_chunkFrames);
      FlutterPcmSound.setFeedCallback((int frames) => _onFeed(frames));
      FlutterPcmSound.start();
      _initialized = true;
    } catch (e) {
      print('Simple audio engine init error: $e');
      _initialized = false;
    }
  }

  void _onFeed(int frames) {
    final chunk = _generateAudio();
    FlutterPcmSound.feed(PcmArrayInt16.fromList(Int16List.view(chunk.buffer)));
  }

  @override
  bool isReady(String tone) => _toneFrequencies.containsKey(tone);

  @override
  int get preparedCount => _toneFrequencies.length;

  @override
  Future<void> onPress(String tone, {double volume = 1.0}) async {
    if (!_initialized || !_toneFrequencies.containsKey(tone)) return;

    final frequency = _toneFrequencies[tone]!;

    // If already playing, remove it first
    _activeTones.remove(tone);

    final state = _ToneState(frequency, volume);
    _activeTones[tone] = state;
  }

  @override
  Future<void> onRelease(String tone) async {
    _activeTones.remove(tone);
  }

  Uint8List _generateAudio() {
    if (_activeTones.isEmpty) {
      // Silence
      return Uint8List(_chunkFrames * _bytesPerSample);
    }

    final buffer = Int16List(_chunkFrames);

    for (int i = 0; i < _chunkFrames; i++) {
      double sample = 0.0;

      // Mix all active tones
      for (final state in _activeTones.values) {
        final phase = state.phase;
        sample += math.sin(2 * math.pi * phase) * state.volume * 0.3;

        // Advance phase
        state.phase += state.frequency / _sampleRate;
        if (state.phase >= 1.0) {
          state.phase -= 1.0;
        }
      }

      // Clamp and convert to 16-bit
      sample = sample.clamp(-1.0, 1.0);
      buffer[i] = (sample * 32767).round();
    }

    return buffer.buffer.asUint8List();
  }

  @override
  void dispose() {
    for (final tone in _activeTones.keys.toList()) {
      onRelease(tone);
    }
    _activeTones.clear();
  }
}

class _ToneState {
  final double frequency;
  final double volume;
  double phase = 0.0;

  _ToneState(this.frequency, this.volume);
}
