// lib/utils/svg_to_schema.dart
// Converts AI-generated SVG into schema layers for SchemaAnimationPlayer.
// The AI generates SVG (which LLMs are great at), and this parser converts it
// to our layer format with 0-1 coordinates, keyframes, and animation.

import 'dart:math' as math;
import 'dart:ui' show Rect;

/// Parse AI-generated SVG string into schema layers (0-1 coordinates).
/// Returns null if the SVG cannot be parsed or has no usable elements.
List<Map<String, dynamic>>? parseSvgToSchemaLayers(String raw) {
  final svgRaw = _extractSvgContent(raw);
  if (svgRaw == null || svgRaw.length < 20) return null;

  final vbW = _parseViewBoxDim(svgRaw, 0);
  final vbH = _parseViewBoxDim(svgRaw, 1);

  // Flatten <g> groups: propagate group animation/pivot to children
  final svg = _preprocessGroups(svgRaw, vbW, vbH);

  final layers = <Map<String, dynamic>>[];

  final tagRe = RegExp(
    r'<(circle|ellipse|rect|path|polygon|polyline|line|text)\b([^>]*?)(?:/>|>([\s\S]*?)</\1\s*>)',
    caseSensitive: false,
  );

  for (final m in tagRe.allMatches(svg)) {
    final tag = m.group(1)!.toLowerCase();
    final attrStr = m.group(2) ?? '';
    final content = m.group(3)?.trim();
    final a = _parseAttrs(attrStr);

    Map<String, dynamic>? layer;
    switch (tag) {
      case 'circle':
        layer = _parseCircle(a, vbW, vbH);
        break;
      case 'ellipse':
        layer = _parseEllipse(a, vbW, vbH);
        break;
      case 'rect':
        layer = _parseRect(a, vbW, vbH);
        break;
      case 'path':
        layer = _parsePath(a, vbW, vbH);
        break;
      case 'polygon':
      case 'polyline':
        layer = _parsePolygon(a, vbW, vbH);
        break;
      case 'line':
        layer = _parseLine(a, vbW, vbH);
        break;
      case 'text':
        layer = _parseText(a, content, vbW, vbH);
        break;
    }
    if (layer == null) continue;

    _applyFillStroke(layer, a);
    _applyAnimation(layer, a);
    layers.add(layer);
  }

  return layers.isEmpty ? null : layers;
}

// ---------------------------------------------------------------------------
// SVG extraction
// ---------------------------------------------------------------------------

String? _extractSvgContent(String raw) {
  var s = raw.trim();
  // Strip markdown code fences
  s = s.replaceAll(RegExp(r'^```\w*\n?', multiLine: true), '');
  s = s.replaceAll(RegExp(r'\n?```$', multiLine: true), '');
  s = s.trim();
  if (!s.contains('<svg') && !s.contains('<SVG')) return null;
  final start = s.indexOf(RegExp(r'<svg\b', caseSensitive: false));
  if (start < 0) return null;
  final end = s.lastIndexOf(RegExp(r'</svg>', caseSensitive: false));
  if (end < 0) return s.substring(start);
  return s.substring(start, end + 6);
}

// ---------------------------------------------------------------------------
// ViewBox
// ---------------------------------------------------------------------------

double _parseViewBoxDim(String svg, int dimIndex) {
  final vb = RegExp(r'viewBox\s*=\s*"([^"]*)"', caseSensitive: false).firstMatch(svg);
  if (vb != null) {
    final parts = vb.group(1)!.trim().split(RegExp(r'[\s,]+'));
    if (parts.length >= 4) {
      // dimIndex 0 = width (parts[2]), 1 = height (parts[3])
      return double.tryParse(parts[dimIndex + 2]) ?? 100;
    }
  }
  // Try width/height attributes
  if (dimIndex == 0) {
    final w = RegExp(r'\bwidth\s*=\s*"(\d+\.?\d*)"', caseSensitive: false).firstMatch(svg);
    if (w != null) return double.tryParse(w.group(1)!) ?? 100;
  } else {
    final h = RegExp(r'\bheight\s*=\s*"(\d+\.?\d*)"', caseSensitive: false).firstMatch(svg);
    if (h != null) return double.tryParse(h.group(1)!) ?? 100;
  }
  return 100;
}

