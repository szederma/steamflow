// lib/models/tone_configuration.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// Configuration for tone widths in the Steamflow instrument
/// Each tone has a customizable width (in cm) that determines its range
class ToneConfiguration {
  /// Default width for all tones (5 cm)
  static const double defaultWidth = 5.0;

  /// Minimum distance from the sensor (start of first tone)
  static const double minDistance = 3.0;

  /// All available tones in order (left side: H3->C3, right side: C4->H4)
  static const List<String> leftTones = ['H3', 'A3', 'G3', 'F3', 'E3', 'D3', 'C3'];
  static const List<String> rightTones = ['C4', 'D4', 'E4', 'F4', 'G4', 'A4', 'H4'];
  static const List<String> allTones = [
    'C3', 'D3', 'E3', 'F3', 'G3', 'A3', 'H3',
    'C4', 'D4', 'E4', 'F4', 'G4', 'A4', 'H4',
  ];

  /// Map of tone name to its width in cm
  final Map<String, double> toneWidths;

  ToneConfiguration({Map<String, double>? toneWidths})
      : toneWidths = toneWidths ?? _createDefaultWidths();

  /// Creates default widths for all tones (5 cm each)
  static Map<String, double> _createDefaultWidths() {
    return {
      for (final tone in allTones) tone: defaultWidth,
    };
  }

  /// Get width for a specific tone
  double getWidth(String tone) {
    return toneWidths[tone] ?? defaultWidth;
  }

  /// Set width for a specific tone
  ToneConfiguration setWidth(String tone, double width) {
    final newWidths = Map<String, double>.from(toneWidths);
    newWidths[tone] = width.clamp(1.0, 20.0); // Min 1cm, max 20cm
    return ToneConfiguration(toneWidths: newWidths);
  }

  /// Set all tones to the same width
  ToneConfiguration setAllWidths(double width) {
    final clampedWidth = width.clamp(1.0, 20.0);
    return ToneConfiguration(
      toneWidths: {
        for (final tone in allTones) tone: clampedWidth,
      },
    );
  }

  /// Reset all tones to default width
  ToneConfiguration resetToDefault() {
    return ToneConfiguration(toneWidths: _createDefaultWidths());
  }

  /// Copy a specific tone's width to all tones
  ToneConfiguration copyToAll(String sourceTone) {
    final width = getWidth(sourceTone);
    return setAllWidths(width);
  }

  /// Calculate the tone ranges based on current widths
  /// Returns a list of (min, max, tone) for the specified side
  List<ToneRange> calculateRanges({required bool isLeft}) {
    final tones = isLeft ? leftTones : rightTones;
    final ranges = <ToneRange>[];
    
    double currentMin = minDistance;
    
    for (final tone in tones) {
      final width = getWidth(tone);
      final max = currentMin + width - 0.01; // Small gap to avoid overlap
      ranges.add(ToneRange(
        min: currentMin,
        max: max,
        tone: tone,
      ));
      currentMin = currentMin + width;
    }
    
    return ranges;
  }

  /// Get total range length for a side
  double getTotalRange({required bool isLeft}) {
    final tones = isLeft ? leftTones : rightTones;
    return tones.fold(0.0, (total, tone) => total + getWidth(tone));
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'toneWidths': toneWidths,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  /// Create from Firestore document
  factory ToneConfiguration.fromFirestore(Map<String, dynamic>? data) {
    if (data == null) {
      return ToneConfiguration();
    }
    
    final widths = data['toneWidths'] as Map<String, dynamic>?;
    if (widths == null) {
      return ToneConfiguration();
    }
    
    return ToneConfiguration(
      toneWidths: widths.map(
        (key, value) => MapEntry(key, (value as num).toDouble()),
      ),
    );
  }

  /// Check if configuration equals default
  bool isDefault() {
    for (final tone in allTones) {
      if (getWidth(tone) != defaultWidth) {
        return false;
      }
    }
    return true;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ToneConfiguration) return false;
    
    for (final tone in allTones) {
      if (getWidth(tone) != other.getWidth(tone)) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => toneWidths.hashCode;
}

/// Represents a range for a single tone
class ToneRange {
  final double min;
  final double max;
  final String tone;

  const ToneRange({
    required this.min,
    required this.max,
    required this.tone,
  });

  /// Check if a distance falls within this range
  bool contains(double distance) {
    return distance >= min && distance <= max;
  }

  @override
  String toString() => 'ToneRange($tone: $min-$max cm)';
}
