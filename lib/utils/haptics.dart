// lib/utils/haptics.dart
import 'package:flutter/services.dart';

/// Haptic feedback utilities for better user experience
class AppHaptics {
  AppHaptics._();

  /// Light tap feedback (for button presses, selections)
  static Future<void> light() async {
    await HapticFeedback.lightImpact();
  }

  /// Medium feedback (for toggles, interactions)
  static Future<void> medium() async {
    await HapticFeedback.mediumImpact();
  }

  /// Heavy feedback (for important actions)
  static Future<void> heavy() async {
    await HapticFeedback.heavyImpact();
  }

  /// Selection feedback (for slider movements, picker changes)
  static Future<void> selection() async {
    await HapticFeedback.selectionClick();
  }

  /// Success feedback
  static Future<void> success() async {
    await HapticFeedback.mediumImpact();
    await Future.delayed(const Duration(milliseconds: 100));
    await HapticFeedback.lightImpact();
  }

  /// Error feedback
  static Future<void> error() async {
    await HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 50));
    await HapticFeedback.heavyImpact();
  }

  /// Warning feedback (for alerts, cautions)
  static Future<void> warning() async {
    await HapticFeedback.mediumImpact();
    await Future.delayed(const Duration(milliseconds: 80));
    await HapticFeedback.mediumImpact();
  }
}
