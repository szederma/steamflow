// lib/widgets/schema_animation_player.dart
// Renders AI-generated animation schemas: the AI outputs a JSON "recipe" (layers + keyframes),
// and this player draws it in Flutter — real shapes (path, polygon, ellipse), alignment, and polish.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Optional icon names for "icon" layer type (e.g. bluetooth, wifi) for better understanding.
const Map<String, IconData> _schemaIcons = {
  'bluetooth': Icons.bluetooth,
  'wifi': Icons.wifi,
  'distance': Icons.straighten,
  'straighten': Icons.straighten,
  'sound': Icons.volume_up,
  'music_note': Icons.music_note,
  'music': Icons.music_note,
  'speed': Icons.speed,
  'sensor': Icons.sensors,
  'sensors': Icons.sensors,
  'mic': Icons.mic,
  'tune': Icons.tune,
  'timer': Icons.timer,
  'help': Icons.help_outline,
};

/// Palette of distinct colors so layers are never all the same color.
const List<Color> _schemaPalette = [
  AppTheme.primaryColor,   // blue
  AppTheme.accentYellow,   // yellow
  AppTheme.accentPurple,   // purple
  AppTheme.accentGreen,    // green
  AppTheme.accentPink,     // pink
  AppTheme.accentOrange,   // orange
  AppTheme.accentRed,      // red
];

/// Parses color from string (hex or name). Supports SVG/CSS named colors.
Color _parseColor(dynamic v, Color fallback) {
  if (v == null) return fallback;
  if (v is String) {
    final raw = v.toString().trim();
    final s = raw.replaceFirst('#', '');
    if (s.length == 6 || s.length == 8) {
      final hex = int.tryParse(s, radix: 16);
      if (hex != null) return Color(s.length == 6 ? 0xFF000000 + hex : hex);
    }
    // Also handle 3-digit hex shorthand (#F0A → #FF00AA)
    if (s.length == 3 && RegExp(r'^[0-9a-fA-F]{3}$').hasMatch(s)) {
      final expanded = '${s[0]}${s[0]}${s[1]}${s[1]}${s[2]}${s[2]}';
      final hex = int.tryParse(expanded, radix: 16);
      if (hex != null) return Color(0xFF000000 + hex);
    }
    switch (raw.toLowerCase()) {
      case 'blue': return AppTheme.primaryColor;
      case 'purple': return AppTheme.accentPurple;
      case 'green': return AppTheme.accentGreen;
      case 'yellow': return AppTheme.accentYellow;
      case 'pink': return AppTheme.accentPink;
      case 'red': return AppTheme.accentRed;
      case 'orange': return AppTheme.accentOrange;
      case 'brown': return const Color(0xFF8B4513);
      case 'gray': case 'grey': return const Color(0xFF808080);
      case 'white': return const Color(0xFFF5F5F5);
      case 'black': return const Color(0xFF2D2D2D);
      // Extended SVG/CSS color names for richer AI output
      case 'navy': return const Color(0xFF000080);
      case 'darkblue': return const Color(0xFF00008B);
      case 'lightblue': return const Color(0xFFADD8E6);
      case 'skyblue': return const Color(0xFF87CEEB);
      case 'steelblue': return const Color(0xFF4682B4);
      case 'dodgerblue': return const Color(0xFF1E90FF);
      case 'royalblue': return const Color(0xFF4169E1);
      case 'cornflowerblue': return const Color(0xFF6495ED);
      case 'darkgreen': return const Color(0xFF006400);
      case 'lightgreen': return const Color(0xFF90EE90);
      case 'forestgreen': return const Color(0xFF228B22);
      case 'limegreen': return const Color(0xFF32CD32);
      case 'lime': return const Color(0xFF00FF00);
      case 'teal': return const Color(0xFF008080);
      case 'cyan': case 'aqua': return const Color(0xFF00FFFF);
      case 'darkred': case 'maroon': return const Color(0xFF800000);
      case 'crimson': return const Color(0xFFDC143C);
      case 'tomato': return const Color(0xFFFF6347);
      case 'coral': return const Color(0xFFFF7F50);
      case 'salmon': return const Color(0xFFFA8072);
      case 'darkmagenta': return const Color(0xFF8B008B);
      case 'magenta': case 'fuchsia': return const Color(0xFFFF00FF);
      case 'violet': return const Color(0xFFEE82EE);
      case 'indigo': return const Color(0xFF4B0082);
      case 'gold': return const Color(0xFFFFD700);
      case 'goldenrod': return const Color(0xFFDAA520);
      case 'khaki': return const Color(0xFFF0E68C);
      case 'beige': return const Color(0xFFF5F5DC);
      case 'wheat': return const Color(0xFFF5DEB3);
      case 'tan': return const Color(0xFFD2B48C);
      case 'sienna': return const Color(0xFFA0522D);
      case 'saddlebrown': return const Color(0xFF8B4513);
      case 'chocolate': return const Color(0xFFD2691E);
      case 'peru': return const Color(0xFFCD853F);
      case 'peachpuff': case 'peach': return const Color(0xFFFFDAB9);
      case 'moccasin': return const Color(0xFFFFE4B5);
      case 'bisque': return const Color(0xFFFFE4C4);
      case 'ivory': return const Color(0xFFFFFFF0);
      case 'linen': return const Color(0xFFFAF0E6);
      case 'lavender': return const Color(0xFFE6E6FA);
      case 'silver': case 'lightgray': case 'lightgrey': return const Color(0xFFC0C0C0);
      case 'darkgray': case 'darkgrey': return const Color(0xFF555555);
      case 'dimgray': case 'dimgrey': return const Color(0xFF696969);
      case 'slategray': case 'slategrey': return const Color(0xFF708090);
      case 'whitesmoke': return const Color(0xFFF5F5F5);
      case 'snow': return const Color(0xFFFFFAFA);
    }
  }
  return fallback;
}

