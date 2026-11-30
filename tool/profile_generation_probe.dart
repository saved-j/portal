import 'dart:io';

import 'package:fl_clash/core/profile_generation.dart';

Future<void> main() async {
  final root = await Directory(
    '.dart_tool/test_scratch',
  ).create(recursive: true);
  final dir = await root.createTemp('generation_probe_');
  var passed = 0;
  Future<bool> quarantine(String path) async {
    if (!await File(path).exists()) return true;
    final target =
        '${dir.path}/retained_${DateTime.now().microsecondsSinceEpoch}_$passed';
    await File(path).rename(target);
    return true;
  }

  try {
    for (final failAfter in [1, 2]) {
      final members = <ProfileGenerationMember>[];
      for (final name in [
        'main_$failAfter',
        'main_$failAfter.xray.txt',
        'main_$failAfter.endpoints.json',
      ]) {
        final live = '${dir.path}/$name';
        final staged = '$live.staged';
        await File(live).writeAsString('old $name');
        await File(staged).writeAsString('new $name');
        members.add((live: live, staged: staged));
      }
      try {
        await publishProfileGeneration(
          members,
          quarantine: quarantine,
          afterInstall: (count) async {
            if (count == failAfter) throw StateError('injected');
          },
        );
        throw StateError('expected injected failure');
      } on StateError catch (error) {
        if (error.message != 'injected') rethrow;
      }
      for (final name in [
        'main_$failAfter',
        'main_$failAfter.xray.txt',
        'main_$failAfter.endpoints.json',
      ]) {
        final value = await File('${dir.path}/$name').readAsString();
        if (value != 'old $name') throw StateError('mixed generation');
      }
      passed++;
    }
    final main = '${dir.path}/absent_main';
    final xray = '${dir.path}/absent_main.xray.txt';
    final endpoints = '${dir.path}/absent_main.endpoints.json';
    await File(main).writeAsString('old');
    for (final path in [main, xray, endpoints]) {
      await File('$path.staged').writeAsString('new');
    }
    try {
      await publishProfileGeneration(
        [
          (live: main, staged: '$main.staged'),
          (live: xray, staged: '$xray.staged'),
          (live: endpoints, staged: '$endpoints.staged'),
        ],
        quarantine: quarantine,
        afterInstall: (count) async {
          if (count == 2) throw StateError('injected');
        },
      );
      throw StateError('expected injected failure');
    } on StateError catch (error) {
      if (error.message != 'injected') rethrow;
    }
    if (await File(main).readAsString() != 'old' ||
        await File(xray).exists() ||
        await File(endpoints).exists()) {
      throw StateError('absent siblings not recovered');
    }
    passed++;
    stdout.writeln('PASS $passed/3 generation recovery probes');
  } finally {
    final result = await Process.run('/usr/bin/trash', [dir.path]);
    if (result.exitCode != 0) {
      // Some sandboxes deny the macOS Trash service. Keep a reversible
      // quarantine inside the test root instead of deleting probe data.
      await dir.rename(
        '${root.path}/retained_${DateTime.now().microsecondsSinceEpoch}',
      );
    }
  }
}
