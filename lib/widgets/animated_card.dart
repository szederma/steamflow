// lib/widgets/animated_card.dart
import 'package:flutter/material.dart';

/// Professional animated card with hover effects and better styling
class AnimatedCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final double? elevation;
  final BorderRadius? borderRadius;
  final bool enableHoverEffect;
  final bool showBorder;

  const AnimatedCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.color,
    this.elevation,
    this.borderRadius,
    this.enableHoverEffect = true,
    this.showBorder = true,
  });

  @override
  State<AnimatedCard> createState() => _AnimatedCardState();
}

class _AnimatedCardState extends State<AnimatedCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPointerDown() {
    _controller.forward();
  }

  void _onPointerUp() {
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius = widget.borderRadius ?? BorderRadius.circular(20);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTapDown: widget.onTap != null ? (_) => _onPointerDown() : null,
        onTapUp: widget.onTap != null ? (_) => _onPointerUp() : null,
        onTapCancel: widget.onTap != null ? () => _onPointerUp() : null,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isHovered && widget.enableHoverEffect && widget.onTap != null
              ? 1.02
              : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: widget.padding ?? const EdgeInsets.all(18),
              decoration: BoxDecoration(
                // Clean, minimal card background
                color: widget.color ?? const Color(0xFF1A1A1A),
                borderRadius: borderRadius,
                border: widget.showBorder
                    ? Border.all(
                        // Very subtle border
                        color: _isHovered && widget.enableHoverEffect
                            ? Colors.white.withValues(alpha:0.12)
                            : Colors.white.withValues(alpha:0.06),
                        width: 1,
                      )
                    : null,
                // Clean shadow, no glow
                boxShadow: _isHovered &&
                        widget.enableHoverEffect &&
                        widget.onTap != null
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha:0.2),
                          blurRadius: 16,
                          spreadRadius: 0,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha:0.08),
                          blurRadius: 8,
                          spreadRadius: 0,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradient card with animated background
class GradientCard extends StatelessWidget {
  final Widget child;
  final List<Color> gradientColors;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final bool showBorder;

  const GradientCard({
    super.key,
    required this.child,
    required this.gradientColors,
    this.padding,
    this.onTap,
    this.showBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      color: Colors.transparent,
      showBorder: showBorder,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        padding: padding ?? const EdgeInsets.all(20),
        child: child,
      ),
    );
  }
}
