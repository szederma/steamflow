// lib/widgets/exercise_animation_widgets.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'schema_animation_player.dart';

/// Parses color from config (hex string or name).
Color _colorFromConfig(Map<String, dynamic> config, Color fallback) {
  final v = config['color'];
  if (v == null) return fallback;
  if (v is String) {
    final s = v.toString().replaceFirst('#', '');
    if (s.length == 6 || s.length == 8) {
      final hex = int.tryParse(s, radix: 16);
      if (hex != null) return Color(s.length == 6 ? 0xFF000000 + hex : hex);
    }
    switch (v.toString().toLowerCase()) {
      case 'blue': return AppTheme.primaryColor;
      case 'purple': return AppTheme.accentPurple;
      case 'green': return AppTheme.accentGreen;
      case 'yellow': return AppTheme.accentYellow;
      case 'pink': return AppTheme.accentPink;
    }
  }
  return fallback;
}

double _double(Map<String, dynamic> config, String key, double def) {
  final v = config[key];
  if (v == null) return def;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? def;
}

int _int(Map<String, dynamic> config, String key, int def) {
  final v = config[key];
  if (v == null) return def;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? def;
}

/// True when [config] contains schema layers (AI-generated or builder schema). Use this to show actual animation instead of a fallback.
bool _configHasSchemaLayers(Map<String, dynamic> config) {
  if (config.isEmpty) return false;
  final schema = config['schema'];
  if (schema is Map && schema['layers'] is List) {
    final layers = schema['layers'] as List;
    if (layers.isNotEmpty) return true;
  }
  if (config['layers'] is List) {
    final layers = config['layers'] as List;
    if (layers.isNotEmpty) return true;
  }
  return false;
}

/// Normalizes step animation config so SchemaAnimationPlayer always gets { schema: { layers: [...] }, durationMs: ... }.
/// Use this in preview so the exact generated animation is shown (no wrong fallback).
Map<String, dynamic> normalizeSchemaConfigForPreview(Map<String, dynamic> config) {
  if (config.isEmpty) return config;
  final Map<String, dynamic> out = {};
  final durationMs = config['durationMs'];
  if (durationMs != null) out['durationMs'] = durationMs is int ? durationMs : 3000;
  List<dynamic>? layers;
  if (config['schema'] is Map && (config['schema'] as Map)['layers'] is List) {
    layers = List<dynamic>.from((config['schema'] as Map)['layers'] as List);
  } else if (config['layers'] is List) {
    layers = List<dynamic>.from(config['layers'] as List);
  }
  if (layers != null && layers.isNotEmpty) {
    final schemaMap = <String, dynamic>{'layers': layers};
    if (config['schema'] is Map) {
      final schema = config['schema'] as Map;
      if (schema['durationMs'] != null) schemaMap['durationMs'] = schema['durationMs'];
    }
    out['schema'] = schemaMap;
  }
  return out;
}

/// Renders the appropriate animation from type + config.
class ExerciseAnimationPlayer extends StatefulWidget {
  final String animationType;
  final Map<String, dynamic> animationConfig;
  final String? caption;
  final double height;

  const ExerciseAnimationPlayer({
    super.key,
    required this.animationType,
    this.animationConfig = const {},
    this.caption,
    this.height = 200,
  });

  @override
  State<ExerciseAnimationPlayer> createState() => _ExerciseAnimationPlayerState();
}

