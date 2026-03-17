// lib/models/recording.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Embedded preset data for recordings - stores the actual preset config
/// so recordings can be played back even if the original preset is deleted
class EmbeddedPresetData {
  final List<double> harmonicLevels;
  final bool beating;
  final bool inharmonicity;
  final bool attackSweep;
  final bool breathNoise;
  final double inharmonicityB;
  final double beatingOffset;
  final double attackSweepStart;
  final double attackSweepEnd;
  final int attackSweepMs;
  final double breathNoiseLevel;

  const EmbeddedPresetData({
    required this.harmonicLevels,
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

  Map<String, dynamic> toJson() => {
        'harmonicLevels': harmonicLevels,
        'beating': beating,
        'inharmonicity': inharmonicity,
        'attackSweep': attackSweep,
        'breathNoise': breathNoise,
        'inharmonicityB': inharmonicityB,
        'beatingOffset': beatingOffset,
        'attackSweepStart': attackSweepStart,
        'attackSweepEnd': attackSweepEnd,
        'attackSweepMs': attackSweepMs,
        'breathNoiseLevel': breathNoiseLevel,
      };

  factory EmbeddedPresetData.fromJson(Map<String, dynamic> json) {
    return EmbeddedPresetData(
      harmonicLevels: (json['harmonicLevels'] as List).map((e) => (e as num).toDouble()).toList(),
      beating: json['beating'] as bool? ?? false,
      inharmonicity: json['inharmonicity'] as bool? ?? false,
      attackSweep: json['attackSweep'] as bool? ?? false,
      breathNoise: json['breathNoise'] as bool? ?? false,
      inharmonicityB: (json['inharmonicityB'] as num?)?.toDouble() ?? 2.0,
      beatingOffset: (json['beatingOffset'] as num?)?.toDouble() ?? 0.5,
      attackSweepStart: (json['attackSweepStart'] as num?)?.toDouble() ?? 12000,
      attackSweepEnd: (json['attackSweepEnd'] as num?)?.toDouble() ?? 3000,
      attackSweepMs: json['attackSweepMs'] as int? ?? 120,
      breathNoiseLevel: (json['breathNoiseLevel'] as num?)?.toDouble() ?? 0.06,
    );
  }
}

class ToneEvent {
  final String tone;
  final int timestampMs; // Milliseconds from start of recording
  final bool isPress; // true for press, false for release
  final double? leftCm;
  final double? rightCm;
  final double? volume; // Volume at time of event
  final String? instrument; // Instrument used for this tone
  final EmbeddedPresetData? presetData; // Embedded preset for custom presets

  ToneEvent({
    required this.tone,
    required this.timestampMs,
    required this.isPress,
    this.leftCm,
    this.rightCm,
    this.volume,
    this.instrument,
    this.presetData,
  });

  Map<String, dynamic> toJson() => {
        'tone': tone,
        'timestampMs': timestampMs,
        'isPress': isPress,
        'leftCm': leftCm,
        'rightCm': rightCm,
        'volume': volume,
        'instrument': instrument,
        if (presetData != null) 'presetData': presetData!.toJson(),
      };

  factory ToneEvent.fromJson(Map<String, dynamic> json) => ToneEvent(
        tone: json['tone'] as String,
        timestampMs: json['timestampMs'] as int,
        isPress: json['isPress'] as bool,
        leftCm: _toDouble(json['leftCm']),
        rightCm: _toDouble(json['rightCm']),
        volume: _toDouble(json['volume']),
        instrument: json['instrument'] as String?,
        presetData: json['presetData'] != null
            ? EmbeddedPresetData.fromJson(json['presetData'] as Map<String, dynamic>)
            : null,
      );

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    return null;
  }
}

class Recording {
  final String id;
  final String name;
  final DateTime createdAt;
  final int durationMs;
  final List<ToneEvent> events;
  final String? userId;
  final double? leftVolume; // Left side volume setting
  final double? rightVolume; // Right side volume setting
  final bool? leftMuted; // Left side mute state
  final bool? rightMuted; // Right side mute state
  final String? leftInstrument; // Left side instrument at recording start
  final String? rightInstrument; // Right side instrument at recording start

  Recording({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.durationMs,
    required this.events,
    this.userId,
    this.leftVolume,
    this.rightVolume,
    this.leftMuted,
    this.rightMuted,
    this.leftInstrument,
    this.rightInstrument,
  });

  // For Firestore (uses Timestamp)
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': Timestamp.fromDate(createdAt),
        'durationMs': durationMs,
        'events': events.map((e) => e.toJson()).toList(),
        'userId': userId,
        'leftVolume': leftVolume,
        'rightVolume': rightVolume,
        'leftMuted': leftMuted,
        'rightMuted': rightMuted,
        'leftInstrument': leftInstrument,
        'rightInstrument': rightInstrument,
      };

  // For local storage (uses ISO string)
  Map<String, dynamic> toJsonLocal() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'durationMs': durationMs,
        'events': events.map((e) => e.toJson()).toList(),
        'userId': userId,
        'leftVolume': leftVolume,
        'rightVolume': rightVolume,
        'leftMuted': leftMuted,
        'rightMuted': rightMuted,
        'leftInstrument': leftInstrument,
        'rightInstrument': rightInstrument,
      };

  factory Recording.fromJson(Map<String, dynamic> json) {
    // Handle both Timestamp (Firestore) and String (local)
    DateTime createdAtDate;
    if (json['createdAt'] is Timestamp) {
      createdAtDate = (json['createdAt'] as Timestamp).toDate();
    } else if (json['createdAt'] is String) {
      createdAtDate = DateTime.parse(json['createdAt'] as String);
    } else {
      createdAtDate = DateTime.now();
    }

    return Recording(
      id: json['id'] as String,
      name: json['name'] as String,
      createdAt: createdAtDate,
      durationMs: json['durationMs'] as int,
      events: (json['events'] as List)
          .map((e) => ToneEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
      userId: json['userId'] as String?,
      leftVolume: _toDouble(json['leftVolume']),
      rightVolume: _toDouble(json['rightVolume']),
      leftMuted: json['leftMuted'] as bool?,
      rightMuted: json['rightMuted'] as bool?,
      leftInstrument: json['leftInstrument'] as String?,
      rightInstrument: json['rightInstrument'] as String?,
    );
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    return null;
  }

  String get formattedDuration {
    final seconds = (durationMs / 1000).round();
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '${mins.toString().padLeft(1, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}
