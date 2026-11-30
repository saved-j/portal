import 'dart:io';

import 'package:test/test.dart';

/// Guards the test suite's own fixture hygiene.
///
/// Two rules, both enforceable by scanning source (no test execution needed):
///
/// 1. No test writes fixtures into the shared system temp dir. Every fixture
///    must come from `scratchTempDir()`, which lands under `.dart_tool/test_scratch`
///    so it is isolated from other suites and from the real machine.
/// 2. No test permanently deletes files or directories. Teardown and any
///    deliberate fixture removal must move them aside with `trashDir()`
///    (directories) or `moveToTrash()` (files); a failed trash always leaves
///    the path in place, so a fixture is never lost.
///
/// The only `.delete`/`.deleteSync` calls that may remain are non-filesystem:
/// the code-editor controller's undo/redo, and drift's table delete on an
/// in-memory database. Literal assertion strings that check production code
/// *never* deletes necessarily name the forbidden calls and are also allowed.
void main() {
  final files = <File>[
    for (final entity in Directory('test').listSync(recursive: true))
      if (entity is File &&
          entity.path.endsWith('.dart') &&
          entity.path != 'test/lint/trash_safe_test.dart')
        entity,
  ];

  test('no test writes fixtures into the shared system temp dir', () {
    final hits = <String>[];
    for (final file in files) {
      for (final line in _numbered(file)) {
        if (line.text.contains('systemTemp')) {
          hits.add('${file.path}:${line.number}: ${line.text.trim()}');
        }
      }
    }
    expect(
      hits,
      isEmpty,
      reason: 'fixtures must come from scratchTempDir(), never '
          'Directory.systemTemp:\n${hits.join('\n')}',
    );
  });

  test('scratch temp helper imports resolve from each test file', () {
    final hits = <String>[];
    final helperImport = RegExp("^import '([^']*helpers/scratch_temp[.]dart)';");
    for (final file in files) {
      for (final line in _numbered(file)) {
        final relative = helperImport.firstMatch(line.text)?.group(1);
        if (relative == null) continue;
        if (!File('${file.parent.path}/$relative').existsSync()) {
          hits.add('${file.path}:${line.number}: $relative');
        }
      }
    }
    expect(hits, isEmpty, reason: 'Broken relative helper imports:\n${hits.join('\n')}');
  });

  test('no test permanently deletes files or directories', () {
    final hits = <String>[];
    for (final file in files) {
      for (final line in _numbered(file)) {
        final text = line.text;
        if (_allowedNonFilesystemDelete(text)) continue;
        if (text.contains('.deleteSync(') || text.contains('.delete(')) {
          hits.add('${file.path}:${line.number}: ${text.trim()}');
        }
      }
    }
    expect(
      hits,
      isEmpty,
      reason: 'teardown must use trashDir()/moveToTrash(), never a permanent '
          'delete:\n${hits.join('\n')}',
    );
  });
}

/// Non-filesystem `.delete` calls that are legitimate in test code:
/// - a literal assertion string asserting production code never deletes;
/// - the code-editor controller's undo/redo (`controller.delete()`);
/// - drift's row/table delete on an in-memory database (`testDatabase.delete(`).
bool _allowedNonFilesystemDelete(String line) {
  if (line.contains('isNot(contains(')) return true;
  if (line.contains('controller.delete()')) return true;
  if (line.contains('testDatabase.delete(')) return true;
  return false;
}

Iterable<({int number, String text})> _numbered(File file) sync* {
  final lines = file.readAsStringSync().split('\n');
  for (var i = 0; i < lines.length; i++) {
    yield (number: i + 1, text: lines[i]);
  }
}
