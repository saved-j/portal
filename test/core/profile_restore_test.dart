import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/profile_restore.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_rotation.dart';
import 'package:fl_clash/core/profile_rollback_working.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// A snapshot whose live generation is moved on, plus the "broken" profile the
/// restore is invoked from (`before`) and the restored profile (`after`).
Future<
  ({String path, ProfileRollback snapshot, Profile before, Profile after})
>
_scenario(Directory root, String name) async {
  final base = Profile.normal(
    label: 'Working',
    url: 'https://sub.example.invalid/working',
  );
  final path = '${root.path}/$name.yaml';
  await File(path).safeWriteAsBytes(_bytes('v1'));
  await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v1'));
  await snapshotProfileRollback(
    base,
    path,
    nextFiles: (main: _bytes('v2'), xray: _bytes('xray v2'), endpoints: null),
    connectedAt: DateTime(2026, 11, 11, 12, 30),
  );
  await File(path).safeWriteAsBytes(_bytes('v2'));
  await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v2'));
  await recoverRollbackRotations(root.path);
  final snapshot = (await loadProfileRollback(path))!;
  final before = base.copyWith(
    label: 'Broken',
    url: 'https://sub.example.invalid/broken',
    lastUpdateDate: DateTime(2026, 11, 20),
  );
  final after = before.copyWith(
    label: snapshot.meta.label,
    url: snapshot.meta.url,
    ageSecretKey: snapshot.meta.ageSecretKey,
    lastUpdateDate: snapshot.meta.lastUpdateDate,
    autoUpdateDuration: snapshot.meta.autoUpdateDuration,
    subscriptionInfo: snapshot.meta.subscriptionInfo,
    providerHeaders: snapshot.meta.providerHeaders,
    sendDeviceHeaders: snapshot.meta.sendDeviceHeaders,
    subscriptionVariants: snapshot.meta.subscriptionVariants,
  );
  return (path: path, snapshot: snapshot, before: before, after: after);
}

String _journalPath(String path) => '$path.restore.pending';

/// A scenario where the snapshot records one variant (`alpha`) while the live
/// set carries it plus an extra variant (`beta`) the snapshot does not know.
/// This is the exact union asymmetry the intent must capture with explicit
/// `absent` tokens on both sides.
Future<
  ({String path, ProfileRollback snapshot, Profile before, Profile after})
