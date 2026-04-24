import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import 'svg_parts.dart';

/// Loads and caches raw SVG text + parts index. The editor reparses an SVG
/// once per unique [assetPath]. Re-renders during animation reuse the cached
/// [SvgPartsIndex].
class SvgSourceCache {
  SvgSourceCache._();
  static final SvgSourceCache instance = SvgSourceCache._();

  final Map<String, SvgPartsIndex> _cache = {};
  final Map<String, Completer<SvgPartsIndex?>> _inFlight = {};

  /// Returns null when the file cannot be found / parsed.
  Future<SvgPartsIndex?> load(String assetPath, {String? projectRoot}) async {
    final key = '${projectRoot ?? ''}|$assetPath';
    final cached = _cache[key];
    if (cached != null) return cached;
    final pending = _inFlight[key];
    if (pending != null) return pending.future;

    final c = Completer<SvgPartsIndex?>();
    _inFlight[key] = c;
    try {
      String? source;
      if (projectRoot != null) {
        final f = File(p.join(projectRoot, assetPath));
        if (f.existsSync()) {
          source = await f.readAsString();
        }
      }
      if (source == null) {
        try {
          source = await rootBundle.loadString(assetPath);
        } catch (_) {
          source = null;
        }
      }
      if (source == null) {
        c.complete(null);
        return null;
      }
      final idx = SvgPartsIndex.parse(source);
      _cache[key] = idx;
      c.complete(idx);
      return idx;
    } catch (_) {
      c.complete(null);
      return null;
    } finally {
      _inFlight.remove(key);
    }
  }

  /// Synchronous accessor when we know the entry is cached.
  SvgPartsIndex? peek(String assetPath, {String? projectRoot}) {
    return _cache['${projectRoot ?? ''}|$assetPath'];
  }

  void invalidate(String assetPath, {String? projectRoot}) {
    _cache.remove('${projectRoot ?? ''}|$assetPath');
  }

  void clear() {
    _cache.clear();
  }
}
