// lib/widgets/app_avatar.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'ai_chat_widget.dart';
import 'ai_suggestion_widgets.dart';

/// Dóri - Realistic interactive avatar with physics-based animations
/// Features: Page-wide cursor tracking, realistic side wave, spring physics
class AppAvatar extends StatefulWidget {
  const AppAvatar({
    super.key,
    this.size = 120,
    this.mood = AvatarMood.happy,
    this.action = AvatarAction.idle,
    this.message,
    this.onTap,
    this.showSpeechBubble = true,
    this.enableEyeTracking = true,
    this.enableInteractions = true,
    this.enableAIChat = true,
    this.currentPage,
    this.currentExercise,
  });

  final double size;
  final AvatarMood mood;
  final AvatarAction action;
  final String? message;
  final VoidCallback? onTap;
  final bool showSpeechBubble;
  final bool enableEyeTracking;
  final bool enableInteractions;

  /// If true, tapping Dóri opens the AI chat modal
  final bool enableAIChat;

  /// Current page name for AI context (e.g., "Home", "High/Low Tones Exercise")
  final String? currentPage;

  /// Current exercise name for AI context
  final String? currentExercise;

  @override
  State<AppAvatar> createState() => AppAvatarState();
}

class AppAvatarState extends State<AppAvatar> with TickerProviderStateMixin {
  // Physics-based spring values
  double _eyeX = 0, _eyeY = 0;
  double _eyeVelX = 0, _eyeVelY = 0;
  double _targetEyeX = 0, _targetEyeY = 0;

  double _armAngle = 0;
  double _armVelocity = 0;
  double _targetArmAngle = 0;

  double _handWave = 0;
  double _handVelocity = 0;

  double _hairSway = 0;

  // Animation state
  late Ticker _ticker;
  double _time = 0;
  double _lastTime = 0;

  // Blink state
  double _blinkValue = 1.0;
  double _nextBlinkTime = 0;
  bool _isBlinking = false;

  // Interaction state
  AvatarMood _currentMood = AvatarMood.happy;
  bool _isHovered = false;
  bool _isWaving = false;
  double _waveStartTime = 0;

  // Speaking state
  bool _isSpeaking = false;
  double _speakingEndTime = 0;
  double _mouthOpenness = 0; // 0-1 for mouth animation

  // Position tracking
  final GlobalKey _avatarKey = GlobalKey();
  Offset? _avatarGlobalPosition;
  Size? _avatarSize;

  // Spring constants
  static const double _eyeSpringK = 8.0; // Stiffness
  static const double _eyeDamping = 4.5; // Damping
  static const double _armSpringK = 12.0;
  static const double _armDamping = 5.0;
  static const double _handSpringK = 25.0;
  static const double _handDamping = 3.0;

  @override
  void initState() {
    super.initState();
    _currentMood = widget.mood;
    _nextBlinkTime = 2.0 + math.Random().nextDouble() * 2.0;

    _ticker = createTicker(_onTick)..start();

    // Start waving if action is set
    if (widget.action == AvatarAction.waving) {
      WidgetsBinding.instance.addPostFrameCallback((_) => startWaving());
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed.inMicroseconds / 1000000.0) - _lastTime;
    _lastTime = elapsed.inMicroseconds / 1000000.0;
    _time = _lastTime;

    if (dt <= 0 || dt > 0.1) return; // Skip bad frames

    setState(() {
      _updatePhysics(dt);
      _updateAnimations(dt);
      _updateBlink(dt);
      _updateWave(dt);
      _updateSpeaking(dt);
    });
  }

  void _updatePhysics(double dt) {
    // Eye spring physics - smooth follow
    final eyeForceX =
        (_targetEyeX - _eyeX) * _eyeSpringK - _eyeVelX * _eyeDamping;
    final eyeForceY =
        (_targetEyeY - _eyeY) * _eyeSpringK - _eyeVelY * _eyeDamping;
    _eyeVelX += eyeForceX * dt;
    _eyeVelY += eyeForceY * dt;
    _eyeX += _eyeVelX * dt;
    _eyeY += _eyeVelY * dt;

    // Arm spring physics
    final armForce = (_targetArmAngle - _armAngle) * _armSpringK -
        _armVelocity * _armDamping;
    _armVelocity += armForce * dt;
    _armAngle += _armVelocity * dt;

    // Hand wave - smooth back and forth when arm is raised
    if (_isWaving && _armAngle > 0.5) {
      // Natural wave motion
      final wavePhase = (_time - _waveStartTime) * 6.0;
      final targetWave = math.sin(wavePhase) * 0.35;
      final handForce = (targetWave - _handWave) * _handSpringK -
          _handVelocity * _handDamping;
      _handVelocity += handForce * dt;
      _handWave += _handVelocity * dt;
    } else {
      // Return to rest
      final handForce =
          (0 - _handWave) * _handSpringK - _handVelocity * _handDamping;
      _handVelocity += handForce * dt;
      _handWave += _handVelocity * dt;
    }
  }

  void _updateSpeaking(double dt) {
    if (_isSpeaking) {
      if (_time >= _speakingEndTime) {
        // Speaking finished
        _isSpeaking = false;
        _mouthOpenness = 0;
      } else {
        // Animate mouth - natural speech rhythm with varying openness
        // Multiple sine waves for more natural movement
        final phase1 = math.sin(_time * 12) * 0.4;
        final phase2 = math.sin(_time * 7.3 + 1.2) * 0.3;
        final phase3 = math.sin(_time * 4.7 + 2.5) * 0.3;
        _mouthOpenness = ((phase1 + phase2 + phase3).abs()).clamp(0.0, 1.0);
      }
    }
  }

