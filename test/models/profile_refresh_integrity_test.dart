import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_rotation.dart';
import 'package:fl_clash/core/profile_rollback_working.dart';
import 'package:fl_clash/core/profile_restore.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';

const _nodeBody = '''
proxies:
  - name: de-3
    type: ss
    server: de-3.example.com
    port: 443
''';

Uint8List _bytes(String body) => Uint8List.fromList(utf8.encode(body));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = scratchTempDir('profile_refresh_integrity_test');
    await useAppPaths(tempDir);
  });

  tearDownAll(() => trashDir(tempDir));

  group('Profile.saveFile integrity', () {
    test(
      'every accepted download is backed up before any core verdict',
      () async {
        final profile = Profile.normal(label: 'all downloads');
        final first = await profile.saveFile(_bytes(_nodeBody), validate: _ok);
        final path = (await first.file).path;
        final secondBody = _nodeBody.replaceAll('de-3', 'de-4');
        final second = await first.saveFile(_bytes(secondBody), validate: _ok);
        final repeated = await second.saveFile(
          _bytes(secondBody),
          validate: _ok,
        );
        // An accepted secondary body can still be unreadable by the child core.
        const variant = SubscriptionVariant(
          id: 'alpha',
          format: SimplePortalFormat.xray,
          userAgent: 'alpha',
          serverCount: 1,
        );
        await repeated.saveFile(
          _bytes(_nodeBody),
          validate: _ok,
          variants: [(variant, _bytes('proxies: broken-for-xray'))],
        );

        final archives = (await File(path).parent.list().toList())
            .whereType<Directory>()
            .where((entry) => entry.path.startsWith('$path.rollback.download.'))
            .toList();
        expect(archives, hasLength(4));
        final bodies = <String>[];
        var savedBrokenVariant = false;
        for (final archive in archives) {
          expect(
            await validateRollbackSnapshot(
              archive.path,
              File(path).uri.pathSegments.last,
            ),
            isTrue,
          );
          bodies.add(await File('${archive.path}/main').readAsString());
          final meta = ProfileRollbackMeta.fromJson(
            Map<String, Object?>.from(
              jsonDecode(await File('${archive.path}/meta.json').readAsString())
                  as Map,
            ),
          );
          expect(meta.connectedAt, isNull);
          expect(meta.workingConfigs, isEmpty);
          final variantFile = File('${archive.path}/simple.alpha.txt');
          if (await variantFile.exists()) {
            savedBrokenVariant = true;
            expect(
              await variantFile.readAsString(),
              'proxies: broken-for-xray',
            );
          }
        }
        expect(
          bodies,
          unorderedEquals([_nodeBody, secondBody, secondBody, _nodeBody]),
        );
        expect(savedBrokenVariant, isTrue);
        expect(
          await readConfigRestoreTarget(path, 'network:mihomo', 'main'),
          isNull,
        );
        expect(await readLiveWorking(path, repeated), isNull);
      },
    );

    Future<File> endpointsFile(Profile profile) async =>
        File('${(await profile.file).path}.endpoints.json');

    test(
      'an identical payload changes nothing and keeps lastUpdateDate',
      () async {
        final profile = Profile.normal(label: 'p');
        final first = await profile.saveFile(_bytes(_nodeBody), validate: _ok);
        final file = await profile.file;
        final written = await file.readAsString();

        var unchanged = false;
        final second = await first.saveFile(
          _bytes(_nodeBody),
          validate: _ok,
          onUnchanged: () => unchanged = true,
        );

        // The stamp is not moved: the accepted version did not change.
        expect(unchanged, isTrue);
        expect(second.lastUpdateDate, first.lastUpdateDate);
        expect(await file.readAsString(), written);
        expect(
          file.parent.listSync().where(
            (entry) =>
                entry.path.startsWith('${file.path}.') &&
                entry.path.endsWith('.tmp'),
          ),
          isEmpty,
          reason: 'no staging file is left behind',
        );
      },
    );

    test('a failed save does not rewrite the endpoint cache', () async {
      final profile = Profile.normal(label: 'p');
      await profile.saveFile(_bytes(_nodeBody), validate: _ok);
      final cache = await endpointsFile(profile);
      final before = await cache.readAsString();

      final conflicting = _bytes('''
proxies:
  - name: other
    type: ss
    server: 2.2.2.2
    port: 443
''');
      await expectLater(
        profile.saveFile(conflicting, validate: (_, _) async => 'invalid'),
        throwsA(isA<MessageException>()),
      );

      // The cache still names the accepted version's endpoint.
      expect(await cache.readAsString(), before);
    });

    test(
      'an accepted config with no endpoints clears the endpoint cache',
      () async {
        final profile = Profile.normal(label: 'p');
        await profile.saveFile(_bytes(_nodeBody), validate: _ok);
        final cache = await endpointsFile(profile);
        expect(await cache.readAsString(), contains('de-3'));

        final providerOnly = _bytes('''
proxy-providers:
  back:
    type: http
    url: https://panel.example.com/provider
    path: ./providers/back.yaml
''');
        await profile.saveFile(providerOnly, validate: _ok);

        // The accepted generation has no inline endpoints, so the stale
        // addresses are replaced with an empty map, not left behind.
        expect(await cache.readAsString(), '{}');
      },
    );

    test('a changed payload stamps a new update time', () async {
      final profile = Profile.normal(label: 'p');
      final first = await profile.saveFile(_bytes(_nodeBody), validate: _ok);
      final changed = _bytes('''
proxies:
  - name: de-3
    type: ss
    server: de-3.example.com
    port: 443
  - name: de-4
    type: ss
    server: de-4.example.com
    port: 443
''');

      final second = await profile.saveFile(changed, validate: _ok);

      expect(second.lastUpdateDate, isNot(first.lastUpdateDate));
    });

    test('a refresh snapshots the version it replaces', () async {
      final profile = Profile.normal(label: 'p');
      final first = await profile.saveFile(_bytes(_nodeBody), validate: _ok);
      // Only a revision confirmed connected by the core is a rollback target.
      await recordLiveWorking(
        (await first.file).path,
        first,
        expectedDigest: (await captureLiveWorkingDigest(
          (await first.file).path,
        ))!,
      );
      final changed = _bytes('''
proxies:
  - name: de-4
    type: ss
    server: de-4.example.com
    port: 443
''');

      await first.saveFile(changed, validate: _ok);

      final path = (await profile.file).path;
      // The snapshot is sealed and swapped before the live files are published;
      // the rotation intent is resolved at startup, so recover it first.
      await recoverRollbackRotations(await appPath.profilesPath);
      expect(await hasProfileRollback(path), isTrue);
      final snapshot = await loadProfileRollback(path);
      expect(utf8.decode(snapshot!.mainFile), _nodeBody);
      expect(snapshot.meta.lastUpdateDate, first.lastUpdateDate);
    });

    test('a newer connected refresh keeps the prior Restore without blocking updates', () async {
      final profile = Profile.normal(label: 'pending prior');
      final first = await profile.saveFile(_bytes(_nodeBody), validate: _ok);
      final path = (await first.file).path;
      final secondBody = _nodeBody.replaceAll('de-3', 'de-4');
      final thirdBody = _nodeBody.replaceAll('de-3', 'de-5');
      await recordLiveConfigWorking(
        path,
        'network:mihomo',
        'main',
        expectedSha256: sha256.convert(_bytes(_nodeBody)).toString(),
      );
      final second = await first.saveFile(_bytes(secondBody), validate: _ok);
      await recoverRollbackRotations(await appPath.profilesPath);
      expect(await hasPendingConfigRestore(path), isTrue);
      await recordLiveConfigWorking(
        path,
        'network:mihomo',
        'main',
        expectedSha256: sha256.convert(_bytes(secondBody)).toString(),
      );

      await second.saveFile(_bytes(thirdBody), validate: _ok);
      await recoverRollbackRotations(await appPath.profilesPath);

      expect(await File(path).readAsString(), thirdBody);
      final retained = await loadProfileRollback(path);
      expect(utf8.decode(retained!.mainFile), _nodeBody);
      expect(
        await readConfigRestoreTarget(path, 'network:mihomo', 'main'),
        isNotNull,
      );
    });

    test(
      'public refresh retains independent connected variant priors',
      () async {
        const a = SubscriptionVariant(
          id: 'alpha',
          format: SimplePortalFormat.xray,
          userAgent: 'alpha',
          serverCount: 1,
        );
        const b = SubscriptionVariant(
          id: 'beta',
          format: SimplePortalFormat.xray,
          userAgent: 'beta',
          serverCount: 1,
        );
        final a2 = a.copyWithServerCount(2);
        final b2 = b.copyWithServerCount(2);
        final profile = Profile.normal(label: 'two variants');
        final first = await profile.saveFile(
          _bytes(_nodeBody),
          validate: _ok,
          variants: [(a, _bytes('A1')), (b, _bytes('B1'))],
        );
        final path = (await first.file).path;
        final aPath = '$path.simple.alpha.txt';
        final bPath = '$path.simple.beta.txt';
        const aKey = 'simple:xray:alpha';
        const bKey = 'simple:xray:beta';
        await recordLiveConfigWorking(
          path,
          aKey,
          'simple.alpha.txt',
          expectedSha256: sha256.convert(_bytes('A1')).toString(),
        );
        final second = await first.saveFile(
          _bytes(_nodeBody),
          validate: _ok,
          variants: [(a2, _bytes('A2')), (b, _bytes('B1'))],
        );
        await recoverRollbackRotations(await appPath.profilesPath);
        final aTarget = await readConfigRestoreTarget(
          path,
          aKey,
          'simple.alpha.txt',
        );
        expect(aTarget, isNotNull);
        expect(
          await readConfigRestoreTarget(path, bKey, 'simple.beta.txt'),
          isNull,
          reason: 'B has never connected',
        );
        await recordLiveConfigWorking(
          path,
          bKey,
          'simple.beta.txt',
          expectedSha256: sha256.convert(_bytes('B1')).toString(),
        );
        final third = await second.saveFile(
          _bytes(_nodeBody),
          validate: _ok,
          variants: [(a2, _bytes('A2')), (b2, _bytes('B2'))],
        );
        await recoverRollbackRotations(await appPath.profilesPath);
        expect(await File(aPath).readAsString(), 'A2');
        expect(await File(bPath).readAsString(), 'B2');
        expect(
          await readConfigRestoreTarget(path, aKey, 'simple.alpha.txt'),
          aTarget,
        );
        final bTarget = await readConfigRestoreTarget(
          path,
          bKey,
          'simple.beta.txt',
        );
        expect(bTarget, isNotNull);
        var stored = third;
        final facts = jsonEncode({
          'label': stored.label,
          'url': stored.url,
          'selection': stored.selectedMap,
          'headers': stored.providerHeaders,
        });
        final bSnapshot = (await loadProfileRollback(path, configKey: bKey))!;
        final restoredB = stored.copyWith(subscriptionVariants: [a2, b]);
        expect(
          await restoreConfigRollbackAtomic(
            path,
            bSnapshot,
            stored,
            member: 'simple.beta.txt',
            configKey: bKey,
            expectedLiveSha256: bTarget!.liveSha256,
            expectedSnapshotSha256: bTarget.snapshotSha256,
            restoredProfile: restoredB,
            commitMetadata: () async => stored = restoredB,
            readMetadataDigest: () async => restoreMetadataDigest(stored),
            rollbackMetadata: () async => stored = third,
          ),
          isTrue,
        );
        expect(await File(aPath).readAsString(), 'A2');
        expect(await File(bPath).readAsString(), 'B1');
        expect(stored.subscriptionVariants, [a2, b]);
        expect(stored.copyWith(subscriptionVariants: third.subscriptionVariants),
            third);
        expect(
          await readConfigRestoreTarget(path, aKey, 'simple.alpha.txt'),
          aTarget,
        );
        expect(
          jsonEncode({
            'label': stored.label,
            'url': stored.url,
            'selection': stored.selectedMap,
            'headers': stored.providerHeaders,
          }),
          facts,
        );
        final aSnapshot = (await loadProfileRollback(path, configKey: aKey))!;
        final restoredA = stored.copyWith(subscriptionVariants: [a, b]);
        expect(
          await restoreConfigRollbackAtomic(
            path,
            aSnapshot,
            stored,
            member: 'simple.alpha.txt',
            configKey: aKey,
            expectedLiveSha256: aTarget!.liveSha256,
            expectedSnapshotSha256: aTarget.snapshotSha256,
            restoredProfile: restoredA,
            commitMetadata: () async => stored = restoredA,
            readMetadataDigest: () async => restoreMetadataDigest(stored),
            rollbackMetadata: () async => stored = restoredB,
          ),
          isTrue,
        );
        expect(await File(aPath).readAsString(), 'A1');
        expect(await File(bPath).readAsString(), 'B1');
        expect(stored.subscriptionVariants, [a, b]);
        expect(stored.copyWith(subscriptionVariants: third.subscriptionVariants),
            third);
        await recordLiveConfigWorking(
          path,
          aKey,
          'simple.alpha.txt',
          expectedSha256: sha256.convert(_bytes('A1')).toString(),
        );
        final laterA = await stored.saveFile(
          _bytes(_nodeBody),
          validate: _ok,
          variants: [(a2, _bytes('A3')), (b, _bytes('B1'))],
        );
        await recoverRollbackRotations(await appPath.profilesPath);
        expect(
          await readConfigRestoreTarget(path, aKey, 'simple.alpha.txt'),
          isNotNull,
        );
        await recordLiveConfigWorking(
          path,
          bKey,
          'simple.beta.txt',
          expectedSha256: sha256.convert(_bytes('B1')).toString(),
        );
        await laterA.saveFile(
          _bytes(_nodeBody),
          validate: _ok,
          variants: [(a2, _bytes('A3')), (b2, _bytes('B3'))],
        );
        await recoverRollbackRotations(await appPath.profilesPath);
        expect(
          await readConfigRestoreTarget(path, bKey, 'simple.beta.txt'),
          isNotNull,
        );
      },
    );

    test('a required config prior storage failure rejects changed refresh',
        () async {
      const variant = SubscriptionVariant(
        id: 'alpha', format: SimplePortalFormat.xray,
        userAgent: 'alpha', serverCount: 1,
      );
      final profile = Profile.normal(label: 'storage failure');
      final first = await profile.saveFile(_bytes(_nodeBody), validate: _ok,
          variants: [(variant, _bytes('A1'))]);
      final path = (await first.file).path;
      await recordLiveConfigWorking(path, 'simple:xray:alpha',
          'simple.alpha.txt',
          expectedSha256: sha256.convert(_bytes('A1')).toString());
      await File(configRollbackDirPath(path, 'simple:xray:alpha'))
          .writeAsString('hostile history');
      await expectLater(
        first.saveFile(_bytes(_nodeBody), validate: _ok,
            variants: [(variant, _bytes('A2'))]),
        throwsA(isA<FileSystemException>()),
      );
      expect(await File('$path.simple.alpha.txt').readAsString(), 'A1');
      expect(await File(path).readAsString(), _nodeBody);
    });

    test('same main with a different xray body still publishes', () async {
      final profile = Profile.normal(label: 'p');
      final xrayA = _bytes('vless://a@host.example.com:443?type=tcp#nodeA\n');
      final xrayB = _bytes('vless://b@host.example.com:443?type=tcp#nodeB\n');
      final first = await profile.saveFile(
        _bytes(_nodeBody),
        validate: _ok,
        xrayBody: xrayA,
      );

      var unchanged = false;
      final second = await first.saveFile(
        _bytes(_nodeBody),
        validate: _ok,
        xrayBody: xrayB,
        onUnchanged: () => unchanged = true,
      );

      // The main file is identical, but the second core's list changed.
      expect(unchanged, isFalse);
      expect(second.lastUpdateDate, isNot(first.lastUpdateDate));
      final sibling = File('${(await profile.file).path}.xray.txt');
      expect(utf8.decode(await sibling.readAsBytes()), utf8.decode(xrayB));
    });

    test('same main and same xray is a no-op', () async {
      final profile = Profile.normal(label: 'p');
      final xrayA = _bytes('vless://a@host.example.com:443?type=tcp#nodeA\n');
      final first = await profile.saveFile(
        _bytes(_nodeBody),
        validate: _ok,
        xrayBody: xrayA,
      );

      var unchanged = false;
      final second = await first.saveFile(
        _bytes(_nodeBody),
        validate: _ok,
        xrayBody: xrayA,
        onUnchanged: () => unchanged = true,
      );

      expect(unchanged, isTrue);
      expect(second.lastUpdateDate, first.lastUpdateDate);
    });
  });
}

Future<String> _ok(String path, String key) async => '';
