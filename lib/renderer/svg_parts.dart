import 'dart:ui' show Color;

import 'package:xml/xml.dart';

/// Metadata about a named element inside an SVG asset. Used by the inspector
/// to expose per-part animation targets and by the renderer to apply them.
class SvgPartInfo {
  const SvgPartInfo({
    required this.id,
    required this.displayName,
    required this.elementType,
    this.fill,
  });

  /// SVG `id` attribute value.
  final String id;

  /// Either the `id` itself or a friendlier label derived from `data-name`.
  final String displayName;

  /// The XML tag name (`g`, `path`, `circle`, `ellipse`, …).
  final String elementType;

  /// Best-effort extracted initial fill color (from `fill=...` attr).
  final Color? fill;
}

/// Parses an SVG string once and exposes its named elements (`id="…"`).
class SvgPartsIndex {
  SvgPartsIndex._(this.parts, this.source);

  final String source;
  final List<SvgPartInfo> parts;

  static SvgPartsIndex parse(String svgSource) {
    final doc = XmlDocument.parse(svgSource);
    final parts = <SvgPartInfo>[];
    for (final el in doc.descendants.whereType<XmlElement>()) {
      final id = el.getAttribute('id');
      if (id == null || id.isEmpty) continue;
      final dataName = el.getAttribute('data-name');
      final displayName = dataName ?? id;
      Color? fill;
      final fillAttr = el.getAttribute('fill');
      if (fillAttr != null && fillAttr.startsWith('#')) {
        fill = _parseHex(fillAttr);
      }
      parts.add(
        SvgPartInfo(
          id: id,
          displayName: displayName,
          elementType: el.name.local,
          fill: fill,
        ),
      );
    }
    return SvgPartsIndex._(parts, svgSource);
  }

  /// Produce a modified SVG string where the given element ids have the
  /// supplied transform/fill overrides applied on top of any existing
  /// attributes. Returns the XML string.
  ///
  /// [overrides] is a map from element id to a `_PartOverride` describing
  /// the current-frame state for that part.
  String applyOverrides(Map<String, SvgPartOverride> overrides) {
    if (overrides.isEmpty) return source;

    final doc = XmlDocument.parse(source);
    for (final el in doc.descendants.whereType<XmlElement>()) {
      final id = el.getAttribute('id');
      if (id == null) continue;
      final ov = overrides[id];
      if (ov == null) continue;

      // Transform: wrap any existing transform with our extra matrix so we
      // don't lose layout transforms set in the original SVG.
      if (ov.transform != null) {
        final existing = el.getAttribute('transform') ?? '';
        final extra = ov.transform!;
        final combined = existing.isEmpty ? extra : '$extra $existing';
        _setAttr(el, 'transform', combined);
      }

      if (ov.fill != null) {
        // Rewrite fill on this element AND all descendants that have a
        // fill attribute (so groups recolor their children).
        final hex = _toHex(ov.fill!);
        _recolor(el, hex);
      }

      if (ov.opacity != null) {
        _setAttr(el, 'opacity', ov.opacity!.toStringAsFixed(3));
      }
    }
    return doc.toXmlString();
  }

  static void _recolor(XmlElement root, String hex) {
    // Change the element itself if it has a fill.
    if (root.getAttribute('fill') != null &&
        root.getAttribute('fill') != 'none') {
      _setAttr(root, 'fill', hex);
    } else if (root.name.local == 'path' ||
        root.name.local == 'circle' ||
        root.name.local == 'ellipse' ||
        root.name.local == 'rect' ||
        root.name.local == 'polygon') {
      // For drawable shapes without an explicit fill attribute, add one
      // so the override is honored.
      _setAttr(root, 'fill', hex);
    }
    // Recurse into descendants.
    for (final child in root.descendants.whereType<XmlElement>()) {
      final f = child.getAttribute('fill');
      if (f == null) {
        // Only recolor shape descendants that would otherwise inherit.
        if (child.name.local == 'path' ||
            child.name.local == 'circle' ||
            child.name.local == 'ellipse' ||
            child.name.local == 'rect' ||
            child.name.local == 'polygon') {
          _setAttr(child, 'fill', hex);
        }
      } else if (f != 'none') {
        _setAttr(child, 'fill', hex);
      }
    }
  }

  static void _setAttr(XmlElement el, String name, String value) {
    final existing = el.getAttributeNode(name);
    if (existing != null) {
      existing.value = value;
    } else {
      el.attributes.add(XmlAttribute(XmlName(name), value));
    }
  }
}

/// Per-frame override to apply to a single SVG element during rendering.
class SvgPartOverride {
  const SvgPartOverride({this.transform, this.fill, this.opacity});

  /// SVG transform string (e.g. `"translate(10 -4) rotate(5)"`) to be
  /// *prepended* to the element's existing transform.
  final String? transform;
  final Color? fill;
  final double? opacity;

  bool get isEmpty => transform == null && fill == null && opacity == null;
}

Color? _parseHex(String s) {
  var h = s.replaceAll('#', '');
  if (h.length == 3) {
    h = h.split('').map((c) => '$c$c').join();
  }
  if (h.length == 6) {
    h = 'FF$h';
  }
  if (h.length != 8) return null;
  final v = int.tryParse(h, radix: 16);
  if (v == null) return null;
  return Color(v);
}

String _toHex(Color c) {
  int ch(double v) => (v.clamp(0.0, 1.0) * 255).round() & 0xFF;
  final r = ch(c.r).toRadixString(16).padLeft(2, '0');
  final g = ch(c.g).toRadixString(16).padLeft(2, '0');
  final b = ch(c.b).toRadixString(16).padLeft(2, '0');
  return '#$r$g$b';
}