  void _updateAnimations(double dt) {
    // Very subtle hair sway - barely noticeable
    _hairSway = math.sin(_time * 0.4) * 0.008;

    // Subtle idle eye drift when no cursor
    if (_targetEyeX == 0 && _targetEyeY == 0 && !_isHovered) {
      _targetEyeX = math.sin(_time * 0.3) * 0.3;
      _targetEyeY = math.sin(_time * 0.25 + 1) * 0.2;
    }
  }

  void _updateBlink(double dt) {
    if (_isBlinking) {
      _blinkValue -= dt * 12; // Fast close
      if (_blinkValue <= 0) {
        _blinkValue = 0;
        _isBlinking = false;
      }
    } else if (_blinkValue < 1.0) {
      _blinkValue += dt * 6; // Slower open
      if (_blinkValue >= 1.0) {
        _blinkValue = 1.0;
        _nextBlinkTime = _time + 2.0 + math.Random().nextDouble() * 3.0;
        // Occasional double blink
        if (math.Random().nextDouble() < 0.15) {
          _nextBlinkTime = _time + 0.15;
        }
      }
    } else if (_time >= _nextBlinkTime) {
      _isBlinking = true;
    }
  }

  void _updateWave(double dt) {
    if (!_isWaving) return;

    final waveElapsed = _time - _waveStartTime;

    // Phase 1: Raise arm up (0-0.4s)
    if (waveElapsed < 0.4) {
      _targetArmAngle = 1.0; // Arm raised up
    }
    // Phase 2: Wave hand back and forth (0.4-2.0s)
    else if (waveElapsed < 2.0) {
      _targetArmAngle = 1.0;
      // Hand wave handled in physics
    }
    // Phase 3: Lower arm (2.0-2.5s)
    else if (waveElapsed < 2.5) {
      _targetArmAngle = 0;
    }
    // Done
    else {
      _isWaving = false;
      _targetArmAngle = 0;
    }
  }

