// lib/pages/onboarding/widgets/dori_narration_bubble.dart
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_avatar.dart';

/// Dóri narration bubble with typing animation
/// Shows the real Dóri avatar (left) + chat bubble (right)
/// Animation: typing dots (0.8-1.2s) → message appears (fade + slight slide)
class DoriNarrationBubble extends StatefulWidget {
  final String message;
  final double avatarSize;
  final Duration typingDuration;
  final Duration messageFadeDuration;
  final bool autoStart;
  final VoidCallback? onTypingComplete;
  final double breathingScale;
  final AvatarMood mood;

  const DoriNarrationBubble({
    super.key,
    required this.message,
    this.avatarSize = 52,
    this.typingDuration = const Duration(milliseconds: 1000),
    this.messageFadeDuration = const Duration(milliseconds: 350),
    this.autoStart = true,
    this.onTypingComplete,
    this.breathingScale = 1.0,
    this.mood = AvatarMood.happy,
  });

  @override
  State<DoriNarrationBubble> createState() => DoriNarrationBubbleState();
}

class DoriNarrationBubbleState extends State<DoriNarrationBubble>
    with TickerProviderStateMixin {
  late AnimationController _typingController;
  late AnimationController _messageController;
  late Animation<double> _messageFade;
  late Animation<Offset> _messageSlide;

  bool _showTyping = true;
  bool _showMessage = false;

  @override
  void initState() {
    super.initState();

    _typingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    )..repeat();

    _messageController = AnimationController(
      vsync: this,
      duration: widget.messageFadeDuration,
    );

    _messageFade = CurvedAnimation(
      parent: _messageController,
      curve: Curves.easeOut,
    );

    _messageSlide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _messageController,
      curve: Curves.easeOutCubic,
    ));

    if (widget.autoStart) {
      _startTypingSequence();
    }
  }

  @override
  void dispose() {
    _typingController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _startTypingSequence() async {
    setState(() {
      _showTyping = true;
      _showMessage = false;
    });

    await Future.delayed(widget.typingDuration);

    if (!mounted) return;

    setState(() {
      _showTyping = false;
      _showMessage = true;
    });

    _messageController.forward();
    widget.onTypingComplete?.call();
  }

  /// Restart the typing animation (useful when slide becomes visible)
  void restart() {
    _messageController.reset();
    _startTypingSequence();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Real Dóri avatar from the app
        Transform.scale(
          scale: widget.breathingScale,
          child: AppAvatar(
            size: widget.avatarSize,
            mood: widget.mood,
            showSpeechBubble: false,
            enableEyeTracking: false,
            enableInteractions: false,
            enableAIChat: false,
          ),
        ),
        const SizedBox(width: 14),

        // Chat bubble
        Expanded(
          child: _showMessage
              ? SlideTransition(
                  position: _messageSlide,
                  child: FadeTransition(
                    opacity: _messageFade,
                    child: _ChatBubble(message: widget.message),
                  ),
                )
              : _showTyping
                  ? _TypingIndicator(controller: _typingController)
                  : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Chat bubble with message - clean, readable design
class _ChatBubble extends StatelessWidget {
  final String message;

  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A24),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
        border: Border.all(
          color: AppTheme.accentPurple.withValues(alpha:0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha:0.2),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14.5,
          height: 1.5,
          fontWeight: FontWeight.w400,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

/// Typing indicator with animated dots
class _TypingIndicator extends StatelessWidget {
  final AnimationController controller;

  const _TypingIndicator({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A24),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
        border: Border.all(
          color: AppTheme.accentPurple.withValues(alpha:0.2),
        ),
      ),
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (index) {
              final delay = index * 0.2;
              final value = ((controller.value + delay) % 1.0);
              final opacity = 0.3 + (0.7 * _bounce(value));

              return Container(
                margin: EdgeInsets.only(right: index < 2 ? 5 : 0),
                child: Opacity(
                  opacity: opacity,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha:0.8),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  double _bounce(double t) {
    if (t < 0.5) {
      return 4 * t * t * t;
    } else {
      final f = (2 * t - 2);
      return 0.5 * f * f * f + 1;
    }
  }
}

/// Simplified Dóri avatar for smaller use cases (uses real AppAvatar)
class DoriAvatarSmall extends StatelessWidget {
  final double size;
  final AvatarMood mood;

  const DoriAvatarSmall({
    super.key,
    this.size = 32,
    this.mood = AvatarMood.happy,
  });

  @override
  Widget build(BuildContext context) {
    return AppAvatar(
      size: size,
      mood: mood,
      showSpeechBubble: false,
      enableEyeTracking: false,
      enableInteractions: false,
      enableAIChat: false,
    );
  }
}