// ---------------------------------------------------------------------------
// Attribute parsing
// ---------------------------------------------------------------------------

Map<String, String> _parseAttrs(String s) {
  final map = <String, String>{};
  for (final m in RegExp(r'([\w-]+)\s*=\s*"([^"]*)"').allMatches(s)) {
    map[m.group(1)!.toLowerCase()] = m.group(2)!;
  }
  // Also parse from style attribute
  final style = map['style'];
  if (style != null) {
    for (final decl in style.split(';')) {
      final idx = decl.indexOf(':');
      if (idx < 0) continue;
      final prop = decl.substring(0, idx).trim().toLowerCase().replaceAll('-', '');
      final val = decl.substring(idx + 1).trim();
      if (prop == 'fill') map.putIfAbsent('fill', () => val);
      if (prop == 'stroke') map.putIfAbsent('stroke', () => val);
      if (prop == 'strokewidth') map.putIfAbsent('stroke-width', () => val);
      if (prop == 'opacity') map.putIfAbsent('opacity', () => val);
      if (prop == 'fillopacity') map.putIfAbsent('fill-opacity', () => val);
    }
  }
  return map;
}

double _ad(Map<String, String> a, String name, double def) {
  final v = a[name];
  return v != null ? (double.tryParse(v) ?? def) : def;
}

// ---------------------------------------------------------------------------
// Element parsers
// ---------------------------------------------------------------------------

Map<String, dynamic> _parseCircle(Map<String, String> a, double vbW, double vbH) {
  final cx = _ad(a, 'cx', vbW / 2);
  final cy = _ad(a, 'cy', vbH / 2);
  final r = _ad(a, 'r', 5);
  return {
    'type': 'circle',
    'x': (cx / vbW).clamp(0.0, 1.0),
    'y': (cy / vbH).clamp(0.0, 1.0),
    'radius': math.max(r / math.max(vbW, vbH), 0.005),
  };
}

Map<String, dynamic> _parseEllipse(Map<String, String> a, double vbW, double vbH) {
  final cx = _ad(a, 'cx', vbW / 2);
  final cy = _ad(a, 'cy', vbH / 2);
  final rx = _ad(a, 'rx', 10);
  final ry = _ad(a, 'ry', 8);
  return {
    'type': 'ellipse',
    'x': (cx / vbW).clamp(0.0, 1.0),
    'y': (cy / vbH).clamp(0.0, 1.0),
    'radiusX': (rx / vbW).clamp(0.005, 0.5),
    'radiusY': (ry / vbH).clamp(0.005, 0.5),
  };
}

Map<String, dynamic> _parseRect(Map<String, String> a, double vbW, double vbH) {
  final sx = _ad(a, 'x', 0);
  final sy = _ad(a, 'y', 0);
  final w = _ad(a, 'width', 10);
  final h = _ad(a, 'height', 10);
  final rx = _ad(a, 'rx', 0);
  final ry = _ad(a, 'ry', rx);
  final centerX = sx + w / 2;
  final centerY = sy + h / 2;
  final layer = <String, dynamic>{
    'type': 'roundedRect',
    'x': (centerX / vbW).clamp(0.0, 1.0),
    'y': (centerY / vbH).clamp(0.0, 1.0),
    'width': (w / vbW).clamp(0.005, 1.0),
    'height': (h / vbH).clamp(0.005, 1.0),
    'cornerRadius': math.max((rx + ry) / 2 / math.max(vbW, vbH), 0),
  };
  // For limb-like rects (taller than wide) with rotation animation,
  // rotation should happen at the top-center (joint), not the center.
  if (h > w && a.containsKey('data-anim') && a['data-anim']!.contains('rotate')) {
    layer['pivotX'] = (centerX / vbW).clamp(0.0, 1.0);
    layer['pivotY'] = (sy / vbH).clamp(0.0, 1.0);
  }
  return layer;
}

Map<String, dynamic>? _parsePath(Map<String, String> a, double vbW, double vbH) {
  final d = a['d'];
  if (d == null || d.trim().isEmpty) return null;
  final normalizedD = _normalizeSvgPathD(d, vbW, vbH);
  if (normalizedD.isEmpty) return null;

  final bounds = _pathBoundsFromNormalized(normalizedD);
  final cx = bounds.left + bounds.width / 2;
  final cy = bounds.top + bounds.height / 2;

  return {
    'type': 'path',
    'd': normalizedD,
    'x': cx.clamp(0.0, 1.0),
    'y': cy.clamp(0.0, 1.0),
    'rawPath': true,
    'fill': a['fill'] != 'none',
    'stroke': a.containsKey('stroke') && a['stroke'] != 'none',
  };
}

