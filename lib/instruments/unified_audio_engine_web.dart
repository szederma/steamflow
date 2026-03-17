// lib/instruments/unified_audio_engine_web.dart
//
// Unified Web audio engine that mirrors index.html EXACTLY for Piano mode
// and adds Simple mode support
// - Piano: 14 tones, 8 partials per tone, with A/B (+0.5 Hz) per partial
// - Inharmonicity B and small detune on harmonics
// - Attack low-pass sweep (exponential), identical timing
// - 5 ms micro-fade at start on each partial (anti-click), identical
// - Strike (white-noise burst) chain HP->LP->Gain in dB
// - On release: compress remaining envelope into exactly 2 s
// - Simple: Single sine wave with fade in/out
// SUPPORTS MULTIPLE SIMULTANEOUS TONES
//
// Works with: package:web: ^1.0.0

import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:web/web.dart' as web;
import 'package:js/js_util.dart' as jsu;

/// Audio effect options for custom harmonics playback
class AudioEffectOptions {
  /// A/B oscillator beating effect (piano: +0.5 Hz offset)
  final bool beating;

  /// String inharmonicity (piano: stretches partials higher)
  final bool inharmonicity;

  /// Low-pass attack sweep (piano hammer strike)
  final bool attackSweep;

  /// Breath noise (flute air sound)
  final bool breathNoise;

  /// Inharmonicity B coefficient (×1e-4), default 2.0
  final double inharmonicityB;

  /// Beating offset in Hz, default 0.5
  final double beatingOffset;

  /// Attack sweep start Hz, default 12000
  final double attackSweepStart;

  /// Attack sweep end Hz, default 3000
  final double attackSweepEnd;

  /// Attack sweep duration ms, default 120
  final int attackSweepMs;

  /// Breath noise level (0-1), default 0.06
  final double breathNoiseLevel;

  const AudioEffectOptions({
    this.beating = false,
    this.inharmonicity = false,
    this.attackSweep = false,
    this.breathNoise = false,
    this.inharmonicityB = 2.0,
    this.beatingOffset = 0.5,
    this.attackSweepStart = 12000,
    this.attackSweepEnd = 3000,
    this.attackSweepMs = 120,
    this.breathNoiseLevel = 0.06,
  });

  /// Piano preset with all piano effects enabled
  static const piano = AudioEffectOptions(
    beating: true,
    inharmonicity: true,
    attackSweep: true,
    breathNoise: false,
  );

  /// Flute preset with breath noise
  static const flute = AudioEffectOptions(
    beating: false,
    inharmonicity: false,
    attackSweep: false,
    breathNoise: true,
    breathNoiseLevel: 0.06,
  );

  /// No effects (pure sine waves)
  static const none = AudioEffectOptions();
}

// Public API
abstract class AudioEngine {
  Future<void> init();
  bool isReady(String tone);
  int get preparedCount;
  Future<void> onPress(String tone,
      {double volume,
      bool useSimpleMode,
      bool useFluteMode,
      bool useXylophoneMode});
  Future<void> onRelease(String tone);

  /// Play a custom harmonic sound with user-defined harmonic levels
  /// [baseFrequency] - The fundamental frequency in Hz
  /// [harmonicLevels] - List of 8 harmonic levels (0.0 to 1.0), index 0 is fundamental
  /// [volume] - Overall volume (0.0 to 1.0)
  /// [durationMs] - Duration in milliseconds
  Future<void> playCustomHarmonics(
      double baseFrequency, List<double> harmonicLevels,
      {double volume = 0.7, int durationMs = 1500});

  /// Play custom harmonics with full effect support
  /// [baseFrequency] - The fundamental frequency in Hz
  /// [harmonicLevels] - List of up to 8 harmonic levels (0.0 to 1.0)
  /// [effects] - Audio effect options (beating, inharmonicity, attack sweep, breath noise)
  /// [volume] - Overall volume (0.0 to 1.0)
  /// [durationMs] - Duration in milliseconds (0 for sustained mode)
  /// [sustained] - If true and durationMs is 0, plays until stopCustomHarmonics() is called
  Future<void> playCustomHarmonicsWithEffects(
      double baseFrequency, List<double> harmonicLevels,
      {AudioEffectOptions effects = const AudioEffectOptions(),
      double volume = 0.7,
      int durationMs = 1500,
      bool sustained = false});

  /// Stop any playing custom harmonics
  void stopCustomHarmonics();

  /// Play a keyed custom harmonic that can coexist with others
  /// [key] - Unique identifier for this harmonic (e.g., tone name)
  /// [baseFrequency] - The fundamental frequency in Hz
  /// [harmonicLevels] - List of harmonic levels (0.0 to 1.0)
  /// [volume] - Overall volume (0.0 to 1.0)
  Future<void> playKeyedCustomHarmonic(
      String key, double baseFrequency, List<double> harmonicLevels,
      {double volume = 0.7});

  /// Stop a specific keyed custom harmonic
  void stopKeyedCustomHarmonic(String key);

  /// Stop all keyed custom harmonics
  void stopAllKeyedCustomHarmonics();

  /// Stop ALL audio - keyed harmonics, custom harmonics, and active tones
  void stopAllAudio();

  void dispose();
}

// Factory (web version) - Returns singleton instance
AudioEngine createAudioEngine() => _UnifiedWebEngine._instance;

class _UnifiedWebEngine implements AudioEngine {
  // Singleton pattern
  static final _UnifiedWebEngine _instance = _UnifiedWebEngine._internal();

  _UnifiedWebEngine._internal();

  // ---- Constants copied from piano_audio_engine_web.dart ----

  // 14 tones → A frequencies per partial (Fund..H7)
  static const Map<String, List<double>> _toneFreqsA = {
    "C3": [132, 264, 398, 531, 660, 793, 924, 1058],
    "D3": [149, 297, 445, 592, 742, 893, 1039, 1184],
    "E3": [168, 334, 500, 669, 838, 1017, 1204, 1399],
    "F3": [177, 354, 532, 704, 879, 1070, 1262, 1462],
    "G3": [198, 398, 592, 791, 992, 1193, 1387, 1575],
    "A3": [227, 441, 667, 888, 1103, 1316, 1521, 1770],
    "H3": [253, 497, 745, 993, 1243, 1492, 1738, 1994],
    "C4": [261, 528, 791, 1052, 1322, 1578, 1839, 2107],
    "D4": [293, 592, 886, 1185, 1484, 1788, 2079, 2379],
    "E4": [334, 666, 998, 1330, 1662, 1994, 2318, 2660],
    "F4": [350, 703, 1056, 1397, 1754, 2101, 2447, 2798],
    "G4": [392, 781, 1176, 1575, 1970, 2371, 2754, 3178],
    "A4": [438, 881, 1321, 1770, 2215, 2651, 3090, 3539],
    "H4": [492, 994, 1492, 1994, 2501, 2988, 3510, 4014],
    // Octave 5 - for wave types exercise (higher octave tones)
    "C5": [523, 1047, 1568, 2093, 2637, 3136, 3729, 4186],
    "D5": [587, 1175, 1760, 2349, 2937, 3520, 4106, 4699],
    "E5": [659, 1319, 1976, 2637, 3296, 3951, 4561, 5274],
    "F5": [698, 1397, 2093, 2794, 3492, 4186, 4882, 5588],
    "G5": [784, 1568, 2349, 3136, 3920, 4699, 5474, 6272],
    "A5": [880, 1760, 2637, 3520, 4400, 5274, 6160, 7040],
    "H5": [988, 1976, 2960, 3951, 4939, 5920, 6907, 7902],
  };