double _num(dynamic v, double def) {
  if (v == null) return def;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? def;
}

/// Professional stroke paint: round cap/join, consistent width.
Paint _strokePaint(Color color, double width) {
  return Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width.clamp(1.0, 24.0)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
}

/// Build a Path from a command string. Coords in 0-1. Supports: M, L, Q, C, Z.
/// Also handles commas as separators (common in SVG output).
Path? _pathFromString(String? s, Size size) {
  if (s == null || s.trim().isEmpty) return null;
  // Tokenize: split on whitespace and commas, also separate letters from adjacent numbers
  final tokens = RegExp(r'[a-zA-Z]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?')
      .allMatches(s)
      .map((m) => m.group(0)!)
      .toList();
  if (tokens.isEmpty) return null;
  final path = Path();
  double x = 0, y = 0;
  int i = 0;
  double nx(double v) => v * size.width;
  double ny(double v) => v * size.height;
  String lastCmd = 'M';
  while (i < tokens.length) {
    final tok = tokens[i];
    final isLetter = RegExp(r'^[a-zA-Z]$').hasMatch(tok);
    final cmd = isLetter ? tok.toUpperCase() : lastCmd;
    if (isLetter) i++;

    if (cmd == 'M' && i + 2 <= tokens.length) {
      x = _num(double.tryParse(tokens[i]), 0);
      y = _num(double.tryParse(tokens[i + 1]), 0);
      path.moveTo(nx(x), ny(y));
      i += 2;
      lastCmd = 'L';
    } else if (cmd == 'L' && i + 2 <= tokens.length) {
      x = _num(double.tryParse(tokens[i]), x);
      y = _num(double.tryParse(tokens[i + 1]), y);
      path.lineTo(nx(x), ny(y));
      i += 2;
      lastCmd = 'L';
    } else if (cmd == 'Q' && i + 4 <= tokens.length) {
      final cx = _num(double.tryParse(tokens[i]), 0);
      final cy = _num(double.tryParse(tokens[i + 1]), 0);
      x = _num(double.tryParse(tokens[i + 2]), 0);
      y = _num(double.tryParse(tokens[i + 3]), 0);
      path.quadraticBezierTo(nx(cx), ny(cy), nx(x), ny(y));
      i += 4;
      lastCmd = 'Q';
    } else if (cmd == 'C' && i + 6 <= tokens.length) {
      final c1x = _num(double.tryParse(tokens[i]), 0);
      final c1y = _num(double.tryParse(tokens[i + 1]), 0);
      final c2x = _num(double.tryParse(tokens[i + 2]), 0);
      final c2y = _num(double.tryParse(tokens[i + 3]), 0);
      x = _num(double.tryParse(tokens[i + 4]), 0);
      y = _num(double.tryParse(tokens[i + 5]), 0);
      path.cubicTo(nx(c1x), ny(c1y), nx(c2x), ny(c2y), nx(x), ny(y));
      i += 6;
      lastCmd = 'C';
    } else if (cmd == 'Z') {
      path.close();
      lastCmd = 'Z';
    } else {
      i++;
    }
  }
  return path;
}

