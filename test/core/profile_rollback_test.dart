import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_rotation.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// Runs a complete refresh at the snapshot layer: the version [prev] describes
/// is snapshotted, the live files are replaced by [nextMain], and the rotation
/// intent is resolved exactly as bootstrap would. Returns the profile path.
Future<String> _refresh(
  String path, {
  required Profile prev,
  required Uint8List nextMain,
}) async {
  await snapshotProfileRollback(
    prev,
    path,
    nextFiles: (main: nextMain, xray: null, endpoints: null),
  );
  await File(path).safeWriteAsBytes(nextMain);
  await recoverRollbackRotations(File(path).parent.path);
  return path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  setUpAll(() => tempDir = scratchTempDir('profile_snapshot_test'));
  tearDownAll(() => trashDir(tempDir));

  test('snapshot retains all accepted bytes and metadata', () async {
    final profile = Profile.normal(label: 'v1');
    final path = '${tempDir.path}/full.yaml';
    await File(path).safeWriteAsBytes(_bytes('proxies: [v1]'));
    await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray body'));
    await File('$path.endpoints.json').safeWriteAsString('{"n": 1}');
    await snapshotProfileRollback(
      profile,
      path,
      nextFiles: (
        main: _bytes('proxies: [v2]'),
        xray: _bytes('xray next'),
        endpoints: _bytes('{"n": 2}'),
      ),
    );
    await File(path).safeWriteAsBytes(_bytes('proxies: [v2]'));
    await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray next'));
    await File('$path.endpoints.json').safeWriteAsBytes(_bytes('{"n": 2}'));
    await recoverRollbackRotations(tempDir.path);
    final saved = await loadProfileRollback(path);
    expect(utf8.decode(saved!.mainFile), 'proxies: [v1]');
    expect(utf8.decode(saved.xraySibling!), 'xray body');
    expect(utf8.decode(saved.endpoints!), '{"n": 1}');
    expect(saved.meta.label, 'v1');
  });

  test('snapshot files and directory are owner only', () async {
    final path = '${tempDir.path}/permissions.yaml';
    await File(path).safeWriteAsBytes(_bytes('proxies: [v1]'));
    await snapshotProfileRollback(
      Profile.normal(label: 'v1'),
      path,
      nextFiles: (main: _bytes('proxies: [v2]'), xray: null, endpoints: null),
    );
    for (final name in ['', '/main', '/meta.json']) {
      final mode = FileStat.statSync('$path.rollback$name').mode;
      expect(mode & 0x3F, 0);
    }
  }, skip: Platform.isWindows);

  test('a snapshot records absent members and rejects a stale member', () async {
    final path = '${tempDir.path}/absent.yaml';
    final dir = Directory('$path.rollback');
    await dir.create();
    await File('${dir.path}/main').writeAsString('A');
    await File('${dir.path}/meta.json').writeAsString('{}');
    // No xray or endpoints members were staged: absence is authenticated.
    await sealRollbackSnapshot(dir.path, 'absent.yaml');
    expect(await validateRollbackSnapshot(dir.path, 'absent.yaml'), isTrue);
    // A stale sibling appearing afterwards must fail closed, not be ignored.
    await File('${dir.path}/xray').writeAsString('stale');
    await expectLater(
      validateRollbackSnapshot(dir.path, 'absent.yaml'),
      throwsStateError,
    );
  });

  test('a superseded refresh reverts to the prior snapshot', () async {
    final path = '${tempDir.path}/superseded.yaml';
    await File(path).writeAsBytes(_bytes('A'));
    await _refresh(path, prev: Profile.normal(label: 'A'), nextMain: _bytes('B'));
    // The refresh snapshots B, then fails its isCurrent check before the new
    // generation is published: live stays B, so the snapshot of B is not a
    // different generation and the prior snapshot A must be restored.
    await snapshotProfileRollback(
      Profile.normal(label: 'B'),
      path,
      nextFiles: (main: _bytes('C'), xray: null, endpoints: null),
    );
    await recoverRollbackRotations(tempDir.path);
    final saved = await loadProfileRollback(path);
    expect(utf8.decode(saved!.mainFile), 'A');
    expect(await File(path).readAsString(), 'B');
  });

  test('privacy verification failure retains the accepted snapshot', () async {
    final path = '${tempDir.path}/policy.yaml';
    await File(path).writeAsBytes(_bytes('proxies: [A]'));
    await _refresh(path, prev: Profile.normal(label: 'A'), nextMain: _bytes('proxies: [B]'));
    await expectLater(
      snapshotProfileRollback(
        Profile.normal(label: 'B'),
        path,
        nextFiles: (main: _bytes('proxies: [C]'), xray: null, endpoints: null),
        privatePathPolicy: (candidate, directory) async {
          if (candidate.endsWith('/main')) {
            throw FileSystemException('privacy failed', candidate);
          }
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(
      utf8.decode((await loadProfileRollback(path))!.mainFile),
      'proxies: [A]',
    );
  });

  test('failed snapshot retains the previous accepted version', () async {
    final path = '${tempDir.path}/failure.yaml';
    await File(path).writeAsBytes(_bytes('proxies: [A]'));
    await _refresh(path, prev: Profile.normal(label: 'A'), nextMain: _bytes('proxies: [B]'));
    await expectLater(
      snapshotProfileRollback(
        Profile.normal(label: 'B'),
        path,
        nextFiles: (main: _bytes('proxies: [C]'), xray: null, endpoints: null),
        privatePathPolicy: (candidate, directory) async {
          if (candidate.endsWith('/meta.json') ||
              candidate.endsWith('\\meta.json')) {
            throw FileSystemException('privacy failed', candidate);
          }
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    final saved = await loadProfileRollback(path);
    expect(utf8.decode(saved!.mainFile), 'proxies: [A]');
  });
}
