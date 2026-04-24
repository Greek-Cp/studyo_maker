import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:xml/xml.dart';

/// Compute axis-aligned bounding boxes (in SVG viewBox coordinates) for
/// every element with an `id` attribute inside an SVG document. Used by
/// the editor to highlight a specific SVG part (tail, ear, …) and to
/// hit-test clicks inside the preview.
class SvgBoundsIndex {
  const SvgBoundsIndex._(this.viewBox, this.bounds);

  /// The SVG `viewBox` rect. When the source has no `viewBox` we fall
  /// back to `0 0 width height`.
  final Rect viewBox;

  /// id → axis-aligned bounding box in viewBox units. Missing ids indicate
  /// the element geometry could not be resolved (e.g. unsupported tag).
  final Map<String, Rect> bounds;

  static SvgBoundsIndex fromSource(String svgSource) {
    final doc = XmlDocument.parse(svgSource);
    final root = doc.rootElement;

    final viewBox = _parseViewBox(root);
    final bounds = <String, Rect>{};
    _computeBoundsRecursive(root, _Mat.identity, bounds);

    return SvgBoundsIndex._(viewBox, bounds);
  }
}

Rect _parseViewBox(XmlElement root) {
  final vb = root.getAttribute('viewBox');
  if (vb != null) {
    final p = vb
        .trim()
        .split(RegExp(r'[\s,]+'))
        .where((s) => s.isNotEmpty)
        .map(double.tryParse)
        .toList();
    if (p.length == 4 && p.every((e) => e != null)) {
      return Rect.fromLTWH(p[0]!, p[1]!, p[2]!, p[3]!);
    }
  }
  final w = double.tryParse(root.getAttribute('width') ?? '') ?? 300;
  final h = double.tryParse(root.getAttribute('height') ?? '') ?? 150;
  return Rect.fromLTWH(0, 0, w, h);
}

/// Walks the tree, accumulates the transform matrix and records bboxes for
/// every element that has a non-empty `id` attribute.
Rect? _computeBoundsRecursive(
  XmlElement el,
  _Mat parent,
  Map<String, Rect> out,
) {
  final localT = _parseTransform(el.getAttribute('transform'));
  final m = parent.mul(localT);

  Rect? selfBounds;
  switch (el.name.local) {
    case 'rect':
      selfBounds = _bboxRect(el, m);
    case 'circle':
      selfBounds = _bboxCircle(el, m);
    case 'ellipse':
      selfBounds = _bboxEllipse(el, m);
    case 'line':
      selfBounds = _bboxLine(el, m);
    case 'polyline':
    case 'polygon':
      selfBounds = _bboxPoly(el, m);
    case 'path':
      selfBounds = _bboxPath(el, m);
  }

  Rect? childrenBounds;
  for (final child in el.children.whereType<XmlElement>()) {
    final b = _computeBoundsRecursive(child, m, out);
    if (b != null) {
      childrenBounds = childrenBounds == null ? b : childrenBounds.expandToInclude(b);
    }
  }

  final combined = _unionOpt(selfBounds, childrenBounds);

  final id = el.getAttribute('id');
  if (id != null && id.isNotEmpty && combined != null) {
    out[id] = combined;
  }
  return combined;
}

Rect? _unionOpt(Rect? a, Rect? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a.expandToInclude(b);
}

// ---------- geometry primitives ----------

Rect? _bboxRect(XmlElement el, _Mat m) {
  final x = _num(el, 'x') ?? 0;
  final y = _num(el, 'y') ?? 0;
  final w = _num(el, 'width') ?? 0;
  final h = _num(el, 'height') ?? 0;
  return _boxFromPoints([
    Offset(x, y),
    Offset(x + w, y),
    Offset(x + w, y + h),
    Offset(x, y + h),
  ], m);
}

Rect? _bboxCircle(XmlElement el, _Mat m) {
  final cx = _num(el, 'cx') ?? 0;
  final cy = _num(el, 'cy') ?? 0;
  final r = _num(el, 'r') ?? 0;
  return _boxFromPoints([
    Offset(cx - r, cy - r),
    Offset(cx + r, cy - r),
    Offset(cx + r, cy + r),
    Offset(cx - r, cy + r),
  ], m);
}