Map<String, dynamic>? _parsePolygon(Map<String, String> a, double vbW, double vbH) {
  final pts = a['points'];
  if (pts == null || pts.trim().isEmpty) return null;
  // Normalize points from SVG coords to 0-1
  final pairs = pts.trim().split(RegExp(r'\s+'));
  final normalized = <String>[];
  double sumX = 0, sumY = 0;
  int count = 0;
  for (final pair in pairs) {
    final coords = pair.split(',');
    if (coords.length >= 2) {
      final x = (double.tryParse(coords[0].trim()) ?? 0) / vbW;
      final y = (double.tryParse(coords[1].trim()) ?? 0) / vbH;
      normalized.add('${x.toStringAsFixed(4)},${y.toStringAsFixed(4)}');
      sumX += x;
      sumY += y;
      count++;
    }
  }
  if (count < 3) return null;
  // Compute extent so the polygon renders at correct scale
  double pMinX = 1, pMaxX = 0, pMinY = 1, pMaxY = 0;
  for (final pair in normalized) {
    final c = pair.split(',');
    if (c.length >= 2) {
      final px = double.tryParse(c[0]) ?? 0.5;
      final py = double.tryParse(c[1]) ?? 0.5;
      pMinX = math.min(pMinX, px);
      pMaxX = math.max(pMaxX, px);
      pMinY = math.min(pMinY, py);
      pMaxY = math.max(pMaxY, py);
    }
  }
  final extent = math.max(pMaxX - pMinX, pMaxY - pMinY).clamp(0.01, 1.0);
  return {
    'type': 'polygon',
    'x': (sumX / count).clamp(0.0, 1.0),
    'y': (sumY / count).clamp(0.0, 1.0),
    'points': normalized.join(' '),
    'shapeSize': extent,
  };
}

Map<String, dynamic> _parseLine(Map<String, String> a, double vbW, double vbH) {
  final x1 = _ad(a, 'x1', 0) / vbW;
  final y1 = _ad(a, 'y1', 0) / vbH;
  final x2 = _ad(a, 'x2', vbW) / vbW;
  final y2 = _ad(a, 'y2', vbH) / vbH;
  final d = 'M ${x1.toStringAsFixed(4)} ${y1.toStringAsFixed(4)} L ${x2.toStringAsFixed(4)} ${y2.toStringAsFixed(4)}';
  return {
    'type': 'path',
    'd': d,
    'x': ((x1 + x2) / 2).clamp(0.0, 1.0),
    'y': ((y1 + y2) / 2).clamp(0.0, 1.0),
    'rawPath': true,
    'fill': false,
    'stroke': true,
  };
}

Map<String, dynamic>? _parseText(Map<String, String> a, String? content, double vbW, double vbH) {
  if (content == null || content.isEmpty) return null;
  final x = _ad(a, 'x', vbW / 2);
  final y = _ad(a, 'y', vbH / 2);
  final fontSize = _ad(a, 'font-size', 5);
  // Store as proportion of viewBox height so it scales with canvas
  final fontSizeNorm = (fontSize / vbH).clamp(0.02, 0.2);
  // Map SVG text-anchor to align
  final anchor = (a['text-anchor'] ?? '').toLowerCase();
  String align;
  switch (anchor) {
    case 'start':
      align = 'left';
      break;
    case 'end':
      align = 'right';
      break;
    default:
      align = 'center';
  }
  return {
    'type': 'text',
    'content': content,
    'x': (x / vbW).clamp(0.0, 1.0),
    'y': (y / vbH).clamp(0.0, 1.0),
    'fontSizeNorm': fontSizeNorm,
    'fontSize': fontSize.clamp(3.0, 18.0),
    'align': align,
  };
}

// ---------------------------------------------------------------------------
// Fill / stroke handling
// ---------------------------------------------------------------------------