/// Bounds of path in logical (0-1) coords from path string (approximate from tokens).
Rect _pathBounds(String? s) {
  if (s == null || s.trim().isEmpty) return Rect.fromLTWH(0.5, 0.5, 0, 0);
  final tokens = s.trim().split(RegExp(r'\s+'));
  double minX = 1, minY = 1, maxX = 0, maxY = 0;
  int i = 0;
  while (i < tokens.length) {
    final cmd = tokens[i].toUpperCase();
    if ((cmd == 'M' || cmd == 'L') && i + 2 < tokens.length) {
      final x = _num(double.tryParse(tokens[i + 1]), 0.5);
      final y = _num(double.tryParse(tokens[i + 2]), 0.5);
      minX = math.min(minX, x); maxX = math.max(maxX, x);
      minY = math.min(minY, y); maxY = math.max(maxY, y);
      i += 3;
    } else if (cmd == 'Q' && i + 5 <= tokens.length) {
      for (int j = 1; j <= 4; j++) {
        final v = _num(double.tryParse(tokens[i + j]), 0.5);
        if (j.isOdd) { minX = math.min(minX, v); maxX = math.max(maxX, v); }
        else { minY = math.min(minY, v); maxY = math.max(maxY, v); }
      }
      i += 5;
    } else if (cmd == 'C' && i + 7 <= tokens.length) {
      for (int j = 1; j <= 6; j++) {
        final v = _num(double.tryParse(tokens[i + j]), 0.5);
        if (j.isOdd) { minX = math.min(minX, v); maxX = math.max(maxX, v); }
        else { minY = math.min(minY, v); maxY = math.max(maxY, v); }
      }
      i += 7;
    } else
      i += 1;
  }
  if (maxX < minX) return Rect.fromLTWH(0.5, 0.5, 0, 0);
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}

/// Optional easing for keyframe interpolation (physical, smooth motion). AI can set "ease":"easeInOut" on a layer.
Curve? _easeFromString(dynamic v) {
  if (v == null) return null;
  final s = v.toString().toLowerCase().replaceAll(' ', '').replaceAll('_', '');
  switch (s) {
    case 'easeinout': return Curves.easeInOut;
    case 'easein': return Curves.easeIn;
    case 'easeout': return Curves.easeOut;
    case 'linear': return Curves.linear;
    case 'bounce': case 'bounceout': return Curves.bounceOut;
    case 'bouncein': return Curves.bounceIn;
    case 'bounceinout': return Curves.bounceInOut;
    case 'elastic': case 'elasticout': return Curves.elasticOut;
    case 'elasticin': return Curves.elasticIn;
    case 'elasticinout': return Curves.elasticInOut;
    case 'decelerate': return Curves.decelerate;
    case 'slowmiddle': return Curves.slowMiddle;
    case 'fastoutslowin': return Curves.fastOutSlowIn;
    default: return null;
  }
}

/// Interpolates between keyframes. Keyframes have t in [0,1]. Returns interpolated values.
/// If [ease] is set (e.g. easeInOut), the interpolation factor is curved for smooth, physical motion.
Map<String, double> _interpolateKeyframes(List<dynamic> keyframes, double progress, { required Map<String, double> defaults, Curve? ease }) {
  if (keyframes.isEmpty) return Map<String, double>.from(defaults);
  final list = keyframes.map((e) {
    final m = e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{};
    final t = _num(m['t'], 0);
    return (m, t);
  }).toList();
  list.sort((a, b) => a.$2.compareTo(b.$2));

  Map<String, double> prev = Map<String, double>.from(defaults);
  double prevT = -1.0;
  for (final entry in list) {
    final m = entry.$1;
    final t = entry.$2;
    if (t > progress) {
      if (prevT < 0) return Map<String, double>.from(defaults);
      final span = t - prevT;
      if (span <= 0) return _readFrame(m, defaults);
      double f = (progress - prevT) / span;
      if (ease != null) f = ease.transform(f.clamp(0.0, 1.0));
      return _lerpFrames(prev, _readFrame(m, defaults), f);
    }
    prev = _readFrame(m, defaults);
    prevT = t;
  }
  return prev;
}

Map<String, double> _readFrame(Map<String, dynamic> m, Map<String, double> defaults) {
  final out = Map<String, double>.from(defaults);
  for (final k in ['x', 'y', 'scale', 'opacity', 'rotation', 'radius', 'radiusX', 'radiusY', 'width', 'height', 'strokeWidth', 'phase']) {
    if (m[k] != null) out[k] = _num(m[k], defaults[k] ?? 1.0);
  }
  return out;
}

Map<String, double> _lerpFrames(Map<String, double> a, Map<String, double> b, double t) {
  final out = <String, double>{};
  for (final k in a.keys) {
    if (b.containsKey(k)) out[k] = a[k]! + (b[k]! - a[k]!) * t;
  }
  return out;
}

/// Canonical aspect ratio for schema animations so editor and actual exercise show the same proportions.
const double _schemaAspectRatio = 280 / 180;

/// Player that renders an animation from a schema (layers + keyframes). Uses the parent's constraints
/// and preserves a fixed aspect ratio so the animation looks the same (true proportions, aligned)
/// in both the exercise editor and the actual exercise.
class SchemaAnimationPlayer extends StatelessWidget {
  final Map<String, dynamic> config;
  final Animation<double> progress;

  const SchemaAnimationPlayer({super.key, required this.config, required this.progress});

