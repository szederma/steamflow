// lib/widgets/proactive_tip_widget.dart
import 'dart:async';
import 'package:flutter/material.dart';
import '../services/ai_memory_service.dart';

/// Proactive tip bubble that appears near the avatar
/// Shows contextual tips based on page, inactivity, or first visit
class ProactiveTipBubble extends StatefulWidget {
  const ProactiveTipBubble({
    super.key,
    required this.pageRoute,
    this.isFirstVisit = false,
    this.onTap,
    this.onDismiss,
    this.alignment = Alignment.topRight,
    this.margin = const EdgeInsets.only(top: 8),
  });

  final String pageRoute;
  final bool isFirstVisit;
  final VoidCallback? onTap;
  final VoidCallback? onDismiss;
  final Alignment alignment;
  final EdgeInsets margin;

  @override
  State<ProactiveTipBubble> createState() => _ProactiveTipBubbleState();
}

class _ProactiveTipBubbleState extends State<ProactiveTipBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  
  ProactiveTip? _currentTip;
  Timer? _inactivityTimer;
  Timer? _autoDismissTimer;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _scaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0, 0.5)),
    );

    _checkForTips();
  }

  @override
  void didUpdateWidget(ProactiveTipBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pageRoute != oldWidget.pageRoute) {
      _dismissed = false;
      _checkForTips();
    }
  }

  void _checkForTips() {
    _inactivityTimer?.cancel();
    
    final memoryService = AIMemoryService.instance;
    final tips = memoryService.getTipsForPage(
      widget.pageRoute,
      isFirstVisit: widget.isFirstVisit,
    );

    if (tips.isEmpty) {
      _hideTip();
      return;
    }

    // Check for immediate tips (first_visit)
    final immediateTip = tips.firstWhere(
      (t) => t.trigger == 'first_visit',
      orElse: () => tips.first,
    );

    if (immediateTip.trigger == 'first_visit' && !_dismissed) {
      _showTip(immediateTip);
      return;
    }

    // Set up inactivity timer for other tips
    final inactivityTip = tips.firstWhere(
      (t) => t.trigger == 'inactivity' && t.inactivitySeconds != null,
      orElse: () => tips.first,
    );

    if (inactivityTip.trigger == 'inactivity' && inactivityTip.inactivitySeconds != null) {
      _inactivityTimer = Timer(
        Duration(seconds: inactivityTip.inactivitySeconds!),
        () {
          if (mounted && !_dismissed) {
            _showTip(inactivityTip);
          }
        },
      );
    }
  }

  void _showTip(ProactiveTip tip) {
    if (_dismissed) return;
    
    setState(() {
      _currentTip = tip;
    });
    
    _controller.forward(from: 0);
    
    // Mark as shown
    AIMemoryService.instance.markTipAsShown(tip.id);
    
    // Auto-dismiss after 10 seconds
    _autoDismissTimer?.cancel();
    _autoDismissTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) {
        _dismissTip();
      }
    });
  }

  void _hideTip() {
    _controller.reverse().then((_) {
      if (mounted) {
        setState(() {
          _currentTip = null;
        });
      }
    });
  }

  void _dismissTip() {
    _dismissed = true;
    _hideTip();
    widget.onDismiss?.call();
  }

  void _onTipTap() {
    widget.onTap?.call();
    _dismissTip();
  }

  /// Reset inactivity timer - call this when user interacts with the page
  void resetInactivityTimer() {
    _inactivityTimer?.cancel();
    if (_currentTip != null) {
      _dismissTip();
    }
    _checkForTips();
  }

  @override
  void dispose() {
    _controller.dispose();
    _inactivityTimer?.cancel();
    _autoDismissTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_currentTip == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: widget.margin,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Opacity(
            opacity: _fadeAnimation.value,
            child: Transform.scale(
              scale: _scaleAnimation.value,
              alignment: widget.alignment,
              child: child,
            ),
          );
        },
        child: _TipBubble(
          message: _currentTip!.message,
          onTap: _onTipTap,
          onDismiss: _dismissTip,
        ),
      ),
    );
  }
}

/// The actual tip bubble UI
class _TipBubble extends StatelessWidget {
  const _TipBubble({
    required this.message,
    this.onTap,
    this.onDismiss,
  });

  final String message;
  final VoidCallback? onTap;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark 
              ? const Color(0xFF2D2D3A)
              : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.3),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Lightbulb icon
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.lightbulb_outline,
                color: theme.colorScheme.primary,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            // Message
            Flexible(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark ? Colors.white : Colors.black87,
                  height: 1.3,
                ),
              ),
            ),
            // Close button
            GestureDetector(
              onTap: onDismiss,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.close,
                  size: 16,
                  color: isDark 
                      ? Colors.white54 
                      : Colors.black38,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Overlay widget that combines AppAvatar with proactive tips
/// Use this instead of AppAvatar directly to get proactive tip functionality
class AvatarWithTips extends StatelessWidget {
  const AvatarWithTips({
    super.key,
    required this.avatar,
    required this.pageRoute,
    this.isFirstVisit = false,
    this.onTipTap,
    this.tipPosition = TipPosition.above,
  });

  final Widget avatar;
  final String pageRoute;
  final bool isFirstVisit;
  final VoidCallback? onTipTap;
  final TipPosition tipPosition;

  @override
  Widget build(BuildContext context) {
    final tipWidget = ProactiveTipBubble(
      pageRoute: pageRoute,
      isFirstVisit: isFirstVisit,
      onTap: onTipTap,
    );

    switch (tipPosition) {
      case TipPosition.above:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            tipWidget,
            avatar,
          ],
        );
      case TipPosition.below:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            avatar,
            tipWidget,
          ],
        );
      case TipPosition.left:
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tipWidget,
            const SizedBox(width: 8),
            avatar,
          ],
        );
      case TipPosition.right:
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            avatar,
            const SizedBox(width: 8),
            tipWidget,
          ],
        );
    }
  }
}

enum TipPosition {
  above,
  below,
  left,
  right,
}