void _applyFillStroke(Map<String, dynamic> layer, Map<String, String> a) {
  final fill = a['fill'];
  final stroke = a['stroke'];
  final strokeWidth = a['stroke-width'];
  final opacity = a['opacity'];
  final fillOpacity = a['fill-opacity'];

  if (fill != null && fill != 'none') {
    layer['color'] = fill;
  } else if (stroke != null && stroke != 'none' && (fill == null || fill == 'none')) {
    layer['color'] = stroke;
  }

  if (stroke != null && stroke != 'none') {
    layer['stroke'] = true;
    if (fill != null && fill != 'none' && stroke != fill) {
      layer['strokeColor'] = stroke;
    }
  }

  if (strokeWidth != null) {
    final sw = double.tryParse(strokeWidth);
    if (sw != null) layer['strokeWidth'] = sw.clamp(0.5, 8.0);
  }

  if (opacity != null) {
    final op = double.tryParse(opacity);
    if (op != null) layer['opacity'] = op.clamp(0.0, 1.0);
  } else if (fillOpacity != null) {
    final op = double.tryParse(fillOpacity);
    if (op != null) layer['opacity'] = op.clamp(0.0, 1.0);
  }
}

// ---------------------------------------------------------------------------
// <g> group preprocessing — flatten groups, propagate animation to children
// ---------------------------------------------------------------------------

String _preprocessGroups(String svg, double vbW, double vbH) {
  final groupRe = RegExp(
    r'<g\b([^>]*)>([\s\S]*?)</g\s*>',
    caseSensitive: false,
  );
  final childTagRe = RegExp(
    r'<(circle|ellipse|rect|path|polygon|polyline|line|text)\b',
    caseSensitive: false,
  );

  var result = svg;
  int iterations = 0;
  // Process innermost groups first (non-greedy), then outer groups
  while (groupRe.hasMatch(result) && iterations < 10) {
    iterations++;
    result = result.replaceAllMapped(groupRe, (m) {
      final attrs = m.group(1) ?? '';
      var children = m.group(2) ?? '';

      final animMatch = RegExp(r'data-anim\s*=\s*"([^"]*)"').firstMatch(attrs);
      final groupAnim = animMatch?.group(1) ?? '';
      if (groupAnim.isEmpty) return children;

      final easeMatch = RegExp(r'data-ease\s*=\s*"([^"]*)"').firstMatch(attrs);
      final groupEase = easeMatch?.group(1) ?? '';

      // Normalize pivot from SVG coords to 0-1
      final pivotMatch = RegExp(r'data-pivot\s*=\s*"([^"]*)"').firstMatch(attrs);
      final pivotRaw = pivotMatch?.group(1) ?? '';
      String pivotNorm = '';
      if (pivotRaw.isNotEmpty) {
        final pp = pivotRaw.trim().split(RegExp(r'[\s,]+'));
        if (pp.length >= 2) {
          final px = ((double.tryParse(pp[0]) ?? 50) / vbW).toStringAsFixed(4);
          final py = ((double.tryParse(pp[1]) ?? 50) / vbH).toStringAsFixed(4);
          pivotNorm = '$px $py';
        }
      }

      // If children already have data-group-anim (from inner group), combine
      if (children.contains('data-group-anim="')) {
        children = children.replaceAllMapped(
          RegExp(r'data-group-anim="([^"]*)"'),
          (em) => 'data-group-anim="${em.group(1)!},$groupAnim"',
        );
      } else {
        // Add group attributes to each child element
        children = children.replaceAllMapped(childTagRe, (cm) {
          var extra = ' data-group-anim="$groupAnim"';
          if (pivotNorm.isNotEmpty) extra += ' data-group-pivot="$pivotNorm"';
          if (groupEase.isNotEmpty) extra += ' data-group-ease="$groupEase"';
          return '${cm.group(0)!}$extra';
        });
      }

      return children;
    });
  }

  return result;
}

// ---------------------------------------------------------------------------
// Animation (data-anim, data-group-anim, data-phase, data-ease)
// ---------------------------------------------------------------------------

