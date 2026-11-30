import 'dart:io';
import 'dart:convert';
import 'package:fl_clash/core/profile_generation.dart';

Future<void> main(List<String> args) async {
  if (args.isNotEmpty) {
    final dir = args[1];
    if (args[0] == 'recover') {
      await recoverProfileGenerations(
        dir,
        afterRecoveryRename: (count) async {
          if (args.length > 2 && count == int.parse(args[2])) exit(74);
        },
      );
      return;
    }
    final stop = int.parse(args[2]);
    await publishProfileGeneration(
      [
        for (final name in ['main', 'main.xray.txt', 'main.endpoints.json'])
          (live: '$dir/$name', staged: '$dir/$name.staged'),
      ],
      quarantine: (_) async => false,
      afterInstall: (count) async {
        if (count == stop) exit(73); // No catch/finally is executed.
      },
    );
    if (stop >= 0) throw StateError('crash hook missed');
    return;
  }
  final root = await Directory(
    '.dart_tool/test_scratch',
  ).create(recursive: true);
  var passed = 0;
  for (final absent in [false, true]) {
    for (var stop = 0; stop <= 3; stop++) {
      final dir = await root.createTemp('crash_v4_');
      for (final name in ['main', 'main.xray.txt', 'main.endpoints.json']) {
        if (!absent || name == 'main') {
          await File(
            '${dir.path}/$name',
          ).writeAsString('old $name', flush: true);
        }
        await File(
          '${dir.path}/$name.staged',
        ).writeAsString('new $name', flush: true);
      }
      Future<ProcessResult> run(List<String> args) => Process.run(
        Platform.resolvedExecutable,
        [Platform.script.toFilePath(), ...args],
      );
      final crash = await run(['publish', dir.path, '$stop']);
      if (crash.exitCode != 73) throw StateError('child: ${crash.stderr}');
      for (var retry = 0; retry < 2; retry++) {
        final recovery = await run(['recover', dir.path]);
        if (recovery.exitCode != 0) throw StateError('${recovery.stderr}');
        for (final name in ['main', 'main.xray.txt', 'main.endpoints.json']) {
          final file = File('${dir.path}/$name');
          if (absent && name != 'main') {
            if (await file.exists()) {
              throw StateError('absent member restored incorrectly');
            }
          } else if (await file.readAsString() != 'old $name') {
            throw StateError('mixed generation');
          }
        }
      }
      passed++;
    }
  }

  Future<ProcessResult> run(List<String> args) => Process.run(
    Platform.resolvedExecutable,
    [Platform.script.toFilePath(), ...args],
  );
  Future<Directory> fixture() async {
    final dir = await root.createTemp('recovery_v4_');
    for (final name in ['main', 'main.xray.txt', 'main.endpoints.json']) {
      await File('${dir.path}/$name').writeAsString('old $name', flush: true);
      await File(
        '${dir.path}/$name.staged',
      ).writeAsString('new $name', flush: true);
    }
    return dir;
  }

  for (var stop = 1; stop <= 6; stop++) {
    final dir = await fixture();
    if ((await run(['publish', dir.path, '3'])).exitCode != 73) {
      throw StateError('publish');
    }
    if ((await run(['recover', dir.path, '$stop'])).exitCode != 74) {
      throw StateError('recovery hook');
    }
    if ((await run(['recover', dir.path])).exitCode != 0) {
      throw StateError('retry');
    }
    for (final name in ['main', 'main.xray.txt', 'main.endpoints.json']) {
      if (await File('${dir.path}/$name').readAsString() != 'old $name') {
        throw StateError('recovery mixture');
      }
    }
    passed++;
  }
  for (final corruption in [
    'traversal',
    'unrelated',
    'truncated',
    'missingBackup',
    'corruptBackup',
  ]) {
    final dir = await fixture();
    if ((await run(['publish', dir.path, '0'])).exitCode != 73) {
      throw StateError('publish');
    }
    // A second publisher must not overwrite the pending transaction.
    if ((await run(['publish', dir.path, '-1'])).exitCode == 0) {
      throw StateError('pending accepted');
    }
    final manifest = File('${dir.path}/main.generation.pending/manifest.json');
    final json = jsonDecode(await manifest.readAsString()) as Map;
    if (corruption == 'truncated') {
      await manifest.writeAsString('{', flush: true);
    } else if (corruption == 'corruptBackup') {
      await File(
        '${dir.path}/main.generation.pending/old.2',
      ).writeAsString('corrupt', flush: true);
    } else if (corruption == 'missingBackup') {
      await File(
        '${dir.path}/main.generation.pending/old.2',
      ).rename('${dir.path}/retainedBackup');
    } else {
      (json['members'] as List)[2]['live'] = corruption == 'traversal'
          ? '../outside'
          : 'unrelated';
      await manifest.writeAsString(jsonEncode(json), flush: true);
    }
    if ((await run(['recover', dir.path])).exitCode == 0) {
      throw StateError('corrupt accepted');
    }
    for (final name in ['main', 'main.xray.txt', 'main.endpoints.json']) {
      if (await File('${dir.path}/$name').readAsString() != 'old $name') {
        throw StateError('corrupt mutated live');
      }
    }
    passed++;
  }
  final complete = await fixture();
  if ((await run(['publish', complete.path, '-1'])).exitCode != 0 ||
      (await run(['recover', complete.path])).exitCode != 0) {
    throw StateError('commit');
  }
  for (final name in ['main', 'main.xray.txt', 'main.endpoints.json']) {
    if (await File('${complete.path}/$name').readAsString() != 'new $name') {
      throw StateError('lost commit');
    }
  }
  passed++;
  final partial = await fixture();
  await publishProfileGeneration([
    (live: '${partial.path}/main', staged: '${partial.path}/main.staged'),
  ], quarantine: (_) async => false);
  await recoverProfileGenerations(partial.path);
  if (await File('${partial.path}/main').readAsString() != 'new main' ||
      await File('${partial.path}/main.xray.txt').readAsString() !=
          'old main.xray.txt' ||
      await File('${partial.path}/main.endpoints.json').readAsString() !=
          'old main.endpoints.json') {
    throw StateError('omitted siblings');
  }
  passed++;
  stdout.writeln(
    'PASS $passed/21 crash, recovery, validation, commit and omission cases; scratch retained',
  );
}
