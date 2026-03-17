// lib/services/audio_service.dart
//
// Global audio service that ensures audio is initialized once at app startup
// This prevents issues with multiple audio engine instances conflicting

import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../instruments/unified_audio_engine.dart' as unified_engine;

/// Global audio service singleton that manages audio initialization
/// Call [AudioService.instance.ensureInitialized()] early in app startup
class AudioService {
  static final AudioService _instance = AudioService._internal();
  static AudioService get instance => _instance;

  AudioService._internal();

  dynamic _engine;
  bool _initialized = false;
  bool _initializing = false;
  final Completer<void> _initCompleter = Completer<void>();

  /// Returns true if audio engine is fully initialized and ready to play
  bool get isInitialized => _initialized;

  /// Returns the audio engine instance (singleton)
  dynamic get engine => _engine;

  /// Ensures audio is initialized. Safe to call multiple times.
  /// Returns immediately if already initialized, otherwise waits for initialization.
  Future<void> ensureInitialized() async {
    if (_initialized) return;

    if (_initializing) {
      // Another caller is already initializing, wait for completion
      return _initCompleter.future;
    }

    _initializing = true;

    try {
      // Create and initialize the unified audio engine (singleton)
      _engine = unified_engine.createAudioEngine();
      await _engine.init();
      _initialized = true;
      _initCompleter.complete();
    } catch (e) {
      print('AudioService initialization error: $e');
      _initCompleter.completeError(e);
      rethrow;
    }
  }

  /// Wake up the audio context - call this on user interaction to ensure
  /// audio can play after browser has suspended the AudioContext due to
  /// inactivity or autoplay policies.
  ///
  /// On web, this plays a silent tone to wake up the AudioContext.
  /// Safe to call multiple times and on non-web platforms (no-op).
  Future<void> wakeUp() async {
    if (!_initialized || _engine == null) {
      await ensureInitialized();
    }

    if (kIsWeb && _engine != null) {
      // Play a very short silent tone to wake up the AudioContext
      // This works because onPress already handles _ensureContextRunning()
      try {
        // Use a tone that exists and play it at zero volume
        await _engine.onPress('C4', volume: 0.0, useSimpleMode: true);
        // Immediately release it
        await Future.delayed(const Duration(milliseconds: 5));
        await _engine.onRelease('C4');
      } catch (_) {
        // Ignore errors - the main goal is to wake up the context
      }
    }
  }

  /// Play a tone. Ensures initialization before playing.
  Future<void> playTone(String tone,
      {double volume = 1.0,
      bool useSimpleMode = false,
      bool useFluteMode = false}) async {
    await ensureInitialized();
    if (_engine != null && _initialized) {
      await _engine.onPress(tone,
          volume: volume,
          useSimpleMode: useSimpleMode,
          useFluteMode: useFluteMode);
    }
  }

  /// Release a tone
  Future<void> releaseTone(String tone) async {
    if (_engine != null && _initialized) {
      await _engine.onRelease(tone);
    }
  }

  /// Check if a tone is ready to play
  bool isReady(String tone) {
    return _initialized && _engine != null && _engine.isReady(tone);
  }

  /// Play a sound file (e.g., for feedback sounds)
  /// Note: This is a stub - implement actual sound file playback as needed
  Future<void> playSound(String soundFile) async {
    // For now, just ensure the engine is initialized
    // Sound file playback could be implemented with audioplayers package
    await ensureInitialized();
    // TODO: Implement actual sound file playback
  }
}