/// Parse an animation string like "rotate:-20 20,moveX:0 1" into 9 keyframes.
List<Map<String, dynamic>>? _parseAnimToKeyframes(String animStr) {
  const int n = 9;
  final keyframes = <Map<String, dynamic>>[
    for (int i = 0; i < n; i++) {'t': i / (n - 1)},
  ];

  bool any = false;
  for (final part in animStr.split(',')) {
    final colonIdx = part.indexOf(':');
    if (colonIdx < 0) continue;
    final prop = part.substring(0, colonIdx).trim().toLowerCase();
    final vals = part.substring(colonIdx + 1).trim().split(RegExp(r'\s+'));
    if (vals.length < 2) continue;
    final from = double.tryParse(vals[0]) ?? 0;
    final to = double.tryParse(vals[1]) ?? 0;

    String key;
    bool isLinear = false;
    switch (prop) {
      case 'rotate':
      case 'rotation':
        key = 'rotation';
        break;
      case 'y':
        key = 'y';
        break;
      case 'x':
        key = 'x';
        break;
      case 'movex':
        key = 'x';
        isLinear = true;
        break;
      case 'movey':
        key = 'y';
        isLinear = true;
        break;
      case 'scale':
        key = 'scale';
        break;
      case 'opacity':
        key = 'opacity';
        break;
      case 'width':
        key = 'width';
        break;
      case 'height':
        key = 'height';
        break;
      case 'radius':
      case 'r':
        key = 'radius';
        break;
      case 'fadein':
        key = 'opacity';
        isLinear = true;
        break;
      case 'fadeout':
        key = 'opacity';
        isLinear = true;
        break;
      default:
        continue;
    }

    any = true;
    final range = to - from;
    for (int i = 0; i < n; i++) {
      final t = i / (n - 1);
      if (isLinear) {
        keyframes[i][key] = from + range * t;
      } else {
        keyframes[i][key] = from + range * math.sin(math.pi * t);
      }
    }
  }

  return any ? keyframes : null;
}

void _applyAnimation(Map<String, dynamic> layer, Map<String, String> a) {
  // Element's own animation
  final anim = a['data-anim'];
  if (anim != null && anim.isNotEmpty) {
    final kf = _parseAnimToKeyframes(anim);
    if (kf != null) {
      layer['keyframes'] = kf;
      layer['loop'] = true;
      layer['ease'] = a['data-ease'] ?? 'linear';
    }
  }

  // Group animation (inherited from parent <g data-anim>)
  final groupAnim = a['data-group-anim'];
  if (groupAnim != null && groupAnim.isNotEmpty) {
    final gkf = _parseAnimToKeyframes(groupAnim);
    if (gkf != null) {
      layer['groupKeyframes'] = gkf;
      layer['groupLoop'] = true;
      layer['groupEase'] = a['data-group-ease'] ?? 'linear';
    }
  }

  // Group rotation/scale pivot (already 0-1 from preprocessing)
  final groupPivot = a['data-group-pivot'];
  if (groupPivot != null && groupPivot.isNotEmpty) {
    final parts = groupPivot.trim().split(RegExp(r'[\s,]+'));
    if (parts.length >= 2) {
      layer['groupPivotX'] = double.tryParse(parts[0]) ?? 0.5;
      layer['groupPivotY'] = double.tryParse(parts[1]) ?? 0.5;
    }
  }

  // Animation timing phase offset (0-1, shifts cycle start)
  final phase = a['data-phase'];
  if (phase != null && phase.isNotEmpty) {
    final p = double.tryParse(phase);
    if (p != null && p != 0) layer['timeOffset'] = p;
  }

  // Dynamic text content (data-content="start,step,count")
  final dataContent = a['data-content'];
  if (dataContent != null && dataContent.isNotEmpty && layer['type'] == 'text') {
    final contentParts = dataContent.split(',');
    if (contentParts.length >= 2) {
      final start = double.tryParse(contentParts[0].trim()) ?? 0;
      final step = double.tryParse(contentParts[1].trim()) ?? 1;
      final count = contentParts.length >= 3
          ? (int.tryParse(contentParts[2].trim()) ?? 10)
          : 10;
      final contentKf = <Map<String, dynamic>>[];
      for (int i = 0; i <= count; i++) {
        final val = start + step * i;
        final label = val == val.roundToDouble()
            ? val.toInt().toString()
            : val.toStringAsFixed(1);
        contentKf.add({'t': i / count, 'content': label});
      }
      layer['contentKeyframes'] = contentKf;
    }
  }
}

// ---------------------------------------------------------------------------
// SVG path d normalization → 0-1 coordinates, absolute commands only
// ---------------------------------------------------------------------------

