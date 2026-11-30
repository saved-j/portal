import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/core/profile_rollback_rotation.dart';

Uint8List bytes(String value) => Uint8List.fromList(utf8.encode(value));

// A real profile file is named `<id>.yaml`; the snapshot manifest must be
// sealed with that same base name, otherwise the rotation reader rejects it.
// This probe reproduces the owner-boundary with real naming and real process
// exits at the two refresh boundaries the rotation intent must survive:
//   superseded — rotation published but the generation was never written
//   published  — rotation published and the live generation moved on
Future<void> writeSnapshot(String directory, String owner, String main) async {
  await Directory(directory).create();
  await File('$directory/main').writeAsString(main, flush: true);
  await File('$directory/meta.json').writeAsString('meta-$main', flush: true);
  await sealRollbackSnapshot(directory, owner);
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty) {
    final mode = args[0];
    final root = args[1];
    final path = '$root/owner.yaml';
    if (mode == 'recover') {
      await recoverRollbackRotations(root);
      return;
    }
    final stage = '$path.rollback.staging.synthetic';
    await writeSnapshot(stage, 'owner.yaml', 'B');
    await publishRollbackRotation(
      path,
      stage,
      before: rollbackFileIdentity((
        main: bytes('B'),
        xray: null,
        endpoints: null,
      )),
      after: rollbackFileIdentity((
        main: bytes('C'),
        xray: null,
        endpoints: null,
      )),
    );
    if (mode == 'superseded') exit(80); // generation never published
    await File(path).writeAsString('C', flush: true); // generation published
    exit(81);
  }
  final scratch = Directory(
    Platform.environment['SCRATCH_DIR'] ?? '.dart_tool/test_scratch',
  );
  await scratch.create(recursive: true);
  var failures = 0;
  for (final mode in ['superseded', 'published']) {
    final root = await scratch.createTemp('rollback_v79_$mode');
    final path = '${root.path}/owner.yaml';
    try {
      await File(path).writeAsString('B', flush: true);
      await writeSnapshot('$path.rollback', 'owner.yaml', 'A');
      final expectedExit = mode == 'superseded' ? 80 : 81;
      final child = await Process.run(Platform.resolvedExecutable, [
        Platform.script.toFilePath(),
        mode,
        root.path,
      ]);
      if (child.exitCode != expectedExit) {
        throw StateError('child $mode: ${child.exitCode} ${child.stderr}');
      }
      for (var i = 0; i < 2; i++) {
        final recovery = await Process.run(Platform.resolvedExecutable, [
          Platform.script.toFilePath(),
          'recover',
          root.path,
        ]);
        if (recovery.exitCode != 0) {
          throw StateError('recovery $mode: ${recovery.stderr}');
        }
      }
      final snapshot = '$path.rollback';
      final expectedSnapshot = mode == 'superseded' ? 'A' : 'B';
      final expectedLive = mode == 'superseded' ? 'B' : 'C';
      if (!await validateRollbackSnapshot(snapshot, 'owner.yaml') ||
          await File('$snapshot/main').readAsString() != expectedSnapshot ||
          await File('$snapshot/meta.json').readAsString() !=
              'meta-$expectedSnapshot' ||
          await File(path).readAsString() != expectedLive) {
        stdout.writeln('FAIL $mode');
        failures++;
      }
    } finally {
      final retained = '${root.path}.retained';
      await root.rename(retained);
      if (await root.exists() || !await Directory(retained).exists()) {
        stderr.writeln('quarantine verification failed');
        failures++;
      }
    }
  }
  stdout.writeln(
    'rollback v79 boundary probe failures=$failures; superseded and '
    'published recoveries in fresh processes; fixtures quarantined',
  );
  if (failures != 0) exitCode = 1;
}
