import 'dart:io';

import 'package:test/test.dart';

final _pxLength = RegExp(r'\b\d+(?:\.\d+)?\s?px\b', caseSensitive: false);

/// A trailing `//` comment (the file never contains `//` inside a length
/// literal); block comments are left alone because no offender lives in one.
final _lineComment = RegExp(r'//.*$');

void main() {
  test('lib and test give Flutter lengths in dp, not px', () {
    final offenders = <String>[];

    for (final root in ['lib', 'test']) {
      for (final entity in Directory(root).listSync(recursive: true)) {
        if (entity is! File ||
            !entity.path.endsWith('.dart') ||
            entity.path.endsWith('.g.dart') ||
            entity.path.contains('/generated/')) {
          continue;
        }
        final lines = entity.readAsLinesSync();
        for (var index = 0; index < lines.length; index++) {
          // Prose is not a Flutter length: a comment that explains a physical
          // pixel constant ("64px covers it at 4x") must not fail the gate.
          final code = lines[index].replaceFirst(_lineComment, '');
          final match = _pxLength.firstMatch(code);
          if (match != null) {
            offenders.add(
              '${entity.path}:${index + 1} — "${match[0]}"; write Flutter '
              'lengths in dp and spell out a physical pixel.',
            );
          }
        }
      }
    }

    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
