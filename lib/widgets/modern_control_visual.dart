// lib/widgets/modern_control_visual.dart
import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../theme/app_theme.dart';

/// Modern circular distance visualization
/// Inspired by premium fitness and music apps
class ModernControlVisual extends StatefulWidget {
  final double? leftDistance;
  final double? rightDistance;
  final String? leftTone;
  final String? rightTone;
  final bool isActive;

  const ModernControlVisual({
    super.key,
    this.leftDistance,
    this.rightDistance,
    this.leftTone,
    this.rightTone,
    this.isActive = false,
  });

  @override
  State<ModernControlVisual> createState() => _ModernControlVisualState();
}

class _ModernControlVisualState extends State<ModernControlVisual>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final diameter = math.min(size.width, size.height * 0.5) * 0.75;

    return SizedBox(
      height: diameter + 100,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Animated pulse rings when active
          if (widget.isActive)
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return CustomPaint(
                  size: Size(diameter, diameter),
                  painter: _PulseRingsPainter(
                    progress: _pulseController.value,
                    color: AppTheme.primaryColor,
                  ),
                );
              },
            ),

          // Main circular gradient orb
          Container(
            width: diameter,
            height: diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  AppTheme.primaryColor.withValues(alpha:0.4),
                  AppTheme.primaryColor.withValues(alpha:0.2),
                  AppTheme.primaryColor.withValues(alpha:0.05),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.4, 0.7, 1.0],
              ),
            ),
          ),

          // Center content
          Container(
            width: diameter * 0.7,
            height: diameter * 0.7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.cardColor,
              border: Border.all(
                color: Colors.white.withValues(alpha:0.1),
                width: 2,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Left sensor display
                _SensorDisplay(
                  label: 'LEFT',
                  distance: widget.leftDistance,
                  tone: widget.leftTone,
                  color: AppTheme.infoColor,
                ),

                const SizedBox(height: 20),

                // Divider
                Container(
                  width: diameter * 0.4,
                  height: 1,
                  color: Colors.white.withValues(alpha:0.1),
                ),

                const SizedBox(height: 20),

                // Right sensor display
                _SensorDisplay(
                  label: 'RIGHT',
                  distance: widget.rightDistance,
                  tone: widget.rightTone,
                  color: AppTheme.successColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Painter for animated pulse rings
class _PulseRingsPainter extends CustomPainter {
  final double progress;
  final Color color;

  _PulseRingsPainter({
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    // Draw 3 expanding rings
    for (int i = 0; i < 3; i++) {
      final ringProgress = (progress + (i * 0.33)) % 1.0;
      final radius = maxRadius * ringProgress;
      final opacity = (1 - ringProgress) * 0.3;

      final paint = Paint()
        ..color = color.withValues(alpha:opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;

      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_PulseRingsPainter oldDelegate) => true;
}

/// Individual sensor display (left/right)
class _SensorDisplay extends StatelessWidget {
  final String label;
  final double? distance;
  final String? tone;
  final Color color;

  const _SensorDisplay({
    required this.label,
    required this.distance,
    required this.tone,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: AppTheme.caption.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        if (distance != null) ...[
          Text(
            distance!.toStringAsFixed(1),
            style: AppTheme.displayLarge.copyWith(
              fontSize: 38,
              color: color,
            ),
          ),
          Text(
            'cm',
            style: AppTheme.bodySmall.copyWith(
              color: color.withValues(alpha:0.7),
            ),
          ),
        ] else ...[
          Text(
            '--',
            style: AppTheme.displayLarge.copyWith(
              fontSize: 38,
              color: AppTheme.textTertiary,
            ),
          ),
        ],
        if (tone != null) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: color.withValues(alpha:0.15),
              borderRadius: BorderRadius.circular(AppTheme.radiusFull),
            ),
            child: Text(
              tone!,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
