// lib/instruments/piano_audio_engine_web.dart
//
// Web audio engine that mirrors index.html EXACTLY:
// - 14 tones
// - 8 partials per tone, with A/B (+0.5 Hz) per partial
// - Inharmonicity B and small detune on harmonics
// - Attack low-pass sweep (exponential), identical timing
// - 5 ms micro-fade at start on each partial (anti-click), identical
// - Strike (white-noise burst) chain HP->LP->Gain in dB
// - On release: compress remaining envelope into exactly 2 s
// NOW SUPPORTS MULTIPLE SIMULTANEOUS TONES
//
// Works with: package:web: ^1.0.0
// No JSFloat32Array index errors, no await-of-incompatible-type.

import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:web/web.dart' as web;
import 'package:js/js_util.dart' as jsu;

// Public API expected by control_page_2.dart
abstract class AudioEngine {
  Future<void> init();
  bool isReady(String tone);
  int get preparedCount;
  Future<void> onPress(String tone, {double volume});
  Future<void> onRelease(String tone);
  void dispose();
}

// Factory (web version)
AudioEngine createAudioEngine() => _IndexHtmlExactWebEngine();

class _IndexHtmlExactWebEngine implements AudioEngine {
  // ---- Constants copied from index.html behavior ----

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
  late final web.AudioContext _ctx;
  late final web.GainNode _destination; // master out

  // Map to hold multiple active tones
  final Map<String, _Nodes> _activeTones = {};

  @override
  Future<void> init() async {
    assert(kIsWeb, 'This engine is Web-only.');
    _ctx = web.AudioContext(web.AudioContextOptions());
    _destination = _ctx.createGain();
    _destination.gain.setValueAtTime(1.0, _ctx.currentTime);
    _destination.connect(_ctx.destination);

    // In modern browsers, audio may start suspended. Trigger resume (no await).
    if (_ctx.state == 'suspended') {
      _ctx.resume();
    }
  }

  @override
  void dispose() {
    _stopAllAudio(immediate: true);
    try {
      _destination.disconnect();
    } catch (_) {}
    _ctx.close();
  }

  @override
  bool isReady(String tone) => _toneFreqsA.containsKey(tone);

  @override
  int get preparedCount => _toneFreqsA.length;

  // --- Press: build full graph & schedule identical ramps as in index.html ---
  @override
  Future<void> onPress(String tone, {double volume = 1.0}) async {
    if (!isReady(tone)) return;

    // Ensure context is running; do NOT await with package:web v1.0.0
    if (_ctx.state == 'suspended') {
      _ctx.resume();
    }

    final freqsA = _toneFreqsA[tone]!;
    final fundA = freqsA[0];
    final mappedSecs = _fundToSecs(fundA);

    // Build per-partial per-second linear envelopes from dB arrays + overrides.
    final envs = _buildEnvLinear(tone);
    final baseN = envs[0].length - 1; // 1..N used
    final timeScale = mappedSecs / baseN;

    // Stop any previous playback of this specific tone
    _stopTone(tone, immediate: true);

    // Sum bus → attack LP (exponential) → master micro-fade → destination
    final sumBus = _ctx.createGain()..gain.setValueAtTime(1, _ctx.currentTime);
    final lp = _ctx.createBiquadFilter()
      ..type = 'lowpass'
      ..frequency.setValueAtTime(_fxStartHz, _ctx.currentTime)
      ..Q.setValueAtTime(0.7, _ctx.currentTime);

    sumBus.connect(lp);

    final master = _ctx.createGain();
    // micro-fade in (0 → 0.9 in 5ms), exactly like index.html, with volume applied
    final t0 = _ctx.currentTime;
    final targetVolume = 0.9 * volume.clamp(0.0, 1.0);
    master.gain.setValueAtTime(0, t0);
    master.gain.linearRampToValueAtTime(targetVolume, t0 + 0.005);

    lp.connect(master);
    master.connect(_destination);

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
      final g = _ctx.createGain()..gain.setValueAtTime(0, t0);
      final oscA = _ctx.createOscillator()..type = 'sine';
      final oscB = _ctx.createOscillator()..type = 'sine';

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
    final start = _ctx.currentTime;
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
    );
  }

  // --- Release: compress remaining envelope to 2s (identical math & order) ---
  @override
  Future<void> onRelease(String tone) async {
    final n = _activeTones[tone];
    if (n == null) return;

    final now = _ctx.currentTime;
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
          milliseconds: ((stopAt - _ctx.currentTime) * 1000).ceil(),
        ), () {
      _stopTone(tone, immediate: true);
    });
  }

  // ---- helpers (mirrored behavior) ----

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

    final ctx = _ctx;
    final durSec = math.min(1.0, math.max(0.01, ms / 1000.0));
    final len = math.max(1, (ctx.sampleRate * durSec).floor());

    // Create 1-channel buffer and fill with white noise
    final buf = ctx.createBuffer(1, len, ctx.sampleRate);
    final data = buf.getChannelData(0); // JSFloat32Array

    // Fill using js_util.setProperty to avoid JS typed array operator issues
    final rnd = math.Random();
    for (var i = 0; i < len; i++) {
      final v = rnd.nextDouble() * 2.0 - 1.0; // -1..+1
      jsu.setProperty<num>(data, i, v);
    }

    final src = ctx.createBufferSource();
    src.buffer = buf;

    // HP -> LP chain like in the page
    final hp = ctx.createBiquadFilter()
      ..type = 'highpass'
      ..frequency.setValueAtTime(math.max(20, loHz), ctx.currentTime);

    final lp = ctx.createBiquadFilter()
      ..type = 'lowpass'
      ..frequency.setValueAtTime(
          math.max(hp.frequency.value + 1, hiHz), ctx.currentTime);

    // Gain convert dB -> linear
    final g = ctx.createGain()
      ..gain.setValueAtTime(_dbToLinear(dB), ctx.currentTime);

    // Connect: src -> hp -> lp -> g -> (after)
    src.connect(hp);
    hp.connect(lp);
    lp.connect(g);
    g.connect(after);

    // Start/stop per duration
    final t = ctx.currentTime;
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
      final now = _ctx.currentTime;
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
    try {
      n.lp.disconnect();
    } catch (_) {}
    try {
      n.sumBus.disconnect();
    } catch (_) {}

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
  final web.GainNode sumBus;
  final web.BiquadFilterNode lp;
  final web.GainNode master;
  final List<web.AudioScheduledSourceNode> sources;

  _Nodes({
    required this.startTime,
    required this.timeScale,
    required this.envs,
    required this.partialGains,
    required this.sumBus,
    required this.lp,
    required this.master,
    required this.sources,
  });
}