class _ExerciseAnimationPlayerState extends State<ExerciseAnimationPlayer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    final durationMs = _int(widget.animationConfig, 'durationMs', 3000);
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: durationMs.clamp(500, 10000)),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    switch (widget.animationType.toLowerCase()) {
      case 'soundwave':
      case 'sound_wave':
        child = _SoundWaveAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'distancemeter':
      case 'distance_meter':
        child = _DistanceMeterAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'echodiagram':
      case 'echo_diagram':
        child = _EchoDiagramAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'propagation':
        child = _PropagationAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'particles':
      case 'sound_particles':
        child = _ParticlesAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'lightning':
        child = _LightningAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'character':
      case 'character_sound':
        child = _CharacterSoundAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'map_overlay':
      case 'map_sound':
        child = _MapOverlayAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'custom':
        child = _CustomConceptAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'illustration':
      case 'generated_image':
        child = _IllustrationAnimation(
          config: widget.animationConfig,
          progress: _controller,
        );
        break;
      case 'schema':
      case 'ai_animation':
        child = _configHasSchemaLayers(widget.animationConfig)
            ? SchemaAnimationPlayer(
                config: widget.animationConfig,
                progress: _controller,
              )
            : _SchemaPlaceholder();
        break;
      default:
        // Prefer actual generated schema over generic fallback when config has layers (e.g. preview must show real animation).
        child = _configHasSchemaLayers(widget.animationConfig)
            ? SchemaAnimationPlayer(
                config: widget.animationConfig,
                progress: _controller,
              )
            : _SoundWaveAnimation(
                config: widget.animationConfig,
                progress: _controller,
              );
    }
    final useExpanded = widget.height.isInfinite || !widget.height.isFinite;
    return Column(
      mainAxisSize: useExpanded ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (useExpanded)
          Expanded(child: Center(child: child))
        else
          SizedBox(
            height: widget.height.clamp(120.0, 800.0),
            child: Center(child: child),
          ),
        if (widget.caption != null && widget.caption!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              widget.caption!,
              style: AppTheme.bodySmall.copyWith(
                color: AppTheme.textSecondary,
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }
}

/// Shown when step is schema/ai_animation but config has no layers yet (no random fallback).
class _SchemaPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        '—',
        style: TextStyle(
          fontSize: 32,
          color: AppTheme.textTertiary.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

/// Smooth travelling sine wave (sound wave).
class _SoundWaveAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _SoundWaveAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final color = _colorFromConfig(config, AppTheme.primaryColor);
    final wavelength = _double(config, 'wavelength', 60);
    final amplitude = _double(config, 'amplitude', 20);
    final cycles = _double(config, 'cycles', 3);

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(280, 120),
          painter: _SoundWavePainter(
            progress: progress.value,
            color: color,
            wavelength: wavelength,
            amplitude: amplitude,
            cycles: cycles,
          ),
        );
      },
    );
  }
}

class _SoundWavePainter extends CustomPainter {
  final double progress;
  final Color color;
  final double wavelength;
  final double amplitude;
  final double cycles;

  _SoundWavePainter({
    required this.progress,
    required this.color,
    required this.wavelength,
    required this.amplitude,
    required this.cycles,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final path = Path();
    final step = 2.0;
    for (double x = 0; x <= size.width + 10; x += step) {
      final t = (x / size.width) * cycles * 2 * math.pi + progress * 2 * math.pi;
      final y = centerY + math.sin(t) * amplitude;
      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final paint = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SoundWavePainter old) =>
      old.progress != progress || old.color != color;
}

/// Distance value with optional animated bar.
class _DistanceMeterAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _DistanceMeterAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final color = _colorFromConfig(config, AppTheme.accentGreen);
    final value = _double(config, 'value', 85);
    final maxValue = _double(config, 'maxValue', 200);
    final unit = config['unit'] as String? ?? 'cm';
    final label = config['label'] as String?;

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final animatedValue = value * (0.3 + 0.7 * progress.value);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (label != null && label.isNotEmpty)
              Text(
                label,
                style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
              ),
            const SizedBox(height: 8),
            Text(
              '${animatedValue.toStringAsFixed(1)} $unit',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: 240,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (animatedValue / maxValue).clamp(0.0, 1.0),
                  backgroundColor: color.withValues(alpha: 0.2),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                  minHeight: 12,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Echo: source, wall, wave path (simplified diagram).
class _EchoDiagramAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _EchoDiagramAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final color = _colorFromConfig(config, AppTheme.accentPurple);
    final distance = _double(config, 'distance', 100);

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(260, 140),
          painter: _EchoDiagramPainter(
            progress: progress.value,
            color: color,
            distance: distance,
          ),
        );
      },
    );
  }
}