  @override
  Widget build(BuildContext context) {
    final schema = config['schema'] is Map ? Map<String, dynamic>.from(config['schema'] as Map) : Map<String, dynamic>.from(config);
    final layers = schema['layers'] as List<dynamic>? ?? [];
    final durationMs = config['durationMs'] ?? schema['durationMs'] ?? 3000;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite && constraints.maxWidth > 0 ? constraints.maxWidth : 280.0;
        final maxH = constraints.maxHeight.isFinite && constraints.maxHeight > 0 ? constraints.maxHeight : 200.0;
        double w, h;
        if (maxW / maxH > _schemaAspectRatio) {
          h = maxH;
          w = maxH * _schemaAspectRatio;
        } else {
          w = maxW;
          h = maxW / _schemaAspectRatio;
        }
        final size = Size(w, h);

        return AnimatedBuilder(
          animation: progress,
          builder: (context, _) {
            return CustomPaint(
              size: size,
              painter: _SchemaPainter(
                layers: layers,
                progress: progress.value,
                durationMs: durationMs is int ? durationMs : 3000,
              ),
            );
          },
        );
      },
    );
  }
}

class _SchemaPainter extends CustomPainter {
  final List<dynamic> layers;
  final double progress;
  final int durationMs;

  _SchemaPainter({required this.layers, required this.progress, required this.durationMs});

