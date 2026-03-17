// lib/models/sound_preset.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Audio effect options for sound presets
class PresetEffectOptions {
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

  const PresetEffectOptions({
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
  static const piano = PresetEffectOptions(
    beating: true,
    inharmonicity: true,
    attackSweep: true,
    breathNoise: false,
  );

  /// Flute preset with breath noise
  static const flute = PresetEffectOptions(
    beating: false,
    inharmonicity: false,
    attackSweep: false,
    breathNoise: true,
    breathNoiseLevel: 0.06,
  );

  /// No effects (pure sine waves)
  static const none = PresetEffectOptions();

  Map<String, dynamic> toJson() => {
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

  factory PresetEffectOptions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PresetEffectOptions();
    return PresetEffectOptions(
      beating: json['beating'] as bool? ?? false,
      inharmonicity: json['inharmonicity'] as bool? ?? false,
      attackSweep: json['attackSweep'] as bool? ?? false,
      breathNoise: json['breathNoise'] as bool? ?? false,
      inharmonicityB: (json['inharmonicityB'] as num?)?.toDouble() ?? 2.0,
      beatingOffset: (json['beatingOffset'] as num?)?.toDouble() ?? 0.5,
      attackSweepStart:
          (json['attackSweepStart'] as num?)?.toDouble() ?? 12000,
      attackSweepEnd: (json['attackSweepEnd'] as num?)?.toDouble() ?? 3000,
      attackSweepMs: json['attackSweepMs'] as int? ?? 120,
      breathNoiseLevel:
          (json['breathNoiseLevel'] as num?)?.toDouble() ?? 0.06,
    );
  }

  PresetEffectOptions copyWith({
    bool? beating,
    bool? inharmonicity,
    bool? attackSweep,
    bool? breathNoise,
    double? inharmonicityB,
    double? beatingOffset,
    double? attackSweepStart,
    double? attackSweepEnd,
    int? attackSweepMs,
    double? breathNoiseLevel,
  }) {
    return PresetEffectOptions(
      beating: beating ?? this.beating,
      inharmonicity: inharmonicity ?? this.inharmonicity,
      attackSweep: attackSweep ?? this.attackSweep,
      breathNoise: breathNoise ?? this.breathNoise,
      inharmonicityB: inharmonicityB ?? this.inharmonicityB,
      beatingOffset: beatingOffset ?? this.beatingOffset,
      attackSweepStart: attackSweepStart ?? this.attackSweepStart,
      attackSweepEnd: attackSweepEnd ?? this.attackSweepEnd,
      attackSweepMs: attackSweepMs ?? this.attackSweepMs,
      breathNoiseLevel: breathNoiseLevel ?? this.breathNoiseLevel,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! PresetEffectOptions) return false;
    return beating == other.beating &&
        inharmonicity == other.inharmonicity &&
        attackSweep == other.attackSweep &&
        breathNoise == other.breathNoise &&
        inharmonicityB == other.inharmonicityB &&
        beatingOffset == other.beatingOffset &&
        attackSweepStart == other.attackSweepStart &&
        attackSweepEnd == other.attackSweepEnd &&
        attackSweepMs == other.attackSweepMs &&
        breathNoiseLevel == other.breathNoiseLevel;
  }

  @override
  int get hashCode => Object.hash(
        beating,
        inharmonicity,
        attackSweep,
        breathNoise,
        inharmonicityB,
        beatingOffset,
        attackSweepStart,
        attackSweepEnd,
        attackSweepMs,
        breathNoiseLevel,
      );
}

/// A custom sound preset created by the user
/// Contains harmonic levels, effects, and metadata
class SoundPreset {
  /// Unique identifier
  final String id;

  /// User-given name for this preset
  final String name;

  /// Harmonic levels (8 values, index 0 = fundamental)
  /// Values are 0.0 to 1.0
  final List<double> harmonicLevels;

  /// Audio effects configuration
  final PresetEffectOptions effects;

  /// User ID who created this preset
  final String? userId;

  /// When this preset was created
  final DateTime createdAt;

  /// When this preset was last modified
  final DateTime updatedAt;

  /// Optional description
  final String? description;

  /// Icon name for display (optional)
  final String? iconName;

  /// Color hex code for display (optional)
  final String? colorHex;

  SoundPreset({
    required this.id,
    required this.name,
    required this.harmonicLevels,
    this.effects = const PresetEffectOptions(),
    this.userId,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.description,
    this.iconName,
    this.colorHex,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  /// Create a default preset with piano-like settings
  factory SoundPreset.defaultPiano({required String id, required String name}) {
    return SoundPreset(
      id: id,
      name: name,
      harmonicLevels: [1.0, 0.5, 0.25, 0.12, 0.06, 0.03, 0.015, 0.008],
      effects: PresetEffectOptions.piano,
    );
  }

  /// Create a default preset with flute-like settings
  factory SoundPreset.defaultFlute({required String id, required String name}) {
    return SoundPreset(
      id: id,
      name: name,
      harmonicLevels: [1.0, 0.35, 0.20, 0.10, 0.05, 0.02, 0.01, 0.005],
      effects: PresetEffectOptions.flute,
    );
  }

  /// Create a simple sine wave preset
  factory SoundPreset.simpleSine({required String id, required String name}) {
    return SoundPreset(
      id: id,
      name: name,
      harmonicLevels: [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
      effects: PresetEffectOptions.none,
    );
  }

  /// Convert to Firestore document for creating new preset
  Map<String, dynamic> toFirestoreCreate() {
    final data = <String, dynamic>{
      'id': id,
      'name': name,
      'harmonicLevels': harmonicLevels,
      'effects': effects.toJson(),
      'createdAt': Timestamp.fromDate(createdAt),
    };
    // Only include optional fields if they have values
    if (userId != null) data['userId'] = userId;
    if (description != null) data['description'] = description;
    if (iconName != null) data['iconName'] = iconName;
    if (colorHex != null) data['colorHex'] = colorHex;
    return data;
  }

  /// Convert to Firestore document for updating existing preset
  Map<String, dynamic> toFirestoreUpdate() {
    final data = <String, dynamic>{
      'name': name,
      'harmonicLevels': harmonicLevels,
      'effects': effects.toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    // Only include optional fields if they have values
    if (description != null) data['description'] = description;
    if (iconName != null) data['iconName'] = iconName;
    if (colorHex != null) data['colorHex'] = colorHex;
    return data;
  }

  /// Convert to Firestore document (deprecated - use toFirestoreCreate/Update)
  Map<String, dynamic> toFirestore() {
    return toFirestoreCreate();
  }

  /// Create from Firestore document
  factory SoundPreset.fromFirestore(Map<String, dynamic> data) {
    return SoundPreset(
      id: data['id'] as String,
      name: data['name'] as String,
      harmonicLevels: (data['harmonicLevels'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
      effects: PresetEffectOptions.fromJson(
          data['effects'] as Map<String, dynamic>?),
      userId: data['userId'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      description: data['description'] as String?,
      iconName: data['iconName'] as String?,
      colorHex: data['colorHex'] as String?,
    );
  }

  /// Convert to JSON for local storage
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'harmonicLevels': harmonicLevels,
      'effects': effects.toJson(),
      'userId': userId,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'description': description,
      'iconName': iconName,
      'colorHex': colorHex,
    };
  }

  /// Create from JSON (local storage)
  factory SoundPreset.fromJson(Map<String, dynamic> data) {
    return SoundPreset(
      id: data['id'] as String,
      name: data['name'] as String,
      harmonicLevels: (data['harmonicLevels'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
      effects: PresetEffectOptions.fromJson(
          data['effects'] as Map<String, dynamic>?),
      userId: data['userId'] as String?,
      createdAt: DateTime.parse(data['createdAt'] as String),
      updatedAt: DateTime.parse(data['updatedAt'] as String),
      description: data['description'] as String?,
      iconName: data['iconName'] as String?,
      colorHex: data['colorHex'] as String?,
    );
  }

  /// Create a copy with updated fields
  SoundPreset copyWith({
    String? id,
    String? name,
    List<double>? harmonicLevels,
    PresetEffectOptions? effects,
    String? userId,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? description,
    String? iconName,
    String? colorHex,
  }) {
    return SoundPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      harmonicLevels: harmonicLevels ?? List.from(this.harmonicLevels),
      effects: effects ?? this.effects,
      userId: userId ?? this.userId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      description: description ?? this.description,
      iconName: iconName ?? this.iconName,
      colorHex: colorHex ?? this.colorHex,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! SoundPreset) return false;
    return id == other.id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'SoundPreset(id: $id, name: $name)';
}