  // DEFAULT_SERIES_8 in dB (index 0 unused; 1..N used)
  static const List<List<double?>> _dbSeries8 = [
    // Fund
    [
      null,
      -22,
      -37,
      -39,
      -47,
      -45,
      -42,
      -54,
      -75,
      -83,
      -76,
      -80,
      -87,
      -68,
      -96,
      -97,
      -87,
      -103,
      -108,
      -105
    ],
    // H1
    [
      null,
      -25,
      -48,
      -66,
      -42,
      -60,
      -74,
      -80,
      -98,
      -106,
      -105,
      -94,
      -115,
      -95,
      -116,
      -119,
      -112,
      -118,
      -119,
      -120
    ],
    // H2
    [
      null,
      -45,
      -58,
      -67,
      -72,
      -69,
      -73,
      -99,
      -115,
      -107,
      -113,
      -121,
      -117,
      -127,
      -119,
      -123,
      null,
      null,
      null,
      null
    ],
    // H3
    [
      null,
      -45,
      -58,
      -68,
      -76,
      -84,
      -87,
      -119,
      -130,
      -131,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null
    ],
    // H4
    [
      null,
      -40,
      -39,
      -53,
      -71,
      -68,
      -81,
      -117,
      -128,
      -122,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null
    ],
    // H5
    [null, -36, -52, -80, -74, -89, -102],
    // H6
    [null, -35, -60, -75, -84, -112],
    // H7
    [null, -38, -50, -70, -78, -114],
  ];

  // Per-tone overrides for H4..H7 on E4/F4/G4/A4/H4
  static const List<double> _ovH4 = [
    -52,
    -62,
    -72,
    -82,
    -92,
    -102,
    -112,
    -122,
    -132
  ];
  static const List<double> _ovH5 = [-62, -72, -82, -92, -102, -112];
  static const List<double> _ovH6 = [-72, -82, -92, -102, -112];
  static const List<double> _ovH7 = [-82, -92, -102, -112, -122];
  static const Set<String> _tonesWithOverrides = {"E4", "F4", "G4", "A4", "H4"};

  // Attack sweep defaults (identical to index.html's defaults)
  static const double _fxStartHz = 12000;
  static const double _fxEndHz = 3000;
  static const int _fxMs = 120;

  // Strike defaults (same as page): muted by default (−80 dB)
  static const int _strikeMs = 120;
  static const double _strikeLo = 35;
  static const double _strikeHi = 1600;
  static const double _strikeDb = -80;

  // Inharmonicity B ×1e-4 and detune cents (page defaults)
  static const double _inhBX1e4 = 2.0;
  static const double _detuneCents = 2.0;

  // 130 Hz → 20 s, 500 Hz → 7 s (linear map)
  static double _fundToSecs(double f) {
    final x = f.clamp(130.0, 500.0);
    return 20 + (x - 130.0) * (-13.0 / 370.0);
  }

  // -- WebAudio nodes/state --
  web.AudioContext? _ctx;
  web.GainNode? _destination; // master out
  bool _inited = false;
  bool _globalListenersAttached = false;
  int _contextRecreationCount = 0;
  static const int _maxContextRecreations = 3;

  /// Get the AudioContext, throwing if not initialized
  web.AudioContext get ctx {
    final c = _ctx;
    if (c == null) throw StateError('AudioContext not initialized');
    return c;
  }

  /// Get the destination gain node, throwing if not initialized
  web.GainNode get dest {
    final d = _destination;
    if (d == null) throw StateError('Destination not initialized');
    return d;
  }

  // Map to hold multiple active tones (Piano or Simple)
  final Map<String, _Nodes> _activeTones = {};

  @override
  Future<void> init() async {
    if (_inited) return; // Already initialized

    assert(kIsWeb, 'This engine is Web-only.');

    await _createAudioContext();
    _attachGlobalListeners();

    _inited = true;
  }

  /// Creates or recreates the AudioContext and destination
  Future<void> _createAudioContext() async {
    // Clean up old context if exists
    if (_ctx != null) {
      try {
        _destination?.disconnect();
        _ctx!.close();
      } catch (_) {}
    }

    _ctx = web.AudioContext(web.AudioContextOptions());
    _destination = ctx.createGain();
    dest.gain.setValueAtTime(1.0, ctx.currentTime);
    dest.connect(ctx.destination);

    // In modern browsers, audio may start suspended. Wait for resume.
    await _tryResumeContext();
  }

  /// Attaches global event listeners to automatically resume audio
  /// on any user interaction. This is critical for web audio reliability.
  void _attachGlobalListeners() {
    if (_globalListenersAttached) return;
    _globalListenersAttached = true;

    final document = web.window.document;

    // Resume audio on any user interaction
    final resumeOnInteraction = () {
      _tryResumeContext();
    }.toJS;

    // Multiple event types to catch all user interactions
    document.addEventListener('click', resumeOnInteraction);
    document.addEventListener('touchstart', resumeOnInteraction);
    document.addEventListener('touchend', resumeOnInteraction);
    document.addEventListener('keydown', resumeOnInteraction);
    document.addEventListener('mousedown', resumeOnInteraction);
    document.addEventListener('pointerdown', resumeOnInteraction);

    // Resume when tab becomes visible again
    document.addEventListener(
        'visibilitychange',
        (() {
          if (document.visibilityState == 'visible') {
            _tryResumeContext();
          }
        }).toJS);

    // Also try to resume on window focus
    web.window.addEventListener('focus', resumeOnInteraction);
  }

  /// Tries to resume the AudioContext. Returns true if context is running.
  Future<bool> _tryResumeContext() async {
    if (_ctx == null) return false;

    final state = ctx.state;
    if (state == 'running') return true;

    if (state == 'suspended') {
      try {
        await ctx.resume().toDart;
        return ctx.state == 'running';
      } catch (e) {
        // Fallback: try without await
        try {
          ctx.resume();
          await Future.delayed(const Duration(milliseconds: 20));
          return ctx.state == 'running';
        } catch (_) {}
      }
    }

    return false;
  }

