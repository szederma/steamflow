// lib/widgets/active_tone_indicator.dart
import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:math' as math;
import '../ble/ble_controller.dart';
import '../services/localization_service.dart';

/// A reusable widget that displays the currently active tone based on BLE distance readings.
/// Used across control page, games, and learning exercises.
class ActiveToneIndicator extends StatefulWidget {
  final bool showLabel;
  final double height;
  final Color? accentColor;

  const ActiveToneIndicator({
    super.key,
    this.showLabel = true,
    this.height = 100,
    this.accentColor,
  });

  @override
  State<ActiveToneIndicator> createState() => _ActiveToneIndicatorState();
}

class _ActiveToneIndicatorState extends State<ActiveToneIndicator>
    with SingleTickerProviderStateMixin {
  StreamSubscription<BleReading>? _bleReadingSub;
  double? _currentDistance;
  String? _currentTone;
  late AnimationController _waveController;

  // Tone mapping based on distance (simplified version)
  final Map<String, double> _toneDistances = {
    'C3': 10.0,
    'D3': 14.0,
    'E3': 18.0,
    'F3': 22.0,
    'G3': 26.0,
    'A3': 30.0,
    'H3': 34.0,
    'C4': 38.0,
    'D4': 42.0,
    'E4': 46.0,
  };

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat();

    _setupBleListener();
  }

  void _setupBleListener() {
    _bleReadingSub = BleController.I.readings.listen((reading) {
      if (mounted) {
        setState(() {
          _currentDistance = reading.leftCm;
          _currentTone = _getToneFromDistance(_currentDistance);
        });
      }
    });
  }

  String? _getToneFromDistance(double? distance) {
    if (distance == null) return null;

    // Find closest tone
    String? closestTone;
    double minDiff = double.infinity;

    _toneDistances.forEach((tone, toneDistance) {
      final diff = (distance - toneDistance).abs();
      if (diff < minDiff) {
        minDiff = diff;
        closestTone = tone;
      }
    });

    // Only return if within reasonable range (±3cm)
    return minDiff < 3.0 ? closestTone : null;
  }

  @override
  void dispose() {
    _waveController.dispose();
    _bleReadingSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.accentColor ?? const Color(0xFF4A90FF);
    final isActive = _currentTone != null;

    return Container(
      height: widget.height,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive
              ? color.withValues(alpha:0.3)
              : Colors.white.withValues(alpha:0.08),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // Icon with animation
          AnimatedBuilder(
            animation: _waveController,
            builder: (context, child) {
              return Transform.scale(
                scale: isActive ? 1.0 + (_waveController.value * 0.1) : 1.0,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isActive
                        ? color.withValues(alpha:0.2)
                        : Colors.white.withValues(alpha:0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isActive
                        ? Icons.graphic_eq_rounded
                        : Icons.music_note_rounded,
                    color: isActive ? color : Colors.white.withValues(alpha:0.3),
                    size: 28,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 16),

          // Tone display
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.showLabel)
                  Text(
                    LocalizationService.instance.tr('current_tone'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha:0.6),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (widget.showLabel) const SizedBox(height: 4),
                Text(
                  _currentTone ?? '—',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: isActive ? color : Colors.white.withValues(alpha:0.4),
                  ),
                ),
              ],
            ),
          ),

          // Animated wave visualization
          if (isActive)
            SizedBox(
              width: 60,
              height: 40,
              child: AnimatedBuilder(
                animation: _waveController,
                builder: (context, child) {
                  return CustomPaint(
                    painter: MiniWavePainter(
                      progress: _waveController.value,
                      color: color,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class MiniWavePainter extends CustomPainter {
  final double progress;
  final Color color;

  MiniWavePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha:0.8)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final path = Path();
    final amplitude = size.height / 3;
    final frequency = 2;

    path.moveTo(0, size.height / 2);

    for (double x = 0; x <= size.width; x++) {
      final y = size.height / 2 +
          amplitude *
              math.sin((x / size.width * frequency * 2 * math.pi) +
                  (progress * 2 * math.pi));
      path.lineTo(x, y);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(MiniWavePainter oldDelegate) =>
      progress != oldDelegate.progress;
}