class _EchoDiagramPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double distance;

  _EchoDiagramPainter({
    required this.progress,
    required this.color,
    required this.distance,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const sourceX = 40.0;
    final wallX = size.width - 50;
    final centerY = size.height / 2;

    // Source (speaker icon simplified as circle)
    final sourcePaint = Paint()..color = color;
    canvas.drawCircle(Offset(sourceX, centerY), 14, sourcePaint);
    canvas.drawCircle(Offset(sourceX, centerY), 10, Paint()..color = AppTheme.surfaceColor);

    // Wall
    final wallPaint = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawRect(Rect.fromLTWH(wallX, 20, 8, size.height - 40), wallPaint);

    // Outgoing wave (arc moving right)
    final waveProgress = progress % 1.0;
    final waveX = sourceX + (wallX - sourceX - 30) * waveProgress;
    if (waveX < wallX - 10) {
      final wavePath = Path();
      wavePath.moveTo(sourceX + 14, centerY);
      wavePath.quadraticBezierTo(
        waveX, centerY - 25,
        waveX + 20, centerY,
      );
      wavePath.quadraticBezierTo(waveX, centerY + 25, sourceX + 14, centerY);
      canvas.drawPath(
        wavePath,
        Paint()
          ..color = color.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // Return wave (after "hit")
    final returnStart = 0.35;
    if (waveProgress > returnStart) {
      final returnProgress = (waveProgress - returnStart) / (1 - returnStart);
      final returnX = wallX - 10 - (wallX - sourceX - 40) * returnProgress;
      if (returnX > sourceX + 20) {
        final returnPath = Path();
        returnPath.moveTo(wallX - 10, centerY);
        returnPath.quadraticBezierTo(
          returnX, centerY + 22,
          returnX - 20, centerY,
        );
        returnPath.quadraticBezierTo(returnX, centerY - 22, wallX - 10, centerY);
        canvas.drawPath(
          returnPath,
          Paint()
            ..color = AppTheme.accentYellow.withValues(alpha: 0.8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EchoDiagramPainter old) =>
      old.progress != progress || old.color != color;
}

/// Circular waves emanating from center (propagation).
class _PropagationAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _PropagationAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final color = _colorFromConfig(config, AppTheme.accentBlue);
    final count = _int(config, 'count', 4);

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(200, 200),
          painter: _PropagationPainter(
            progress: progress.value,
            color: color,
            count: count,
          ),
        );
      },
    );
  }
}

class _PropagationPainter extends CustomPainter {
  final double progress;
  final Color color;
  final int count;

  _PropagationPainter({
    required this.progress,
    required this.color,
    required this.count,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2 - 10;

    for (int i = 0; i < count; i++) {
      final phase = (progress + i / count) % 1.0;
      final r = maxR * phase;
      if (r > 5) {
        final opacity = (1 - phase) * 0.8;
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..color = color.withValues(alpha: opacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
    canvas.drawCircle(center, 12, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PropagationPainter old) =>
      old.progress != progress || old.color != color;
}

/// Floating or pulsing particles (sound/energy feel).
class _ParticlesAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _ParticlesAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final color = _colorFromConfig(config, AppTheme.accentPurple);
    final density = _int(config, 'density', 24);
    final speed = _double(config, 'speed', 1.0);

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(280, 160),
          painter: _ParticlesPainter(
            progress: progress.value,
            color: color,
            density: density.clamp(8, 60),
            speed: speed,
          ),
        );
      },
    );
  }
}

class _ParticlesPainter extends CustomPainter {
  final double progress;
  final Color color;
  final int density;
  final double speed;

  _ParticlesPainter({
    required this.progress,
    required this.color,
    required this.density,
    required this.speed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final center = Offset(size.width / 2, size.height / 2);
    for (int i = 0; i < density; i++) {
      final angle = (rng.nextDouble() * 2 * math.pi) + progress * speed * 0.5;
      final dist = 20 + (rng.nextDouble() * (size.shortestSide * 0.4));
      final x = center.dx + math.cos(angle) * dist;
      final y = center.dy + math.sin(angle) * dist;
      final phase = (progress * speed + i * 0.1) % 1.0;
      final radius = 2.0 + 3.0 * (0.5 + 0.5 * math.sin(phase * 2 * math.pi));
      final alpha = (0.3 + 0.7 * (0.5 + 0.5 * math.sin(phase * 2 * math.pi)));
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlesPainter old) =>
      old.progress != progress || old.density != density;
}

/// Lightning bolt that flashes.
class _LightningAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _LightningAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final color = _colorFromConfig(config, AppTheme.accentYellow);
    final frequency = _double(config, 'frequency', 2.0);

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(120, 180),
          painter: _LightningPainter(
            progress: progress.value,
            color: color,
            frequency: frequency,
          ),
        );
      },
    );
  }
}