  /// Ensures the AudioContext is in 'running' state.
  /// Web browsers suspend AudioContext after inactivity or without user gesture.
  /// This must be called before any audio playback attempt.
  /// If the context is stuck, it will try to recreate it.
  Future<void> _ensureContextRunning() async {
    if (_ctx == null) {
      await _createAudioContext();
      return;
    }

    // Try to resume the existing context
    if (await _tryResumeContext()) return;

    // If still suspended after trying, wait and retry
    await Future.delayed(const Duration(milliseconds: 50));
    if (await _tryResumeContext()) return;

    // If context is 'closed' or stuck, try to recreate it
    final state = ctx.state;
    if (state == 'closed' ||
        (state == 'suspended' &&
            _contextRecreationCount < _maxContextRecreations)) {
      _contextRecreationCount++;
      await _createAudioContext();
      // Clear active tones since we have a new context
      _activeTones.clear();
    }
  }

  @override
  void dispose() {
    _stopAllAudio(immediate: true);
    try {
      _destination?.disconnect();
    } catch (_) {}
    _ctx?.close();
  }

  @override
  bool isReady(String tone) => _toneFreqsA.containsKey(tone);

  @override
  int get preparedCount => _toneFreqsA.length;

  // --- Press: Piano mode, Simple mode, Flute mode, or Xylophone mode ---
  @override
  Future<void> onPress(String tone,
      {double volume = 1.0,
      bool useSimpleMode = false,
      bool useFluteMode = false,
      bool useXylophoneMode = false}) async {
    if (!isReady(tone)) return;

    // CRITICAL: Ensure context is running before ANY audio playback
    // Web browsers suspend AudioContext after inactivity or tab switch
    await _ensureContextRunning();

    // Stop any previous playback of this specific tone
    _stopTone(tone, immediate: true);

    if (useXylophoneMode) {
      // XYLOPHONE MODE: Percussive metallic tone with quick decay
      await _pressXylophone(tone, volume);
    } else if (useFluteMode) {
      // FLUTE MODE: Air column model with harmonics and breath noise
      await _pressFlute(tone, volume);
    } else if (useSimpleMode) {
      // SIMPLE MODE: Single sine wave
      await _pressSimple(tone, volume);
    } else {
      // PIANO MODE: EXACT ORIGINAL CODE
      await _pressPiano(tone, volume);
    }
  }

  // Simple mode press
  Future<void> _pressSimple(String tone, double volume) async {
    final freqsA = _toneFreqsA[tone];
    if (freqsA == null) return;

    final freq = freqsA[0]; // fundamental
    final t0 = ctx.currentTime;

    final osc = ctx.createOscillator()..type = 'sine';
    osc.frequency.setValueAtTime(freq, t0);

    final gain = ctx.createGain();
    gain.gain.setValueAtTime(0, t0);
    gain.gain.linearRampToValueAtTime(volume * 0.3, t0 + 0.01); // 10ms fade in

    osc.connect(gain);
    gain.connect(dest);

    osc.start(t0);

    _activeTones[tone] = _Nodes(
      startTime: t0,
      timeScale: 0.0,
      envs: [],
      partialGains: [],
      sumBus: null,
      lp: null,
      master: gain,
      sources: [osc],
      isSimple: true,
    );
  }

  // ============================================================
  // FLUTE MODE - Exact copy from index.html flute implementation
  // Stable air column model with harmonics and breath noise
  // ============================================================
  Future<void> _pressFlute(String tone, double volume) async {
    final freqsA = _toneFreqsA[tone];
    if (freqsA == null) return;

    final f0 = freqsA[0]; // fundamental frequency
    final t0 = ctx.currentTime;

    // Master envelope (steady airflow, no wobble) - exactly like index.html
    final envelope = ctx.createGain();
    envelope.gain.setValueAtTime(0, t0);
    envelope.gain
        .linearRampToValueAtTime(0.75 * volume, t0 + 0.03); // 30ms attack
    envelope.connect(dest);

    // Gentle resonance shaping - bandpass filter
    final filter = ctx.createBiquadFilter();
    filter.type = 'bandpass';
    filter.frequency.setValueAtTime(math.max(900, f0 * 2), t0);
    filter.Q.setValueAtTime(0.6, t0);
    filter.connect(envelope);

    // Harmonics: fundamental + 4 overtones - EXACTLY like index.html
    final harmonics = [
      {'mult': 1.0, 'amp': 1.0},
      {'mult': 2.0, 'amp': 0.35},
      {'mult': 3.0, 'amp': 0.20},
      {'mult': 4.0, 'amp': 0.10},
      {'mult': 5.0, 'amp': 0.05},
    ];

    final srcs = <web.AudioScheduledSourceNode>[];

    for (final h in harmonics) {
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();

      osc.type = 'sine';
      osc.frequency.setValueAtTime(f0 * (h['mult'] as double), t0);
      gain.gain.setValueAtTime((h['amp'] as double) * 0.4, t0);

      osc.connect(gain);
      gain.connect(filter);

      osc.start(t0);
      srcs.add(osc);
    }

    // Breath noise (steady, with smooth fade-in like real instrument)
    final noiseSource = ctx.createBufferSource();
    noiseSource.buffer = _createNoiseBuffer(1.0); // 1 second buffer
    noiseSource.loop = true;

    final noiseFilter = ctx.createBiquadFilter();
    noiseFilter.type = 'bandpass';
    noiseFilter.frequency.setValueAtTime(2500, t0);
    noiseFilter.Q.setValueAtTime(0.9, t0);

    final noiseGain = ctx.createGain();
    // Smooth fade-in for breath noise - matches the 30ms attack of the master envelope
    noiseGain.gain.setValueAtTime(0, t0);
    noiseGain.gain
        .linearRampToValueAtTime(0.06, t0 + 0.03); // 30ms smooth fade-in

    noiseSource.connect(noiseFilter);
    noiseFilter.connect(noiseGain);
    noiseGain.connect(filter);

    noiseSource.start(t0);
    srcs.add(noiseSource);

    _activeTones[tone] = _Nodes(
      startTime: t0,
      timeScale: 0.0,
      envs: [],
      partialGains: [],
      sumBus: null,
      lp: null,
      master: envelope,
      sources: srcs,
      isSimple: false,
      isFlute: true,
    );
  }