Rect? _bboxEllipse(XmlElement el, _Mat m) {
  final cx = _num(el, 'cx') ?? 0;
  final cy = _num(el, 'cy') ?? 0;
  final rx = _num(el, 'rx') ?? 0;
  final ry = _num(el, 'ry') ?? 0;
  return _boxFromPoints([
    Offset(cx - rx, cy - ry),
    Offset(cx + rx, cy - ry),
    Offset(cx + rx, cy + ry),
    Offset(cx - rx, cy + ry),
  ], m);
}

Rect? _bboxLine(XmlElement el, _Mat m) {
  final x1 = _num(el, 'x1') ?? 0;
  final y1 = _num(el, 'y1') ?? 0;
  final x2 = _num(el, 'x2') ?? 0;
  final y2 = _num(el, 'y2') ?? 0;
  return _boxFromPoints([Offset(x1, y1), Offset(x2, y2)], m);
}

Rect? _bboxPoly(XmlElement el, _Mat m) {
  final raw = el.getAttribute('points');
  if (raw == null) return null;
  final nums = raw
      .split(RegExp(r'[\s,]+'))
      .where((s) => s.isNotEmpty)
      .map(double.tryParse)
      .whereType<double>()
      .toList();
  final pts = <Offset>[];
  for (var i = 0; i + 1 < nums.length; i += 2) {
    pts.add(Offset(nums[i], nums[i + 1]));
  }
  return _boxFromPoints(pts, m);
}

Rect? _bboxPath(XmlElement el, _Mat m) {
  final d = el.getAttribute('d');
  if (d == null || d.isEmpty) return null;
  final pts = _parsePathPoints(d);
  return _boxFromPoints(pts, m);
}

// ---------- path tokenizer ----------

final _pathToken = RegExp(r'[a-zA-Z]|-?\d*\.?\d+(?:[eE][-+]?\d+)?');

List<Offset> _parsePathPoints(String d) {
  final tokens = _pathToken.allMatches(d).map((m) => m.group(0)!).toList();
  final pts = <Offset>[];
  double cx = 0, cy = 0, sx = 0, sy = 0;
  String? lastCmd;
  var i = 0;
  while (i < tokens.length) {
    String cmd;
    if (RegExp(r'^[a-zA-Z]$').hasMatch(tokens[i])) {
      cmd = tokens[i];
      i++;
    } else if (lastCmd != null) {
      cmd = lastCmd;
    } else {
      cmd = 'M';
    }
    lastCmd = cmd;
    final rel = cmd == cmd.toLowerCase();
    final lower = cmd.toLowerCase();

    double rd() => double.parse(tokens[i++]);
    Offset apply(double x, double y) => rel ? Offset(cx + x, cy + y) : Offset(x, y);

    switch (lower) {
      case 'm':
        final x = rd(), y = rd();
        final p = apply(x, y);
        cx = p.dx; cy = p.dy; sx = cx; sy = cy;
        pts.add(p);
        lastCmd = rel ? 'l' : 'L';
      case 'l':
      case 't':
        final x = rd(), y = rd();
        final p = apply(x, y);
        cx = p.dx; cy = p.dy;
        pts.add(p);
      case 'h':
        final x = rd();
        cx = rel ? cx + x : x;
        pts.add(Offset(cx, cy));
      case 'v':
        final y = rd();
        cy = rel ? cy + y : y;
        pts.add(Offset(cx, cy));
      case 'c':
        final x1 = rd(), y1 = rd(), x2 = rd(), y2 = rd(), x = rd(), y = rd();
        pts.add(apply(x1, y1));
        pts.add(apply(x2, y2));
        final p = apply(x, y);
        cx = p.dx; cy = p.dy;
        pts.add(p);
      case 's':
      case 'q':
        final x2 = rd(), y2 = rd(), x = rd(), y = rd();
        pts.add(apply(x2, y2));
        final p = apply(x, y);
        cx = p.dx; cy = p.dy;
        pts.add(p);
      case 'a':
        rd(); rd(); rd(); rd(); rd();
        final x = rd(), y = rd();
        final p = apply(x, y);
        cx = p.dx; cy = p.dy;
        pts.add(p);
      case 'z':
        cx = sx; cy = sy;
      default:
        // unknown command; advance one token to avoid infinite loop
        if (i < tokens.length && !RegExp(r'^[a-zA-Z]$').hasMatch(tokens[i])) i++;
    }
  }
  return pts;
}

