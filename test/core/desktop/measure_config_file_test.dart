import 'dart:io';

import 'package:fl_clash/core/desktop/measure_config_file.dart';
import 'package:test/test.dart';

void main() {
  test('trashes the directory after successful measurement', () async {
    final events = <String>[];
    final result = await withTemporaryMeasureConfig(
      'secret',
      (path) async {
        events.add('run');
        return 'rows';
      },
      createDirectory: () async => Directory('/unused-measure-config'),
      writeConfig: (path, contents) async {
        expect(contents, 'secret');
        events.add('write');
      },
      trashDirectory: (path) async {
        events.add('trash');
      },
    );
    expect(result, 'rows');
    expect(events, ['write', 'run', 'trash']);
  });

  test('trashes the directory after a config write failure', () async {
    var trashed = false;
    await expectLater(
      withTemporaryMeasureConfig(
        'secret',
        (_) async => 'never',
        createDirectory: () async => Directory('/unused-measure-config'),
        writeConfig: (_, contents) async => throw StateError('write failed'),
        trashDirectory: (_) async {
          trashed = true;
        },
      ),
      throwsStateError,
    );
    expect(trashed, isTrue);
  });

  test('trashes the directory after measurement failure', () async {
    var trashed = false;
    await expectLater(
      withTemporaryMeasureConfig(
        'secret',
        (_) async => throw StateError('run failed'),
        createDirectory: () async => Directory('/unused-measure-config'),
        writeConfig: (_, contents) async {},
        trashDirectory: (_) async {
          trashed = true;
        },
      ),
      throwsStateError,
    );
    expect(trashed, isTrue);
  });

  test('reports a failed Trash move even after successful work', () async {
    await expectLater(
      withTemporaryMeasureConfig(
        'secret',
        (_) async => 'rows',
        createDirectory: () async => Directory('/unused-measure-config'),
        writeConfig: (_, contents) async {},
        trashDirectory: (_) async => throw StateError('private path'),
      ),
      throwsA(isA<MeasureCleanupException>()),
    );
  });

  test(
    'OS commands request Trash or Recycle Bin without shell interpolation',
    () async {
      final calls = <(String, List<String>, Map<String, String>?)>[];
      Future<ProcessResult> fake(
        String command,
        List<String> args, {
        Map<String, String>? environment,
      }) async {
        calls.add((command, args, environment));
        return ProcessResult(0, 0, '', '');
      }

      const path = '/unused-measure-config';
      await trashMeasureDirectory(path, run: fake, platform: 'macos');
      expect(calls.single.$1, '/usr/bin/trash');
      expect(calls.single.$2, [path]);
      calls.clear();
      await trashMeasureDirectory(path, run: fake, platform: 'windows');
      expect(calls.single.$1, 'powershell.exe');
      expect(calls.single.$2.join(' '), contains('SendToRecycleBin'));
      expect(calls.single.$3, {'PORTAL_MEASURE_TRASH_PATH': path});
    },
  );

  test('a failed OS move is reported', () async {
    await expectLater(
      trashMeasureDirectory(
        '/unused-measure-config',
        platform: 'macos',
        run: (_, args, {environment}) async =>
            ProcessResult(0, 1, '', 'private error'),
      ),
      throwsA(isA<MeasureCleanupException>()),
    );
  });

  test(
    'an OS command that leaves the directory in place is a failure',
    () async {
      await expectLater(
        trashMeasureDirectory(
          Directory.current.path,
          platform: 'macos',
          run: (_, args, {environment}) async => ProcessResult(0, 0, '', ''),
        ),
        throwsA(isA<MeasureCleanupException>()),
      );
    },
  );

  test('measurement config code has no permanent unlink operation', () {
    final source =
        File('lib/core/desktop/xray_child.dart').readAsStringSync() +
        File('lib/core/desktop/measure_config_file.dart').readAsStringSync();
    expect(source, isNot(contains('.delete(')));
    expect(source, isNot(contains('.deleteSync(')));
    expect(source, isNot(contains('DeleteFile')));
    expect(source, isNot(contains('recursive: true')));
  });
}
