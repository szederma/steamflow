// lib/instruments/unified_audio_engine_mobile.dart
//
// Unified audio engine supporting BOTH Piano and Simple modes
// Piano mode: EXACT copy of piano_audio_engine_mobile.dart (no changes to sound!)
// Simple mode: Basic sine wave
//
// Uses single FlutterPcmSound instance to avoid conflicts
// Tuned for minimal latency: 48 kHz, 64-frame chunks, small feed threshold

import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';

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

// ---------- Tone tables (from index.html) ----------
const Map<String, List<double>> _toneFreqsA = {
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

// DEFAULT_SERIES_8 dB tables: 8 partials (Fund..H7). Index 1..N used.
const List<List<double?>> _dbSeries8 = [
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
  [
    null,
    -36,
    -52,
    -80,
    -74,
    -89,
    -102,
    null,
    null,
    null,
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
  [
    null,
    -35,
    -60,
    -75,
    -84,
    -112,
    null,
    null,
    null,
    null,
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
  [
    null,
    -38,
    -50,
    -70,
    -78,
    -114,
    null,
    null,
    null,
    null,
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
];

// Per-tone overrides (H4..H7 columns for E4/F4/G4/A4/H4)
const Map<String, List<double>> _ovH4 = {
  "H4": [-52, -62, -72, -82, -92, -102, -112, -122, -132],
  "H5": [-62, -72, -82, -92, -102, -112],
  "H6": [-72, -82, -92, -102, -112],
  "H7": [-82, -92, -102, -112, -122],
};
const Map<String, Map<String, List<double>>> _overrideEnv = {
  "E4": _ovH4,
  "F4": _ovH4,
  "G4": _ovH4,
  "A4": _ovH4,
  "H4": _ovH4,
};

// ----------------- helpers -----------------
double _dbToLin(double? db) =>
    db == null ? 0.0 : math.pow(10.0, db / 20.0).toDouble();

// 130 Hz → 20 s, 500 Hz → 7 s (same mapping as the page)
double _fundHzToSecs(double f) {
  final x = f.clamp(130.0, 500.0);
  return 20.0 + (x - 130.0) * (-13.0 / 370.0);
}

class _State {
  // Mode flags: isSimple = simple sine wave, isFlute = flute synthesis, isXylophone = xylophone, else piano
  bool isSimple = false;
  bool isFlute = false;
  bool isXylophone = false;

  // Xylophone-specific parameters
  double xylophoneDecayTime = 1.0; // seconds
  double xylophoneStartFrame = 0.0;
  List<double> xylophoneHarmonicMults = [1.0, 3.0, 6.0, 9.1, 12.2];
  List<double> xylophoneHarmonicAmps = [1.0, 0.5, 0.25, 0.12, 0.06];
  List<double> xylophoneHarmonicDecays = [1.0, 0.7, 0.5, 0.4, 0.3];
  List<double> xylophonePhases = List.filled(5, 0.0);

  // per-tone preparation
  List<double> fa = List.filled(8, 0.0); // partial A freqs
  List<double> fb = List.filled(8, 0.0); // partial B freqs (A + 0.5 Hz)
  List<List<double>> env =
      List.generate(8, (_) => <double>[0.0]); // linear envelope rows

  // duration mapping (original seconds-rows → desired real seconds)
  double desiredSecs = 20.0;
  double baseN = 20.0;
  double scale = 1.0;

  // FX like web
  double fxStartHz = 12000.0;
  double fxEndHz = 3000.0;
  double fxMs = 120.0; // attack sweep duration

  double strikeMs = 120.0;
  double strikeLo = 35.0;
  double strikeHi = 1600.0;
  double strikeDb = -80.0; // ≤ -60 dB: basically off

  // inharmonicity (+ detune)
  double inhB = 2.0e-4;
  double detuneCents = 2.0; // tiny

  // Flute-specific parameters (from index.html)
  List<double> fluteHarmonicAmps = [1.0, 0.35, 0.20, 0.10, 0.05]; // 5 harmonics
  double fluteFilterFreq = 900.0; // Bandpass center freq (max(900, f0*2))
  double fluteFilterQ = 0.6;
  double fluteNoiseAmount = 0.06; // Subtle breath noise
  double fluteNoiseFilterFreq = 2500.0;
  double fluteNoiseFilterQ = 0.9;
  double fluteAttackMs = 30.0; // 30ms attack like index.html

  // Flute noise generator state
  int noiseState = 12345; // Simple LCG seed for noise
  double noiseLpY = 0.0; // Low-pass filter state for noise

  // runtime
  bool active = false;
  bool released = false;
  double startFrame = 0.0;
  double releaseFrame = 0.0;
  double releaseOrigP = 0.0;
  double remainOrig = 0.0;

  // oscillator phases
  List<double> phaseA = List.filled(8, 0.0);
  List<double> phaseB = List.filled(8, 0.0);

  // one-pole LP memory
  double lpY = 0.0;

  // strike
  bool strikeDone = false;
  double strikeEndFrame = 0.0;

  // deterministic detune (stable beating)
  List<double> detuneA_cents = List.filled(8, 0.0);
  List<double> detuneB_cents = List.filled(8, 0.0);

  // volume control (0.0 to 1.0)
  double volume = 1.0;

  // Custom harmonic levels for educational exercises
  List<double>? customHarmonicLevels;

  // Effect flags for custom harmonics with effects
  bool useBeating = false;
  bool useInharmonicity = false;
  bool useAttackSweep = false;
  bool useBreathNoise = false;
  double breathNoiseLevel = 0.06;

  // Attack sweep parameters for custom harmonics
  double customFxStartHz = 12000.0;
  double customFxEndHz = 3000.0;
  double customFxMs = 120.0;
}

class _MobilePcmEngine implements AudioEngine {
  // Singleton pattern to prevent multiple PCM instances
  static _MobilePcmEngine? _instance;

  factory _MobilePcmEngine() {
    _instance ??= _MobilePcmEngine._internal();
    return _instance!;
  }

  _MobilePcmEngine._internal();

  // Use 48 kHz like WebAudio default on many devices
  static const int _sampleRate = 48000;
  static const int _channels = 1;
  static const double _twoPi = math.pi * 2.0;

  // Ultra-low latency parameters
  static const int _framesPerChunk = 64; // ~1.33 ms @ 48 kHz
  static const int _feedThreshold = 64; // request feed ASAP

  // Map to hold multiple active tones
  final Map<String, _State> _activeTones = {};

  bool _inited = false;
  int _playedFrames = 0;

  @override
  Future<void> init() async {
    if (_inited) {
      // Already initialized, just ensure all tones are stopped
      _activeTones.clear();
      return;
    }
    try {
      await FlutterPcmSound.setup(
          sampleRate: _sampleRate, channelCount: _channels);
      await FlutterPcmSound.setFeedThreshold(_feedThreshold);
      FlutterPcmSound.setFeedCallback(_onFeed);
      FlutterPcmSound.start();
      _inited = true;
    } catch (e) {
      print('Audio engine init error: $e');
      _inited = false;
    }
  }

  @override
  bool isReady(String tone) => _inited && _toneFreqsA.containsKey(tone);

  @override
  int get preparedCount => _toneFreqsA.length;

  @override
  Future<void> onPress(String tone,
      {double volume = 1.0,
      bool useSimpleMode = false,
      bool useFluteMode = false,
      bool useXylophoneMode = false}) async {
    if (!_inited) return;
    final arr = _toneFreqsA[tone];
    if (arr == null || arr.length < 8) return;

    // Create new state for this tone
    final st = _State();
    st.isSimple = useSimpleMode;
    st.isFlute = useFluteMode;
    st.isXylophone = useXylophoneMode;
    st.volume = volume.clamp(0.0, 1.0);

    // set freqs & reset phases
    for (var i = 0; i < 8; i++) {
      final a = arr[i].toDouble();
      st.fa[i] = a;
      st.fb[i] = a + 0.5;
      st.phaseA[i] = 0.0;
      st.phaseB[i] = 0.0;
    }

    // Flute mode: set up flute-specific parameters
    if (useFluteMode) {
      final f0 = arr[0].toDouble();
      st.fluteFilterFreq = math.max(900.0, f0 * 2);
      st.noiseState =
          12345 + tone.hashCode; // Deterministic noise seed per tone
    }

    // Xylophone mode: set up xylophone-specific parameters
    if (useXylophoneMode) {
      final f0 = arr[0].toDouble();
      // Decay time varies with pitch (lower = longer, higher = shorter)
      st.xylophoneDecayTime =
          (1.5 - (f0 - 130) / (500 - 130) * 0.9).clamp(0.6, 1.5);
      st.noiseState = 12345 + tone.hashCode;
      // Reset xylophone phases
      for (var i = 0; i < 5; i++) {
        st.xylophonePhases[i] = 0.0;
      }
    }

    // envelopes → linear
    final env = List.generate(8, (_) => <double>[0.0]);
    final int N = _dbSeries8[0].length - 1; // rows 1..N used
    for (var p = 0; p < 8; p++) {
      env[p] = List<double>.generate(
          N + 1, (i) => i == 0 ? 0.0 : _dbToLin(_dbSeries8[p][i]));
    }
    // apply H4..H7 overrides for certain tones
    final ov = _overrideEnv[tone];
    if (ov != null) {
      final colMap = {"H4": 4, "H5": 5, "H6": 6, "H7": 7};
      for (final e in colMap.entries) {
        final src = ov[e.key];
        if (src == null) continue;
        final col = e.value;
        for (int s = 1; s <= N && s <= src.length; s++) {
          env[col][s] = _dbToLin(src[s - 1]);
        }
      }
    }
    st.env = env;
    st.baseN = N.toDouble();

    // map duration by fundamental (same curve as page)
    final fundA = st.fa[0];
    st.desiredSecs = _fundHzToSecs(fundA);
    st.scale = st.desiredSecs / st.baseN;

    // deterministic tiny cents detune (stable beating like web)
    double detuneFor(String t, int p, bool bSide) {
      final seed = t.codeUnits.fold<int>(
          p + (bSide ? 37 : 13), (h, c) => ((h * 1664525) ^ c) & 0x7fffffff);
      final norm = (seed / 0x7fffffff) * 2.0 - 1.0;
      return (p > 0 ? (norm * st.detuneCents) : 0.0);
    }

    for (var p = 0; p < 8; p++) {
      st.detuneA_cents[p] = detuneFor(tone, p, false);
      st.detuneB_cents[p] = detuneFor(tone, p, true);
    }

    // runtime state
    st.active = true;
    st.released = false;
    st.startFrame = _playedFrames.toDouble();
    st.lpY = 0.0;
    st.strikeDone = false;
    st.strikeEndFrame = st.startFrame + (st.strikeMs / 1000.0) * _sampleRate;

    // Add to active tones map
    _activeTones[tone] = st;

    // Aggressive prefill: push a few tiny chunks immediately
    await _onFeed(0);
    await _onFeed(0);
    await _onFeed(0);
    await _onFeed(0);
  }

  @override
  Future<void> onRelease(String tone) async {
    if (!_inited) return;
    final st = _activeTones[tone];
    if (st == null || !st.active || st.released) return;

    final now = _playedFrames.toDouble();
    st.released = true;
    st.releaseFrame = now;

    // Piano mode needs the envelope release calculations
    if (!st.isSimple) {
      final pOrig = (now - st.startFrame) / _sampleRate / st.scale;
      st.releaseOrigP = pOrig.clamp(0.0, st.baseN);
      st.remainOrig = (st.baseN - st.releaseOrigP).clamp(0.0, st.baseN);
    }
  }

  @override
  void dispose() {
    // Release all active tones properly before clearing
    final tonesToRelease = _activeTones.keys.toList();
    for (final tone in tonesToRelease) {
      final st = _activeTones[tone];
      if (st != null) {
        st.active = false;
        st.released = true;
      }
    }
    _activeTones.clear();
    // Note: We keep the PCM engine running as it's shared
  }

  // --- Custom Harmonics for educational exercises ---
  _State? _customHarmonicState;
  bool _playingCustomHarmonics = false;

  @override
  Future<void> playCustomHarmonics(
      double baseFrequency, List<double> harmonicLevels,
      {double volume = 0.7, int durationMs = 1500}) async {
    if (!_inited) return;

    // Stop any existing custom harmonics
    stopCustomHarmonics();

    // Create a custom state for harmonics playback
    final st = _State();
    st.isSimple = false; // We'll handle it specially
    st.volume = volume.clamp(0.0, 1.0);
    st.active = true;
    st.released = false;
    st.startFrame = _playedFrames.toDouble();

    // Set frequencies for each harmonic (fundamental, 2nd, 3rd, etc.)
    for (var i = 0; i < 8; i++) {
      final freq = baseFrequency * (i + 1);
      st.fa[i] = freq;
      st.fb[i] = freq + 0.5; // Slight detune for richness
      st.phaseA[i] = 0.0;
      st.phaseB[i] = 0.0;
    }

    // Store harmonic levels directly (we'll use these instead of envelope)
    st.customHarmonicLevels = List<double>.from(harmonicLevels);
    while (st.customHarmonicLevels!.length < 8) {
      st.customHarmonicLevels!.add(0.0);
    }

    // Simple envelope: just ramp up, sustain, ramp down
    st.scale = 1.0;
    st.baseN = 20;
    // Create simple flat envelopes (will be multiplied by customHarmonicLevels)
    st.env = List.generate(8, (_) => List<double>.filled(21, 1.0));

    _customHarmonicState = st;
    _playingCustomHarmonics = true;

    // Prefill
    await _onFeed(0);
    await _onFeed(0);

    // Schedule automatic stop
    Future.delayed(Duration(milliseconds: durationMs), () {
      if (_playingCustomHarmonics && _customHarmonicState == st) {
        stopCustomHarmonics();
      }
    });
  }

  @override
  void stopCustomHarmonics() {
    _playingCustomHarmonics = false;
    if (_customHarmonicState != null) {
      _customHarmonicState!.active = false;
      _customHarmonicState = null;
    }
  }

  // --- Keyed Custom Harmonics (multiple can play simultaneously) ---
  final Map<String, _State> _keyedCustomHarmonics = {};

  @override
  Future<void> playKeyedCustomHarmonic(
      String key, double baseFrequency, List<double> harmonicLevels,
      {double volume = 0.7}) async {
    if (!_inited) return;

    // Stop existing harmonic with this key if any
    stopKeyedCustomHarmonic(key);

    // Create a custom state for this keyed harmonic
    final st = _State();
    st.isSimple = false;
    st.volume = volume.clamp(0.0, 1.0);
    st.active = true;
    st.released = false;
    st.startFrame = _playedFrames.toDouble();

    // Set frequencies for each harmonic (pure sine: only fundamental)
    for (var i = 0; i < 8; i++) {
      final freq = baseFrequency * (i + 1);
      st.fa[i] = freq;
      st.fb[i] = freq; // No beating for pure sine
      st.phaseA[i] = 0.0;
      st.phaseB[i] = 0.0;
    }

    // Store harmonic levels
    st.customHarmonicLevels = List<double>.from(harmonicLevels);
    while (st.customHarmonicLevels!.length < 8) {
      st.customHarmonicLevels!.add(0.0);
    }

    // Simple flat envelope
    st.scale = 1.0;
    st.baseN = 20;
    st.env = List.generate(8, (_) => List<double>.filled(21, 1.0));

    _keyedCustomHarmonics[key] = st;

    // Prefill
    await _onFeed(0);
    await _onFeed(0);
  }

  @override
  void stopKeyedCustomHarmonic(String key) {
    final st = _keyedCustomHarmonics[key];
    if (st != null) {
      st.active = false;
      _keyedCustomHarmonics.remove(key);
    }
  }

  @override
  void stopAllKeyedCustomHarmonics() {
    for (final st in _keyedCustomHarmonics.values) {
      st.active = false;
    }
    _keyedCustomHarmonics.clear();
  }

  @override
  void stopAllAudio() {
    // Stop all keyed custom harmonics
    stopAllKeyedCustomHarmonics();

    // Stop custom harmonics (preset sounds)
    stopCustomHarmonics();

    // Stop all active piano/instrument tones
    for (final st in _activeTones.values) {
      st.active = false;
      st.released = true;
    }
    _activeTones.clear();
  }

  @override
  Future<void> playCustomHarmonicsWithEffects(
      double baseFrequency, List<double> harmonicLevels,
      {AudioEffectOptions effects = const AudioEffectOptions(),
      double volume = 0.7,
      int durationMs = 1500,
      bool sustained = false}) async {
    if (!_inited) return;

    // Stop any existing custom harmonics
    stopCustomHarmonics();

    // For sustained mode (durationMs == 0 and sustained == true), use a very long duration
    final effectiveDurationMs =
        (sustained && durationMs == 0) ? 60000 : durationMs;
    final isSustainedMode = sustained && durationMs == 0;

    // Create a custom state for harmonics playback with effects
    final st = _State();
    st.isSimple = false;
    st.volume = volume.clamp(0.0, 1.0);
    st.active = true;
    st.released = false;
    st.startFrame = _playedFrames.toDouble();

    // Store effect options in state
    st.useBeating = effects.beating;
    st.useInharmonicity = effects.inharmonicity;
    st.useAttackSweep = effects.attackSweep;
    st.useBreathNoise = effects.breathNoise;
    st.breathNoiseLevel = effects.breathNoiseLevel;

    // Store attack sweep parameters
    st.customFxStartHz = effects.attackSweepStart;
    st.customFxEndHz = effects.attackSweepEnd;
    st.customFxMs = effects.attackSweepMs.toDouble();

    // Inharmonicity coefficient
    final inhB = effects.inharmonicity ? effects.inharmonicityB * 1e-4 : 0.0;

    // Set frequencies for each harmonic with inharmonicity
    for (var i = 0; i < 8; i++) {
      final n = i + 1;
      double baseFreq = baseFrequency * n;

      // Apply inharmonicity (piano string stiffness)
      if (effects.inharmonicity) {
        final factor = math.sqrt(1 + inhB * n * n);
        baseFreq = baseFrequency * n * factor;
      }

      // Deterministic detune for richness (only on overtones)
      // Using deterministic values based on index for stable beating
      double detuneA = 0.0;
      double detuneB = 0.0;
      if (effects.inharmonicity && i > 0) {
        detuneA = ((i % 2 == 0) ? 1 : -1) * 2.0; // ±2 cents
        detuneB = ((i % 2 == 0) ? -1 : 1) * 2.0; // opposite of A
      }

      st.fa[i] = baseFreq * math.pow(2, detuneA / 1200);
      // Beating effect: B oscillator at +0.5 Hz offset (Schwebung)
      // Apply detune to B as well, then add the beating offset
      st.fb[i] = effects.beating
          ? (baseFreq * math.pow(2, detuneB / 1200)) + effects.beatingOffset
          : st.fa[i];
      st.phaseA[i] = 0.0;
      st.phaseB[i] = 0.0;
    }

    // Store harmonic levels
    st.customHarmonicLevels = List<double>.from(harmonicLevels);
    while (st.customHarmonicLevels!.length < 8) {
      st.customHarmonicLevels!.add(0.0);
    }

    // Simple envelope
    st.scale = 1.0;
    st.baseN = 20;
    st.env = List.generate(8, (_) => List<double>.filled(21, 1.0));

    _customHarmonicState = st;
    _playingCustomHarmonics = true;

    // Prefill
    await _onFeed(0);
    await _onFeed(0);

    // Schedule automatic stop only for non-sustained mode
    if (!isSustainedMode) {
      Future.delayed(Duration(milliseconds: effectiveDurationMs), () {
        if (_playingCustomHarmonics && _customHarmonicState == st) {
          stopCustomHarmonics();
        }
      });
    }
  }

  // ---- PCM feeding ----
  Future<void> _onFeed(int remainingFrames) async {
    final samples = Int16List(_framesPerChunk * _channels);

    for (int i = 0; i < _framesPerChunk; i++) {
      final smpIdx = _playedFrames + i;
      double mixedOut = 0.0;

      // Process all active tones
      final tonesToRemove = <String>[];

      for (final entry in _activeTones.entries) {
        final tone = entry.key;
        final st = entry.value;

        final t = (smpIdx - st.startFrame) / _sampleRate;
        double out = 0.0;

        if (st.active && t >= 0) {
          // progress in original envelope "rows"
          double pOrig = t / st.scale;

          // Release compression: compress remaining original rows into exactly 2s
          if (st.released && smpIdx.toDouble() >= st.releaseFrame) {
            final twoSec = 2.0;
            final tRel = (smpIdx.toDouble() - st.releaseFrame) / _sampleRate;
            final factor =
                (st.remainOrig <= 0.0) ? 0.0 : (st.remainOrig / twoSec);
            pOrig = st.releaseOrigP + tRel.clamp(0.0, twoSec) * factor;
          }

          // Stop conditions (different for simple, flute, xylophone vs piano mode)
          if (st.isSimple) {
            // Simple mode: 500ms release
            if (st.released &&
                (smpIdx.toDouble() - st.releaseFrame) >= 0.5 * _sampleRate) {
              st.active = false;
              tonesToRemove.add(tone);
            }
          } else if (st.isFlute) {
            // Flute mode: 60ms release (like index.html)
            if (st.released &&
                (smpIdx.toDouble() - st.releaseFrame) >= 0.06 * _sampleRate) {
              st.active = false;
              tonesToRemove.add(tone);
            }
          } else if (st.isXylophone) {
            // Xylophone mode: auto-stop after decay time (no sustain)
            if (t >= st.xylophoneDecayTime + 0.1) {
              st.active = false;
              tonesToRemove.add(tone);
            }
          } else {
            // Piano mode: original logic
            if ((!st.released && pOrig >= st.baseN) ||
                (st.released &&
                    (smpIdx.toDouble() - st.releaseFrame) >=
                        2.0 * _sampleRate)) {
              st.active = false;
              tonesToRemove.add(tone);
            }
          }

          if (st.active) {
            if (st.isSimple) {
              // SIMPLE MODE: Pure sine wave matching web implementation
              final freq = st.fa[0]; // Use fundamental frequency
              st.phaseA[0] += _twoPi * freq / _sampleRate;
              // Keep phase bounded to prevent floating point precision issues
              if (st.phaseA[0] > _twoPi) st.phaseA[0] -= _twoPi;

              double amplitude = st.volume;

              // 10ms fade-in matching web (linearRampToValueAtTime over 0.01s)
              if (t < 0.01) {
                amplitude *= (t / 0.01);
              }

              // 500ms exponential fade out on release (matching web)
              if (st.released) {
                final releaseTime =
                    (smpIdx.toDouble() - st.releaseFrame) / _sampleRate;
                // Exponential decay like web's exponentialRampToValueAtTime
                amplitude *= math.exp(-5.0 * releaseTime).clamp(0.0, 1.0);
              }

              // Volume level 0.3 matches web (volume * 0.3 in simple mode)
              out = (math.sin(st.phaseA[0]) * amplitude * 0.3).clamp(-1.0, 1.0);
            } else if (st.isFlute) {
              // ============================================================
              // FLUTE MODE: Exact match to index.html flute implementation
              // Stable air column model with harmonics and breath noise
              // ============================================================
              double sample = 0.0;
              final f0 = st.fa[0]; // Fundamental frequency

              // Generate 5 harmonics with specific amplitudes (from index.html)
              // harmonics: { mult: 1, amp: 1.0 }, { mult: 2, amp: 0.35 },
              //            { mult: 3, amp: 0.20 }, { mult: 4, amp: 0.10 },
              //            { mult: 5, amp: 0.05 }
              for (int h = 0; h < 5; h++) {
                final mult = (h + 1).toDouble();
                final amp = st.fluteHarmonicAmps[h];
                final freq = f0 * mult;

                st.phaseA[h] += _twoPi * freq / _sampleRate;
                if (st.phaseA[h] > _twoPi) st.phaseA[h] -= _twoPi;

                sample += math.sin(st.phaseA[h]) * amp * 0.4;
              }

              // Add breath noise (bandpass filtered white noise)
              // Generate white noise using LCG
              st.noiseState = (st.noiseState * 1103515245 + 12345) & 0x7fffffff;
              final whiteNoise = (st.noiseState / 0x7fffffff) * 2.0 - 1.0;

              // Simple bandpass approximation for noise (center ~2500Hz, Q=0.9)
              // Using a one-pole lowpass for simplicity
              final noiseAlpha = 1.0 -
                  math.exp(
                      -2.0 * math.pi * st.fluteNoiseFilterFreq / _sampleRate);
              st.noiseLpY =
                  st.noiseLpY + noiseAlpha * (whiteNoise - st.noiseLpY);
              final filteredNoise = st.noiseLpY;

              // Smooth fade-in for breath noise (30ms attack like master envelope)
              // This prevents clicking and makes it sound like a real instrument
              double noiseAmount = st.fluteNoiseAmount;
              final attackTime = st.fluteAttackMs / 1000.0;
              if (t < attackTime) {
                noiseAmount *= (t / attackTime);
              }
              // Smooth fade-out on release (60ms)
              if (st.released) {
                final releaseTime =
                    (smpIdx.toDouble() - st.releaseFrame) / _sampleRate;
                noiseAmount *= (1.0 - (releaseTime / 0.06)).clamp(0.0, 1.0);
              }

              sample += filteredNoise * noiseAmount;

              // Apply bandpass filter approximation for resonance
              // Using simple one-pole LP as approximation
              final filterAlpha = 1.0 -
                  math.exp(-2.0 * math.pi * st.fluteFilterFreq / _sampleRate);
              st.lpY = st.lpY + filterAlpha * (sample - st.lpY);
              sample = st.lpY;

              // Envelope: 30ms attack, steady airflow (0.75 gain)
              double envelope = 0.75 * st.volume;
              if (t < attackTime) {
                envelope *= (t / attackTime);
              }

              // Fade out on release (60ms like index.html)
              if (st.released) {
                final releaseTime =
                    (smpIdx.toDouble() - st.releaseFrame) / _sampleRate;
                envelope *= (1.0 - (releaseTime / 0.06)).clamp(0.0, 1.0);
              }

              out = (sample * envelope).clamp(-1.0, 1.0);
            } else if (st.isXylophone) {
              // ============================================================
              // XYLOPHONE MODE: Percussive metallic sound
              // Fast attack, quick decay, slightly inharmonic partials
              // ============================================================
              double sample = 0.0;
              final f0 = st.fa[0]; // Fundamental frequency

              // Xylophone decay varies with pitch
              final decayTime = st.xylophoneDecayTime;

              // Generate harmonics with inharmonic multipliers for metallic timbre
              // Real xylophones have partials at approx 1, 3, 6, 9, 12 (not strictly harmonic)
              for (int h = 0; h < 5; h++) {
                final mult = st.xylophoneHarmonicMults[h];
                final amp = st.xylophoneHarmonicAmps[h];
                final decayMult = st.xylophoneHarmonicDecays[h];
                final freq = f0 * mult;

                st.xylophonePhases[h] += _twoPi * freq / _sampleRate;
                if (st.xylophonePhases[h] > _twoPi) {
                  st.xylophonePhases[h] -= _twoPi;
                }

                // Triangle wave for softer, more wooden attack
                // phase -> triangle: fold at pi
                final phase = st.xylophonePhases[h];
                final tri = (phase < math.pi)
                    ? (2.0 * phase / math.pi - 1.0)
                    : (3.0 - 2.0 * phase / math.pi);

                // Each partial has its own exponential decay
                final partialDecay = decayTime * decayMult;
                final partialEnv = math.exp(-5.0 * t / partialDecay);

                sample += tri * amp * partialEnv * 0.6;
              }

              // Add strike transient (short noise burst for mallet sound)
              if (t < 0.03) {
                // 30ms strike
                st.noiseState =
                    (st.noiseState * 1103515245 + 12345) & 0x7fffffff;
                final noise = (st.noiseState / 0x7fffffff) * 2.0 - 1.0;
                final strikeEnv = math.exp(-t / 0.01); // 10ms decay
                sample += noise * 0.15 * strikeEnv;
              }

              // Percussive envelope: instant attack, exponential decay
              final envelope = st.volume * 0.8 * math.exp(-3.0 * t / decayTime);

              // High-pass filter to remove rumble (simple approximation)
              final hpAlpha =
                  1.0 - math.exp(-2.0 * math.pi * (f0 * 0.5) / _sampleRate);
              final hpSample = sample - st.lpY;
              st.lpY = st.lpY + hpAlpha * hpSample;

              out = (hpSample * envelope).clamp(-1.0, 1.0);
            } else {
              // PIANO MODE: EXACT ORIGINAL CODE - DO NOT MODIFY!
              double sample = 0.0;

              for (int p = 0; p < 8; p++) {
                final envVal = _envAt(st.env[p], pOrig);
                if (envVal <= 0.0) continue;

                // inharmonicity factor
                double inharm(double base, int idx) {
                  final n = (idx == 0 ? 1.0 : (idx + 1).toDouble());
                  final factor = math.sqrt(1.0 + st.inhB * n * n);
                  return base * factor;
                }

                double centsToRatio(double cents) =>
                    math.pow(2.0, cents / 1200.0).toDouble();

                final fa =
                    inharm(st.fa[p], p) * centsToRatio(st.detuneA_cents[p]);
                final fb =
                    inharm(st.fb[p], p) * centsToRatio(st.detuneB_cents[p]);

                final incA = _twoPi * fa / _sampleRate;
                final incB = _twoPi * fb / _sampleRate;

                st.phaseA[p] += incA;
                st.phaseB[p] += incB;
                // Keep phases bounded to prevent floating point drift artifacts
                if (st.phaseA[p] > _twoPi) st.phaseA[p] -= _twoPi;
                if (st.phaseB[p] > _twoPi) st.phaseB[p] -= _twoPi;

                // 5 ms micro fade-in (exactly like web/index.html for click-free start)
                double micro = 1.0;
                if (t < 0.005) micro = (t / 0.005).clamp(0.0, 1.0);

                sample += (math.sin(st.phaseA[p]) + math.sin(st.phaseB[p])) *
                    envVal *
                    micro *
                    0.5;
              }

              // Strike burst (short band-limited noise)
              if (!st.strikeDone && st.strikeDb > -60.0) {
                if (smpIdx.toDouble() <= st.strikeEndFrame) {
                  final nyq = _sampleRate / 2.0;
                  final w = ((st.strikeHi - st.strikeLo) / nyq).clamp(0.0, 1.0);
                  // deterministic noise via simple LCG for stable feel
                  int z = (smpIdx * 1103515245 + 12345) & 0x7fffffff;
                  final n = ((z / 0x7fffffff) * 2.0 - 1.0);
                  sample += n * _dbToLin(st.strikeDb) * w;
                } else {
                  st.strikeDone = true;
                }
              }

              // Attack sweep LP: exponential ramp like web AudioContext
              double cutoff = st.fxEndHz;
              final msFromStart = t * 1000.0;
              if (msFromStart < st.fxMs) {
                final k = (msFromStart / st.fxMs).clamp(0.0, 1.0);
                cutoff = st.fxStartHz *
                    math.pow(st.fxEndHz / st.fxStartHz, k).toDouble();
              }
              cutoff = cutoff.clamp(50.0, _sampleRate / 2 - 200.0);

              // Use smoother 2-pole LP approximation for better sound quality
              // alpha derived for -3dB at cutoff frequency
              final omega = 2.0 * math.pi * cutoff / _sampleRate;
              final alpha = omega / (omega + 1.0); // Smooth coefficient
              st.lpY = st.lpY + alpha * (sample - st.lpY);

              // headroom near the web page gain staging, with volume control applied
              // Slightly boost to compensate for filter attenuation
              out = (st.lpY * 0.9 * st.volume).clamp(-1.0, 1.0);
            }
          }
        }

        mixedOut += out;
      }

      // Remove inactive tones
      for (final tone in tonesToRemove) {
        _activeTones.remove(tone);
      }

      // Process custom harmonics if playing
      if (_playingCustomHarmonics && _customHarmonicState != null) {
        final st = _customHarmonicState!;
        final t = (smpIdx - st.startFrame) / _sampleRate;

        if (t >= 0 && st.customHarmonicLevels != null) {
          double sample = 0.0;

          for (int p = 0; p < 8; p++) {
            final level = st.customHarmonicLevels![p];
            if (level < 0.01) continue;

            final freq = st.fa[p];
            st.phaseA[p] += _twoPi * freq / _sampleRate;

            // For proper Schwebung (beating), oscillator B needs same amplitude as A
            st.phaseB[p] += _twoPi * st.fb[p] / _sampleRate;

            // Keep phases bounded to prevent floating point drift artifacts
            if (st.phaseA[p] > _twoPi) st.phaseA[p] -= _twoPi;
            if (st.phaseB[p] > _twoPi) st.phaseB[p] -= _twoPi;

            // Equal amplitude mixing for A and B oscillators creates proper beating
            // When beating is enabled, both oscillators contribute equally
            // The interference pattern creates amplitude modulation at the difference frequency
            final oscA = math.sin(st.phaseA[p]);
            final oscB = math.sin(st.phaseB[p]);
            // Use 0.5 each for proper beating interference
            sample += (oscA * 0.5 + oscB * 0.5) * level;
          }

          // Add breath noise if enabled (matching flute mode)
          if (st.useBreathNoise) {
            // Generate white noise using LCG
            st.noiseState = (st.noiseState * 1103515245 + 12345) & 0x7fffffff;
            final whiteNoise = (st.noiseState / 0x7fffffff) * 2.0 - 1.0;

            // Simple bandpass approximation for noise (center ~2500Hz)
            final noiseAlpha =
                1.0 - math.exp(-2.0 * math.pi * 2500.0 / _sampleRate);
            st.noiseLpY = st.noiseLpY + noiseAlpha * (whiteNoise - st.noiseLpY);
            final filteredNoise = st.noiseLpY;

            // Smooth fade-in for breath noise (30ms attack)
            double noiseAmount = st.breathNoiseLevel;
            if (t < 0.03) {
              noiseAmount *= (t / 0.03);
            }

            sample += filteredNoise * noiseAmount;
          }

          // Apply attack sweep low-pass filter if enabled (piano hammer strike effect)
          // This creates the characteristic "muted" attack that opens up over time
          if (st.useAttackSweep) {
            // Calculate time-varying cutoff frequency (exponential sweep from high to low)
            final msFromStart = t * 1000.0;
            double cutoff = st.customFxEndHz;
            if (msFromStart < st.customFxMs) {
              final k = (msFromStart / st.customFxMs).clamp(0.0, 1.0);
              cutoff = st.customFxStartHz *
                  math.pow(st.customFxEndHz / st.customFxStartHz, k).toDouble();
            }
            cutoff = cutoff.clamp(50.0, _sampleRate / 2 - 200.0);

            // Use smoother filter coefficient (matching piano mode improvement)
            final omega = 2.0 * math.pi * cutoff / _sampleRate;
            final alpha = omega / (omega + 1.0);
            st.lpY = st.lpY + alpha * (sample - st.lpY);
            sample = st.lpY;
          }

          // Apply volume and 5ms fade-in (matching piano mode)
          double amplitude = st.volume * 0.28;
          if (t < 0.005) amplitude *= (t / 0.005);

          mixedOut += (sample * amplitude).clamp(-0.5, 0.5);
        }
      }

      // Process keyed custom harmonics (multiple can play simultaneously)
      final keyedToRemove = <String>[];
      for (final entry in _keyedCustomHarmonics.entries) {
        final key = entry.key;
        final st = entry.value;

        if (!st.active) {
          keyedToRemove.add(key);
          continue;
        }

        final t = (smpIdx - st.startFrame) / _sampleRate;

        if (t >= 0 && st.customHarmonicLevels != null) {
          double sample = 0.0;

          for (int p = 0; p < 8; p++) {
            final level = st.customHarmonicLevels![p];
            if (level < 0.01) continue;

            final freq = st.fa[p];
            st.phaseA[p] += _twoPi * freq / _sampleRate;

            // Keep phase bounded
            if (st.phaseA[p] > _twoPi) st.phaseA[p] -= _twoPi;

            // Pure sine wave
            sample += math.sin(st.phaseA[p]) * level;
          }

          // Apply volume and 5ms fade-in
          double amplitude = st.volume * 0.28;
          if (t < 0.005) amplitude *= (t / 0.005);

          mixedOut += (sample * amplitude).clamp(-0.5, 0.5);
        }
      }

      // Remove inactive keyed harmonics
      for (final key in keyedToRemove) {
        _keyedCustomHarmonics.remove(key);
      }

      // Clamp mixed output and convert float → int16
      mixedOut = mixedOut.clamp(-1.0, 1.0);
      samples[i] = (mixedOut * 32767.0).round().clamp(-32768, 32767);
    }

    await FlutterPcmSound.feed(PcmArrayInt16.fromList(samples));
    _playedFrames += _framesPerChunk;
  }

  // envelope lookup with linear interpolation in original "rows"
  double _envAt(List<double> values, double pOrig) {
    final N = values.length - 1;
    if (N <= 0) return 0.0;
    if (pOrig <= 1.0) return values[1];
    if (pOrig >= N) return values[N];
    if (pOrig < 2.0) {
      final t = pOrig / 2.0;
      return values[1] + (values[2] - values[1]) * t;
    }
    final k = pOrig.floor().clamp(1, N - 1);
    final t = pOrig - k;
    return values[k] + (values[k + 1] - values[k]) * t;
  }
}

// Factory for mobile
AudioEngine createAudioEngine() => _MobilePcmEngine();
