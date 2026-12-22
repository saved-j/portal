import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final _plainController = RegExp(r'\bScrollController\(');

final _primaryOptOut = RegExp(r'\bprimary:\s*false\b');

const _allowed = {
  'lib/ui/inherited.dart',
  // A drag on the editor's completion overlay must never move a sheet.
  'lib/features/editor/completion_popup.dart',
  // Nor a drag on a popup menu, which stands over the sheet it opened from.
  'lib/ui/popup.dart',
  // Nor a drag along the proxies group chips, which run across the sheet.
  'lib/views/proxies/group_tabs.dart',
};

/// Owner-deferred baseline (fact_store #379): "real design-lint visual changes"
/// are postponed until after the functional release. Exact frozen violations
/// only; any NEW plain ScrollController not listed here still fails the guard.
const _deferred = <String>{
  'lib/views/dashboard/hero.dart:482 — a plain ScrollController never hands a drag to the bottom sheet around it; use sheetScrollController(context).',
  'lib/views/dashboard/portal_controls.dart:3133 — a plain ScrollController never hands a drag to the bottom sheet around it; use sheetScrollController(context).',
};

int _lineOf(String source, int offset) =>
    '\n'.allMatches(source.substring(0, offset)).length + 1;

void main() {
  test('scroll views in lib let a bottom sheet take their drags', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File ||
          !entity.path.endsWith('.dart') ||
          entity.path.contains('/generated/')) {
        continue;
      }
      final path = p.relative(entity.path);
      if (_allowed.contains(path)) {
        continue;
      }
      final source = entity.readAsStringSync();
      for (final match in _plainController.allMatches(source)) {
        offenders.add(
          '$path:${_lineOf(source, match.start)} — a plain ScrollController '
          'never hands a drag to the bottom sheet around it; use '
          'sheetScrollController(context).',
        );
      }
      for (final match in _primaryOptOut.allMatches(source)) {
        offenders.add(
          '$path:${_lineOf(source, match.start)} — primary: false scrolls '
          'with a controller of its own, which never hands a drag to the '
          'bottom sheet around it; pass sheetScrollController(context).',
        );
      }
    }

    final remaining = offenders
        .where((offender) => !_deferred.contains(offender))
        .toList();
    expect(remaining, isEmpty, reason: remaining.join('\n'));
  });
}