  // ============================================================
  // XYLOPHONE MODE - Synthesized metallic percussive sound
  // Characteristics: fast attack, quick decay, bright metallic timbre
  // Uses slightly inharmonic partials for metallic character
  // ============================================================
  Future<void> _pressXylophone(String tone, double volume) async {
    final freqsA = _toneFreqsA[tone];
    if (freqsA == null) return;

    final f0 = freqsA[0]; // fundamental frequency
    final t0 = ctx.currentTime;

    // Xylophone decay time varies with pitch (higher = shorter)
    // Low notes: ~1.5s, high notes: ~0.6s
    final decayTime = 1.5 - (f0 - 130) / (500 - 130) * 0.9;
    final clampedDecay = decayTime.clamp(0.6, 1.5);

    // Master gain with percussive envelope (fast attack, exponential decay)
    final master = ctx.createGain();
    final targetVol = volume * 0.8;
    master.gain.setValueAtTime(0, t0);
    master.gain.linearRampToValueAtTime(
        targetVol, t0 + 0.002); // 2ms attack (percussive)
    master.gain.exponentialRampToValueAtTime(
        0.001, t0 + clampedDecay); // decay to silence

    master.connect(dest);

    // High-pass filter to remove low rumble and add brightness
    final hp = ctx.createBiquadFilter();
    hp.type = 'highpass';
    hp.frequency.setValueAtTime(f0 * 0.5, t0);
    hp.Q.setValueAtTime(0.5, t0);
    hp.connect(master);

    // Slight resonance peak for metallic character
    final resonance = ctx.createBiquadFilter();
    resonance.type = 'peaking';
    resonance.frequency.setValueAtTime(f0 * 3, t0);
    resonance.Q.setValueAtTime(2.0, t0);
    resonance.gain.setValueAtTime(3.0, t0);
    resonance.connect(hp);

    final srcs = <web.AudioScheduledSourceNode>[];

    // Xylophone harmonics: fundamental + slightly inharmonic overtones
    // Real xylophones have partials at 1, 3, 6, etc. (not strictly harmonic)
    // We use slight stretching for metallic timbre
    final harmonics = [
      {'mult': 1.0, 'amp': 1.0, 'decay': 1.0}, // Fundamental
      {'mult': 3.0, 'amp': 0.5, 'decay': 0.7}, // 3rd harmonic (strong)
      {'mult': 6.0, 'amp': 0.25, 'decay': 0.5}, // 6th (slightly inharmonic)
      {'mult': 9.1, 'amp': 0.12, 'decay': 0.4}, // Stretched 9th
      {'mult': 12.2, 'amp': 0.06, 'decay': 0.3}, // Stretched 12th
    ];

    for (final h in harmonics) {
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();

      // Triangle wave for softer, more wooden attack character
      // (can use 'sine' for purer metallic sound)
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(f0 * (h['mult'] as double), t0);

      // Each partial has its own decay envelope
      final partialAmp = (h['amp'] as double) * 0.6;
      final partialDecay = clampedDecay * (h['decay'] as double);
      gain.gain.setValueAtTime(0, t0);
      gain.gain.linearRampToValueAtTime(partialAmp, t0 + 0.002);
      gain.gain.exponentialRampToValueAtTime(0.001, t0 + partialDecay);

      osc.connect(gain);
      gain.connect(resonance);

      osc.start(t0);
      // Schedule stop slightly after decay to clean up
      osc.stop(t0 + clampedDecay + 0.1);
      srcs.add(osc);
    }

    // Attack transient - short burst of noise for "mallet strike" sound
    final strikeNoise = ctx.createBufferSource();
    strikeNoise.buffer = _createNoiseBuffer(0.05); // 50ms noise buffer

    final strikeBp = ctx.createBiquadFilter();
    strikeBp.type = 'bandpass';
    strikeBp.frequency
        .setValueAtTime(f0 * 4, t0); // Centered around 4th harmonic
    strikeBp.Q.setValueAtTime(1.5, t0);

    final strikeGain = ctx.createGain();
    strikeGain.gain.setValueAtTime(0.15, t0);
    strikeGain.gain
        .exponentialRampToValueAtTime(0.001, t0 + 0.03); // 30ms strike

    strikeNoise.connect(strikeBp);
    strikeBp.connect(strikeGain);
    strikeGain.connect(master);

    strikeNoise.start(t0);
    srcs.add(strikeNoise);

    _activeTones[tone] = _Nodes(
      startTime: t0,
      timeScale: 0.0,
      envs: [],
      partialGains: [],
      sumBus: null,
      lp: null,
      master: master,
      sources: srcs,
      isSimple: false,
      isFlute: false,
      isXylophone: true,
    );

    // Auto-release after decay (xylophone doesn't sustain)
    Future.delayed(Duration(milliseconds: (clampedDecay * 1000).toInt() + 100),
        () {
      _stopTone(tone, immediate: true);
    });
  }

  // Create noise buffer for flute breath sound - EXACTLY like index.html
  web.AudioBuffer _createNoiseBuffer(double duration) {
    final context = ctx;
    final sampleRate = context.sampleRate.toInt();
    final length = (sampleRate * duration).toInt();
    final buffer = context.createBuffer(1, length, context.sampleRate);
    final data = buffer.getChannelData(0);

    final rnd = math.Random();
    for (var i = 0; i < length; i++) {
      final v = rnd.nextDouble() * 2.0 - 1.0; // -1..+1
      jsu.setProperty<num>(data, i, v);
    }

    return buffer;
  }