  void _updateAvatarPosition() {
    final RenderBox? box =
        _avatarKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      _avatarGlobalPosition = box.localToGlobal(Offset.zero);
      _avatarSize = box.size;
    }
  }

  /// Call this from parent to update eye tracking based on global cursor position
  void updateEyeTarget(Offset globalPosition) {
    if (!widget.enableEyeTracking) return;

    _updateAvatarPosition();
    if (_avatarGlobalPosition == null || _avatarSize == null) return;

    // Calculate center of avatar face
    final centerX = _avatarGlobalPosition!.dx + _avatarSize!.width / 2;
    final centerY = _avatarGlobalPosition!.dy + _avatarSize!.height * 0.35;

    // Calculate direction to cursor (normalized)
    final dx = (globalPosition.dx - centerX) / 200; // Sensitivity
    final dy = (globalPosition.dy - centerY) / 200;

    // Apply with limits
    _targetEyeX = dx.clamp(-2.5, 2.5);
    _targetEyeY = dy.clamp(-1.5, 2.0);
    _isHovered = true;
  }

  void resetEyeTarget() {
    _targetEyeX = 0;
    _targetEyeY = 0;
    _isHovered = false;
  }

  void startWaving() {
    if (_isWaving) return;
    _isWaving = true;
    _waveStartTime = _time;
  }

  /// Start speaking animation - duration based on text length
  /// Roughly 50ms per character for natural reading pace
  void startSpeaking(String text) {
    _isSpeaking = true;
    // Calculate duration: minimum 1.5s, ~50ms per character, max 8s
    final duration = (text.length * 0.05).clamp(1.5, 8.0);
    _speakingEndTime = _time + duration;
  }

  void stopSpeaking() {
    _isSpeaking = false;
    _mouthOpenness = 0;
  }

  void _onTap() {
    // Start wave on tap
    startWaving();

    // Open AI chat if enabled
    if (widget.enableAIChat) {
      showAIChatModal(
        context,
        currentPage: widget.currentPage,
        currentExercise: widget.currentExercise,
      );
    }

    widget.onTap?.call();
  }

  @override
  void didUpdateWidget(AppAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mood != oldWidget.mood) {
      _currentMood = widget.mood;
    }
    if (widget.action == AvatarAction.waving &&
        oldWidget.action != AvatarAction.waving &&
        !_isWaving) {
      startWaving();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.enableInteractions ? _onTap : null,
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) {
          resetEyeTarget();
          setState(() => _isHovered = false);
        },
        onHover: (event) => updateEyeTarget(event.position),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.showSpeechBubble && widget.message != null)
              _SpeechBubble(message: widget.message!),
            SizedBox(
              key: _avatarKey,
              width: widget.size,
              height: widget.size * 1.3, // Shorter proportions
              child: CustomPaint(
                painter: _DoriPainter(
                  mood: _currentMood,
                  blinkValue: _blinkValue,
                  eyeOffsetX: _eyeX,
                  eyeOffsetY: _eyeY,
                  armAngle: _armAngle,
                  handWave: _handWave,
                  hairSway: _hairSway,
                  isHovered: _isHovered,
                  isWaving: _isWaving,
                  mouthOpenness: _mouthOpenness,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== PAGE-WIDE EYE TRACKING WRAPPER ====================

/// Wrap your page content with this to enable page-wide eye tracking
class AvatarEyeTrackingRegion extends StatelessWidget {
  const AvatarEyeTrackingRegion({
    super.key,
    required this.avatarKey,
    required this.child,
  });

  final GlobalKey<AppAvatarState> avatarKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onHover: (event) {
        avatarKey.currentState?.updateEyeTarget(event.position);
      },
      onExit: (_) {
        avatarKey.currentState?.resetEyeTarget();
      },
      child: Listener(
        onPointerMove: (event) {
          avatarKey.currentState?.updateEyeTarget(event.position);
        },
        behavior: HitTestBehavior.translucent,
        child: child,
      ),
    );
  }
}

// ==================== SPEECH BUBBLE ====================

class _SpeechBubble extends StatefulWidget {
  const _SpeechBubble({required this.message});
  final String message;

  @override
  State<_SpeechBubble> createState() => _SpeechBubbleState();
}

class _SpeechBubbleState extends State<_SpeechBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0, 0.7)),
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _controller.forward();
  }

  @override
  void didUpdateWidget(_SpeechBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.message != oldWidget.message) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return SlideTransition(
          position: _slideAnimation,
          child: Transform.scale(
            scale: _scaleAnimation.value,
            alignment: Alignment.bottomCenter,
            child: Opacity(
              opacity: _fadeAnimation.value,
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                constraints: const BoxConstraints(maxWidth: 280),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha:0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: buildFormattedAIText(
                  widget.message,
                  baseStyle: const TextStyle(
                    color: Color(0xFF2D3436),
                    fontSize: 14,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ==================== REALISTIC DÓRI PAINTER ====================

class _DoriPainter extends CustomPainter {
  _DoriPainter({
    required this.mood,
    required this.blinkValue,
    required this.eyeOffsetX,
    required this.eyeOffsetY,
    required this.armAngle,
    required this.handWave,
    required this.hairSway,
    required this.isHovered,
    required this.isWaving,
    this.mouthOpenness = 0,
  });

  final AvatarMood mood;
  final double blinkValue;
  final double eyeOffsetX;
  final double eyeOffsetY;
  final double armAngle;
  final double handWave;
  final double hairSway;
  final bool isHovered;
  final bool isWaving;
  final double mouthOpenness; // 0-1 for speaking animation

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final s = size.width / 100;

    // ===== COLOR PALETTE =====
    const skinLight = Color(0xFFFCEBE0);
    const skinBase = Color(0xFFF5D5C5);
    const skinMid = Color(0xFFEDC5B5);
    const skinShadow = Color(0xFFDDB0A0);
    const skinDark = Color(0xFFCB9A8A);

    const hairLight = Color(0xFFBD9A70);
    const hairBase = Color(0xFFA07F58);
    const hairMid = Color(0xFF7D6245);
    const hairDark = Color(0xFF5C4832);
    const hairHighlight = Color(0xFFD4B088);

    const eyeWhite = Color(0xFFFFFDF8);
    const eyeIris = Color(0xFF6B5848);
    const eyePupil = Color(0xFF252018);
    const eyebrowColor = Color(0xFF6A5545);
    const lashColor = Color(0xFF3A3028);

    const lipBase = Color(0xFFD4A098);
    const lipDark = Color(0xFFC08080);
    const lipLight = Color(0xFFE8BBB0);
    const teethColor = Color(0xFFFFFCF8);

    const blushColor = Color(0xFFEAA898);
    const freckleColor = Color(0xFFD0A090);

    const shirtRed = Color(0xFFE24545);
    const shirtWhite = Color(0xFFFFFBF5);

    // Draw layers back to front
    _drawHairBack(canvas, cx, s, hairBase, hairMid, hairDark, hairHighlight);
    _drawNeck(canvas, cx, s, skinBase, skinMid, skinShadow);
    _drawShoulders(canvas, cx, s, shirtRed, shirtWhite);
    // Only draw arm when waving
    if (isWaving || armAngle > 0.05) {
      _drawWavingArm(
          canvas, cx, s, skinBase, skinMid, skinShadow, shirtRed, shirtWhite);
    }
    _drawEars(canvas, cx, s, skinBase, skinMid, skinShadow);
    _drawFace(
        canvas, cx, s, skinLight, skinBase, skinMid, skinShadow, skinDark);
    _drawFreckles(canvas, cx, s, freckleColor);
    _drawHairFront(
        canvas, cx, s, hairLight, hairBase, hairMid, hairDark, hairHighlight);
    _drawEyebrows(canvas, cx, s, eyebrowColor);
    _drawEyes(canvas, cx, s, eyeWhite, eyeIris, eyePupil, lashColor);
    _drawNose(canvas, cx, s, skinMid, skinShadow);
    _drawBlush(canvas, cx, s, blushColor);
    _drawMouth(canvas, cx, s, lipBase, lipDark, lipLight, teethColor);
  }

  void _drawHairBack(Canvas canvas, double cx, double s, Color base, Color mid,
      Color dark, Color highlight) {
    canvas.save();
    canvas.translate(cx, 85 * s);
    canvas.rotate(hairSway);
    canvas.translate(-cx, -85 * s);

    // Long wavy hair
    final hairPath = Path();
    hairPath.moveTo(cx - 36 * s, 32 * s);
    hairPath.cubicTo(
      cx - 46 * s,
      55 * s,
      cx - 44 * s,
      90 * s,
      cx - 38 * s,
      130 * s,
    );
    hairPath.lineTo(cx - 32 * s, 145 * s);
    hairPath.lineTo(cx + 32 * s, 145 * s);
    hairPath.lineTo(cx + 38 * s, 130 * s);
    hairPath.cubicTo(
      cx + 44 * s,
      90 * s,
      cx + 46 * s,
      55 * s,
      cx + 36 * s,
      32 * s,
    );
    hairPath.close();

    canvas.drawPath(
      hairPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [mid, base, mid, dark],
          stops: const [0.0, 0.35, 0.7, 1.0],
        ).createShader(Rect.fromLTWH(cx - 46 * s, 32 * s, 92 * s, 113 * s)),
    );

    // Wavy texture lines
    final wavePaint = Paint()
      ..color = dark.withValues(alpha:0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * s
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 6; i++) {
      final xOff = (i - 2.5) * 10 * s;
      final path = Path();
      path.moveTo(cx + xOff, 65 * s + i * 6 * s);
      path.quadraticBezierTo(
        cx + xOff + 5 * s,
        85 * s + i * 6 * s,
        cx + xOff - 2 * s,
        105 * s + i * 6 * s,
      );
      canvas.drawPath(path, wavePaint);
    }

    canvas.restore();
  }

  void _drawNeck(
      Canvas canvas, double cx, double s, Color base, Color mid, Color shadow) {
    // Shorter, more realistic neck
    final neckRect = Rect.fromCenter(
      center: Offset(cx, 95 * s),
      width: 26 * s,
      height: 18 * s,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(neckRect, Radius.circular(10 * s)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [shadow, mid, base, base, mid, shadow],
          stops: const [0.0, 0.18, 0.35, 0.65, 0.82, 1.0],
        ).createShader(neckRect),
    );

    // Shadow under chin
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, 87 * s), width: 28 * s, height: 6 * s),
      Paint()..color = shadow.withValues(alpha:0.25),
    );
  }

  void _drawShoulders(
      Canvas canvas, double cx, double s, Color red, Color white) {
    // Shoulders positioned for shorter neck
    final shirtPath = Path();
    shirtPath.moveTo(cx - 48 * s, 130 * s);
    shirtPath.quadraticBezierTo(cx - 42 * s, 102 * s, cx - 18 * s, 100 * s);
    shirtPath.lineTo(cx + 18 * s, 100 * s);
    shirtPath.quadraticBezierTo(cx + 42 * s, 102 * s, cx + 48 * s, 130 * s);
    shirtPath.close();

    canvas.drawPath(shirtPath, Paint()..color = white);

    // Stripes
    canvas.save();
    canvas.clipPath(shirtPath);
    for (var i = 0; i < 7; i++) {
      final y = 100 * s + i * 5 * s;
      if (i % 2 == 0) {
        canvas.drawRect(
          Rect.fromLTWH(cx - 48 * s, y, 96 * s, 3 * s),
          Paint()..color = red,
        );
      }
    }
    canvas.restore();

    // Collar shadow
    final collarPath = Path();
    collarPath.moveTo(cx - 15 * s, 108 * s);
    collarPath.quadraticBezierTo(cx, 115 * s, cx + 15 * s, 108 * s);
    canvas.drawPath(
      collarPath,
      Paint()
        ..color = white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * s
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawWavingArm(Canvas canvas, double cx, double s, Color skinBase,
      Color skinMid, Color skinShadow, Color red, Color white) {
    // Natural waving arm - raised UP with hand waving side to side

    canvas.save();

    // Shoulder connection point (right side)
    final shoulderX = cx + 38 * s;
    final shoulderY = 105 * s;

    // Arm angle: 0 = down, 1.0 = raised up for waving
    // When raised, arm goes UP and slightly out
    final raiseAmount = armAngle.clamp(0.0, 1.0);

    // Upper arm rotation - raises arm up
    final upperArmAngle =
        -raiseAmount * 2.2; // Rotate up (negative = counterclockwise)

    canvas.translate(shoulderX, shoulderY);
    canvas.rotate(upperArmAngle);

    final upperArmLen = 25 * s;
    final forearmLen = 22 * s;

    // Upper arm with sleeve
    final upperArmPath = Path();
    upperArmPath.moveTo(-6 * s, -2 * s);
    upperArmPath.lineTo(-5 * s, upperArmLen);
    upperArmPath.lineTo(5 * s, upperArmLen);
    upperArmPath.lineTo(6 * s, -2 * s);
    upperArmPath.close();

    // Sleeve with stripes
    canvas.save();
    canvas.clipPath(upperArmPath);
    canvas.drawPath(upperArmPath, Paint()..color = white);
    for (var i = 0; i < 4; i++) {
      final y = i * 6 * s;
      if (i % 2 == 0) {
        canvas.drawRect(
          Rect.fromLTWH(-7 * s, y, 14 * s, 3.5 * s),
          Paint()..color = red,
        );
      }
    }
    canvas.restore();

    // Move to elbow
    canvas.translate(0, upperArmLen);

    // Forearm bends at elbow - when raised, forearm points UP
    // Add wave motion to the forearm/hand
    final elbowBend = raiseAmount * 0.8; // Bend elbow when raised
    canvas.rotate(elbowBend + handWave);

    // Forearm (skin)
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(-4 * s, 0, 8 * s, forearmLen),
        bottomLeft: Radius.circular(4 * s),
        bottomRight: Radius.circular(4 * s),
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [skinShadow, skinBase, skinMid],
        ).createShader(Rect.fromLTWH(-4 * s, 0, 8 * s, forearmLen)),
    );

    // Hand
    final handY = forearmLen;

    // Palm - simple oval
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(0, handY + 5 * s), width: 10 * s, height: 12 * s),
      Paint()..color = skinBase,
    );

    // Simple fingers
    final fingerPaint = Paint()
      ..color = skinBase
      ..strokeWidth = 2.5 * s
      ..strokeCap = StrokeCap.round;

    // 4 fingers
    for (var i = 0; i < 4; i++) {
      final xOff = (i - 1.5) * 2.2 * s;
      canvas.drawLine(
        Offset(xOff, handY + 9 * s),
        Offset(xOff, handY + 16 * s),
        fingerPaint,
      );
    }

    // Thumb
    canvas.drawLine(
      Offset(-4 * s, handY + 3 * s),
      Offset(-8 * s, handY + 8 * s),
      fingerPaint,
    );

    canvas.restore();
  }

  void _drawEars(
      Canvas canvas, double cx, double s, Color base, Color mid, Color shadow) {
    for (final side in [-1.0, 1.0]) {
      // Ears positioned for realistic face
      final earX = cx + 32 * s * side;
      final earY = 50 * s;

      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(earX, earY), width: 9 * s, height: 14 * s),
        Paint()
          ..shader = RadialGradient(
            center: Alignment(0.3 * side, -0.2),
            colors: [base, mid, shadow],
            stops: const [0.4, 0.7, 1.0],
          ).createShader(Rect.fromCenter(
              center: Offset(earX, earY), width: 9 * s, height: 14 * s)),
      );

      // Inner ear
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(earX, earY), width: 4 * s, height: 7 * s),
        Paint()..color = shadow.withValues(alpha:0.35),
      );
    }
  }

  void _drawFace(Canvas canvas, double cx, double s, Color light, Color base,
      Color mid, Color shadow, Color dark) {
    // Realistic face proportions
    final faceRect = Rect.fromCenter(
      center: Offset(cx, 48 * s),
      width: 60 * s,
      height: 70 * s,
    );

    // Main face with subtle 3D gradient
    canvas.drawOval(
      faceRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.1, -0.15),
          radius: 0.9,
          colors: [light, base, mid, shadow],
          stops: const [0.0, 0.45, 0.75, 1.0],
        ).createShader(faceRect),
    );

    // Subtle forehead highlight
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(cx - 3 * s, 28 * s), width: 24 * s, height: 14 * s),
      Paint()..color = light.withValues(alpha:0.3),
    );

    // Subtle cheek highlights
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(cx - 16 * s, 50 * s), width: 12 * s, height: 10 * s),
      Paint()..color = light.withValues(alpha:0.2),
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(cx + 15 * s, 51 * s), width: 10 * s, height: 9 * s),
      Paint()..color = light.withValues(alpha:0.15),
    );

    // Subtle jaw shadow
    canvas.drawArc(
      Rect.fromCenter(
          center: Offset(cx, 75 * s), width: 38 * s, height: 20 * s),
      0.2,
      math.pi - 0.4,
      false,
      Paint()
        ..color = shadow.withValues(alpha:0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * s,
    );

    // Temple shadows
    for (final side in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(cx + 27 * s * side, 42 * s),
            width: 9 * s,
            height: 20 * s),
        Paint()..color = shadow.withValues(alpha:0.12),
      );
    }
  }

  void _drawFreckles(Canvas canvas, double cx, double s, Color color) {
    final random = math.Random(42);
    final positions = [
      Offset(cx - 3 * s, 52 * s),
      Offset(cx + 2 * s, 55 * s),
      Offset(cx - 1 * s, 57 * s),
      Offset(cx - 13 * s, 48 * s),
      Offset(cx - 16 * s, 52 * s),
      Offset(cx - 11 * s, 55 * s),
      Offset(cx - 19 * s, 50 * s),
      Offset(cx - 14 * s, 57 * s),
      Offset(cx + 13 * s, 50 * s),
      Offset(cx + 16 * s, 54 * s),
      Offset(cx + 11 * s, 52 * s),
      Offset(cx + 18 * s, 52 * s),
      Offset(cx - 9 * s, 34 * s),
      Offset(cx + 6 * s, 32 * s),
      Offset(cx - 2 * s, 37 * s),
    ];

    for (final pos in positions) {
      final r = 0.7 * s + random.nextDouble() * 0.5 * s;
      canvas.drawCircle(
          pos,
          r,
          Paint()
            ..color = color.withValues(alpha:0.32 + random.nextDouble() * 0.15));
    }
  }

  void _drawHairFront(Canvas canvas, double cx, double s, Color light,
      Color base, Color mid, Color dark, Color highlight) {
    canvas.save();
    canvas.translate(cx, 40 * s);
    canvas.rotate(hairSway * 0.6);
    canvas.translate(-cx, -40 * s);

    // Top hair
    final hairTop = Path();
    hairTop.moveTo(cx - 34 * s, 52 * s);
    hairTop.cubicTo(
        cx - 40 * s, 28 * s, cx - 30 * s, 12 * s, cx - 5 * s, 10 * s);
    hairTop.cubicTo(
        cx + 15 * s, 8 * s, cx + 35 * s, 18 * s, cx + 34 * s, 52 * s);
    hairTop.quadraticBezierTo(cx + 22 * s, 38 * s, cx + 10 * s, 36 * s);
    hairTop.quadraticBezierTo(cx - 5 * s, 32 * s, cx - 14 * s, 36 * s);
    hairTop.quadraticBezierTo(cx - 26 * s, 40 * s, cx - 34 * s, 52 * s);

    canvas.drawPath(
      hairTop,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.25, -1),
          end: const Alignment(0.25, 1),
          colors: [highlight, light, base, mid],
          stops: const [0.0, 0.28, 0.62, 1.0],
        ).createShader(Rect.fromLTWH(cx - 40 * s, 8 * s, 80 * s, 46 * s)),
    );

    // Hair shine
    canvas.drawArc(
      Rect.fromCenter(
          center: Offset(cx - 14 * s, 20 * s), width: 28 * s, height: 14 * s),
      -math.pi * 0.78,
      math.pi * 0.48,
      false,
      Paint()
        ..color = highlight.withValues(alpha:0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * s
        ..strokeCap = StrokeCap.round,
    );

    // Side strands
    for (final side in [-1.0, 1.0]) {
      final strandPath = Path();
      strandPath.moveTo(cx + 32 * s * side, 46 * s);
      strandPath.cubicTo(
        cx + 42 * s * side,
        68 * s,
        cx + 40 * s * side,
        95 * s,
        cx + 35 * s * side,
        125 * s,
      );

      canvas.drawPath(
        strandPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [base, mid, dark],
          ).createShader(
              Rect.fromLTWH(cx + 28 * s * side, 46 * s, 18 * s, 79 * s))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18 * s
          ..strokeCap = StrokeCap.round,
      );

      // Highlight on strand
      canvas.drawPath(
        strandPath,
        Paint()
          ..color = highlight.withValues(alpha:0.32)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * s
          ..strokeCap = StrokeCap.round,
      );
    }

    // Wispy front strands
    final wispPaint = Paint()
      ..color = base
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
        Offset(cx - 20 * s, 36 * s), Offset(cx - 23 * s, 44 * s), wispPaint);
    canvas.drawLine(
        Offset(cx + 16 * s, 37 * s), Offset(cx + 14 * s, 45 * s), wispPaint);

    canvas.restore();
  }

  void _drawEyebrows(Canvas canvas, double cx, double s, Color color) {
    final browPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.3 * s
      ..strokeCap = StrokeCap.round;

    // Adjusted for bigger head
    final browY = 36 * s;

    switch (mood) {
      case AvatarMood.happy:
      case AvatarMood.excited:
      case AvatarMood.celebrating:
        final raise =
            mood == AvatarMood.excited || mood == AvatarMood.celebrating
                ? -2 * s
                : 0.0;
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx - 14 * s, browY + raise),
              width: 16 * s,
              height: 5 * s),
          -math.pi * 0.8,
          math.pi * 0.52,
          false,
          browPaint,
        );
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx + 14 * s, browY + raise),
              width: 16 * s,
              height: 5 * s),
          -math.pi * 0.2,
          -math.pi * 0.52,
          false,
          browPaint,
        );
        break;
      case AvatarMood.thinking:
      case AvatarMood.curious:
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx - 14 * s, browY - 2 * s),
              width: 16 * s,
              height: 7 * s),
          -math.pi * 0.8,
          math.pi * 0.52,
          false,
          browPaint,
        );
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx + 14 * s, browY), width: 16 * s, height: 5 * s),
          -math.pi * 0.2,
          -math.pi * 0.52,
          false,
          browPaint,
        );
        break;
      case AvatarMood.surprised:
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx - 14 * s, browY - 4 * s),
              width: 16 * s,
              height: 9 * s),
          -math.pi * 0.8,
          math.pi * 0.52,
          false,
          browPaint,
        );
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx + 14 * s, browY - 4 * s),
              width: 16 * s,
              height: 9 * s),
          -math.pi * 0.2,
          -math.pi * 0.52,
          false,
          browPaint,
        );
        break;
      case AvatarMood.sad:
        canvas.drawLine(
          Offset(cx - 22 * s, browY - 1 * s),
          Offset(cx - 8 * s, browY + 2 * s),
          browPaint,
        );
        canvas.drawLine(
          Offset(cx + 8 * s, browY + 2 * s),
          Offset(cx + 22 * s, browY - 1 * s),
          browPaint,
        );
        break;
      case AvatarMood.explaining:
      case AvatarMood.encouraging:
      case AvatarMood.proud:
        // Slightly raised, confident brows
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx - 14 * s, browY - 1 * s),
              width: 16 * s,
              height: 5 * s),
          -math.pi * 0.8,
          math.pi * 0.52,
          false,
          browPaint,
        );
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx + 14 * s, browY - 1 * s),
              width: 16 * s,
              height: 5 * s),
          -math.pi * 0.2,
          -math.pi * 0.52,
          false,
          browPaint,
        );
        break;
    }
  }

  void _drawEyes(Canvas canvas, double cx, double s, Color white, Color iris,
      Color pupil, Color lash) {
    final eyeY = 48 * s; // Slightly higher for bigger head
    final eyeSpacing = 14 * s; // Slightly wider apart

    for (final side in [-1.0, 1.0]) {
      final eyeX = cx + eyeSpacing * side;

      if (blinkValue > 0.15) {
        // Bigger, friendlier eyes!
        final eyeH = 11 * s * blinkValue;
        final eyeW = 13 * s;

        // Eye socket shadow
        canvas.drawOval(
          Rect.fromCenter(
              center: Offset(eyeX, eyeY + 1 * s),
              width: eyeW + 3 * s,
              height: eyeH + 2 * s),
          Paint()..color = const Color(0xFFDDB0A0).withValues(alpha:0.25),
        );

        // Eye white
        canvas.drawOval(
          Rect.fromCenter(
              center: Offset(eyeX, eyeY), width: eyeW, height: eyeH),
          Paint()..color = white,
        );

        // Iris with offset from tracking - bigger iris
        final irisOffX = eyeOffsetX * s * 0.8;
        final irisOffY = eyeOffsetY * s * 0.5;
        final irisX = eyeX + irisOffX.clamp(-3.5 * s, 3.5 * s);
        final irisY = eyeY + irisOffY.clamp(-2 * s, 3 * s);
        final irisR = 5 * s * blinkValue.clamp(0.5, 1.0);

        // Iris gradient
        canvas.drawCircle(
          Offset(irisX, irisY),
          irisR,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.25, -0.25),
              colors: [iris.withValues(alpha:0.85), iris, const Color(0xFF4A3830)],
              stops: const [0.0, 0.6, 1.0],
            ).createShader(
                Rect.fromCircle(center: Offset(irisX, irisY), radius: irisR)),
        );

        // Pupil - bigger
        canvas.drawCircle(
          Offset(irisX, irisY),
          2.6 * s * blinkValue.clamp(0.5, 1.0),
          Paint()..color = pupil,
        );

        // Eye shine - bigger and sparkler!
        canvas.drawCircle(
          Offset(irisX - 1.5 * s, irisY - 1.5 * s),
          1.8 * s,
          Paint()..color = Colors.white.withValues(alpha:0.9),
        );
        canvas.drawCircle(
          Offset(irisX + 1 * s, irisY + 1 * s),
          0.8 * s,
          Paint()..color = Colors.white.withValues(alpha:0.6),
        );

        // Upper lashes
        final lashPaint = Paint()
          ..color = lash
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8 * s
          ..strokeCap = StrokeCap.round;

        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(eyeX, eyeY - 0.5 * s),
              width: eyeW + 2 * s,
              height: eyeH + 1 * s),
          -math.pi * 0.85,
          math.pi * 0.7,
          false,
          lashPaint,
        );
      } else {
        // Closed eye - happy curved line
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(eyeX, eyeY), width: 12 * s, height: 5 * s),
          0.1,
          math.pi - 0.2,
          false,
          Paint()
            ..color = lash
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8 * s
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  void _drawNose(Canvas canvas, double cx, double s, Color mid, Color shadow) {
    // Subtle nose shadow
    final nosePath = Path();
    nosePath.moveTo(cx, 52 * s);
    nosePath.quadraticBezierTo(cx + 1 * s, 60 * s, cx, 65 * s);

    canvas.drawPath(
      nosePath,
      Paint()
        ..color = shadow.withValues(alpha:0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s
        ..strokeCap = StrokeCap.round,
    );

    // Nose tip highlight
    canvas.drawCircle(
      Offset(cx, 64 * s),
      2 * s,
      Paint()..color = mid.withValues(alpha:0.18),
    );

    // Nostrils
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(cx - 3 * s, 66 * s), width: 3.5 * s, height: 2 * s),
      Paint()..color = shadow.withValues(alpha:0.22),
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(cx + 3 * s, 66 * s), width: 3.5 * s, height: 2 * s),
      Paint()..color = shadow.withValues(alpha:0.22),
    );
  }

  void _drawBlush(Canvas canvas, double cx, double s, Color color) {
    // Subtle natural blush
    for (final side in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + 18 * s * side, 56 * s),
          width: 10 * s,
          height: 6 * s,
        ),
        Paint()..color = color.withValues(alpha:isHovered ? 0.25 : 0.18),
      );
    }
  }

  void _drawMouth(Canvas canvas, double cx, double s, Color base, Color dark,
      Color light, Color teeth) {
    final mouthY = 70 * s;

    // Speaking animation overrides mood-based mouth
    if (mouthOpenness > 0.05) {
      // Animated speaking mouth
      final openAmount = mouthOpenness.clamp(0.0, 1.0);
      final mouthWidth = 10 * s + (openAmount * 4 * s);
      final mouthHeight = 3 * s + (openAmount * 8 * s);

      // Mouth interior (dark)
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(cx, mouthY + 1 * s),
            width: mouthWidth,
            height: mouthHeight),
        Paint()..color = const Color(0xFF5A3030),
      );

      // Teeth showing when mouth open enough
      if (openAmount > 0.3) {
        canvas.drawRect(
          Rect.fromCenter(
              center: Offset(cx, mouthY - 1 * s),
              width: mouthWidth * 0.7,
              height: mouthHeight * 0.3),
          Paint()..color = teeth,
        );
      }

      // Lip outline
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(cx, mouthY + 1 * s),
            width: mouthWidth,
            height: mouthHeight),
        Paint()
          ..color = base
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s,
      );
      return;
    }

    switch (mood) {
      case AvatarMood.happy:
      case AvatarMood.excited:
        // Natural friendly smile
        final smileW = mood == AvatarMood.excited ? 14 * s : 12 * s;
        final smileH = mood == AvatarMood.excited ? 6 * s : 5 * s;

        // Simple smile curve
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY), width: smileW, height: smileH * 2),
          0.15,
          math.pi - 0.3,
          false,
          Paint()
            ..color = dark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * s
            ..strokeCap = StrokeCap.round,
        );

        // Subtle lip color
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY + 1 * s),
              width: smileW - 2 * s,
              height: smileH * 1.5),
          0.2,
          math.pi - 0.4,
          false,
          Paint()
            ..color = base.withValues(alpha:0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * s
            ..strokeCap = StrokeCap.round,
        );
        break;

      case AvatarMood.thinking:
        // Slight neutral expression
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx + 1 * s, mouthY), width: 8 * s, height: 3 * s),
          0.2,
          math.pi - 0.4,
          false,
          Paint()
            ..color = dark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8 * s
            ..strokeCap = StrokeCap.round,
        );
        break;

      case AvatarMood.surprised:
        // Small O mouth
        canvas.drawOval(
          Rect.fromCenter(
              center: Offset(cx, mouthY + 1 * s), width: 7 * s, height: 8 * s),
          Paint()..color = const Color(0xFF6B3B3B),
        );
        canvas.drawOval(
          Rect.fromCenter(
              center: Offset(cx, mouthY + 1 * s), width: 7 * s, height: 8 * s),
          Paint()
            ..color = dark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * s,
        );
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY - 3 * s), width: 12 * s, height: 6 * s),
          math.pi * 0.15,
          math.pi * 0.7,
          false,
          Paint()
            ..color = dark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * s,
        );
        // Lower lip
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY + 7 * s), width: 11 * s, height: 6 * s),
          -math.pi * 0.15,
          -math.pi * 0.7,
          false,
          Paint()
            ..color = base
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5 * s,
        );
        break;

      case AvatarMood.sad:
        // Downturned mouth
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY + 6 * s),
              width: 12 * s,
              height: 10 * s),
          -math.pi * 0.75,
          math.pi * 0.5,
          false,
          Paint()
            ..color = base
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5 * s
            ..strokeCap = StrokeCap.round,
        );
        break;

      case AvatarMood.curious:
        // Slightly pursed, interested expression
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx + 2 * s, mouthY), width: 8 * s, height: 4 * s),
          0.1,
          math.pi - 0.2,
          false,
          Paint()
            ..color = dark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8 * s
            ..strokeCap = StrokeCap.round,
        );
        break;

      case AvatarMood.explaining:
      case AvatarMood.encouraging:
        // Friendly open smile
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY), width: 13 * s, height: 6 * s),
          0.15,
          math.pi - 0.3,
          false,
          Paint()
            ..color = dark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * s
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY + 1 * s), width: 11 * s, height: 5 * s),
          0.2,
          math.pi - 0.4,
          false,
          Paint()
            ..color = base.withValues(alpha:0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * s
            ..strokeCap = StrokeCap.round,
        );
        break;

      case AvatarMood.proud:
      case AvatarMood.celebrating:
        // Big happy smile
        final smileW = 15 * s;
        final smileH = 7 * s;
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY), width: smileW, height: smileH * 2),
          0.15,
          math.pi - 0.3,
          false,
          Paint()
            ..color = dark
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 * s
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawArc(
          Rect.fromCenter(
              center: Offset(cx, mouthY + 1 * s),
              width: smileW - 2 * s,
              height: smileH * 1.5),
          0.2,
          math.pi - 0.4,
          false,
          Paint()
            ..color = base.withValues(alpha:0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 * s
            ..strokeCap = StrokeCap.round,
        );
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _DoriPainter oldDelegate) {
    return mood != oldDelegate.mood ||
        blinkValue != oldDelegate.blinkValue ||
        eyeOffsetX != oldDelegate.eyeOffsetX ||
        eyeOffsetY != oldDelegate.eyeOffsetY ||
        armAngle != oldDelegate.armAngle ||
        handWave != oldDelegate.handWave ||
        hairSway != oldDelegate.hairSway ||
        isHovered != oldDelegate.isHovered ||
        isWaving != oldDelegate.isWaving ||
        mouthOpenness != oldDelegate.mouthOpenness;
  }
}