  @override
  void paint(Canvas canvas, Size size) {
    final pad = size.shortestSide * 0.08;
    final contentWidth = size.width - pad * 2;
    final contentHeight = size.height - pad * 2;
    final contentSize = Size(contentWidth, contentHeight);
    // No background: animation is transparent; app background is already dark, text layers use white by default

    // Map normalized 0-1 to content area so 0.5 = center
    double cx(double n) => pad + contentWidth * n;
    double cy(double n) => pad + contentHeight * n;

    int layerIndex = 0;
    for (final layer in layers) {
      final map = layer is Map ? Map<String, dynamic>.from(layer) : <String, dynamic>{};
      final type = (map['type'] as String?)?.toLowerCase() ?? 'circle';
      final keyframes = map['keyframes'] as List<dynamic>? ?? [];
      final loop = map['loop'] == true;
      double t = progress;
      if (loop && keyframes.isNotEmpty) {
        final maxT = keyframes.map((e) => _num((e is Map ? e['t'] : null), 0)).fold(0.0, math.max);
        if (maxT > 0) t = (progress % 1.0) * maxT;
      }

      // Apply animation phase/timing offset (data-phase)
      final timeOffset = _num(map['timeOffset'], 0);
      if (timeOffset != 0 && loop) {
        t = (t + timeOffset) % 1.0;
      }

      final defaults = <String, double>{
        'x': _num(map['x'], 0.5),
        'y': _num(map['y'], 0.5),
        'scale': _num(map['scale'], 1),
        'opacity': _num(map['opacity'], 1),
        'rotation': _num(map['rotation'], 0),
        'radius': _num(map['radius'], 0.12),
        'radiusX': _num(map['radiusX'], 0.1),
        'radiusY': _num(map['radiusY'], 0.06),
        'width': _num(map['width'], 0.2),
        'height': _num(map['height'], 0.12),
        'strokeWidth': _num(map['strokeWidth'], 2),
        'phase': _num(map['phase'], 0),
      };
      final frame = _interpolateKeyframes(keyframes, t, defaults: defaults, ease: _easeFromString(map['ease']));

      var x = cx(frame['x'] ?? defaults['x']!);
      var y = cy(frame['y'] ?? defaults['y']!);
      final scale = frame['scale'] ?? 1.0;
      var opacity = (frame['opacity'] ?? 1.0).clamp(0.0, 1.0);
      final rotation = (frame['rotation'] ?? 0) * math.pi / 180;

      // --- Group transform (from parent <g data-anim>) ---
      final groupKeyframes = map['groupKeyframes'] as List<dynamic>? ?? [];
      double groupDx = 0, groupDy = 0, groupRot = 0, groupScl = 1;
      if (groupKeyframes.isNotEmpty) {
        double gt = progress;
        if (map['groupLoop'] == true) {
          final maxGT = groupKeyframes
              .map((e) => _num((e is Map ? e['t'] : null), 0))
              .fold(0.0, math.max);
          if (maxGT > 0) gt = (progress % 1.0) * maxGT;
        }
        const gDefaults = <String, double>{
          'x': 0, 'y': 0, 'scale': 1, 'rotation': 0, 'opacity': 1,
        };
        final gFrame0 = _interpolateKeyframes(
          groupKeyframes, 0,
          defaults: gDefaults,
          ease: _easeFromString(map['groupEase']),
        );
        final gFrameT = _interpolateKeyframes(
          groupKeyframes, gt,
          defaults: gDefaults,
          ease: _easeFromString(map['groupEase']),
        );
        groupDx = ((gFrameT['x'] ?? 0) - (gFrame0['x'] ?? 0)) * contentWidth;
        groupDy = ((gFrameT['y'] ?? 0) - (gFrame0['y'] ?? 0)) * contentHeight;
        groupRot = (gFrameT['rotation'] ?? 0) * math.pi / 180;
        groupScl = gFrameT['scale'] ?? 1;
        opacity *= (gFrameT['opacity'] ?? 1.0).clamp(0.0, 1.0);
      }

      final baseColor = map['color'] != null
          ? _parseColor(map['color'], AppTheme.primaryColor)
          : _schemaPalette[layerIndex % _schemaPalette.length];
      final color = baseColor.withValues(alpha: opacity.clamp(0.0, 1.0));

      final isLabelLayer = type == 'text' || type == 'emoji' || type == 'icon';
      final effectiveRotation = isLabelLayer ? 0.0 : rotation;
      final effectiveScale = isLabelLayer ? 1.0 : scale;

      final hasPivot = map['pivotX'] != null && map['pivotY'] != null;
      final pivotX = hasPivot ? cx(_num(map['pivotX'], 0.5)) : x;
      final pivotY = hasPivot ? cy(_num(map['pivotY'], 0.5)) : y;

      canvas.save();

      // 1) Group transform: translate + rotate around group pivot + scale
      if (groupKeyframes.isNotEmpty) {
        if (groupDx != 0 || groupDy != 0) {
          canvas.translate(groupDx, groupDy);
        }
        if (groupRot != 0) {
          final gpx = map['groupPivotX'] != null
              ? cx(_num(map['groupPivotX'], 0.5))
              : x;
          final gpy = map['groupPivotY'] != null
              ? cy(_num(map['groupPivotY'], 0.5))
              : y;
          canvas.translate(gpx, gpy);
          canvas.rotate(groupRot);
          canvas.translate(-gpx, -gpy);
        }
        if (groupScl != 1) {
          final gpx = map['groupPivotX'] != null
              ? cx(_num(map['groupPivotX'], 0.5))
              : x;
          final gpy = map['groupPivotY'] != null
              ? cy(_num(map['groupPivotY'], 0.5))
              : y;
          canvas.translate(gpx, gpy);
          canvas.scale(groupScl);
          canvas.translate(-gpx, -gpy);
        }
      }

      // 2) Element's own transform
      canvas.translate(pivotX, pivotY);
      canvas.rotate(effectiveRotation);
      canvas.scale(effectiveScale);
      canvas.translate(-pivotX, -pivotY);

      switch (type) {
        case 'emoji':
          _drawEmoji(canvas, map, x, y, opacity);
          break;
        case 'text':
          _drawText(canvas, size, map, x, y, color, progress, loop);
          break;
        case 'icon':
          _drawIcon(canvas, size, map, x, y, opacity);
          break;
        case 'circle':
          _drawCircle(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'ellipse':
          _drawEllipse(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'rect':
          _drawRect(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'roundedrect':
        case 'rounded_rect':
          _drawRoundedRect(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'line':
          _drawLine(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'arc':
          _drawArc(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'path':
          _drawPath(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'polygon':
          _drawPolygon(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'wave':
          _drawWave(canvas, map, frame, contentSize, color, x, y);
          break;
        case 'particles':
          _drawParticles(canvas, map, frame, contentSize, progress, x, y, color);
          break;
        case 'ring':
          _drawRing(canvas, map, frame, contentSize, color, x, y);
          break;
        default:
          _drawCircle(canvas, map, frame, contentSize, color, x, y);
      }

      canvas.restore();
      layerIndex++;
    }
  }

  void _drawEmoji(Canvas canvas, Map<String, dynamic> map, double x, double y, double opacity) {
    final content = (map['content'] as String?) ?? '✨';
    final tp = TextPainter(
      text: TextSpan(text: content, style: TextStyle(fontSize: 48, color: Colors.white.withValues(alpha: opacity))),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height / 2));
  }

  void _drawText(Canvas canvas, Size size, Map<String, dynamic> map, double x, double y, Color color, double progress, bool loop) {
    String content = (map['content'] as String?) ?? '';
    final contentKeyframes = map['contentKeyframes'] as List<dynamic>?;
    if (contentKeyframes != null && contentKeyframes.isNotEmpty) {
      double t = progress;
      if (loop) {
        final maxT = contentKeyframes
            .map((e) => e is Map ? _num(e['t'], 0) : 0.0)
            .fold(0.0, math.max);
        if (maxT > 0) t = (progress % 1.0) * maxT;
      }
      String? fromContent;
      double fromT = -1;
      for (final e in contentKeyframes) {
        if (e is! Map) continue;
        final ct = _num(e['t'], 0);
        if (ct <= t && ct >= fromT) {
          fromT = ct;
          fromContent = (e['content'] as String?) ?? '';
        }
      }
      if (fromContent != null) content = fromContent;
      else if (contentKeyframes.isNotEmpty && contentKeyframes.first is Map)
        content = ((contentKeyframes.first as Map)['content'] as String?) ?? content;
    }
    if (content.isEmpty) return;
    // Use proportional fontSize if available (from SVG conversion), else fallback
    final double fontSize;
    if (map['fontSizeNorm'] != null) {
      fontSize = (_num(map['fontSizeNorm'], 0.05) * size.height).clamp(6.0, 24.0);
    } else {
      fontSize = (_num(map['fontSize'], 11)).clamp(8.0, 18.0);
    }
    final align = (map['align'] as String?)?.toLowerCase() ?? 'center';
    // On dark background default to white for visibility; only use layer color if explicitly set
    final textColor = map['color'] != null
        ? _parseColor(map['color'], const Color(0xFFF5F5F5)).withValues(alpha: color.a)
        : const Color(0xFFF5F5F5).withValues(alpha: color.a);
    final tp = TextPainter(
      text: TextSpan(
        text: content,
        style: TextStyle(
          fontSize: fontSize,
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width * 0.85);
    double dx = x - tp.width / 2;
    if (align == 'left') dx = x;
    if (align == 'right') dx = x - tp.width;
    tp.paint(canvas, Offset(dx, y - tp.height / 2));
  }

  void _drawIcon(Canvas canvas, Size size, Map<String, dynamic> map, double x, double y, double opacity) {
    final name = (map['iconName'] as String?)?.toLowerCase() ?? 'help';
    final iconData = _schemaIcons[name] ?? _schemaIcons['help']!;
    final iconSize = (_num(map['size'], 24)).clamp(12.0, 48.0);
    final color = map['color'] != null
        ? _parseColor(map['color'], AppTheme.primaryColor).withValues(alpha: opacity)
        : AppTheme.primaryColor.withValues(alpha: opacity);
    final align = (map['align'] as String?)?.toLowerCase() ?? 'center';
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(iconData.codePoint),
        style: TextStyle(
          fontFamily: iconData.fontFamily ?? 'MaterialIcons',
          fontSize: iconSize,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    double dx = x - tp.width / 2;
    if (align == 'left') dx = x;
    if (align == 'right') dx = x - tp.width;
    tp.paint(canvas, Offset(dx, y - tp.height / 2));
  }

  void _drawCircle(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    final rRaw = (frame['radius'] ?? 0.12) * contentSize.shortestSide;
    final r = rRaw.clamp(2.0, contentSize.shortestSide * 0.45);
    if (map['fill'] != false) {
      canvas.drawCircle(Offset(x, y), r, Paint()..color = color);
    }
    if (map['stroke'] == true) {
      final sc = map['strokeColor'] != null ? _parseColor(map['strokeColor'], color) : color;
      canvas.drawCircle(Offset(x, y), r, _strokePaint(sc, (frame['strokeWidth'] ?? 1.5).clamp(0.5, 6.0)));
    }
  }

  void _drawRect(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    final w = ((frame['width'] ?? 0.2) * contentSize.width).clamp(4.0, contentSize.width * 0.9);
    final h = ((frame['height'] ?? 0.1) * contentSize.height).clamp(4.0, contentSize.height * 0.9);
    final rect = Rect.fromCenter(center: Offset(x, y), width: w, height: h);
    if (map['fill'] != false) {
      canvas.drawRect(rect, Paint()..color = color);
    }
    if (map['stroke'] == true) {
      final sc = map['strokeColor'] != null ? _parseColor(map['strokeColor'], color) : color;
      canvas.drawRect(rect, _strokePaint(sc, (frame['strokeWidth'] ?? 1.5).clamp(0.5, 6.0)));
    }
  }

  void _drawEllipse(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    double rx = (frame['radiusX'] ?? 0.1) * contentSize.width;
    double ry = (frame['radiusY'] ?? 0.06) * contentSize.height;
    rx = rx.clamp(2.0, contentSize.width * 0.45);
    ry = ry.clamp(2.0, contentSize.height * 0.45);
    final oval = Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2);
    if (map['fill'] != false) {
      canvas.drawOval(oval, Paint()..color = color);
    }
    if (map['stroke'] == true) {
      final sc = map['strokeColor'] != null ? _parseColor(map['strokeColor'], color) : color;
      canvas.drawOval(oval, _strokePaint(sc, (frame['strokeWidth'] ?? 1.5).clamp(0.5, 6.0)));
    }
  }

  void _drawRoundedRect(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    final w = ((frame['width'] ?? 0.2) * contentSize.width).clamp(4.0, contentSize.width * 0.9);
    final h = ((frame['height'] ?? 0.12) * contentSize.height).clamp(4.0, contentSize.height * 0.9);
    final r = _num(map['cornerRadius'], 0.02) * contentSize.shortestSide;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(x, y), width: w, height: h),
      Radius.circular(r.clamp(0, 40)),
    );
    if (map['fill'] != false) {
      canvas.drawRRect(rrect, Paint()..color = color);
    }
    if (map['stroke'] == true) {
      final sc = map['strokeColor'] != null ? _parseColor(map['strokeColor'], color) : color;
      canvas.drawRRect(rrect, _strokePaint(sc, (frame['strokeWidth'] ?? 1.5).clamp(0.5, 6.0)));
    }
  }

  void _drawLine(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    // Line (x1,y1)-(x2,y2): accept 0-1 (0.5=center) or -0.5 to 0.5 as offset from center
    double toOffset(double v) => (v >= -0.5 && v <= 0.5) ? v : (v - 0.5);
    final x1 = x + contentSize.width * toOffset(_num(map['x1'], 0.3));
    final y1 = y + contentSize.height * toOffset(_num(map['y1'], 0.5));
    final x2 = x + contentSize.width * toOffset(_num(map['x2'], 0.7));
    final y2 = y + contentSize.height * toOffset(_num(map['y2'], 0.5));
    final stroke = (frame['strokeWidth'] ?? map['strokeWidth'] ?? 2).clamp(1.0, 20.0);
    canvas.drawLine(Offset(x1, y1), Offset(x2, y2), _strokePaint(color, stroke));
  }

  void _drawArc(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    final rRaw = (frame['radius'] ?? map['radius'] ?? 0.2) * contentSize.shortestSide;
    final r = rRaw.clamp(2.0, contentSize.shortestSide * 0.45);
    final start = _num(map['startAngle'], 0) * math.pi;
    final sweep = _num(map['endAngle'], 1) * math.pi - start;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(x, y), width: r * 2, height: r * 2),
      start,
      sweep,
      false,
      _strokePaint(color, (frame['strokeWidth'] ?? 2).clamp(1.0, 10.0)),
    );
  }

  void _drawPath(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    final pathStr = map['path'] as String? ?? map['d'] as String?;
    if (pathStr == null || pathStr.isEmpty) return;
    Path? path = _pathFromString(pathStr, contentSize);
    if (path == null) return;

    final doFill = map['fill'] != false;
    final doStroke = map['stroke'] == true || (map['stroke'] != false && map['rawPath'] != true);
    final strokeColor = map['strokeColor'] != null
        ? _parseColor(map['strokeColor'], color)
        : color;

    if (map['rawPath'] == true) {
      // SVG-converted path: coordinates are already in correct 0-1→pixel space from _pathFromString.
      // The main paint loop's translate/rotate/scale transform handles rotation around (x, y).
      if (doFill) canvas.drawPath(path, Paint()..color = color);
      if (doStroke) canvas.drawPath(path, _strokePaint(strokeColor, (frame['strokeWidth'] ?? 1.5).clamp(0.5, 8.0)));
      return;
    }

    // Legacy schema: center and scale path around layer position
    final bounds = _pathBounds(pathStr);
    final pathCx = bounds.left + bounds.width / 2;
    final pathCy = bounds.top + bounds.height / 2;
    final shapeSize = _num(map['shapeSize'], 0.42) * contentSize.shortestSide;
    final pathW = bounds.width * contentSize.width;
    final pathH = bounds.height * contentSize.height;
    final scale = pathW > 0 && pathH > 0 ? (shapeSize / math.max(pathW, pathH)) : 1.0;
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(scale);
    canvas.translate(-pathCx * contentSize.width, -pathCy * contentSize.height);
    if (doFill) canvas.drawPath(path, Paint()..color = color);
    if (doStroke) canvas.drawPath(path, _strokePaint(strokeColor, (frame['strokeWidth'] ?? 2).clamp(1.0, 8.0)));
    canvas.restore();
  }

  /// Parse polygon points from string "x1,y1 x2,y2 x3,y3" (0-1) or from list of [x,y] / {x,y}.
  List<Offset> _parsePolygonPoints(dynamic pointsRaw, Size contentSize) {
    final pts = <Offset>[];
    if (pointsRaw is String) {
      final parts = pointsRaw.trim().split(RegExp(r'\s+'));
      for (final part in parts) {
        final coords = part.split(',');
        if (coords.length >= 2) {
          final px = _num(double.tryParse(coords[0].trim()), 0.5);
          final py = _num(double.tryParse(coords[1].trim()), 0.5);
          pts.add(Offset(px * contentSize.width, py * contentSize.height));
        }
      }
      return pts;
    }
    if (pointsRaw is! List || pointsRaw.isEmpty) return pts;
    for (final p in pointsRaw) {
      double px, py;
      if (p is List && p.length >= 2) {
        px = _num(p[0], 0.5);
        py = _num(p[1], 0.5);
      } else if (p is Map) {
        px = _num(p['x'], 0.5);
        py = _num(p['y'], 0.5);
      } else
        continue;
      pts.add(Offset(px * contentSize.width, py * contentSize.height));
    }
    return pts;
  }

  void _drawPolygon(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    final pointsRaw = map['points'];
    final pts = _parsePolygonPoints(pointsRaw, contentSize);
    if (pts.length < 2) return;
    double minX = pts[0].dx, maxX = pts[0].dx, minY = pts[0].dy, maxY = pts[0].dy;
    for (final o in pts) {
      minX = math.min(minX, o.dx); maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy); maxY = math.max(maxY, o.dy);
    }
    final centerX = (minX + maxX) / 2;
    final centerY = (minY + maxY) / 2;
    final pathW = (maxX - minX).clamp(1.0, double.infinity);
    final pathH = (maxY - minY).clamp(1.0, double.infinity);
    final targetSize = _num(map['shapeSize'], 0.42) * contentSize.shortestSide;
    final scale = targetSize / math.max(pathW, pathH);
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(scale);
    canvas.translate(-centerX, -centerY);
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (int i = 1; i < pts.length; i++) path.lineTo(pts[i].dx, pts[i].dy);
    path.close();
    if (map['fill'] != false) canvas.drawPath(path, Paint()..color = color);
    if (map['stroke'] != false) canvas.drawPath(path, _strokePaint(color, (frame['strokeWidth'] ?? 2).clamp(1.0, 8.0)));
    canvas.restore();
  }

  void _drawWave(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    double wavelength = _num(map['wavelength'], 40);
    double amplitude = _num(map['amplitude'], 15);
    if (wavelength > 0 && wavelength <= 1) wavelength = contentSize.width * wavelength;
    if (amplitude > 0 && amplitude <= 1) amplitude = contentSize.height * amplitude;
    wavelength = wavelength.clamp(8.0, contentSize.width);
    amplitude = amplitude.clamp(2.0, contentSize.height * 0.4);
    final phase = (frame['phase'] ?? progress * 2 * math.pi);
    final waveType = (map['waveType'] as String?)?.toLowerCase() ?? 'sine';
    final strokeW = _num(map['strokeWidth'], 2.5).clamp(1.0, 6.0);

    // Span: use xStart/xEnd if provided (0-1 coords), otherwise full width
    final xStartNorm = _num(map['xStart'], 0);
    final xEndNorm = _num(map['xEnd'], 1);
    final xStart = x - contentSize.width / 2 + contentSize.width * xStartNorm;
    final xEnd = x - contentSize.width / 2 + contentSize.width * xEndNorm;
    final span = (xEnd - xStart).abs();
    if (span < 1) return;

    final path = Path();
    // High resolution: smaller step for smoother curves
    final step = math.max(1.0, span / 200);
    for (double i = 0; i <= span + step; i += step) {
      final px = xStart + i;
      final t = (i / wavelength) + phase;
      double wave;
      switch (waveType) {
        case 'cosine':
        case 'cos':
          wave = math.cos(t);
          break;
        case 'square':
          wave = math.sin(t) >= 0 ? 1.0 : -1.0;
          break;
        case 'sawtooth':
        case 'saw':
          wave = 2 * ((t / (2 * math.pi)) - ((t / (2 * math.pi)) + 0.5).floorToDouble());
          break;
        case 'triangle':
          wave = (2 / math.pi) * (t - (2 * math.pi) * ((t / (2 * math.pi)) + 0.5).floorToDouble()).abs() * 2 - 1;
          break;
        default: // sine
          wave = math.sin(t);
      }
      final py = y + wave * amplitude;
      if (i == 0) path.moveTo(px, py);
      else path.lineTo(px, py);
    }
    canvas.drawPath(path, _strokePaint(color, strokeW));
  }

  void _drawParticles(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, double progress, double x, double y, Color color) {
    final count = (map['count'] is int) ? map['count'] as int : 20;
    final spread = _num(map['spread'], 0.4) * contentSize.shortestSide;
    final rng = math.Random(42);
    for (int i = 0; i < count; i++) {
      final angle = rng.nextDouble() * 2 * math.pi + progress * 2;
      final dist = rng.nextDouble() * spread;
      final px = x + math.cos(angle) * dist;
      final py = y + math.sin(angle) * dist;
      final radius = 2.0 + 4.0 * (0.5 + 0.5 * math.sin(progress * 4 + i));
      canvas.drawCircle(Offset(px, py), radius, Paint()..color = color);
    }
  }

  void _drawRing(Canvas canvas, Map<String, dynamic> map, Map<String, double> frame, Size contentSize, Color color, double x, double y) {
    final rRaw = (frame['radius'] ?? map['radius'] ?? 0.15) * contentSize.shortestSide;
    final r = rRaw.clamp(2.0, contentSize.shortestSide * 0.45);
    canvas.drawCircle(Offset(x, y), r, _strokePaint(color, (frame['strokeWidth'] ?? 3).clamp(1.0, 10.0)));
  }

  @override
  bool shouldRepaint(covariant _SchemaPainter old) =>
      old.progress != progress || old.layers != layers;
}