class _LightningPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double frequency;

  _LightningPainter({
    required this.progress,
    required this.color,
    required this.frequency,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final flashPhase = (progress * frequency) % 1.0;
    if (flashPhase > 0.85) return; // off most of the time
    final alpha = 0.5 + 0.5 * (1 - flashPhase / 0.85);
    final cx = size.width / 2;
    final path = Path();
    path.moveTo(cx, 0);
    path.lineTo(cx - 8, size.height * 0.35);
    path.lineTo(cx + 6, size.height * 0.45);
    path.lineTo(cx - 10, size.height * 0.7);
    path.lineTo(cx + 4, size.height);
    path.lineTo(cx + 12, size.height * 0.75);
    path.lineTo(cx - 2, size.height * 0.5);
    path.lineTo(cx + 10, size.height * 0.25);
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: alpha)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: alpha * 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _LightningPainter old) =>
      old.progress != progress || old.color != color;
}

/// Character or animal making sound (emoji + wave bursts).
class _CharacterSoundAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _CharacterSoundAnimation({required this.config, required this.progress});

  static const Map<String, String> _subjectEmoji = {
    'dog': '🐕',
    'person': '👤',
    'man': '👨',
    'woman': '👩',
    'cat': '🐈',
    'bird': '🐦',
    'default': '🔊',
  };

  @override
  Widget build(BuildContext context) {
    final color = _colorFromConfig(config, AppTheme.primaryColor);
    final subject = (config['subject'] as String?)?.toLowerCase() ?? 'person';
    final emoji = _subjectEmoji[subject] ?? _subjectEmoji['default']!;
    final intensity = _double(config, 'intensity', 0.8).clamp(0.2, 1.0);

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        return SizedBox(
          width: 260,
          height: 140,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(260, 140),
                painter: _CharacterSoundPainter(
                  progress: progress.value,
                  color: color,
                  intensity: intensity,
                ),
              ),
              Text(emoji, style: const TextStyle(fontSize: 56)),
            ],
          ),
        );
      },
    );
  }
}

class _CharacterSoundPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double intensity;

  _CharacterSoundPainter({
    required this.progress,
    required this.color,
    required this.intensity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    for (int i = 0; i < 5; i++) {
      final phase = (progress + i * 0.2) % 1.0;
      final angle = -math.pi / 2 + (i - 2) * 0.35 + math.sin(progress * 2 * math.pi) * 0.1;
      final r = 40 + phase * 50;
      final x = center.dx + math.cos(angle) * r;
      final y = center.dy + math.sin(angle) * r;
      final alpha = (1 - phase) * 0.7 * intensity;
      canvas.drawCircle(
        Offset(x, y),
        6 + (1 - phase) * 4,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CharacterSoundPainter old) =>
      old.progress != progress || old.color != color;
}

/// Map outline (e.g. Germany) with sound waves or particles overlay.
class _MapOverlayAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _MapOverlayAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final color = _colorFromConfig(config, AppTheme.primaryColor);
    final region = (config['region'] as String?)?.toLowerCase() ?? 'germany';
    final overlayType = (config['overlayType'] as String?)?.toLowerCase() ?? 'waves';

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(220, 160),
          painter: _MapOverlayPainter(
            progress: progress.value,
            color: color,
            region: region,
            overlayType: overlayType,
          ),
        );
      },
    );
  }
}

class _MapOverlayPainter extends CustomPainter {
  final double progress;
  final Color color;
  final String region;
  final String overlayType;

