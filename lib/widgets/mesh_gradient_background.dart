import 'package:flutter/material.dart';

class MeshGradientBackground extends StatelessWidget {
  final List<Color> colors;
  final int variant;

  const MeshGradientBackground({
    super.key,
    required this.colors,
    required this.variant,
  });

  @override
  Widget build(BuildContext context) {
    // Base background color
    final baseColor = colors[0].withValues(alpha:0.15);
    final accentColor = colors.length > 1 ? colors[1] : colors[0];

    return Container(
      color: baseColor,
      child: Stack(
        children: [
          // Custom painted "looping lines"
          Positioned.fill(
            child: CustomPaint(
              painter: LoopingLinePainter(
                colors: [colors[0], accentColor],
                variant: variant,
              ),
            ),
          ),

          // Subtle glass overlay for premium feel
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha:0.12),
                    Colors.white.withValues(alpha:0.02),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.4, 1.0],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LoopingLinePainter extends CustomPainter {
  final List<Color> colors;
  final int variant;

  LoopingLinePainter({required this.colors, required this.variant});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Draw 1-2 distinct, clean looping lines mostly on the right side
    _drawLoopingLine(canvas, size, paint);
  }

  void _drawLoopingLine(Canvas canvas, Size size, Paint paint) {
    final path = Path();
    final color = colors[0];
    final accent = colors.length > 1 ? colors[1] : colors[0];

    // Thinner than a blob, but thick enough to be a "thick line"
    paint.strokeWidth = size.width * 0.25;

    // Create a shader that follows the line roughly
    final shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        color.withValues(alpha:0.8),
        accent.withValues(alpha:0.4),
        color.withValues(alpha:0.0),
      ],
      stops: const [0.0, 0.6, 1.0],
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    paint.shader = shader;

    // All variants focus on the right side (width * 0.5 to width * 1.0)
    switch (variant % 4) {
      case 0: // S-curve loop on right
        path.moveTo(size.width * 0.6, -size.height * 0.1);
        path.cubicTo(
          size.width * 1.2, size.height * 0.2, // Control point 1 (far right)
          size.width * 0.4, size.height * 0.5, // Control point 2 (center)
          size.width * 0.9, size.height * 1.1, // End point (bottom right)
        );
        break;

      case 1: // C-curve loop
        path.moveTo(size.width * 0.9, -size.height * 0.1);
        path.quadraticBezierTo(
          size.width * 0.4, size.height * 0.5, // Control point (pulls left)
          size.width * 1.0, size.height * 1.1, // End point (bottom right)
        );
        break;

      case 2: // Double loop / Figure 8 style top half
        path.moveTo(size.width * 0.5, size.height * 0.2);
        path.cubicTo(
          size.width * 1.1,
          size.height * 0.1,
          size.width * 1.1,
          size.height * 0.9,
          size.width * 0.6,
          size.height * 1.1,
        );
        break;

      case 3: // Bottom-up sweep
        path.moveTo(size.width * 0.7, size.height * 1.2);
        path.cubicTo(
          size.width * 1.2,
          size.height * 0.8,
          size.width * 0.5,
          size.height * 0.4,
          size.width * 0.8,
          -size.height * 0.1,
        );
        break;
    }

    canvas.drawPath(path, paint);

    // Optional: Add a second, thinner accent line for depth (very subtle)
    final path2 = Path();
    paint.strokeWidth = size.width * 0.15;
    paint.shader = LinearGradient(
      colors: [accent.withValues(alpha:0.4), accent.withValues(alpha:0.0)],
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    switch (variant % 4) {
      case 0:
        path2.moveTo(size.width * 0.8, size.height * 0.1);
        path2.quadraticBezierTo(
          size.width * 1.1,
          size.height * 0.4,
          size.width * 0.8,
          size.height * 0.8,
        );
        break;
      case 1:
        path2.moveTo(size.width * 1.1, size.height * 0.3);
        path2.quadraticBezierTo(
          size.width * 0.7,
          size.height * 0.6,
          size.width * 1.1,
          size.height * 0.9,
        );
        break;
      // Add more if needed, but keeping it simple "not too much"
    }
    if (variant % 2 == 0) {
      // Only draw accent on some variants to keep it clean
      canvas.drawPath(path2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
