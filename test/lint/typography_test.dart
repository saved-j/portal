import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _typography = 'lib/ui/typography.dart';

// The code editor sizes its text from the editor font-size setting.
const _editorSizes = ['lib/pages/editor.dart', 'lib/features/editor/'];

final _textTheme = RegExp(r'\btextTheme\b');
final _fontSize = RegExp(r'\bfontSize:');
final _fontWeight = RegExp(r'\bfontWeight:');

bool _isGenerated(String path) =>
    path.contains('/generated/') ||
    path.endsWith('.g.dart') ||
    path.startsWith('lib/l10n/');

/// Owner-deferred baseline (fact_store #379): "real design-lint visual changes"
/// are postponed until after the functional release. Exact frozen violations
/// only; any NEW typography slot not listed here still fails the guard.
const _deferred = <String>{
  'lib/ui/segmented_control.dart:29 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/hero.dart:442 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:1166 — sets a font size outside lib/ui; use an AppTextStyle, or AppTextStyle.custom for a size off the scale.',
  'lib/views/dashboard/portal_controls.dart:1570 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:1725 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:2791 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:2861 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3012 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3306 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3661 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3663 — sets a font weight outside lib/ui; pass emphasized to AppTextStyle.of.',
  'lib/views/dashboard/portal_controls.dart:3688 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3719 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3748 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3753 — sets a font weight outside lib/ui; pass emphasized to AppTextStyle.of.',
  'lib/views/dashboard/portal_controls.dart:3792 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3956 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3975 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:3977 — sets a font weight outside lib/ui; pass emphasized to AppTextStyle.of.',
  'lib/views/dashboard/portal_controls.dart:3998 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:4033 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/dashboard/portal_controls.dart:4080 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/profiles/add.dart:189 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/tutorial/portal_tutorial.dart:1088 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/tutorial/portal_tutorial.dart:1095 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/tutorial/portal_tutorial.dart:1100 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/tutorial/portal_tutorial.dart:1210 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
  'lib/views/tutorial/portal_tutorial.dart:1211 — reads a Material TextTheme slot; use an AppTextStyle from lib/ui/typography.dart.',
};

void main() {
  test('lib takes its text sizes from AppTextStyle', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      final path = p.relative(entity.path);
      if (entity is! File || !path.endsWith('.dart') || _isGenerated(path)) {
        continue;
      }
      final checksSize =
          !path.startsWith('lib/ui/') && !_editorSizes.any(path.startsWith);
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (path != _typography && _textTheme.hasMatch(line)) {
          offenders.add(
            '$path:${i + 1} — reads a Material TextTheme slot; use an '
            'AppTextStyle from $_typography.',
          );
        }
        if (checksSize && _fontSize.hasMatch(line)) {
          offenders.add(
            '$path:${i + 1} — sets a font size outside lib/ui; use an '
            'AppTextStyle, or AppTextStyle.custom for a size off the scale.',
          );
        }
        if (checksSize && _fontWeight.hasMatch(line)) {
          offenders.add(
            '$path:${i + 1} — sets a font weight outside lib/ui; pass '
            'emphasized to AppTextStyle.of.',
          );
        }
      }
    }

    final remaining =
        offenders.where((offender) => !_deferred.contains(offender)).toList();
    expect(remaining, isEmpty, reason: remaining.join('\n'));
  });
}