  // Piano mode press - EXACT COPY OF ORIGINAL
  Future<void> _pressPiano(String tone, double volume) async {
    final freqsA = _toneFreqsA[tone]!;
    final fundA = freqsA[0];
    final mappedSecs = _fundToSecs(fundA);

    // Build per-partial per-second linear envelopes from dB arrays + overrides.
    final envs = _buildEnvLinear(tone);
    final baseN = envs[0].length - 1; // 1..N used
    final timeScale = mappedSecs / baseN;

    // Sum bus → attack LP (exponential) → master micro-fade → destination
    final sumBus = ctx.createGain()..gain.setValueAtTime(1, ctx.currentTime);
    final lp = ctx.createBiquadFilter()
      ..type = 'lowpass'
      ..frequency.setValueAtTime(_fxStartHz, ctx.currentTime)
      ..Q.setValueAtTime(0.7, ctx.currentTime);

    sumBus.connect(lp);

    final master = ctx.createGain();
    // micro-fade in (0 → 0.9 in 5ms), exactly like index.html, with volume applied
    final t0 = ctx.currentTime;
    final targetVolume = 0.9 * volume.clamp(0.0, 1.0);
    master.gain.setValueAtTime(0, t0);
    master.gain.linearRampToValueAtTime(targetVolume, t0 + 0.005);

    lp.connect(master);
    master.connect(dest);

    // Attack sweep (exponential) identical timing
    lp.frequency.setValueAtTime(_fxStartHz, t0);
    lp.frequency.exponentialRampToValueAtTime(
      math.max(50, _fxEndHz),
      t0 + _fxMs / 1000.0,
    );

    // Create partial oscillators: for each harmonic i => A and B (+0.5 Hz)
    final partGains = <web.AudioParam>[];
    final srcs = <web.AudioScheduledSourceNode>[];

    final inhB = _inhBX1e4 * 1e-4;
    double applyInharm(double base, int idx) {
      final n = (idx == 0 ? 1.0 : (idx + 1).toDouble());
      final factor = math.sqrt(1 + inhB * n * n);
      // Detune only harmonics (not Fund), random ±detuneCents
      final cents = (idx > 0)
          ? ((math.Random().nextDouble() * 2 - 1) * _detuneCents)
          : 0.0;
      return base * factor * math.pow(2, cents / 1200.0);
    }

    for (int i = 0; i < 8; i++) {
      final g = ctx.createGain()..gain.setValueAtTime(0, t0);
      final oscA = ctx.createOscillator()..type = 'sine';
      final oscB = ctx.createOscillator()..type = 'sine';

      final fa = applyInharm(freqsA[i], i);
      final fb = applyInharm(freqsA[i] + 0.5, i);

      oscA.frequency.setValueAtTime(fa, t0);
      oscB.frequency.setValueAtTime(fb, t0);

      oscA.connect(g);
      oscB.connect(g);
      g.connect(sumBus);

      oscA.start(t0);
      oscB.start(t0);

      partGains.add(g.gain);
      srcs.addAll([oscA, oscB]);
    }

    // Schedule envelopes exactly like index.html (start immediately)
    final start = ctx.currentTime;
    for (int i = 0; i < 8; i++) {
      _scheduleScaledEnvelope(partGains[i], envs[i], start, timeScale);
    }

    // Strike (noise burst) – identical to index.html (muted by default @ -80 dB)
    final strike = _playStrike(
      after: lp,
      ms: _strikeMs,
      loHz: _strikeLo,
      hiHz: _strikeHi,
      dB: _strikeDb,
    );
    if (strike != null) srcs.add(strike);

    _activeTones[tone] = _Nodes(
      startTime: start,
      timeScale: timeScale,
      envs: envs,
      partialGains: partGains,
      sumBus: sumBus,
      lp: lp,
      master: master,
      sources: srcs,
      isSimple: false,
    );
  }

  // --- Release: different handling for Simple, Flute, vs Piano ---
  @override
  Future<void> onRelease(String tone) async {
    final n = _activeTones[tone];
    if (n == null) return;

    if (n.isSimple) {
      // Simple mode: 500ms fade out
      final now = ctx.currentTime;
      n.master.gain.cancelScheduledValues(now);
      n.master.gain.setValueAtTime(n.master.gain.value, now);
      n.master.gain.exponentialRampToValueAtTime(0.001, now + 0.5);

      final stopAt = now + 0.6;
      for (final s in n.sources) {
        try {
          s.stop(stopAt);
        } catch (_) {}
      }

      Future.delayed(Duration(milliseconds: 650), () {
        _stopTone(tone, immediate: true);
      });
    } else if (n.isFlute) {
      // Flute mode: 60ms fade out - EXACTLY like index.html stopSound()
      final now = ctx.currentTime;
      n.master.gain.cancelScheduledValues(now);
      n.master.gain.linearRampToValueAtTime(0, now + 0.06); // 60ms fade out

      final stopAt = now + 0.07;
      for (final s in n.sources) {
        try {
          s.stop(stopAt);
        } catch (_) {}
      }

      Future.delayed(Duration(milliseconds: 100), () {
        _stopTone(tone, immediate: true);
      });
    } else {
      // Piano mode: compress remaining envelope to 2s (EXACT ORIGINAL)
      final now = ctx.currentTime;
      double maxSpan = 0.0;

      for (int i = 0; i < n.partialGains.length; i++) {
        final span = _compressRemainderTo2s(
          n.partialGains[i],
          n.envs[i],
          n.startTime,
          now,
          n.timeScale,
        );
        if (span > maxSpan) maxSpan = span;
      }

      // schedule stop a bit after the longest compressed span
      final stopAt = now + math.max(2.0, maxSpan) + 0.2;
      for (final s in n.sources) {
        try {
          s.stop(stopAt);
        } catch (_) {}
      }

      // Let ramps finish, then nuke the graph
      Future.delayed(
          Duration(
            milliseconds: ((stopAt - ctx.currentTime) * 1000).ceil(),
          ), () {
        _stopTone(tone, immediate: true);
      });
    }
  }

  // --- Custom Harmonics for educational exercises ---
  // Nodes for custom harmonics playback
  List<web.OscillatorNode>? _customHarmonicOscillators;
  web.GainNode? _customHarmonicMaster;

  @override
  Future<void> playCustomHarmonics(
      double baseFrequency, List<double> harmonicLevels,
      {double volume = 0.7, int durationMs = 1500}) async {
    // Stop any existing custom harmonics
    stopCustomHarmonics();

    // CRITICAL: Ensure context is running before ANY audio playback
    await _ensureContextRunning();

    final t0 = ctx.currentTime;

    // Create master gain for overall volume control
    _customHarmonicMaster = ctx.createGain();
    _customHarmonicMaster!.gain.setValueAtTime(0, t0);
    _customHarmonicMaster!.gain
        .linearRampToValueAtTime(volume * 0.25, t0 + 0.02); // 20ms fade in
    _customHarmonicMaster!.connect(dest);

    _customHarmonicOscillators = [];

    // Create oscillators for each harmonic
    for (int i = 0; i < harmonicLevels.length && i < 8; i++) {
      final level = harmonicLevels[i];
      if (level < 0.01) continue; // Skip nearly silent harmonics

      final freq = baseFrequency *
          (i + 1); // i=0 is fundamental, i=1 is 2nd harmonic, etc.

      final osc = ctx.createOscillator()..type = 'sine';
      osc.frequency.setValueAtTime(freq, t0);

      // Individual gain for this harmonic
      final gain = ctx.createGain();
      gain.gain.setValueAtTime(level, t0);

      osc.connect(gain);
      gain.connect(_customHarmonicMaster!);
      osc.start(t0);

      _customHarmonicOscillators!.add(osc);
    }

    // Schedule automatic stop with fade out
    final fadeOutStart = t0 + (durationMs / 1000.0) - 0.1;
    final stopTime = t0 + (durationMs / 1000.0);

    _customHarmonicMaster!.gain.setValueAtTime(volume * 0.25, fadeOutStart);
    _customHarmonicMaster!.gain.linearRampToValueAtTime(0.001, stopTime);

    // Schedule oscillator stops
    for (final osc in _customHarmonicOscillators!) {
      try {
        osc.stop(stopTime + 0.05);
      } catch (_) {}
    }

    // Clean up after playback
    Future.delayed(Duration(milliseconds: durationMs + 100), () {
      stopCustomHarmonics();
    });
  }