>
_variantScenario(Directory root, String name) async {
  final base = Profile.normal(
    label: 'Working',
    url: 'https://sub.example.invalid/working',
  );
  final path = '${root.path}/$name.yaml';
  await File(path).safeWriteAsBytes(_bytes('v1'));
  await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v1'));
  await File('$path.simple.alpha.txt').safeWriteAsBytes(_bytes('alpha v1'));
  await snapshotProfileRollback(
    base,
    path,
    nextFiles: (main: _bytes('v2'), xray: _bytes('xray v2'), endpoints: null),
    nextVariants: {'alpha': _bytes('alpha v2')},
    connectedAt: DateTime(2026, 11, 11, 12, 30),
  );
  await File(path).safeWriteAsBytes(_bytes('v2'));
  await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v2'));
  await File('$path.simple.alpha.txt').safeWriteAsBytes(_bytes('alpha v2'));
  await recoverRollbackRotations(root.path);
  // An extra live variant the snapshot did not record, added only after the
  // rotation resolved (so it exists at restore time, not at snapshot time).
  await File('$path.simple.beta.txt').safeWriteAsBytes(_bytes('beta v2'));
  final snapshot = (await loadProfileRollback(path))!;
  final before = base.copyWith(
    label: 'Broken',
    url: 'https://sub.example.invalid/broken',
    lastUpdateDate: DateTime(2026, 11, 20),
  );
  final after = before.copyWith(
    label: snapshot.meta.label,
    url: snapshot.meta.url,
    ageSecretKey: snapshot.meta.ageSecretKey,
    lastUpdateDate: snapshot.meta.lastUpdateDate,
    autoUpdateDuration: snapshot.meta.autoUpdateDuration,
    subscriptionInfo: snapshot.meta.subscriptionInfo,
    providerHeaders: snapshot.meta.providerHeaders,
    sendDeviceHeaders: snapshot.meta.sendDeviceHeaders,
    subscriptionVariants: snapshot.meta.subscriptionVariants,
  );
  return (path: path, snapshot: snapshot, before: before, after: after);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  setUp(() => tempDir = scratchTempDir('profile_restore_test'));
  tearDown(() => trashDir(tempDir));

  test('config restore changes only A and keeps B and profile facts', () async {
    final s = await _variantScenario(tempDir, 'per-config');
    final b = await File('${s.path}.simple.beta.txt').readAsBytes();
    final main = await File(s.path).readAsBytes();
    var digest = restoreMetadataDigest(s.before);
    final ok = await restoreConfigRollbackAtomic(
      s.path,
      s.snapshot,
      s.before,
      member: 'simple.alpha.txt',
      expectedSnapshotSha256: (await rollbackSnapshotSha(s.path))!,
      expectedLiveSha256: sha256.convert(_bytes('alpha v2')).toString(),
      commitMetadata: () async {},
      readMetadataDigest: () async => digest,
      rollbackMetadata: () async => digest = restoreMetadataDigest(s.before),
    );
    expect(ok, isTrue);
    expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'alpha v1');
    expect(await File('${s.path}.simple.beta.txt').readAsBytes(), b);
    expect(await File(s.path).readAsBytes(), main);
    expect(digest, restoreMetadataDigest(s.before));
  });

  test('config restore rejects an absent prior and a stale live revision', () async {
    final s = await _variantScenario(tempDir, 'config-preflight');
    final digest = restoreMetadataDigest(s.before);
    Future<bool> attempt(String member, String expected) async =>
        restoreConfigRollbackAtomic(
          s.path,
          s.snapshot,
          s.before,
          member: member,
          expectedSnapshotSha256: (await rollbackSnapshotSha(s.path))!,
          expectedLiveSha256: expected,
          commitMetadata: () async {},
          readMetadataDigest: () async => digest,
          rollbackMetadata: () async {},
        );
    expect(await attempt('simple.beta.txt', 'absent'), isFalse);
    await expectLater(
      attempt('simple.alpha.txt', sha256.convert(_bytes('stale')).toString()),
      throwsStateError,
    );
    expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'alpha v2');
    expect(await File('${s.path}.simple.beta.txt').readAsString(), 'beta v2');
  });

  test('only a core-connected variant gets a Restore target', () async {
    final path = '${tempDir.path}/working-rows.yaml';
    final profile = Profile.normal(url: 'https://example.invalid/sub').copyWith(
      subscriptionVariants: const [
        SubscriptionVariant(
          id: 'alpha', format: SimplePortalFormat.xray,
          userAgent: 'A', serverCount: 1),
        SubscriptionVariant(
          id: 'beta', format: SimplePortalFormat.xray,
          userAgent: 'B', serverCount: 1),
      ],
    );
    await File(path).writeAsBytes(_bytes('main'), flush: true);
    await File('$path.simple.alpha.txt').writeAsBytes(_bytes('alpha v1'), flush: true);
    await File('$path.simple.beta.txt').writeAsBytes(_bytes('beta v1'), flush: true);
    await recordLiveConfigWorking(path, 'simple:xray:alpha',
        'simple.alpha.txt',
        expectedSha256: sha256.convert(_bytes('alpha v1')).toString());
    await snapshotProfileRollback(profile, path,
        nextFiles: (main: _bytes('main'), xray: null, endpoints: null),
        nextVariants: {'alpha': _bytes('alpha v2'), 'beta': _bytes('beta v2')},
        connectedAt: DateTime.utc(2026, 1, 1));
    await File('$path.simple.alpha.txt').writeAsBytes(_bytes('alpha v2'), flush: true);
    await File('$path.simple.beta.txt').writeAsBytes(_bytes('beta v2'), flush: true);
    await recoverRollbackRotations(tempDir.path);
    expect(await readConfigRestoreTarget(path, 'simple:xray:alpha',
        'simple.alpha.txt'), isNotNull);
    expect(await readConfigRestoreTarget(path, 'simple:xray:beta',
        'simple.beta.txt'), isNull);
    expect(await hasPendingConfigRestore(path), isTrue);
  });

  test('config restore rolls back file publication and metadata failures', () async {
    for (final boundary in [1, 2]) {
      final s = await _variantScenario(tempDir, 'config-failure-$boundary');
      final before = restoreMetadataDigest(s.before);
      var dao = before;
      final b = await File('${s.path}.simple.beta.txt').readAsBytes();
      final operation = restoreConfigRollbackAtomic(
        s.path,
        s.snapshot,
        s.before,
        member: 'simple.alpha.txt',
        expectedSnapshotSha256: (await rollbackSnapshotSha(s.path))!,
        expectedLiveSha256: sha256.convert(_bytes('alpha v2')).toString(),
        restoredProfile: s.after,
        commitMetadata: boundary == 2
            ? () async => throw StateError('metadata write failed')
            : () async {},
        readMetadataDigest: () async => dao,
        rollbackMetadata: () async => dao = before,
        afterInstall: boundary == 1
            ? (_) async => throw StateError('file publish failed')
            : null,
      );
      if (boundary == 1) {
        await expectLater(operation, throwsStateError);
      } else {
        expect(await operation, isFalse);
      }
      expect(await File('${s.path}.simple.alpha.txt').readAsString(),
          'alpha v2');
      expect(await File('${s.path}.simple.beta.txt').readAsBytes(), b);
      expect(await hasProfileRestoreIntent(s.path), isFalse);
    }
  });

  test('config restore recovers a committed interrupted publication without touching B',
      () async {
    final s = await _variantScenario(tempDir, 'config-recovery');
    final b = await File('${s.path}.simple.beta.txt').readAsBytes();
    final digest = restoreMetadataDigest(s.before);
    final txn = await beginProfileRestore(
      s.path, s.snapshot,
      plan: ProfileRestorePlan(
        present: {'simple.alpha.txt': s.snapshot.variants['alpha']!},
        members: ['simple.alpha.txt'],
      ),
      metadataBeforeSha256: digest,
      metadataAfterSha256: restoreMetadataDigest(s.after),
    );
    // The persisted row is the commit point. Simulate a crash after that
    // write, with the chosen file displaced before its replacement lands.
    await File('${s.path}.simple.alpha.txt').rename(
        '${txn.journal.path}/interrupted-alpha');
    await recoverProfileRestoreIntents(tempDir.path,
        readMetadataDigest: (_) async => restoreMetadataDigest(s.after));
    expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'alpha v1');
    expect(await File('${s.path}.simple.beta.txt').readAsBytes(), b);
    expect(await hasProfileRestoreIntent(s.path), isFalse);
  });

  test('file-only config restore rolls back when unchanged metadata write fails',
      () async {
    final s = await _variantScenario(tempDir, 'same-metadata-failure');
    final before = restoreMetadataDigest(s.before);
    final ok = await restoreConfigRollbackAtomic(
      s.path, s.snapshot, s.before,
      member: 'simple.alpha.txt',
      expectedSnapshotSha256: (await rollbackSnapshotSha(s.path))!,
      expectedLiveSha256: sha256.convert(_bytes('alpha v2')).toString(),
      commitMetadata: () async => throw StateError('SQLite write failed'),
      readMetadataDigest: () async => before,
      rollbackMetadata: () async {},
    );
    expect(ok, isFalse);
    expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'alpha v2');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
  });

  test('success retires the journal then the intent', () async {
    final s = await _scenario(tempDir, 'success');
    final beforeSha = restoreMetadataDigest(s.before);
    final afterSha = restoreMetadataDigest(s.after);
    var dao = beforeSha;

    final ok = await restoreProfileRollbackAtomic(
      s.path,
      s.snapshot,
      s.before,
      commitMetadata: () async => dao = afterSha,
      readMetadataDigest: () async => dao,
      rollbackMetadata: () async => dao = beforeSha,
    );

    expect(ok, isTrue);
    expect(await File(s.path).readAsString(), 'v1');
    expect(await File('${s.path}.xray.txt').readAsString(), 'xray v1');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('a thrown metadata commit that did not land rolls the files back',
      () async {
    final s = await _scenario(tempDir, 'commit-fail');
    final beforeSha = restoreMetadataDigest(s.before);
    var dao = beforeSha;

    final ok = await restoreProfileRollbackAtomic(
      s.path,
      s.snapshot,
      s.before,
      commitMetadata: () async => throw StateError('synthetic commit failure'),
      readMetadataDigest: () async => dao,
      rollbackMetadata: () async => dao = beforeSha,
    );

    expect(ok, isFalse);
    // Both stores are the original generation; no mixed state.
    expect(await File(s.path).readAsString(), 'v2');
    expect(await File('${s.path}.xray.txt').readAsString(), 'xray v2');
    expect(dao, beforeSha);
    expect(await hasProfileRestoreIntent(s.path), isFalse);
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('a thrown metadata commit that did land is treated as committed',
      () async {
    final s = await _scenario(tempDir, 'commit-landed');
    final beforeSha = restoreMetadataDigest(s.before);
    final afterSha = restoreMetadataDigest(s.after);
    var dao = afterSha; // the commit landed despite the throw

    final ok = await restoreProfileRollbackAtomic(
      s.path,
      s.snapshot,
      s.before,
      commitMetadata: () async => throw StateError('synthetic commit failure'),
      readMetadataDigest: () async => dao,
      rollbackMetadata: () async => dao = beforeSha,
    );

    expect(ok, isTrue);
    expect(await File(s.path).readAsString(), 'v1');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('a rollback failure leaves the intent and journal (P0 #1)', () async {
    final s = await _scenario(tempDir, 'rollback-fail');
    final beforeSha = restoreMetadataDigest(s.before);
    var dao = beforeSha;

    await expectLater(
      restoreProfileRollbackAtomic(
        s.path,
        s.snapshot,
        s.before,
        commitMetadata: () async => throw StateError('commit failure'),
        readMetadataDigest: () async => dao,
        rollbackMetadata: () async => dao = beforeSha,
        // Corrupt the journal after the main member is installed so the
        // subsequent rollback throws; the intent must survive it.
        afterInstall: (installed) async {
          if (installed == 1) {
            await File('${_journalPath(s.path)}/absent.0').writeAsBytes(
              [],
              flush: true,
            );
          }
        },
      ),
      throwsStateError,
    );

    // The rollback failed, so the intent and journal must remain for recovery;
    // they must never be cleared on a failed rollback.
    expect(await hasProfileRestoreIntent(s.path), isTrue);
    expect(await Directory(_journalPath(s.path)).exists(), isTrue);
  });

  test('a database undo failure aborts before any file rollback (P0 #2)',
      () async {
    final s = await _scenario(tempDir, 'db-undo-fail');
    final afterSha = restoreMetadataDigest(s.after);
    var dao = afterSha; // metadata committed
    var undoAttempted = false;

    await expectLater(
      restoreProfileRollbackAtomic(
        s.path,
        s.snapshot,
        s.before,
        commitMetadata: () async => dao = afterSha,
        readMetadataDigest: () async => dao,
        rollbackMetadata: () async {
          undoAttempted = true;
          throw StateError('database undo failure');
        },
        // Force the files to mismatch the snapshot so the abort path runs.
        afterInstall: (installed) async {
          if (installed == 1) {
            await File(s.path).safeWriteAsBytes(_bytes('wrong'));
          }
        },
      ),
      throwsStateError,
    );

    expect(undoAttempted, isTrue);
    // The database undo failed, so the intent and journal stay for recovery.
    expect(await hasProfileRestoreIntent(s.path), isTrue);
    expect(await Directory(_journalPath(s.path)).exists(), isTrue);
  });

  test('an unrecognized database row stops the restore and leaves the intent',
      () async {
    final s = await _scenario(tempDir, 'unknown');
    final beforeSha = restoreMetadataDigest(s.before);
    final afterSha = restoreMetadataDigest(s.after);
    // A row that is neither the original nor the restored generation.
    final unknown = restoreMetadataDigest(
      Profile.normal(url: 'https://other.example.invalid/x'),
    );
    var dao = beforeSha;

    await expectLater(
      restoreProfileRollbackAtomic(
        s.path,
        s.snapshot,
        s.before,
        commitMetadata: () async => dao = unknown,
        readMetadataDigest: () async => dao,
        rollbackMetadata: () async => dao = beforeSha,
      ),
      throwsStateError,
    );

    expect(dao, unknown);
    expect(await hasProfileRestoreIntent(s.path), isTrue);
    expect(await Directory(_journalPath(s.path)).exists(), isTrue);
    // Sanity: the two recorded digests really do differ.
    expect(afterSha, isNot(beforeSha));
  });

  test('recovery rolls back when the row is the original generation', () async {
    final s = await _scenario(tempDir, 'recover-before');
    final beforeSha = restoreMetadataDigest(s.before);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: beforeSha,
      metadataAfterSha256: restoreMetadataDigest(s.after),
    );
    expect(await File(s.path).readAsString(), 'v1');

    await recoverProfileRestoreIntents(
      tempDir.path,
      readMetadataDigest: (_) async => beforeSha,
    );

    expect(await File(s.path).readAsString(), 'v2');
    expect(await File('${s.path}.xray.txt').readAsString(), 'xray v2');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('recovery rolls forward when the row is the restored generation',
      () async {
    final s = await _scenario(tempDir, 'recover-after');
    final afterSha = restoreMetadataDigest(s.after);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: restoreMetadataDigest(s.before),
      metadataAfterSha256: afterSha,
    );
    // Simulate a crash after the metadata commit but before the files finished
    // publishing.
    await File(s.path).safeWriteAsBytes(_bytes('v2'));
    await File('${s.path}.xray.txt').safeWriteAsBytes(_bytes('xray v2'));

    await recoverProfileRestoreIntents(
      tempDir.path,
      readMetadataDigest: (_) async => afterSha,
    );

    expect(await File(s.path).readAsString(), 'v1');
    expect(await File('${s.path}.xray.txt').readAsString(), 'xray v1');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('committed recovery refuses a mismatched snapshot manifest (P1)',
      () async {
    final s = await _scenario(tempDir, 'manifest-mismatch');
    final afterSha = restoreMetadataDigest(s.after);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: restoreMetadataDigest(s.before),
      metadataAfterSha256: afterSha,
    );
    // Tamper with the snapshot so its manifest digest no longer matches the
    // intent: roll-forward must refuse rather than publish unknown bytes.
    await File('${s.path}.rollback/main').writeAsString('tampered');

    await expectLater(
      recoverProfileRestoreIntents(
        tempDir.path,
        readMetadataDigest: (_) async => afterSha,
      ),
      throwsStateError,
    );
    expect(await hasProfileRestoreIntent(s.path), isTrue);
  });

  test('recovery leaves the intent when the row is unrecognized', () async {
    final s = await _scenario(tempDir, 'recover-unknown');
    final unknown = restoreMetadataDigest(
      Profile.normal(url: 'https://other.example.invalid/x'),
    );

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: restoreMetadataDigest(s.before),
      metadataAfterSha256: restoreMetadataDigest(s.after),
    );

    await expectLater(
      recoverProfileRestoreIntents(
        tempDir.path,
        readMetadataDigest: (_) async => unknown,
      ),
      throwsStateError,
    );
    expect(await hasProfileRestoreIntent(s.path), isTrue);
    expect(await Directory(_journalPath(s.path)).exists(), isTrue);
  });

  test('rollback is idempotent and retryable across repeated attempts',
      () async {
    final s = await _scenario(tempDir, 'idempotent');
    final beforeSha = restoreMetadataDigest(s.before);
    final afterSha = restoreMetadataDigest(s.after);

    final txn = await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: beforeSha,
      metadataAfterSha256: afterSha,
    );
    expect(await File(s.path).readAsString(), 'v1');

    await txn.rollbackFiles();
    await txn.rollbackFiles(); // retry must converge, not throw
    expect(await File(s.path).readAsString(), 'v2');
    expect(await File('${s.path}.xray.txt').readAsString(), 'xray v2');

    await txn.retireJournal();
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('recovery tolerates a journal already retired before the intent',
      () async {
    final s = await _scenario(tempDir, 'retired-journal');
    final afterSha = restoreMetadataDigest(s.after);

    final txn = await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: restoreMetadataDigest(s.before),
      metadataAfterSha256: afterSha,
    );
    // Crash between the journal retire and the intent clear: files and row are
    // the restored generation, the journal is gone, the intent remains.
    await txn.retireJournal();

    await recoverProfileRestoreIntents(
      tempDir.path,
      readMetadataDigest: (_) async => afterSha,
    );

    expect(await File(s.path).readAsString(), 'v1');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
  });

  test('a tampered retired journal never overwrites live files', () async {
    final s = await _scenario(tempDir, 'tampered-retired');
    final afterSha = restoreMetadataDigest(s.after);
    final txn = await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: restoreMetadataDigest(s.before),
      metadataAfterSha256: afterSha,
    );
    await txn.retireJournal();
    final liveBeforeRecovery = await File(s.path).readAsString();
    final retired = await tempDir.list().firstWhere(
      (entity) => entity.path.startsWith('${s.path}.restore.retained.'),
    );
    await File('${retired.path}/old.0').writeAsString('tampered');

    await expectLater(
      recoverProfileRestoreIntents(
        tempDir.path,
        readMetadataDigest: (_) async => afterSha,
      ),
      throwsStateError,
    );
    expect(await File(s.path).readAsString(), liveBeforeRecovery);
    expect(await hasProfileRestoreIntent(s.path), isTrue);
  });

  test('success restores main, xray, endpoints and every variant', () async {
    final root = tempDir;
    final base = Profile.normal(label: 'v1');
    final path = '${root.path}/variants.yaml';
    await File(path).safeWriteAsBytes(_bytes('v1'));
    await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v1'));
    await File('$path.endpoints.json').safeWriteAsBytes(_bytes('{"n":1}'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v1'));
    await snapshotProfileRollback(
      base,
      path,
      nextFiles: (
        main: _bytes('v2'),
        xray: _bytes('xray v2'),
        endpoints: _bytes('{"n":2}'),
      ),
      nextVariants: {'wireguard-0': _bytes('wg v2')},
    );
    await File(path).safeWriteAsBytes(_bytes('v2'));
    await File('$path.xray.txt').safeWriteAsBytes(_bytes('xray v2'));
    await File('$path.endpoints.json').safeWriteAsBytes(_bytes('{"n":2}'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v2'));
    await recoverRollbackRotations(root.path);
    final snapshot = (await loadProfileRollback(path))!;

    final before = base.copyWith(url: 'https://broken.example.invalid/x');
    final after = before.copyWith(
      url: snapshot.meta.url,
      ageSecretKey: snapshot.meta.ageSecretKey,
      lastUpdateDate: snapshot.meta.lastUpdateDate,
      autoUpdateDuration: snapshot.meta.autoUpdateDuration,
      subscriptionInfo: snapshot.meta.subscriptionInfo,
      providerHeaders: snapshot.meta.providerHeaders,
      sendDeviceHeaders: snapshot.meta.sendDeviceHeaders,
      subscriptionVariants: snapshot.meta.subscriptionVariants,
    );
    final afterSha = restoreMetadataDigest(after);
    var dao = restoreMetadataDigest(before);

    final ok = await restoreProfileRollbackAtomic(
      path,
      snapshot,
      before,
      commitMetadata: () async => dao = afterSha,
      readMetadataDigest: () async => dao,
      rollbackMetadata: () async => dao = restoreMetadataDigest(before),
    );

    expect(ok, isTrue);
    expect(await File(path).readAsString(), 'v1');
    expect(await File('$path.xray.txt').readAsString(), 'xray v1');
    expect(await File('$path.endpoints.json').readAsString(), '{"n":1}');
    expect(await File('$path.simple.wireguard-0.txt').readAsString(), 'wg v1');
    expect(await hasProfileRestoreIntent(path), isFalse);
  });

  test('an intent records the union with explicit absent tokens', () async {
    final s = await _variantScenario(tempDir, 'union');
    final beforeSha = restoreMetadataDigest(s.before);
    final afterSha = restoreMetadataDigest(s.after);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: beforeSha,
      metadataAfterSha256: afterSha,
    );

    final intent = await readProfileRestoreIntent(s.path);
    expect(intent, isNotNull);
    expect(
      intent!.members,
      containsAll(['main', 'xray', 'endpoints.json', 'simple.alpha.txt', 'simple.beta.txt']),
    );
    // Before: the extra live variant and the snapshot variant both existed.
    expect(intent.before['simple.beta.txt'], isNot('absent'));
    expect(intent.before['simple.alpha.txt'], isNot('absent'));
    // After: the extra live variant is gone, the snapshot variant remains.
    expect(intent.after['simple.beta.txt'], 'absent');
    expect(intent.after['simple.alpha.txt'], isNot('absent'));
  });

  test('roll-back restores an extra variant and removes the snapshot variant',
      () async {
    final s = await _variantScenario(tempDir, 'rollback-variants');
    final beforeSha = restoreMetadataDigest(s.before);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: beforeSha,
      metadataAfterSha256: restoreMetadataDigest(s.after),
    );
    // Published: main v1, alpha v1, beta removed.
    expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'alpha v1');
    expect(await File('${s.path}.simple.beta.txt').exists(), isFalse);

    await recoverProfileRestoreIntents(
      tempDir.path,
      readMetadataDigest: (_) async => beforeSha,
    );

    // Rolled back: main v2, alpha v2, beta restored.
    expect(await File(s.path).readAsString(), 'v2');
    expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'alpha v2');
    expect(await File('${s.path}.simple.beta.txt').readAsString(), 'beta v2');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
  });

  test('roll-forward removes an extra variant and installs the snapshot variant',
      () async {
    final s = await _variantScenario(tempDir, 'forward-variants');
    final afterSha = restoreMetadataDigest(s.after);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: restoreMetadataDigest(s.before),
      metadataAfterSha256: afterSha,
    );
    // Simulate a crash before the files finished publishing: the live set is
    // back at the original generation with the extra variant still present.
    await File(s.path).safeWriteAsBytes(_bytes('v2'));
    await File('${s.path}.xray.txt').safeWriteAsBytes(_bytes('xray v2'));
    await File('${s.path}.simple.alpha.txt').safeWriteAsBytes(_bytes('alpha v2'));
    await File('${s.path}.simple.beta.txt').safeWriteAsBytes(_bytes('beta v2'));

    await recoverProfileRestoreIntents(
      tempDir.path,
      readMetadataDigest: (_) async => afterSha,
    );

    expect(await File(s.path).readAsString(), 'v1');
    expect(await File('${s.path}.simple.alpha.txt').readAsString(), 'alpha v1');
    expect(await File('${s.path}.simple.beta.txt').exists(), isFalse);
    expect(await hasProfileRestoreIntent(s.path), isFalse);
  });

  test('recovery rolls back a crash-displaced main when the row is the original',
      () async {
    final s = await _scenario(tempDir, 'recover-before-displaced');
    final beforeSha = restoreMetadataDigest(s.before);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: beforeSha,
      metadataAfterSha256: restoreMetadataDigest(s.after),
    );
    expect(await File(s.path).readAsString(), 'v1');

    // Simulate the exact crash gap: begin displaced main to the journal and
    // installed the new bytes; a crash after the displace and before the
    // replacement landed leaves main absent (retained, never deleted).
    await File(s.path).rename('${s.path}.retained.crashed');
    expect(await File(s.path).exists(), isFalse);

    await recoverProfileRestoreIntents(
      tempDir.path,
      readMetadataDigest: (_) async => beforeSha,
    );

    expect(await File(s.path).readAsString(), 'v2');
    expect(await File('${s.path}.xray.txt').readAsString(), 'xray v2');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('recovery rolls forward a crash-displaced main when the row is restored',
      () async {
    final s = await _scenario(tempDir, 'recover-after-displaced');
    final afterSha = restoreMetadataDigest(s.after);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: restoreMetadataDigest(s.before),
      metadataAfterSha256: afterSha,
    );
    expect(await File(s.path).readAsString(), 'v1');

    await File(s.path).rename('${s.path}.retained.crashed');
    expect(await File(s.path).exists(), isFalse);

    await recoverProfileRestoreIntents(
      tempDir.path,
      readMetadataDigest: (_) async => afterSha,
    );

    expect(await File(s.path).readAsString(), 'v1');
    expect(await File('${s.path}.xray.txt').readAsString(), 'xray v1');
    expect(await hasProfileRestoreIntent(s.path), isFalse);
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('a concurrent live change during journaling aborts the restore fail-closed',
      () async {
    final s = await _scenario(tempDir, 'journal-race');
    final beforeSha = restoreMetadataDigest(s.before);
    final afterSha = restoreMetadataDigest(s.after);
    var dao = beforeSha;

    await expectLater(
      restoreProfileRollbackAtomic(
        s.path,
        s.snapshot,
        s.before,
        commitMetadata: () async => dao = afterSha,
        readMetadataDigest: () async => dao,
        rollbackMetadata: () async => dao = beforeSha,
        afterJournal: () async {
          // A concurrent refresh rewrites main after it was journaled but
          // before the restore publishes.
          await File(s.path).safeWriteAsBytes(_bytes('concurrent'));
        },
      ),
      throwsStateError,
    );

    // Fail-closed: nothing published, no intent or journal left, the
    // concurrent writer's bytes remain in place, and no metadata commit ran.
    expect(await File(s.path).readAsString(), 'concurrent');
    expect(dao, beforeSha);
    expect(await hasProfileRestoreIntent(s.path), isFalse);
    expect(await Directory(_journalPath(s.path)).exists(), isFalse);
  });

  test('recovery leaves the intent when a repaired main does not match the target',
      () async {
    final s = await _scenario(tempDir, 'recover-strict');
    final beforeSha = restoreMetadataDigest(s.before);

    await beginProfileRestore(
      s.path,
      s.snapshot,
      metadataBeforeSha256: beforeSha,
      metadataAfterSha256: restoreMetadataDigest(s.after),
    );

    await File(s.path).rename('${s.path}.retained.crashed');
    // Corrupt the journaled original so the rollback restores bytes that do
    // not match the intent's recorded before identity: strict verification
    // must then keep the intent and journal instead of retiring them.
    await File('${_journalPath(s.path)}/old.0').writeAsBytes(
      _bytes('tampered'),
      flush: true,
    );

    await expectLater(
      recoverProfileRestoreIntents(
        tempDir.path,
        readMetadataDigest: (_) async => beforeSha,
      ),
      throwsStateError,
    );

    expect(await hasProfileRestoreIntent(s.path), isTrue);
    expect(await Directory(_journalPath(s.path)).exists(), isTrue);
  });
}