List<String> _tokenizeSvgPathD(String d) {
  return RegExp(r'[a-zA-Z]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();
}

String _normalizeSvgPathD(String d, double vbW, double vbH) {
  final tokens = _tokenizeSvgPathD(d);
  final buf = StringBuffer();
  double cx = 0, cy = 0;
  double sx = 0, sy = 0;
  // Track last control point for smooth curves (S/s and T/t)
  double lastCpX = 0, lastCpY = 0;
  String lastCmd = '';
  int i = 0;

  double nextNum() {
    if (i >= tokens.length) return 0;
    return double.tryParse(tokens[i++]) ?? 0;
  }

  bool isNum() {
    if (i >= tokens.length) return false;
    return double.tryParse(tokens[i]) != null;
  }

  String nx(double v) => (v / vbW).toStringAsFixed(4);
  String ny(double v) => (v / vbH).toStringAsFixed(4);

  while (i < tokens.length) {
    final t = tokens[i];
    if (double.tryParse(t) != null) {
      // Bare numbers after a command → implicit L
      final x = nextNum();
      final y = isNum() ? nextNum() : cy;
      cx = x;
      cy = y;
      buf.write('L ${nx(cx)} ${ny(cy)} ');
      continue;
    }
    i++;

    switch (t) {
      case 'M':
        cx = nextNum();
        cy = nextNum();
        sx = cx;
        sy = cy;
        lastCmd = 'M';
        buf.write('M ${nx(cx)} ${ny(cy)} ');
        while (isNum()) {
          cx = nextNum();
          cy = nextNum();
          lastCmd = 'L';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        }
        break;
      case 'm':
        cx += nextNum();
        cy += nextNum();
        sx = cx;
        sy = cy;
        lastCmd = 'M';
        buf.write('M ${nx(cx)} ${ny(cy)} ');
        while (isNum()) {
          cx += nextNum();
          cy += nextNum();
          lastCmd = 'L';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        }
        break;
      case 'L':
        do {
          cx = nextNum();
          cy = nextNum();
          lastCmd = 'L';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'l':
        do {
          cx += nextNum();
          cy += nextNum();
          lastCmd = 'L';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'H':
        do {
          cx = nextNum();
          lastCmd = 'L';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'h':
        do {
          cx += nextNum();
          lastCmd = 'L';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'V':
        do {
          cy = nextNum();
          lastCmd = 'L';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'v':
        do {
          cy += nextNum();
          lastCmd = 'L';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'C':
        do {
          final c1x = nextNum();
          final c1y = nextNum();
          final c2x = nextNum();
          final c2y = nextNum();
          cx = nextNum();
          cy = nextNum();
          lastCpX = c2x;
          lastCpY = c2y;
          lastCmd = 'C';
          buf.write('C ${nx(c1x)} ${ny(c1y)} ${nx(c2x)} ${ny(c2y)} ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'c':
        do {
          final dc1x = nextNum();
          final dc1y = nextNum();
          final dc2x = nextNum();
          final dc2y = nextNum();
          final dx = nextNum();
          final dy = nextNum();
          lastCpX = cx + dc2x;
          lastCpY = cy + dc2y;
          lastCmd = 'C';
          buf.write('C ${nx(cx + dc1x)} ${ny(cy + dc1y)} ${nx(lastCpX)} ${ny(lastCpY)} ${nx(cx + dx)} ${ny(cy + dy)} ');
          cx += dx;
          cy += dy;
        } while (isNum());
        break;
      case 'Q':
        do {
          final qcx = nextNum();
          final qcy = nextNum();
          cx = nextNum();
          cy = nextNum();
          lastCpX = qcx;
          lastCpY = qcy;
          lastCmd = 'Q';
          buf.write('Q ${nx(qcx)} ${ny(qcy)} ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'q':
        do {
          final dqcx = nextNum();
          final dqcy = nextNum();
          final dx = nextNum();
          final dy = nextNum();
          lastCpX = cx + dqcx;
          lastCpY = cy + dqcy;
          lastCmd = 'Q';
          buf.write('Q ${nx(lastCpX)} ${ny(lastCpY)} ${nx(cx + dx)} ${ny(cy + dy)} ');
          cx += dx;
          cy += dy;
        } while (isNum());
        break;
      case 'S':
        do {
          // Reflected control point from previous C/S
          final rc1x = (lastCmd == 'C' || lastCmd == 'S') ? 2 * cx - lastCpX : cx;
          final rc1y = (lastCmd == 'C' || lastCmd == 'S') ? 2 * cy - lastCpY : cy;
          final c2x = nextNum();
          final c2y = nextNum();
          cx = nextNum();
          cy = nextNum();
          lastCpX = c2x;
          lastCpY = c2y;
          lastCmd = 'S';
          buf.write('C ${nx(rc1x)} ${ny(rc1y)} ${nx(c2x)} ${ny(c2y)} ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 's':
        do {
          final rc1x = (lastCmd == 'C' || lastCmd == 'S') ? 2 * cx - lastCpX : cx;
          final rc1y = (lastCmd == 'C' || lastCmd == 'S') ? 2 * cy - lastCpY : cy;
          final dc2x = nextNum();
          final dc2y = nextNum();
          final dx = nextNum();
          final dy = nextNum();
          lastCpX = cx + dc2x;
          lastCpY = cy + dc2y;
          lastCmd = 'S';
          buf.write('C ${nx(rc1x)} ${ny(rc1y)} ${nx(lastCpX)} ${ny(lastCpY)} ${nx(cx + dx)} ${ny(cy + dy)} ');
          cx += dx;
          cy += dy;
        } while (isNum());
        break;
      case 'A':
      case 'a':
        do {
          nextNum();
          nextNum();
          nextNum();
          nextNum();
          nextNum(); // rx, ry, rotation, large-arc, sweep
          if (t == 'A') {
            cx = nextNum();
            cy = nextNum();
          } else {
            cx += nextNum();
            cy += nextNum();
          }
          lastCmd = 'A';
          buf.write('L ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'T':
        do {
          final rqcx = (lastCmd == 'Q' || lastCmd == 'T') ? 2 * cx - lastCpX : cx;
          final rqcy = (lastCmd == 'Q' || lastCmd == 'T') ? 2 * cy - lastCpY : cy;
          cx = nextNum();
          cy = nextNum();
          lastCpX = rqcx;
          lastCpY = rqcy;
          lastCmd = 'T';
          buf.write('Q ${nx(rqcx)} ${ny(rqcy)} ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 't':
        do {
          final rqcx = (lastCmd == 'Q' || lastCmd == 'T') ? 2 * cx - lastCpX : cx;
          final rqcy = (lastCmd == 'Q' || lastCmd == 'T') ? 2 * cy - lastCpY : cy;
          cx += nextNum();
          cy += nextNum();
          lastCpX = rqcx;
          lastCpY = rqcy;
          lastCmd = 'T';
          buf.write('Q ${nx(rqcx)} ${ny(rqcy)} ${nx(cx)} ${ny(cy)} ');
        } while (isNum());
        break;
      case 'Z':
      case 'z':
        buf.write('Z ');
        cx = sx;
        cy = sy;
        lastCmd = 'Z';
        break;
    }
  }

  return buf.toString().trim();
}

/// Compute approximate bounding box of a normalized (0-1) path string.
Rect _pathBoundsFromNormalized(String d) {
  double minX = 1, minY = 1, maxX = 0, maxY = 0;
  final numRe = RegExp(r'[-+]?(?:\d+\.?\d*|\.\d+)');
  final tokens = d.split(RegExp(r'\s+'));
  int idx = 0;
  while (idx < tokens.length) {
    final t = tokens[idx];
    if (t.isEmpty) {
      idx++;
      continue;
    }
    final isCmd = RegExp(r'^[A-Za-z]$').hasMatch(t);
    if (isCmd) {
      idx++;
      continue;
    }
    if (numRe.hasMatch(t)) {
      final v = double.tryParse(t);
      if (v != null) {
        // Alternate x/y based on position (simplified)
        if (idx + 1 < tokens.length) {
          final next = double.tryParse(tokens[idx + 1]);
          if (next != null) {
            minX = math.min(minX, v);
            maxX = math.max(maxX, v);
            minY = math.min(minY, next);
            maxY = math.max(maxY, next);
            idx += 2;
            continue;
          }
        }
        minX = math.min(minX, v);
        maxX = math.max(maxX, v);
      }
    }
    idx++;
  }
  if (maxX < minX) return const Rect.fromLTWH(0.5, 0.5, 0, 0);
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}