  @override
  void stopCustomHarmonics() {
    if (_customHarmonicOscillators != null) {
      for (final osc in _customHarmonicOscillators!) {
        try {
          osc.stop();
          osc.disconnect();
        } catch (_) {}
      }
      _customHarmonicOscillators = null;
    }
    if (_customHarmonicMaster != null) {
      try {
        _customHarmonicMaster!.disconnect();
      } catch (_) {}
      _customHarmonicMaster = null;
    }
    // Also stop breath noise if playing
    _stopBreathNoise();
  }

  // Breath noise nodes
  web.AudioBufferSourceNode? _breathNoiseSource;
  web.GainNode? _breathNoiseGain;

  void _stopBreathNoise() {
    if (_breathNoiseSource != null) {
      try {
        _breathNoiseSource!.stop();
        _breathNoiseSource!.disconnect();
      } catch (_) {}
      _breathNoiseSource = null;
    }
    if (_breathNoiseGain != null) {
      try {
        _breathNoiseGain!.disconnect();
      } catch (_) {}
      _breathNoiseGain = null;
    }
  }

  @override
  Future<void> playCustomHarmonicsWithEffects(
      double baseFrequency, List<double> harmonicLevels,
      {AudioEffectOptions effects = const AudioEffectOptions(),
      double volume = 0.7,
      int durationMs = 1500,
      bool sustained = false}) async {
    // Stop any existing custom harmonics
    stopCustomHarmonics();

    // CRITICAL: Ensure context is running before ANY audio playback
    await _ensureContextRunning();

    final t0 = ctx.currentTime;
    // For sustained mode (durationMs == 0 and sustained == true), use a very long duration
    // The sound will play until stopCustomHarmonics() is called
    final effectiveDurationMs = (sustained && durationMs == 0)
        ? 60000
        : durationMs; // 60 seconds max for sustained
    final durationSec = effectiveDurationMs / 1000.0;
    final isSustainedMode = sustained && durationMs == 0;

    // === SETUP AUDIO CHAIN ===
    // The chain is: oscillators -> individual gains -> (optional filter) -> master -> destination

    // Create master gain for overall volume control
    _customHarmonicMaster = ctx.createGain();
    _customHarmonicMaster!.gain.setValueAtTime(0, t0);
    _customHarmonicMaster!.gain
        .linearRampToValueAtTime(volume * 0.35, t0 + 0.03); // 30ms fade in

    // Optional attack sweep filter (piano effect)
    web.BiquadFilterNode? attackFilter;
    if (effects.attackSweep) {
      attackFilter = ctx.createBiquadFilter();
      attackFilter.type = 'lowpass';
      attackFilter.frequency.setValueAtTime(effects.attackSweepStart, t0);
      attackFilter.frequency.exponentialRampToValueAtTime(
        math.max(50, effects.attackSweepEnd),
        t0 + effects.attackSweepMs / 1000.0,
      );
      attackFilter.Q.setValueAtTime(0.7, t0);
      _customHarmonicMaster!.connect(attackFilter);
      attackFilter.connect(dest);
    } else {
      _customHarmonicMaster!.connect(dest);
    }

    _customHarmonicOscillators = [];

    // Inharmonicity coefficient (piano string stiffness)
    final inhB = effects.inharmonicity ? effects.inharmonicityB * 1e-4 : 0.0;

    // === CREATE OSCILLATORS ===
    for (int i = 0; i < harmonicLevels.length && i < 8; i++) {
      final level = harmonicLevels[i];
      if (level < 0.005) continue; // Skip nearly silent harmonics

      // Calculate base frequency for this harmonic
      final n = i + 1; // n=1 for fundamental, n=2 for first overtone, etc.
      double baseFreq = baseFrequency * n;

      // Apply inharmonicity (piano string stiffness): f_n = n * f0 * sqrt(1 + B*n^2)
      if (effects.inharmonicity) {
        final factor = math.sqrt(1 + inhB * n * n);
        baseFreq = baseFrequency * n * factor;
      }

      // Small random detune for richness (only on overtones)
      // Use deterministic detune based on harmonic index for stable beating
      double detuneA = 0.0;
      double detuneB = 0.0;
      if (effects.inharmonicity && i > 0) {
        // Deterministic detune: alternating ± based on index for consistent sound
        detuneA = ((i % 2 == 0) ? 1 : -1) * 2.0; // ±2 cents
        detuneB = ((i % 2 == 0) ? -1 : 1) * 2.0; // opposite of A
      }

      final freqA = baseFreq * math.pow(2, detuneA / 1200);

      // Individual gain for this harmonic
      // When beating is enabled, we use two oscillators so each gets half amplitude
      final gain = ctx.createGain();
      final gainPerOsc = effects.beating ? level * 0.25 : level * 0.5;
      gain.gain.setValueAtTime(gainPerOsc, t0);

      // === OSCILLATOR A (main) ===
      final oscA = ctx.createOscillator()..type = 'sine';
      oscA.frequency.setValueAtTime(freqA, t0);
      oscA.connect(gain);
      oscA.start(t0);
      _customHarmonicOscillators!.add(oscA);

      // === OSCILLATOR B (beating/Schwebung effect - +0.5 Hz offset like real piano) ===
      // This creates the characteristic "wobble" sound of a piano
      // The A and B oscillators interfere to create amplitude modulation at beatingOffset Hz
      if (effects.beating) {
        // Apply inharmonicity to B frequency as well, then add beating offset
        final freqB =
            (baseFreq * math.pow(2, detuneB / 1200)) + effects.beatingOffset;

        // Create separate gain for osc B to match osc A amplitude
        final gainB = ctx.createGain();
        gainB.gain.setValueAtTime(gainPerOsc, t0);

        final oscB = ctx.createOscillator()..type = 'sine';
        oscB.frequency.setValueAtTime(freqB, t0);
        oscB.connect(gainB);
        gainB.connect(_customHarmonicMaster!);
        oscB.start(t0);
        _customHarmonicOscillators!.add(oscB);
      }

      gain.connect(_customHarmonicMaster!);
    }

    // === BREATH NOISE (flute effect) ===
    if (effects.breathNoise) {
      _breathNoiseSource = ctx.createBufferSource();
      _breathNoiseSource!.buffer = _createNoiseBuffer(durationSec + 0.5);
      _breathNoiseSource!.loop = true;

      // Bandpass filter for breath character (centered around 2500 Hz like flute)
      final noiseFilter = ctx.createBiquadFilter();
      noiseFilter.type = 'bandpass';
      noiseFilter.frequency.setValueAtTime(2500, t0);
      noiseFilter.Q.setValueAtTime(0.9, t0);

      _breathNoiseGain = ctx.createGain();
      _breathNoiseGain!.gain.setValueAtTime(0, t0);
      _breathNoiseGain!.gain.linearRampToValueAtTime(
          effects.breathNoiseLevel * volume, t0 + 0.03);

      _breathNoiseSource!.connect(noiseFilter);
      noiseFilter.connect(_breathNoiseGain!);

      // Connect to either the attack filter or directly to destination
      if (attackFilter != null) {
        _breathNoiseGain!.connect(attackFilter);
      } else {
        _breathNoiseGain!.connect(dest);
      }

      _breathNoiseSource!.start(t0);
    }

    // === SCHEDULE FADE OUT AND STOP (only for non-sustained mode) ===
    if (!isSustainedMode) {
      final fadeOutStart = t0 + durationSec - 0.1;
      final stopTime = t0 + durationSec;

      _customHarmonicMaster!.gain.setValueAtTime(volume * 0.35, fadeOutStart);
      _customHarmonicMaster!.gain.linearRampToValueAtTime(0.001, stopTime);

      if (effects.breathNoise && _breathNoiseGain != null) {
        _breathNoiseGain!.gain
            .setValueAtTime(effects.breathNoiseLevel * volume, fadeOutStart);
        _breathNoiseGain!.gain.linearRampToValueAtTime(0.001, stopTime);
      }

      // Schedule oscillator stops
      for (final osc in _customHarmonicOscillators!) {
        try {
          osc.stop(stopTime + 0.05);
        } catch (_) {}
      }

      if (_breathNoiseSource != null) {
        try {
          _breathNoiseSource!.stop(stopTime + 0.05);
        } catch (_) {}
      }

      // Clean up after playback
      Future.delayed(Duration(milliseconds: effectiveDurationMs + 150), () {
        stopCustomHarmonics();
      });
    }
    // For sustained mode: no automatic scheduling, stopCustomHarmonics() must be called manually
  }

