import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/profile_restore.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_working.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() => root = scratchTempDir('config_restore_independent'));
  tearDown(() => trashDir(root));

  Future<
    ({
      String path,
      ProfileRollback snapshot,
      Profile before,
      Profile after,
      String sha,
    })
  >
  scenario(String name) async {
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
    final base = Profile.normal(label: 'facts')
        .copyWith(subscriptionVariants: [a, b]);
    final path = '${root.path}/$name.yaml';
    await File(path).safeWriteAsBytes(_bytes('main'));
    await File('$path.simple.alpha.txt').safeWriteAsBytes(_bytes('A2'));
    await File('$path.simple.beta.txt').safeWriteAsBytes(_bytes('B1'));
    await recordLiveConfigWorking(
      path,
      'simple:xray:beta',
      'simple.beta.txt',
      expectedSha256: sha256.convert(_bytes('B1')).toString(),
    );
    await snapshotProfileRollback(
      base,
      path,
      nextFiles: (main: _bytes('main'), xray: null, endpoints: null),
      nextVariants: {'alpha': _bytes('A2'), 'beta': _bytes('B2')},
      configKey: 'simple:xray:beta',
      configMember: 'simple.beta.txt',
    );
    await File('$path.simple.beta.txt').safeWriteAsBytes(_bytes('B2'));
    final snapshot = (await loadProfileRollback(
      path,
      configKey: 'simple:xray:beta',
    ))!;
    final sha = (await rollbackSnapshotSha(
      path,
      configKey: 'simple:xray:beta',
    ))!;
    return (
      path: path,
      snapshot: snapshot,
      before: base.copyWith(
        subscriptionVariants: [a, b.copyWithServerCount(2)],
      ),
      after: base,
      sha: sha,
    );
  }

  test('stale revision and manifest races preserve live siblings', () async {
    for (final manifestRace in [false, true]) {
      final s = await scenario('race$manifestRace');
      final bPath = '${s.path}.simple.beta.txt';
      final operation = restoreConfigRollbackAtomic(
        s.path,
        s.snapshot,
        s.before,
        member: 'simple.beta.txt',
        configKey: 'simple:xray:beta',
        expectedLiveSha256: sha256.convert(_bytes('B2')).toString(),
        expectedSnapshotSha256: s.sha,
        commitMetadata: () async {},
        readMetadataDigest: () async => restoreMetadataDigest(s.before),
        rollbackMetadata: () async {},
        afterJournal: () async {
          if (manifestRace) {
            await File(
              '${configRollbackDirPath(s.path, 'simple:xray:beta')}/manifest.json',
            ).writeAsString(
              '${await File('${configRollbackDirPath(s.path, 'simple:xray:beta')}/manifest.json').readAsString()} ',
            );
          } else {
            await File(bPath).writeAsString('raced');
          }
        },
      );
      await expectLater(operation, throwsA(isA<StateError>()));
      expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'A2');
      expect(await File(bPath).readAsString(), manifestRace ? 'B2' : 'raced');
      expect(await hasProfileRestoreIntent(s.path), isFalse);
    }
  });

  test('metadata failure rolls back the published config only', () async {
    final s = await scenario('metadata');
    final ok = await restoreConfigRollbackAtomic(
      s.path,
      s.snapshot,
      s.before,
      member: 'simple.beta.txt',
      configKey: 'simple:xray:beta',
      expectedLiveSha256: sha256.convert(_bytes('B2')).toString(),
      expectedSnapshotSha256: s.sha,
      restoredProfile: s.after,
      commitMetadata: () async => throw StateError('database refused'),
      readMetadataDigest: () async => restoreMetadataDigest(s.before),
      rollbackMetadata: () async {},
    );
    expect(ok, isFalse);
    expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'A2');
    expect(await File('${s.path}.simple.beta.txt').readAsString(), 'B2');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
  });

  test(
    'restart rolls a committed config intent forward from its own seal',
    () async {
      final s = await scenario('restart');
      await beginProfileRestore(
        s.path,
        s.snapshot,
        configKey: 'simple:xray:beta',
        expectedManifestSha256: s.sha,
        plan: ProfileRestorePlan(
          present: {'simple.beta.txt': _bytes('B1')},
          members: ['simple.beta.txt'],
        ),
        metadataBeforeSha256: restoreMetadataDigest(s.before),
        metadataAfterSha256: restoreMetadataDigest(s.after),
      );
      await File('${s.path}.simple.beta.txt').writeAsString('partial');
      await recoverProfileRestoreIntents(
        root.path,
        readMetadataDigest: (_) async => restoreMetadataDigest(s.after),
      );
      expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'A2');
      expect(await File('${s.path}.simple.beta.txt').readAsString(), 'B1');
      expect(await hasProfileRestoreIntent(s.path), isFalse);
    },
  );
}
