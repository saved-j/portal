import 'dart:io';

import 'package:test/test.dart';

final _circularProgress = RegExp(r'\bCircularProgressIndicator\b');

/// Owner-deferred baseline (fact_store #379): "real design-lint visual changes"
/// are postponed until after the functional release. These exact frozen
/// violations stay; the guard below still rejects any NEW offender (path, line
/// and message must all match) so the rule keeps protecting new code.
const _deferred = <String>{
  'lib/views/dashboard/portal_controls.dart:1579 — use CommonCircleLoading, sized as the glyph it stands in for.',
  'lib/views/dashboard/portal_controls.dart:3972 — use CommonCircleLoading, sized as the glyph it stands in for.',
};

void main() {
  test('lib shows circular loading with CommonCircleLoading', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File ||
          !entity.path.endsWith('.dart') ||
          entity.path.contains('/generated/')) {
        continue;
      }
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (_circularProgress.hasMatch(lines[i])) {
          offenders.add(
            '${entity.path}:${i + 1} — use CommonCircleLoading, sized as the '
            'glyph it stands in for.',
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
