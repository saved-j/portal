import 'dart:io';

import 'package:test/test.dart';

final _circularApi = RegExp(
  r'\b(?:RoundedRectangleBorder|ContinuousRectangleBorder|StadiumBorder'
  r'|ClipRRect|drawRRect|drawDRRect|addRRect|clipRRect)\b|\bRRect\.',
);

final _radiusCall = RegExp(r'\b(BoxDecoration|InkWell|InkResponse)\(');

/// Owner-deferred baseline (fact_store #379): "real design-lint visual changes"
/// are postponed until after the functional release. Exact frozen violations
/// only; any NEW circular corner not listed here still fails the guard.
const _deferred = <String>{
  'lib/views/about.dart:254 — ClipRRect draws circular corners; use the superellipse API or AppShape.',
  'lib/views/access.dart:619 — BoxDecoration with borderRadius rounds with circular arcs; use a ShapeDecoration or customBorder with an AppShape.',
  'lib/views/access.dart:696 — InkWell with borderRadius rounds with circular arcs; use a ShapeDecoration or customBorder with an AppShape.',
  'lib/views/dashboard/portal_controls.dart:3777 — BoxDecoration with borderRadius rounds with circular arcs; use a ShapeDecoration or customBorder with an AppShape.',
  'lib/views/dashboard/portal_controls.dart:4135 — RoundedRectangleBorder draws circular corners; use the superellipse API or AppShape.',
  'lib/views/profiles/subscription_lights.dart:345 — BoxDecoration with borderRadius rounds with circular arcs; use a ShapeDecoration or customBorder with an AppShape.',
  'lib/views/profiles/subscription_lights.dart:354 — InkWell with borderRadius rounds with circular arcs; use a ShapeDecoration or customBorder with an AppShape.',
  'lib/views/tutorial/portal_tutorial.dart:1552 — BoxDecoration with borderRadius rounds with circular arcs; use a ShapeDecoration or customBorder with an AppShape.',
  'lib/views/tutorial/portal_tutorial.dart:1597 — ClipRRect draws circular corners; use the superellipse API or AppShape.',
  'lib/views/tutorial/portal_tutorial.dart:1819 — addRRect draws circular corners; use the superellipse API or AppShape.',
  'lib/views/tutorial/portal_tutorial.dart:1824 — drawRRect draws circular corners; use the superellipse API or AppShape.',
  'lib/views/tutorial/portal_tutorial.dart:1825 — RRect. draws circular corners; use the superellipse API or AppShape.',
};

bool _hasTopLevelBorderRadius(String source, int open) {
  var depth = 0;
  for (var i = open; i < source.length; i++) {
    switch (source[i]) {
      case '(' || '[' || '{':
        depth++;
      case ')' || ']' || '}':
        depth--;
        if (depth == 0) {
          return false;
        }
      default:
        if (depth == 1 &&
            source.startsWith('borderRadius:', i) &&
            !RegExp(r'\w').hasMatch(source[i - 1])) {
          return true;
        }
    }
  }
  return false;
}

int _lineOf(String source, int offset) =>
    '\n'.allMatches(source.substring(0, offset)).length + 1;

void main() {
  test('lib rounds corners with superellipses, not circular arcs', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File ||
          !entity.path.endsWith('.dart') ||
          entity.path.contains('/generated/')) {
        continue;
      }
      final source = entity.readAsStringSync();
      final reported = <int>{};
      for (final match in _circularApi.allMatches(source)) {
        if (!reported.add(_lineOf(source, match.start))) {
          continue;
        }
        offenders.add(
          '${entity.path}:${_lineOf(source, match.start)} — ${match[0]} '
          'draws circular corners; use the superellipse API or AppShape.',
        );
      }
      for (final match in _radiusCall.allMatches(source)) {
        if (_hasTopLevelBorderRadius(source, match.end - 1)) {
          offenders.add(
            '${entity.path}:${_lineOf(source, match.start)} — ${match[1]} '
            'with borderRadius rounds with circular arcs; use a '
            'ShapeDecoration or customBorder with an AppShape.',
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
