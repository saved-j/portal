import 'dart:io';

import 'package:test/test.dart';

final _materialIcon = RegExp(r'\b(?:Animated)?Icons\.\w+');

/// Owner-deferred baseline (fact_store #379): "real design-lint visual changes"
/// are postponed until after the functional release. Exact frozen violations
/// only; any NEW Material icon not listed here still fails the guard.
const _deferred = <String>{
  'lib/views/access.dart:705 — Icons.check_box is a Material icon; draw it in AppGlyphs and show it with GlyphIcon.',
  'lib/views/profiles/add.dart:219 — Icons.content_paste is a Material icon; draw it in AppGlyphs and show it with GlyphIcon.',
  'lib/views/proxies/list.dart:925 — Icons.power_settings_new is a Material icon; draw it in AppGlyphs and show it with GlyphIcon.',
  'lib/views/tutorial/portal_tutorial.dart:1501 — Icons.close is a Material icon; draw it in AppGlyphs and show it with GlyphIcon.',
};

void main() {
  test('lib draws its icons from AppGlyphs, not Material icons', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File ||
          !entity.path.endsWith('.dart') ||
          entity.path.contains('/generated/')) {
        continue;
      }
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final match = _materialIcon.firstMatch(lines[i]);
        if (match != null) {
          offenders.add(
            '${entity.path}:${i + 1} — ${match[0]} is a Material icon; '
            'draw it in AppGlyphs and show it with GlyphIcon.',
          );
        }
      }
    }

    final remaining = offenders
        .where((offender) => !_deferred.contains(offender))
        .toList();
    expect(remaining, isEmpty, reason: remaining.join('\n'));
  });
}
