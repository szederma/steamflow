// lib/pages/onboarding/widgets/mock_waveform_view.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';

/// Animated waveform/oscilloscope view for mock UI
/// Simple procedural animation that responds to a distance value
class MockWaveformView extends StatelessWidget {
  final double progress; // Animation progress 0.0 - 1.0
  final double amplitude; // Amplitude multiplier
  final double height;
  final Color? color;

  const MockWaveformView({
    super.key,
    required this.progress,
    this.amplitude = 1.0,
    this.height = 50,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        size: Size(double.infinity, height),
        painter: _WaveformPainter(
          progress: progress,
          amplitude: amplitude,
          color: color ?? AppTheme.primaryColor,
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final double progress;
  final double amplitude;
  final Color color;

  _WaveformPainter({
    required this.progress,
    required this.amplitude,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha:0.8)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final glowPaint = Paint()
      ..color = color.withValues(alpha:0.3)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    final path = Path();
    final centerY = size.height / 2;
    final phase = progress * 2 * math.pi;

    for (double x = 0; x <= size.width; x += 2) {
      final normalizedX = x / size.width;

      // Multiple wave components for rich waveform
      final y1 = math.sin(normalizedX * 6 * math.pi + phase) * 12 * amplitude;
      final y2 = math.sin(normalizedX * 10 * math.pi - phase * 1.5) * 6 * amplitude;
      final y3 = math.sin(normalizedX * 14 * math.pi + phase * 0.7) * 3 * amplitude;

      // Fade at edges for smooth look
      final edgeFade = math.sin(normalizedX * math.pi);
      final y = (y1 + y2 + y3) * edgeFade;

      if (x == 0) {
        path.moveTo(x, centerY + y);
      } else {
        path.lineTo(x, centerY + y);
      }
    }

    // Draw glow first
    canvas.drawPath(path, glowPaint);
    // Draw main line
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.amplitude != amplitude;
}

/// Bar-style audio visualizer
class MockBarVisualizer extends StatelessWidget {
  final double progress;
  final int barCount;
  final double height;
  final Color? color;

  const MockBarVisualizer({
    super.key,
    required this.progress,
    this.barCount = 20,
    this.height = 40,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final barColor = color ?? AppTheme.primaryColor;

    return SizedBox(
      height: height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(barCount, (index) {
          // Create varying heights based on progress and position
          final phase = (index / barCount) * 2 * math.pi;
          final offset = progress * 2 * math.pi;
          final heightFactor = 0.3 + 
              0.4 * (math.sin(phase + offset) + 1) / 2 +
              0.3 * (math.sin(phase * 2 - offset * 1.5) + 1) / 2;

          return Container(
            width: 3,
            height: height * heightFactor,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  barColor,
                  barColor.withValues(alpha:0.5),
                ],
              ),
              borderRadius: BorderRadius.circular(1.5),
            ),
          );
        }),
      ),
    );
  }
}

/// Distance indicator display
class MockDistanceDisplay extends StatelessWidget {
  final int distanceCm;
  final Color? color;

  const MockDistanceDisplay({
    super.key,
    required this.distanceCm,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final displayColor = color ?? AppTheme.primaryColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: displayColor.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: displayColor.withValues(alpha:0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.straighten_rounded,
            size: 14,
            color: displayColor.withValues(alpha:0.7),
          ),
          const SizedBox(width: 6),
          Text(
            '$distanceCm cm',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: displayColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Live indicator badge
class MockLiveIndicator extends StatelessWidget {
  final bool isActive;

  const MockLiveIndicator({super.key, this.isActive = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isActive
            ? AppTheme.successColor.withValues(alpha:0.15)
            : Colors.white.withValues(alpha:0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive
              ? AppTheme.successColor.withValues(alpha:0.4)
              : Colors.white.withValues(alpha:0.1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: isActive ? AppTheme.successColor : AppTheme.textTertiary,
              shape: BoxShape.circle,
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: AppTheme.successColor.withValues(alpha:0.5),
                        blurRadius: 4,
                      ),
                    ]
                  : null,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'Live',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: isActive ? AppTheme.successColor : AppTheme.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}
