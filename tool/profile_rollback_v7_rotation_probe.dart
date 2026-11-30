import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/core/profile_rollback_rotation.dart';

Uint8List bytes(String value) => Uint8List.fromList(utf8.encode(value));

Future<void> writeSnapshot(
  String directory,
  String owner,
  String main, {
  bool full = true,
}) async {
  await Directory(directory).create();
  await File('$directory/main').writeAsString(main, flush: true);
  await File('$directory/meta.json').writeAsString('meta-$main', flush: true);
  if (full) {
    await File('$directory/xray').writeAsString('xray-$main', flush: true);
    await File(
      '$directory/endpoints.json',
    ).writeAsString('endpoints-$main', flush: true);
  }
  await sealRollbackSnapshot(directory, owner);
}

Future<void> main(List<String> args) async {
  if (args.isNotEmpty) {
    final mode = args[0];
    final root = args[1];
    final full = args[2] == 'full';
    final path = '$root/owner';
    if (mode == 'recover') {
      await recoverRollbackRotations(root);
      return;
    }
    final stage = '$path.rollback.staging.synthetic';
    await writeSnapshot(stage, 'owner', 'B', full: full);
    if (mode == 'stage') exit(71);
    await publishRollbackRotation(
      path,
      stage,
      before: rollbackFileIdentity((
        main: bytes('B'),
        xray: full ? bytes('live-xray-B') : null,
        endpoints: full ? bytes('live-endpoints-B') : null,
      )),
      after: rollbackFileIdentity((
        main: bytes('C'),
        xray: full ? bytes('live-xray-C') : null,
        endpoints: full ? bytes('live-endpoints-C') : null,
      )),
      afterBoundary: (boundary) async {
        if (mode == 'intent' && boundary == 0) exit(72);
        if (mode == 'displace' && boundary == 1) exit(73);
        if (mode == 'publish' && boundary == 2) exit(74);
      },
    );
    await File(path).writeAsString('C', flush: true);
    if (full) {
      await File('$path.xray.txt').writeAsString('live-xray-C', flush: true);
      await File(
        '$path.endpoints.json',
      ).writeAsString('live-endpoints-C', flush: true);
    }
    exit(75);
  }
  final scratch = Directory(
    Platform.environment['SCRATCH_DIR'] ?? '.dart_tool/test_scratch',
  );
  await scratch.create(recursive: true);
  var failures = 0;
  for (final full in [true, false]) {
    for (final boundary in ['stage', 'intent', 'displace', 'publish', 'live']) {
      final root = await scratch.createTemp('rollback_v7_$boundary');
      final path = '${root.path}/owner';
      try {
        await File(path).writeAsString('B', flush: true);
        if (full) {
          await File(
            '$path.xray.txt',
          ).writeAsString('live-xray-B', flush: true);
          await File(
            '$path.endpoints.json',
          ).writeAsString('live-endpoints-B', flush: true);
        }
        await writeSnapshot('$path.rollback', 'owner', 'A', full: full);
        final child = await Process.run(Platform.resolvedExecutable, [
          Platform.script.toFilePath(),
          boundary,
          root.path,
          full ? 'full' : 'absent',
        ]);
        final expectedExit = {
          'stage': 71,
          'intent': 72,
          'displace': 73,
          'publish': 74,
          'live': 75,
        }[boundary];
        if (child.exitCode != expectedExit) {
          throw StateError(
            'child $boundary: ${child.exitCode} ${child.stderr}',
          );
        }
        for (var i = 0; i < 2; i++) {
          final recovery = await Process.run(Platform.resolvedExecutable, [
            Platform.script.toFilePath(),
            'recover',
            root.path,
            full ? 'full' : 'absent',
          ]);
          if (recovery.exitCode != 0) {
            throw StateError('recovery $boundary: ${recovery.stderr}');
          }
        }
        final expected = boundary == 'live' ? 'B' : 'A';
        final snapshot = '$path.rollback';
        if (!await validateRollbackSnapshot(snapshot, 'owner') ||
            await File('$snapshot/main').readAsString() != expected ||
            await File('$snapshot/meta.json').readAsString() !=
                'meta-$expected' ||
            (await File('$snapshot/xray').exists()) != full ||
            (await File('$snapshot/endpoints.json').exists()) != full ||
            (full &&
                (await File('$snapshot/xray').readAsString() !=
                        'xray-$expected' ||
                    await File('$snapshot/endpoints.json').readAsString() !=
                        'endpoints-$expected')) ||
            await File(path).readAsString() !=
                (boundary == 'live' ? 'C' : 'B')) {
          stdout.writeln('FAIL $boundary ${full ? 'full' : 'absent'}');
          failures++;
        }
        if (boundary == 'live') {
          final manifest = File('$snapshot/manifest.json');
          final original = await manifest.readAsString();
          final altered = original.replaceFirst(
            '"owner":"owner"',
            '"owner":"other"',
          );
          await manifest.writeAsString(altered, flush: true);
          try {
            await validateRollbackSnapshot(snapshot, 'owner');
            failures++;
          } on StateError {
            // Wrong owner fails closed.
          }
          await manifest.writeAsString(original, flush: true);
          await File('$snapshot/main').writeAsString('tampered', flush: true);
          try {
            await validateRollbackSnapshot(snapshot, 'owner');
            failures++;
          } on StateError {
            // Digest mismatch fails closed.
          }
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
  }
  stdout.writeln(
    'rotation probe failures=$failures; 10 crash cases, '
    'two fresh recoveries each; fixtures quarantined',
  );
  if (failures != 0) exitCode = 1;
}
