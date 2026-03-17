// lib/widgets/waveform_display.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';

class WaveformDisplay extends StatefulWidget {
  final bool isLeftActive;
  final bool isRightActive;
  final double leftFrequency;
  final double rightFrequency;
  final double leftVolume;
  final double rightVolume;
  final bool leftMuted;
  final bool rightMuted;
  final bool enhanced;

  const WaveformDisplay({
    super.key,
    required this.isLeftActive,
    required this.isRightActive,
    required this.leftFrequency,
    required this.rightFrequency,
    required this.leftVolume,
    required this.rightVolume,
    required this.leftMuted,
    required this.rightMuted,
    this.enhanced = false,
  });

  @override
  State<WaveformDisplay> createState() => _WaveformDisplayState();
}

class _WaveformDisplayState extends State<WaveformDisplay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enhanced = widget.enhanced;
    
    // Enhanced mode: slightly taller waveform display
    final height = enhanced ? 150.0 : 120.0;
    final borderRadius = enhanced ? 18.0 : 16.0;
    final margin = enhanced 
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 10)
        : const EdgeInsets.symmetric(horizontal: 20, vertical: 10);

    return Container(
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: enhanced 
              ? colors.outline.withValues(alpha:0.25)
              : colors.outline.withValues(alpha:0.2),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return CustomPaint(
              painter: WaveformPainter(
                isLeftActive: widget.isLeftActive,
                isRightActive: widget.isRightActive,
                leftFrequency: widget.leftFrequency,
                rightFrequency: widget.rightFrequency,
                leftVolume: widget.leftVolume,
                rightVolume: widget.rightVolume,
                leftMuted: widget.leftMuted,
                rightMuted: widget.rightMuted,
                phase: _controller.value * 2 * math.pi,
                leftColor: const Color(0xFF4A90FF), // Blue
                rightColor: const Color(0xFF9F6BFF), // Purple
                centerLineColor: colors.primary,
                backgroundColor: colors.surface,
                enhanced: enhanced,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class WaveformPainter extends CustomPainter {
  final bool isLeftActive;
  final bool isRightActive;
  final double leftFrequency;
  final double rightFrequency;
  final double leftVolume;
  final double rightVolume;
  final bool leftMuted;
  final bool rightMuted;
  final double phase;
  final Color leftColor;
  final Color rightColor;
  final Color centerLineColor;
  final Color backgroundColor;
  final bool enhanced;

  WaveformPainter({
    required this.isLeftActive,
    required this.isRightActive,
    required this.leftFrequency,
    required this.rightFrequency,
    required this.leftVolume,
    required this.rightVolume,
    required this.leftMuted,
    required this.rightMuted,
    required this.phase,
    required this.leftColor,
    required this.rightColor,
    required this.centerLineColor,
    required this.backgroundColor,
    this.enhanced = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;

    // Draw center line
    final centerLinePaint = Paint()
      ..color = centerLineColor.withValues(alpha:enhanced ? 0.3 : 0.2)
      ..strokeWidth = enhanced ? 1.5 : 1
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(0, centerY),
      Offset(size.width, centerY),
      centerLinePaint,
    );
    
    // Draw subtle grid lines for enhanced mode
    if (enhanced) {
      final gridPaint = Paint()
        ..color = centerLineColor.withValues(alpha:0.08)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      
      // Horizontal grid lines
      for (int i = 1; i < 4; i++) {
        final y = size.height * i / 4;
        canvas.drawLine(
          Offset(0, y),
          Offset(size.width, y),
          gridPaint,
        );
      }
      
      // Vertical grid lines
      for (int i = 1; i < 8; i++) {
        final x = size.width * i / 8;
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          gridPaint,
        );
      }
    }

    // Draw left waveform (top half)
    if (isLeftActive && !leftMuted) {
      _drawWaveform(
        canvas,
        size,
        leftFrequency,
        leftVolume,
        phase,
        leftColor,
        true, // top half
      );
    }

    // Draw right waveform (bottom half)
    if (isRightActive && !rightMuted) {
      _drawWaveform(
        canvas,
        size,
        rightFrequency,
        rightVolume,
        phase,
        rightColor,
        false, // bottom half
      );
    }

    // Draw frequency labels
    if (isLeftActive && !leftMuted) {
      _drawLabel(
        canvas,
        size,
        'L: ${leftFrequency.toStringAsFixed(0)} Hz',
        enhanced ? 14 : 10,
        enhanced ? 14 : 10,
        leftColor,
      );
    }

    if (isRightActive && !rightMuted) {
      _drawLabel(
        canvas,
        size,
        'R: ${rightFrequency.toStringAsFixed(0)} Hz',
        enhanced ? 14 : 10,
        size.height - (enhanced ? 30 : 25),
        rightColor,
      );
    }
  }

  void _drawWaveform(
    Canvas canvas,
    Size size,
    double frequency,
    double volume,
    double phase,
    Color color,
    bool topHalf,
  ) {
    // Enhanced mode: thicker, smoother lines with better glow
    final strokeWidth = enhanced ? 3.0 : 2.0;
    final glowStrokeWidth = enhanced ? 10.0 : 6.0;
    final glowBlur = enhanced ? 6.0 : 4.0;
    final stepSize = enhanced ? 1.0 : 2.0; // Smoother curve in enhanced mode
    
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final glowPaint = Paint()
      ..color = color.withValues(alpha:enhanced ? 0.4 : 0.3)
      ..strokeWidth = glowStrokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowBlur);

    final path = Path();
    final glowPath = Path();

    // Calculate wave properties
    final centerY = size.height / 2;
    final amplitudePadding = enhanced ? 20.0 : 15.0;
    final maxAmplitude = (size.height / 2 - amplitudePadding) * volume;
    final wavelength =
        size.width / (frequency / 200); // Scale frequency to visible waves

    bool firstPoint = true;
    for (double x = 0; x <= size.width; x += stepSize) {
      // Calculate sine wave
      final angle = (x / wavelength * 2 * math.pi) + phase;
      final y = math.sin(angle) * maxAmplitude;

      final pointY = topHalf ? centerY - y : centerY + y;

      if (firstPoint) {
        path.moveTo(x, pointY);
        glowPath.moveTo(x, pointY);
        firstPoint = false;
      } else {
        path.lineTo(x, pointY);
        glowPath.lineTo(x, pointY);
      }
    }

    // Draw glow effect first
    canvas.drawPath(glowPath, glowPaint);
    // Draw main wave
    canvas.drawPath(path, paint);
  }

  void _drawLabel(
    Canvas canvas,
    Size size,
    String text,
    double x,
    double y,
    Color color,
  ) {
    final fontSize = enhanced ? 15.0 : 13.0;
    final textSpan = TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        fontFamily: 'LeagueSpartan',
      ),
    );

    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    );

    textPainter.layout();
    textPainter.paint(canvas, Offset(x, y));
  }

  @override
  bool shouldRepaint(WaveformPainter oldDelegate) {
    return isLeftActive != oldDelegate.isLeftActive ||
        isRightActive != oldDelegate.isRightActive ||
        leftFrequency != oldDelegate.leftFrequency ||
        rightFrequency != oldDelegate.rightFrequency ||
        leftVolume != oldDelegate.leftVolume ||
        rightVolume != oldDelegate.rightVolume ||
        leftMuted != oldDelegate.leftMuted ||
        rightMuted != oldDelegate.rightMuted ||
        phase != oldDelegate.phase ||
        enhanced != oldDelegate.enhanced;
  }
}