// ---------- matrix ----------

class _Mat {
  const _Mat(this.a, this.b, this.c, this.d, this.e, this.f);
  static const identity = _Mat(1, 0, 0, 1, 0, 0);
  final double a, b, c, d, e, f;

  _Mat mul(_Mat o) => _Mat(
        a * o.a + c * o.b,
        b * o.a + d * o.b,
        a * o.c + c * o.d,
        b * o.c + d * o.d,
        a * o.e + c * o.f + e,
        b * o.e + d * o.f + f,
      );

  Offset xform(Offset p) =>
      Offset(a * p.dx + c * p.dy + e, b * p.dx + d * p.dy + f);
}

final _transformCallRe = RegExp(r'([a-zA-Z]+)\s*\(([^)]*)\)');

_Mat _parseTransform(String? attr) {
  if (attr == null || attr.isEmpty) return _Mat.identity;
  var m = _Mat.identity;
  for (final match in _transformCallRe.allMatches(attr)) {
    final name = match.group(1)!.toLowerCase();
    final argsRaw = match.group(2)!.trim();
    final args = argsRaw
        .split(RegExp(r'[\s,]+'))
        .where((s) => s.isNotEmpty)
        .map(double.tryParse)
        .whereType<double>()
        .toList();
    final t = _transformOp(name, args);
    m = m.mul(t);
  }
  return m;
}

_Mat _transformOp(String name, List<double> a) {
  switch (name) {
    case 'translate':
      final tx = a.isNotEmpty ? a[0] : 0.0;
      final ty = a.length > 1 ? a[1] : 0.0;
      return _Mat(1, 0, 0, 1, tx, ty);
    case 'scale':
      final sx = a.isNotEmpty ? a[0] : 1.0;
      final sy = a.length > 1 ? a[1] : sx;
      return _Mat(sx, 0, 0, sy, 0, 0);
    case 'rotate':
      final deg = a.isNotEmpty ? a[0] : 0.0;
      final rad = deg * math.pi / 180;
      final co = math.cos(rad), si = math.sin(rad);
      if (a.length == 3) {
        final cx = a[1], cy = a[2];
        return _Mat(1, 0, 0, 1, cx, cy)
            .mul(_Mat(co, si, -si, co, 0, 0))
            .mul(_Mat(1, 0, 0, 1, -cx, -cy));
      }
      return _Mat(co, si, -si, co, 0, 0);
    case 'matrix':
      if (a.length == 6) {
        return _Mat(a[0], a[1], a[2], a[3], a[4], a[5]);
      }
      return _Mat.identity;
    case 'skewx':
      final t = math.tan((a.isNotEmpty ? a[0] : 0) * math.pi / 180);
      return _Mat(1, 0, t, 1, 0, 0);
    case 'skewy':
      final t = math.tan((a.isNotEmpty ? a[0] : 0) * math.pi / 180);
      return _Mat(1, t, 0, 1, 0, 0);
    default:
      return _Mat.identity;
  }
}

// ---------- util ----------

double? _num(XmlElement el, String name) {
  final raw = el.getAttribute(name);
  if (raw == null) return null;
  return double.tryParse(raw);
}

Rect? _boxFromPoints(List<Offset> local, _Mat m) {
  if (local.isEmpty) return null;
  double? minX, minY, maxX, maxY;
  for (final p in local) {
    final q = m.xform(p);
    if (minX == null || q.dx < minX) minX = q.dx;
    if (minY == null || q.dy < minY) minY = q.dy;
    if (maxX == null || q.dx > maxX) maxX = q.dx;
    if (maxY == null || q.dy > maxY) maxY = q.dy;
  }
  return Rect.fromLTRB(minX!, minY!, maxX!, maxY!);
}