  // --- Keyed Custom Harmonics (multiple can play simultaneously) ---
  final Map<String, List<web.OscillatorNode>> _keyedOscillators = {};
  final Map<String, web.GainNode> _keyedGains = {};
  // Generation per key: stop() increments it so in-flight play() won't add oscillators after stop
  final Map<String, int> _keyedPlayGeneration = {};

  @override
  Future<void> playKeyedCustomHarmonic(
      String key, double baseFrequency, List<double> harmonicLevels,
      {double volume = 0.7}) async {
    // Stop existing harmonic with this key if any
    stopKeyedCustomHarmonic(key);

    final gen = (_keyedPlayGeneration[key] ?? 0) + 1;
    _keyedPlayGeneration[key] = gen;

    // Ensure context is running (async - stop may be called before this completes)
    await _ensureContextRunning();

    // If stop was called for this key, generation will have changed; do not add oscillators
    if (_keyedPlayGeneration[key] != gen) return;

    final ctx = _ctx;
    if (ctx == null) return;

    final t0 = ctx.currentTime;
    final oscillators = <web.OscillatorNode>[];

    // Create master gain for this keyed harmonic
    final master = ctx.createGain();
    master.gain.setValueAtTime(0, t0);
    master.gain
        .linearRampToValueAtTime(volume * 0.35, t0 + 0.005); // 5ms fade in
    master.connect(ctx.destination);

    // Create oscillators for each harmonic
    for (int i = 0; i < harmonicLevels.length && i < 8; i++) {
      final level = harmonicLevels[i];
      if (level < 0.01) continue;

      final freq = baseFrequency * (i + 1);
      final osc = ctx.createOscillator();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(freq, t0);

      final gain = ctx.createGain();
      gain.gain.setValueAtTime(level, t0);

      osc.connect(gain);
      gain.connect(master);
      osc.start(t0);

      oscillators.add(osc);
    }

    if (_keyedPlayGeneration[key] != gen) {
      for (final osc in oscillators) {
        try {
          osc.stop();
          osc.disconnect();
        } catch (_) {}
      }
      try {
        master.disconnect();
      } catch (_) {}
      return;
    }
    _keyedOscillators[key] = oscillators;
    _keyedGains[key] = master;
  }

  @override
  void stopKeyedCustomHarmonic(String key) {
    _keyedPlayGeneration[key] = (_keyedPlayGeneration[key] ?? 0) + 1;
    final oscillators = _keyedOscillators[key];
    final master = _keyedGains[key];

    if (oscillators != null) {
      for (final osc in oscillators) {
        try {
          osc.stop();
          osc.disconnect();
        } catch (_) {}
      }
      _keyedOscillators.remove(key);
    }

    if (master != null) {
      try {
        master.disconnect();
      } catch (_) {}
      _keyedGains.remove(key);
    }
  }

  @override
  void stopAllKeyedCustomHarmonics() {
    _keyedPlayGeneration.clear();
    for (final oscillators in _keyedOscillators.values) {
      for (final osc in oscillators) {
        try {
          osc.stop();
          osc.disconnect();
        } catch (_) {}
      }
    }
    _keyedOscillators.clear();
    for (final master in _keyedGains.values) {
      try {
        master.disconnect();
      } catch (_) {}
    }
    _keyedGains.clear();
  }

  @override
  void stopAllAudio() {
    // Stop all keyed custom harmonics
    stopAllKeyedCustomHarmonics();

    // Stop custom harmonics (preset sounds)
    stopCustomHarmonics();

    // Stop all active piano/instrument tones
    for (final info in _activeTones.values) {
      try {
        for (final src in info.sources) {
          src.stop();
          src.disconnect();
        }
        info.master.disconnect();
      } catch (_) {}
    }
    _activeTones.clear();
  }

  // ---- helpers (mirrored behavior from piano_audio_engine_web.dart) ----

  // Build 8 linear envelopes (1..N used) from default dB arrays + E4/F4/G4/A4/H4 overrides
  static List<List<double>> _buildEnvLinear(String tone) {
    // deep copy
    final base = _dbSeries8.map((col) => List<double?>.from(col)).toList();

    if (_tonesWithOverrides.contains(tone)) {
      // target columns 4..7 → override with provided arrays
      final overrides = [_ovH4, _ovH5, _ovH6, _ovH7];
      for (int hCol = 4; hCol <= 7; hCol++) {
        final vals = overrides[hCol - 4];
        if (base[hCol].length < vals.length + 1) {
          base[hCol].length = vals.length + 1;
        }
        for (int i = 1; i <= vals.length; i++) {
          base[hCol][i] = vals[i - 1];
        }
      }
    }

    // Convert dB→linear; missing → 0. Keep index 0 unused.
    return base.map((col) {
      final N = col.length - 1;
      final out = List<double>.filled(N + 1, 0.0);
      for (int i = 1; i <= N; i++) {
        final v = col[i];
        out[i] = (v == null)
            ? 0.0
            : math.pow(10.0, v / 20.0).toDouble().clamp(0.0, 1.0);
      }
      return out;
    }).toList(growable: false);
  }

