import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_rotation.dart';
import 'package:fl_clash/core/profile_rollback_working.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// A reversible sibling quarantine: never deletes, only renames. Used so tests
/// do not depend on a platform trash binary being present.
Future<bool> _quarantine(String path) async {
  final type = FileSystemEntity.typeSync(path);
  if (type == FileSystemEntityType.notFound) return true;
  final entity =
      type == FileSystemEntityType.directory ? Directory(path) : File(path);
  final quarantine = Directory('${entity.parent.path}/.trash');
  await quarantine.create(recursive: true);
  await entity.rename(
    '${quarantine.path}/${entity.uri.pathSegments.last}.'
    '${DateTime.now().microsecondsSinceEpoch}',
  );
  return true;
}

/// Publishes a snapshot of [prev] and moves the live files on to [next], then
/// resolves the rotation exactly as bootstrap would.
Future<String> _refresh(
  String path, {
  required Profile prev,
  required Uint8List nextMain,
  Uint8List? nextXray,
  Uint8List? nextEndpoints,
}) async {
  await snapshotProfileRollback(
    prev,
    path,
    nextFiles: (main: nextMain, xray: nextXray, endpoints: nextEndpoints),
  );
  await File(path).safeWriteAsBytes(nextMain);
  if (nextXray != null) await File('$path.xray.txt').safeWriteAsBytes(nextXray);
  if (nextEndpoints != null) {
    await File('$path.endpoints.json').safeWriteAsBytes(nextEndpoints);
  }
  await recoverRollbackRotations(File(path).parent.path);
  return path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  setUpAll(() => tempDir = scratchTempDir('profile_rollback_working_test'));
  tearDownAll(() => trashDir(tempDir));

  group('working verdict', () {
    test(
      'a changed variant cannot inherit a whole-generation success',
      () async {
        final path = '${tempDir.path}/variant-generation.yaml';
        final profile = Profile.normal(label: 'variant generation');
        await File(path).writeAsString('main');
        final variant = File('$path.simple.alpha.txt');
        await variant.writeAsString('variant A');
        final digest = (await captureLiveWorkingDigest(path))!;
        final at = DateTime(2026, 11, 11, 12, 30);
        await recordLiveWorking(
          path,
          profile,
          expectedDigest: digest,
          connectedAt: at,
        );
        expect(await readLiveWorking(path, profile), at);
        // Even an unchanged database revision must not certify different bytes.
        await variant.writeAsString('variant B');
        expect(await readLiveWorking(path, profile), isNull);
        await recordLiveWorking(path, profile, expectedDigest: digest);
        expect(await readLiveWorking(path, profile), isNull);
      },
    );

    test('records and reads a verdict tied to the snapshot and revision',
        () async {
      final path = '${tempDir.path}/working.yaml';
      final profile = Profile.normal(
        label: 'v1',
        url: 'https://sub.example.invalid/a',
      );
      await File(path).safeWriteAsBytes(_bytes('proxies: [v1]'));
      await _refresh(
        path,
        prev: profile,
        nextMain: _bytes('proxies: [v2]'),
      );
      final sha = await rollbackSnapshotSha(path);
      expect(sha, isNotNull);
      final at = DateTime(2026, 11, 11, 12, 30);
      await recordRollbackWorking(
        path,
        snapshotSha256: sha!,
        revisionKey: rollbackRevisionKey(profile),
        connectedAt: at,
      );
      final working = await readRollbackWorking(path);
      expect(working, isNotNull);
      expect(working!.snapshotSha256, sha);
      expect(working.revisionKey, rollbackRevisionKey(profile));
      expect(working.connectedAt, at);
    });

    test('a missing working marker reads as null', () async {
      final path = '${tempDir.path}/absent-marker.yaml';
      final profile = Profile.normal(label: 'v1');
      await File(path).safeWriteAsBytes(_bytes('v1'));
      await _refresh(path, prev: profile, nextMain: _bytes('v2'));
      expect(await File(rollbackWorkingPath(path)).exists(), isFalse);
      expect(await readRollbackWorking(path), isNull);
    });

    test('a verdict for a superseded snapshot is not working', () async {
      final path = '${tempDir.path}/superseded.yaml';
      final v1 = Profile.normal(label: 'v1');
      await File(path).safeWriteAsBytes(_bytes('A'));
      await _refresh(path, prev: v1, nextMain: _bytes('B'));
      final sha1 = (await rollbackSnapshotSha(path))!;
      await recordRollbackWorking(
        path,
        snapshotSha256: sha1,
        revisionKey: rollbackRevisionKey(v1),
      );
      // A second generation displaces the snapshot sha1 certified.
      await _refresh(path, prev: Profile.normal(label: 'v2'), nextMain: _bytes('C'));
      expect(await readRollbackWorking(path), isNull);
    });

    test('a verdict for a different revision is not working', () async {
      final path = '${tempDir.path}/wrong-revision.yaml';
      final profile = Profile.normal(label: 'v1');
      await File(path).safeWriteAsBytes(_bytes('v1'));
      await _refresh(path, prev: profile, nextMain: _bytes('v2'));
      final sha = (await rollbackSnapshotSha(path))!;
      await recordRollbackWorking(
        path,
        snapshotSha256: sha,
        revisionKey: 'some other revision',
      );
      expect(await readRollbackWorking(path), isNull);
    });

    test('a profile with no snapshot has no working version', () async {
      final path = '${tempDir.path}/none.yaml';
      await File(path).safeWriteAsBytes(_bytes('x'));
      expect(await rollbackSnapshotSha(path), isNull);
      expect(await readRollbackWorking(path), isNull);
    });
  });

  group('restore', () {
    test('writes the snapshot back and removes a member recorded absent',
        () async {
      final path = '${tempDir.path}/restore.yaml';
      await File(path).safeWriteAsBytes(_bytes('v1'));
      await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v1'));
      // Snapshot v1: xray present, endpoints absent.
      await _refresh(
        path,
        prev: Profile.normal(label: 'v1'),
        nextMain: _bytes('v2'),
        nextXray: _bytes('xray v2'),
        nextEndpoints: _bytes('{"n":2}'),
      );

      final restored = await restoreProfileRollbackFiles(
        path,
        quarantine: _quarantine,
      );

      expect(restored, isNotNull);
      expect(await File(path).readAsString(), 'v1');
      expect(await File('$path.xray.txt').readAsString(), 'xray v1');
      expect(await File('$path.endpoints.json').exists(), isFalse);
    });

    test('failure leaves the live files unchanged', () async {
      final path = '${tempDir.path}/corrupt.yaml';
      await File(path).safeWriteAsBytes(_bytes('v1'));
      await _refresh(path, prev: Profile.normal(label: 'v1'), nextMain: _bytes('v2'));
      await File('$path.rollback/main').writeAsString('tampered');
      await expectLater(
        restoreProfileRollbackFiles(path, quarantine: _quarantine),
        throwsA(isA<StateError>()),
      );
      expect(await File(path).readAsString(), 'v2');
    });
  });

  group('immediate resolution', () {
    test('resolveRollbackRotation makes a fresh snapshot readable', () async {
      final path = '${tempDir.path}/resolve.yaml';
      await File(path).safeWriteAsBytes(_bytes('v1'));
      await snapshotProfileRollback(
        Profile.normal(label: 'v1'),
        path,
        nextFiles: (main: _bytes('v2'), xray: null, endpoints: null),
      );
      // The intent is pending until resolved: not readable yet.
      expect(await hasProfileRollback(path), isFalse);
      await File(path).safeWriteAsBytes(_bytes('v2'));
      expect(await resolveRollbackRotation(path), isTrue);
      expect(await hasProfileRollback(path), isTrue);
      expect(utf8.decode((await loadProfileRollback(path))!.mainFile), 'v1');
    });

    test('resolveRollbackRotation reports false when nothing is pending',
        () async {
      final path = '${tempDir.path}/idle.yaml';
      await File(path).safeWriteAsBytes(_bytes('v1'));
      await _refresh(path, prev: Profile.normal(label: 'v1'), nextMain: _bytes('v2'));
      expect(await resolveRollbackRotation(path), isFalse);
    });
  });

  group('live-config marker file names', () {
    // A file name component Windows accepts: no reserved characters, no
    // trailing dot or space. `:` is the one the working-config keys carry.
    bool windowsSafe(String name) =>
        !RegExp(r'[<>:"/\\|?*\x00-\x1f]').hasMatch(name) &&
        !name.endsWith('.') &&
        !name.endsWith(' ');

    Future<List<String>> markers(String dir, String base) async {
      final names = <String>[];
      await for (final entry in Directory(dir).list(followLinks: false)) {
        final name = entry.uri.pathSegments.last;
        if (name.startsWith('$base.rollback.live-config.')) names.add(name);
      }
      names.sort();
      return names;
    }

    test('a colon-bearing key writes a Windows-safe marker that reads back',
        () async {
      final path = '${tempDir.path}/win-safe.yaml';
      await File(path).safeWriteAsBytes(_bytes('main'));
      await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray'));
      const key = 'simple:xray:xray-1';
      await recordLiveConfigWorking(
        path,
        key,
        'xray',
        expectedSha256: sha256.convert(_bytes('xray')).toString(),
      );

      final names = await markers(tempDir.path, 'win-safe.yaml');
      expect(names, hasLength(1));
      for (final name in names) {
        expect(windowsSafe(name), isTrue, reason: name);
      }
      // The logical key is still the one that reads the record back.
      expect(await readLiveConfigWorking(path, key, 'xray'), isTrue);
    });

    test('distinct keys stay distinct and do not read each other', () async {
      final path = '${tempDir.path}/win-isolation.yaml';
      await File(path).safeWriteAsBytes(_bytes('main'));
      await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray'));
      final mainSha = sha256.convert(_bytes('main')).toString();
      final xraySha = sha256.convert(_bytes('xray')).toString();
      await recordLiveConfigWorking(path, 'network:mihomo', 'main',
          expectedSha256: mainSha);
      await recordLiveConfigWorking(path, 'simple:xray:xray-1', 'xray',
          expectedSha256: xraySha);
      await recordLiveConfigWorking(path, 'simple:xray:xray-2', 'xray',
          expectedSha256: xraySha);

      final names = await markers(tempDir.path, 'win-isolation.yaml');
      expect(names, hasLength(3));
      expect(names.toSet(), hasLength(3));
      for (final name in names) {
        expect(windowsSafe(name), isTrue, reason: name);
      }
      expect(await readLiveConfigWorking(path, 'network:mihomo', 'main'),
          isTrue);
      expect(await readLiveConfigWorking(path, 'simple:xray:xray-1', 'xray'),
          isTrue);
      expect(await readLiveConfigWorking(path, 'simple:xray:xray-2', 'xray'),
          isTrue);
      expect(await readLiveConfigWorking(path, 'simple:xray:xray-2', 'main'),
          isFalse);
    });

    test(
      'a marker already on disk under the legacy raw key still reads',
      skip: Platform.isWindows
          ? 'Windows cannot hold a colon in a file name'
          : false,
      () async {
        final path = '${tempDir.path}/legacy-key.yaml';
        await File(path).safeWriteAsBytes(_bytes('main'));
        await File('$path.xray.txt').safeWriteAsBytes(_bytes('legacy'));
        await File('$path.rollback.live-config.simple:xray:legacy.json')
            .writeAsString(jsonEncode({
          'member': 'xray',
          'sha256': sha256.convert(_bytes('legacy')).toString(),
        }));

        expect(
          await readLiveConfigWorking(path, 'simple:xray:legacy', 'xray'),
          isTrue,
        );
      },
    );
  });
}