// ==================== ENUMS & CONTROLLERS ====================

enum AvatarMood {
  happy,
  excited,
  thinking,
  surprised,
  sad,
  curious,
  explaining,
  encouraging,
  proud,
  celebrating,
}

enum AvatarAction { idle, waving, speaking, pointing }

/// Controller for programmatic avatar control
class AvatarController {
  AvatarController();

  GlobalKey<AppAvatarState>? _avatarKey;

  void attach(GlobalKey<AppAvatarState> key) {
    _avatarKey = key;
  }

  void wave() {
    _avatarKey?.currentState?.startWaving();
  }

  void updateEyeTarget(Offset globalPosition) {
    _avatarKey?.currentState?.updateEyeTarget(globalPosition);
  }

  void resetEyes() {
    _avatarKey?.currentState?.resetEyeTarget();
  }
}

// ==================== HELPER WIDGETS ====================

/// Floating avatar with glow effect
class FloatingAvatar extends StatelessWidget {
  const FloatingAvatar({
    super.key,
    required this.avatarKey,
    this.size = 120,
    this.mood = AvatarMood.happy,
    this.glowColor,
    this.onTap,
  });

  final GlobalKey<AppAvatarState> avatarKey;
  final double size;
  final AvatarMood mood;
  final Color? glowColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: (glowColor ?? const Color(0xFF6C5CE7)).withValues(alpha:0.3),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: AppAvatar(
        key: avatarKey,
        size: size,
        mood: mood,
        onTap: onTap,
      ),
    );
  }
}

/// Avatar with speech bubble
class AvatarWithMessage extends StatelessWidget {
  const AvatarWithMessage({
    super.key,
    required this.avatarKey,
    required this.message,
    this.size = 100,
    this.mood = AvatarMood.happy,
  });

  final GlobalKey<AppAvatarState> avatarKey;
  final String message;
  final double size;
  final AvatarMood mood;

  @override
  Widget build(BuildContext context) {
    return AppAvatar(
      key: avatarKey,
      size: size,
      mood: mood,
      message: message,
      showSpeechBubble: true,
    );
  }
}