  // Exactly like the page: anti-click microfade to first point, then linear ramps at scaled times
  void _scheduleScaledEnvelope(
    web.AudioParam gainParam,
    List<double> values,
    double startTime,
    double scale,
  ) {
    final N = values.length - 1;
    final t0 = startTime;
    final v1 = values[1];

    gainParam.cancelScheduledValues(0);
    gainParam.setValueAtTime(0, t0); // start at silence
    gainParam.linearRampToValueAtTime(v1, t0 + 0.005); // 5ms micro-fade

    for (int T = 2; T <= N; T++) {
      final v = values[T];
      final tScaled = t0 + scale * T;
      gainParam.linearRampToValueAtTime(v, tScaled);
    }

    final tend = t0 + scale * N;
    gainParam.setTargetAtTime(0, tend + 0.02, 0.05); // gentle tail
  }

  // Envelope value at original time coordinate pOrig (piecewise linear interp)
  static double _envValueAt(List<double> values, double pOrig) {
    final N = values.length - 1;
    if (pOrig <= 0) return values[1];
    if (pOrig >= N) return values[N];
    if (pOrig < 2) {
      final t = pOrig / 2.0;
      final v1 = values[1], v2 = values[2];
      return v1 + (v2 - v1) * t;
    }
    final k = math.min(N - 1, pOrig.floor());
    final vA = values[k], vB = values[k + 1];
    final t = pOrig - k;
    return vA + (vB - vA) * t;
  }

  // Compress remaining original envelope (from current pOrig) into 2 seconds
  // Returns the scheduled span (seconds) after "now".
  double _compressRemainderTo2s(
    web.AudioParam gParam,
    List<double> values,
    double startTime,
    double now,
    double scale,
  ) {
    final N = values.length - 1;
    final pOrig = ((now - startTime) / scale).clamp(0.0, N.toDouble());
    if (pOrig >= N) {
      gParam.cancelScheduledValues(now);
      gParam.setTargetAtTime(0, now, 0.03);
      return 0;
    }

    final vNow = _envValueAt(values, pOrig);
    final remainOrig = N - pOrig;
    final factor = 2.0 / remainOrig; // seconds per original 1 unit

    gParam.cancelScheduledValues(now);
    gParam.setValueAtTime(vNow, now);

    double last = now;
    // schedule remaining knots linearly
    for (double T = (pOrig < 2 ? 2 : pOrig.ceilToDouble()); T <= N; T += 1) {
      final tNew = now + (T - pOrig) * factor;
      final v = values[T.toInt()];
      gParam.linearRampToValueAtTime(v, tNew);
      last = tNew;
    }
    gParam.setTargetAtTime(0, last + 0.02, 0.05);
    return (last - now);
  }

  // Strike: white-noise → HP → LP → Gain(dB), identical to index.html
  web.AudioBufferSourceNode? _playStrike({
    required web.AudioNode after,
    required int ms,
    required double loHz,
    required double hiHz,
    required double dB,
  }) {
    if (dB <= -60 || ms <= 0) return null; // muted by default like the page

    final context = ctx; // Use safe getter
    final durSec = math.min(1.0, math.max(0.01, ms / 1000.0));
    final len = math.max(1, (context.sampleRate * durSec).floor());

    // Create 1-channel buffer and fill with white noise
    final buf = context.createBuffer(1, len, context.sampleRate);
    final data = buf.getChannelData(0); // JSFloat32Array

    // Fill using js_util.setProperty to avoid JS typed array operator issues
    final rnd = math.Random();
    for (var i = 0; i < len; i++) {
      final v = rnd.nextDouble() * 2.0 - 1.0; // -1..+1
      jsu.setProperty<num>(data, i, v);
    }

    final src = context.createBufferSource();
    src.buffer = buf;

    // HP -> LP chain like in the page
    final hp = context.createBiquadFilter()
      ..type = 'highpass'
      ..frequency.setValueAtTime(math.max(20, loHz), context.currentTime);

    final lp = context.createBiquadFilter()
      ..type = 'lowpass'
      ..frequency.setValueAtTime(
          math.max(hp.frequency.value + 1, hiHz), context.currentTime);

    // Gain convert dB -> linear
    final g = context.createGain()
      ..gain.setValueAtTime(_dbToLinear(dB), context.currentTime);

    // Connect: src -> hp -> lp -> g -> (after)
    src.connect(hp);
    hp.connect(lp);
    lp.connect(g);
    g.connect(after);

    // Start/stop per duration
    final t = context.currentTime;
    src.start(t);
    src.stop(t + durSec + 0.01);

    return src;
  }

  static double _dbToLinear(double db) =>
      math.max(0.0, math.pow(10.0, db / 20.0).toDouble());

  void _stopTone(String tone, {required bool immediate}) {
    final n = _activeTones[tone];
    if (n == null) return;

    try {
      final now = ctx.currentTime;
      if (!immediate) {
        n.master.gain.setTargetAtTime(0, now, 0.03);
      }
      for (final s in n.sources) {
        try {
          s.stop(now + 0.06);
        } catch (_) {}
      }
    } catch (_) {}
    // Disconnect
    try {
      n.master.disconnect();
    } catch (_) {}
    if (n.lp != null) {
      try {
        n.lp!.disconnect();
      } catch (_) {}
    }
    if (n.sumBus != null) {
      try {
        n.sumBus!.disconnect();
      } catch (_) {}
    }

    _activeTones.remove(tone);
  }

  void _stopAllAudio({required bool immediate}) {
    final tonesToStop = List<String>.from(_activeTones.keys);
    for (final tone in tonesToStop) {
      _stopTone(tone, immediate: immediate);
    }
  }
}

class _Nodes {
  final double startTime;
  final double timeScale;
  final List<List<double>> envs;
  final List<web.AudioParam> partialGains;
  final web.GainNode? sumBus;
  final web.BiquadFilterNode? lp;
  final web.GainNode master;
  final List<web.AudioScheduledSourceNode> sources;
  final bool isSimple;
  final bool isFlute;
  final bool isXylophone;

  _Nodes({
    required this.startTime,
    required this.timeScale,
    required this.envs,
    required this.partialGains,
    required this.sumBus,
    required this.lp,
    required this.master,
    required this.sources,
    this.isSimple = false,
    this.isFlute = false,
    this.isXylophone = false,
  });
}