  _MapOverlayPainter({
    required this.progress,
    required this.color,
    required this.region,
    required this.overlayType,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // Simple Germany-like outline (simplified polygon)
    final path = Path();
    if (region == 'germany' || region == 'de') {
      path.moveTo(80, 20);
      path.lineTo(180, 30);
      path.lineTo(200, 70);
      path.lineTo(160, 120);
      path.lineTo(100, 140);
      path.lineTo(40, 100);
      path.lineTo(30, 50);
      path.close();
    } else {
      path.addRect(Rect.fromCenter(center: center, width: 120, height: 100));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.25)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (overlayType == 'waves' || overlayType == 'sound_waves') {
      for (int i = 0; i < 3; i++) {
        final phase = (progress + i * 0.33) % 1.0;
        final y = size.height * 0.3 + phase * size.height * 0.5;
        final wavePath = Path();
        for (double x = 0; x <= size.width; x += 4) {
          final waveY = y + math.sin((x / 30) + progress * 2 * math.pi) * 8;
          if (x == 0) wavePath.moveTo(x, waveY);
          else wavePath.lineTo(x, waveY);
        }
        canvas.drawPath(
          wavePath,
          Paint()
            ..color = color.withValues(alpha: 0.6 - i * 0.15)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    } else {
      final rng = math.Random(1);
      for (int i = 0; i < 15; i++) {
        final px = 40.0 + rng.nextDouble() * (size.width - 80);
        final py = 30.0 + rng.nextDouble() * (size.height - 60);
        final phase = (progress + i * 0.1) % 1.0;
        canvas.drawCircle(
          Offset(px, py),
          2 + phase * 2,
          Paint()..color = color.withValues(alpha: 0.4 + 0.4 * (1 - phase)),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MapOverlayPainter old) =>
      old.progress != progress || old.region != region || old.overlayType != overlayType;
}

/// Custom concept: show user's description with a clear animated background.
/// AI-generated illustration: any object/scene the user described. Shows image when available.
class _IllustrationAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _IllustrationAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final imageUrl = config['imageUrl'] as String?;
    final imageDataUrl = config['imageDataUrl'] as String?;
    final displayDescription =
        (config['displayDescription'] as String?) ?? (config['description'] as String?) ?? '';

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final scale = 0.96 + 0.04 * (0.5 + 0.5 * math.sin(progress.value * 2 * math.pi));
        return SizedBox(
          width: 280,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (imageUrl != null && imageUrl.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Transform.scale(
                    scale: scale,
                    child: Image.network(
                      imageUrl,
                      width: 240,
                      height: 140,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return SizedBox(
                          width: 240,
                          height: 140,
                          child: Center(
                            child: CircularProgressIndicator(
                              value: loadingProgress.expectedTotalBytes != null
                                  ? loadingProgress.cumulativeBytesLoaded /
                                      loadingProgress.expectedTotalBytes!
                                  : null,
                            ),
                          ),
                        );
                      },
                      errorBuilder: (_, __, ___) => _descriptionCard(displayDescription),
                    ),
                  ),
                )
              else if (imageDataUrl != null && imageDataUrl.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Transform.scale(
                    scale: scale,
                    child: Image.network(
                      imageDataUrl,
                      width: 240,
                      height: 140,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _descriptionCard(displayDescription),
                    ),
                  ),
                )
              else
                _descriptionCard(displayDescription),
            ],
          ),
        );
      },
    );
  }

  Widget _descriptionCard(String text) {
    if (text.isEmpty) {
      return Container(
        width: 240,
        height: 120,
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.3)),
        ),
        child: const Center(child: Text('Illustration')),
      );
    }
    return Container(
      width: 260,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppTheme.bodyMedium.copyWith(
          color: AppTheme.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _CustomConceptAnimation extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const _CustomConceptAnimation({required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final displayDescription =
        (config['displayDescription'] as String?) ?? (config['description'] as String?) ?? '';
    final style = (config['style'] as String?)?.toLowerCase() ?? 'particles';
    final color = _colorFromConfig(config, AppTheme.primaryColor);

    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        return SizedBox(
          width: 280,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (style == 'waves')
                CustomPaint(
                  size: const Size(280, 140),
                  painter: _CustomWaveBgPainter(progress: progress.value, color: color),
                )
              else
                CustomPaint(
                  size: const Size(280, 140),
                  painter: _CustomParticlesBgPainter(progress: progress.value, color: color),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Text(
                  displayDescription,
                  textAlign: TextAlign.center,
                  style: AppTheme.bodyMedium.copyWith(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CustomWaveBgPainter extends CustomPainter {
  final double progress;
  final Color color;

  _CustomWaveBgPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    for (int i = 0; i < 2; i++) {
      final path = Path();
      for (double x = 0; x <= size.width + 10; x += 3) {
        final y = centerY + math.sin((x / 40) + progress * 2 * math.pi + i * 0.5) * 25;
        if (x == 0) path.moveTo(x, y);
        else path.lineTo(x, y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CustomWaveBgPainter old) =>
      old.progress != progress || old.color != color;
}

class _CustomParticlesBgPainter extends CustomPainter {
  final double progress;
  final Color color;

  _CustomParticlesBgPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(2);
    for (int i = 0; i < 20; i++) {
      final x = rng.nextDouble() * size.width;
      final y = (rng.nextDouble() * size.height + progress * 80) % (size.height + 20) - 10;
      canvas.drawCircle(
        Offset(x, y),
        3,
        Paint()..color = color.withValues(alpha: 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CustomParticlesBgPainter old) =>
      old.progress != progress || old.color != color;
}
