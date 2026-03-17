// lib/instruments/piano_audio_engine_mobile.dart
//
// Ultra-low-latency mobile synth (Android/iOS) mirroring index.html behavior.
// Uses flutter_pcm_sound to stream real-time 16-bit mono PCM.
// Tuned for minimal latency: 48 kHz, 64-frame chunks, small feed threshold,
// aggressive prefill on press.
// NOW SUPPORTS MULTIPLE SIMULTANEOUS TONES
//
// pubspec:
//   dependencies:
//     flutter_pcm_sound: ^3.3.3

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
  Future<void> onPress(String tone, {double volume = 1.0}) async {
    if (!_inited) return;
    final arr = _toneFreqsA[tone];
    if (arr == null || arr.length < 8) return;

    // Create new state for this tone
    final st = _State();
    st.volume = volume.clamp(0.0, 1.0);

    // set freqs & reset phases
    for (var i = 0; i < 8; i++) {
      final a = arr[i].toDouble();
      st.fa[i] = a;
      st.fb[i] = a + 0.5;
      st.phaseA[i] = 0.0;
      st.phaseB[i] = 0.0;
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

    final pOrig = (now - st.startFrame) / _sampleRate / st.scale;
    st.releaseOrigP = pOrig.clamp(0.0, st.baseN);
    st.remainOrig = (st.baseN - st.releaseOrigP).clamp(0.0, st.baseN);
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

          // Stop conditions
          if ((!st.released && pOrig >= st.baseN) ||
              (st.released &&
                  (smpIdx.toDouble() - st.releaseFrame) >= 2.0 * _sampleRate)) {
            st.active = false;
            tonesToRemove.add(tone);
          }

          if (st.active) {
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

              // 0.25 ms micro fade-in (super snappy, click-free)
              double micro = 1.0;
              if (t < 0.00025) micro = (t / 0.00025).clamp(0.0, 1.0);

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

            // Attack sweep LP: alpha = 1 - exp(-2π fc / fs), time-varying fc
            double cutoff = st.fxEndHz;
            final msFromStart = t * 1000.0;
            if (msFromStart < st.fxMs) {
              final k = (msFromStart / st.fxMs).clamp(0.0, 1.0);
              cutoff = st.fxStartHz *
                  math.pow(st.fxEndHz / st.fxStartHz, k).toDouble();
            }
            cutoff = cutoff.clamp(50.0, _sampleRate / 2 - 200.0);
            final alpha = 1.0 - math.exp(-2.0 * math.pi * cutoff / _sampleRate);
            st.lpY = st.lpY + alpha * (sample - st.lpY);

            // headroom near the web page gain staging, with volume control applied
            out = (st.lpY * 0.85 * st.volume).clamp(-1.0, 1.0);
          }
        }

        mixedOut += out;
      }

      // Remove inactive tones
      for (final tone in tonesToRemove) {
        _activeTones.remove(tone);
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
