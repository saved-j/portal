import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_rotation.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// A reversible sibling quarantine: never deletes, only renames.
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  setUpAll(() => tempDir = scratchTempDir('profile_rollback_variants_test'));
  tearDownAll(() => trashDir(tempDir));

  test('a snapshot seals and validates simple variant members', () async {
    final path = '${tempDir.path}/variants.yaml';
    final dir = Directory('$path.rollback');
    await dir.create();
    await File('${dir.path}/main').writeAsString('A');
    await File('${dir.path}/meta.json').writeAsString('{}');
    await File('${dir.path}/simple.wireguard-0.txt').writeAsString('wg body');
    await sealRollbackSnapshot(dir.path, 'variants.yaml');
    expect(await validateRollbackSnapshot(dir.path, 'variants.yaml'), isTrue);
  });

  test('restore writes back the snapshot variant files', () async {
    final path = '${tempDir.path}/restore-variants.yaml';
    await File(path).safeWriteAsBytes(_bytes('v1'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v1'));
    await snapshotProfileRollback(
      Profile.normal(label: 'v1'),
      path,
      nextFiles: (main: _bytes('v2'), xray: null, endpoints: null),
      nextVariants: {'wireguard-0': _bytes('wg v2')},
    );
    await File(path).safeWriteAsBytes(_bytes('v2'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v2'));
    await recoverRollbackRotations(tempDir.path);
    await restoreProfileRollbackFiles(path, quarantine: _quarantine);
    expect(await File('$path.simple.wireguard-0.txt').readAsString(), 'wg v1');
  });

  test('restore quarantines a live variant the snapshot does not record',
      () async {
    final path = '${tempDir.path}/extra-variants.yaml';
    await File(path).safeWriteAsBytes(_bytes('v1'));
    await snapshotProfileRollback(
      Profile.normal(label: 'v1'),
      path,
      nextFiles: (main: _bytes('v2'), xray: null, endpoints: null),
    );
    await File(path).safeWriteAsBytes(_bytes('v2'));
    await recoverRollbackRotations(tempDir.path);
    // A variant added after the snapshot must be removed on restore.
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v2'));
    await restoreProfileRollbackFiles(path, quarantine: _quarantine);
    expect(await File('$path.simple.wireguard-0.txt').exists(), isFalse);
  });

  test('a variant-only refresh rotates instead of throwing indistinguishable',
      () async {
    final path = '${tempDir.path}/variant-only.yaml';
    final profile = Profile.normal(label: 'v1');
    await File(path).safeWriteAsBytes(_bytes('proxies: [v1]'));
    await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v1'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v1'));
    // First generation: snapshot v1, live moves to v2 with every member.
    await snapshotProfileRollback(
      profile,
      path,
      nextFiles: (
        main: _bytes('proxies: [v2]'),
        xray: _bytes('xray v2'),
        endpoints: _bytes('{"n":2}'),
      ),
      nextVariants: {'wireguard-0': _bytes('wg v2')},
    );
    await File(path).safeWriteAsBytes(_bytes('proxies: [v2]'));
    await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v2'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v2'));
    await File('$path.endpoints.json').safeWriteAsBytes(_bytes('{"n":2}'));
    await recoverRollbackRotations(tempDir.path);
    expect(
      utf8.decode((await loadProfileRollback(path))!.mainFile),
      'proxies: [v1]',
    );

    // Variant-only refresh: main/xray/endpoints are byte-identical to live, so
    // only the variant distinguishes the generations. This must not throw.
    await snapshotProfileRollback(
      profile,
      path,
      nextFiles: (
        main: _bytes('proxies: [v2]'),
        xray: _bytes('xray v2'),
        endpoints: _bytes('{"n":2}'),
      ),
      nextVariants: {'wireguard-0': _bytes('wg v3')},
    );
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v3'));
    await recoverRollbackRotations(tempDir.path);
    final saved = await loadProfileRollback(path);
    expect(utf8.decode(saved!.mainFile), 'proxies: [v2]');
    expect(utf8.decode(saved.variants['wireguard-0']!), 'wg v2');
  });

  test('snapshot meta records subscription variants and device-header flag',
      () async {
    final path = '${tempDir.path}/meta-variants.yaml';
    const variant = SubscriptionVariant(
      id: 'wireguard-0',
      format: SimplePortalFormat.wireguard,
      userAgent: 'ua',
      serverCount: 2,
    );
    final profile = Profile.normal(label: 'v1').copyWith(
      sendDeviceHeaders: false,
      subscriptionVariants: [variant],
    );
    await File(path).safeWriteAsBytes(_bytes('v1'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v1'));
    await snapshotProfileRollback(
      profile,
      path,
      nextFiles: (main: _bytes('v2'), xray: null, endpoints: null),
      nextVariants: {'wireguard-0': _bytes('wg v1')},
    );
    await File(path).safeWriteAsBytes(_bytes('v2'));
    await recoverRollbackRotations(tempDir.path);
    final saved = await loadProfileRollback(path);
    expect(saved!.meta.sendDeviceHeaders, isFalse);
    expect(saved.meta.subscriptionVariants, [variant]);
    expect(utf8.decode(saved.variants['wireguard-0']!), 'wg v1');
  });

  test('an unmanifested variant file is rejected even though its hash matches',
      () async {
    final path = '${tempDir.path}/unmanifested.yaml';
    final dir = Directory('$path.rollback');
    await dir.create();
    await File('${dir.path}/main').writeAsString('A');
    await File('${dir.path}/meta.json').writeAsString('{}');
    await sealRollbackSnapshot(dir.path, 'unmanifested.yaml');
    // The manifest digest covers only the members it declares; a valid-name
    // variant written after sealing is not part of it, so the digest (and a
    // naive snapshotSha256) is unchanged — yet the bytes are unauthenticated.
    final manifestFile = File('${dir.path}/manifest.json');
    final digestBefore = sha256.convert(await manifestFile.readAsBytes()).toString();
    await File('${dir.path}/simple.wireguard-0.txt').writeAsString('unauthenticated');
    expect(
      sha256.convert(await manifestFile.readAsBytes()).toString(),
      digestBefore,
    );
    await expectLater(
      validateRollbackSnapshot(dir.path, 'unmanifested.yaml'),
      throwsStateError,
    );
    await expectLater(loadProfileRollback(path), throwsStateError);
  });
}
