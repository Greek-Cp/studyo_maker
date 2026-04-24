import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyo_maker/renderer/svg_bounds.dart';

void main() {
  test(
    'SvgBoundsIndex parses cat_fullbody.svg and returns sensible bounds',
    () {
      final file = File('assets/sample/cat_fullbody.svg');
      expect(file.existsSync(), isTrue);
      final src = file.readAsStringSync();

      final idx = SvgBoundsIndex.fromSource(src);

      expect(idx.viewBox.width, closeTo(341.539, 0.01));
      expect(idx.viewBox.height, closeTo(395.805, 0.01));

      expect(idx.bounds.isNotEmpty, isTrue);
      expect(idx.bounds.containsKey('cat'), isTrue);
      expect(idx.bounds.containsKey('Group_8672'), isTrue);
      expect(idx.bounds.containsKey('Group_8671'), isTrue);

      for (final entry in idx.bounds.entries) {
        final r = entry.value;
        expect(r.width >= 0, isTrue, reason: '${entry.key} has negative width');
        expect(
          r.height >= 0,
          isTrue,
          reason: '${entry.key} has negative height',
        );
      }

      final cat = idx.bounds['cat']!;
      expect(cat.width, greaterThan(100));
      expect(cat.height, greaterThan(100));
    },
  );
}
