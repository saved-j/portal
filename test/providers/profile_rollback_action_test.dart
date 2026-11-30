import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/profile_rollback.dart';
import 'package:fl_clash/core/profile_rollback_rotation.dart';
import 'package:fl_clash/database/database.dart' as db;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_profiles.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// Records the re-apply the restore must trigger only after a full success.
class _RecordingRollbackSetupAction extends SetupAction {
  int applyDebounceCount = 0;
  int reapplyCount = 0;

  @override
  void applyProfileDebounce({bool silence = false, bool force = false}) {
    applyDebounceCount++;
  }

  @override
  Future<bool> reapplyPortalDocument() async {
    reapplyCount++;
    return true;
  }
}

/// A profile store that persists to the real database, so the restore
/// coordinator's DAO read-back sees what the awaited commit actually wrote.
class _DbProfiles extends TestProfiles {
  _DbProfiles(super.initial);

  @override
  Future<void> putAwaiting(Profile profile) async {
    put(profile);
    await db.database.profiles.put(profile.toCompanion());
  }
}

/// A profile store whose awaited commit fails: the metadata write never lands.
class _FailingProfiles extends TestProfiles {
  _FailingProfiles(super.initial);

  @override
  Future<void> putAwaiting(Profile profile) async {
    throw StateError('synthetic metadata commit failure');
  }
}

/// Opens an in-memory database and seeds it with [live].
Future<db.Database> _seedDatabase(Profile live) async {
  final testDb = db.Database(NativeDatabase.memory());
  db.database = testDb;
  await testDb.profiles.put(live.toCompanion());
  return testDb;
}

/// Writes a live generation and snapshots it, then moves the live file on and
/// resolves the rotation, leaving a snapshot of [snapshotLabel]/[snapshotUrl].
Future<
  ({int id, String path, Profile live})
>
_prepare({
  required Directory root,
  required String snapshotLabel,
  required String snapshotUrl,
}) async {
  final base = Profile.normal(label: snapshotLabel, url: snapshotUrl);
  final id = base.id;
  final path = await appPath.getProfilePath(id.toString());
  await File(path).safeWriteAsBytes(_bytes('v1'));
  await snapshotProfileRollback(
    base,
    path,
    nextFiles: (main: _bytes('v2'), xray: null, endpoints: null),
    connectedAt: DateTime(2026, 11, 11, 12, 30),
  );
  await File(path).safeWriteAsBytes(_bytes('v2'));
  await recoverRollbackRotations(await appPath.profilesPath);
  final live = base.copyWith(
    label: 'Broken',
    url: 'https://sub.example.invalid/broken',
    lastUpdateDate: DateTime(2026, 11, 20),
  );
  return (id: id, path: path, live: live);
}

ProviderContainer _container(
  Profile live,
  int currentId,
  _RecordingRollbackSetupAction setup,
  Profiles profiles,
) {
  return ProviderContainer(
    overrides: [
      currentProfileIdProvider.overrideWithBuild((_, _) => currentId),
      profilesProvider.overrideWith(() => profiles),
      setupActionProvider.overrideWith(() => setup),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rollbackProfile returns false when there is no snapshot', () async {
    final root = scratchTempDir('rollback_action_none_');
    addTearDown(() => trashDir(root));
    await useAppPaths(root);
    final profile = Profile.normal(label: 'p');
    final setup = _RecordingRollbackSetupAction();
    final container = _container(profile, profile.id, setup, TestProfiles([profile]));
    addTearDown(container.dispose);

    final action = container.read(profilesActionProvider.notifier);
    expect(await action.rollbackProfile(profile.id), isFalse);
    expect(setup.applyDebounceCount, 0);
    expect(setup.reapplyCount, 0);
  });

  test('rollbackProfile restores files and metadata and re-applies', () async {
    final root = scratchTempDir('rollback_action_ok_');
    addTearDown(() => trashDir(root));
    await useAppPaths(root);
    final prepared = await _prepare(
      root: root,
      snapshotLabel: 'Working',
      snapshotUrl: 'https://sub.example.invalid/working',
    );
    final testDb = await _seedDatabase(prepared.live);
    addTearDown(testDb.close);
    final setup = _RecordingRollbackSetupAction();
    final container = _container(
      prepared.live,
      prepared.id,
      setup,
      _DbProfiles([prepared.live]),
    );
    addTearDown(container.dispose);

    final action = container.read(profilesActionProvider.notifier);
    expect(await action.rollbackProfile(prepared.id), isTrue);

    expect(await File(prepared.path).readAsString(), 'v1');
    final restored = container.read(profilesProvider).single;
    expect(restored.label, 'Working');
    expect(restored.url, 'https://sub.example.invalid/working');
    expect(setup.applyDebounceCount, 1);
    expect(setup.reapplyCount, 1);
  });

  test('rollbackProfile failure does not switch the live route', () async {
    final root = scratchTempDir('rollback_action_fail_');
    addTearDown(() => trashDir(root));
    await useAppPaths(root);
    final prepared = await _prepare(
      root: root,
      snapshotLabel: 'Working',
      snapshotUrl: 'https://sub.example.invalid/working',
    );
    // Corrupt the snapshot: integrity must fail closed before any file is
    // touched and before any re-apply.
    await File('${prepared.path}.rollback/main').writeAsString('tampered');
    final testDb = await _seedDatabase(prepared.live);
    addTearDown(testDb.close);
    final setup = _RecordingRollbackSetupAction();
    final container = _container(
      prepared.live,
      prepared.id,
      setup,
      _DbProfiles([prepared.live]),
    );
    addTearDown(container.dispose);

    final action = container.read(profilesActionProvider.notifier);
    expect(await action.rollbackProfile(prepared.id), isFalse);

    expect(await File(prepared.path).readAsString(), 'v2');
    final state = container.read(profilesProvider).single;
    expect(state.label, 'Broken');
    expect(setup.applyDebounceCount, 0);
    expect(setup.reapplyCount, 0);
  });

  test('a failed metadata commit rolls the files back and keeps the route',
      () async {
    final root = scratchTempDir('rollback_action_db_fail_');
    addTearDown(() => trashDir(root));
    await useAppPaths(root);
    final prepared = await _prepare(
      root: root,
      snapshotLabel: 'Working',
      snapshotUrl: 'https://sub.example.invalid/working',
    );
    final testDb = await _seedDatabase(prepared.live);
    addTearDown(testDb.close);
    final setup = _RecordingRollbackSetupAction();
    final container = _container(
      prepared.live,
      prepared.id,
      setup,
      _FailingProfiles([prepared.live]),
    );
    addTearDown(container.dispose);

    final action = container.read(profilesActionProvider.notifier);
    expect(await action.rollbackProfile(prepared.id), isFalse);

    // The files were published and then rolled back; the metadata write never
    // landed, so both stores still describe the original generation.
    expect(await File(prepared.path).readAsString(), 'v2');
    final state = container.read(profilesProvider).single;
    expect(state.label, 'Broken');
    expect(state.url, 'https://sub.example.invalid/broken');
    expect(setup.applyDebounceCount, 0);
    expect(setup.reapplyCount, 0);
  });

  test('restore reproduces variants and device-header metadata', () async {
    final root = scratchTempDir('rollback_action_variants_');
    addTearDown(() => trashDir(root));
    await useAppPaths(root);
    const variant = SubscriptionVariant(
      id: 'wireguard-0',
      format: SimplePortalFormat.wireguard,
      userAgent: 'ua',
      serverCount: 2,
    );
    final base = Profile.normal(
      label: 'Working',
      url: 'https://sub.example.invalid/working',
    ).copyWith(sendDeviceHeaders: false, subscriptionVariants: [variant]);
    final id = base.id;
    final path = await appPath.getProfilePath(id.toString());
    await File(path).safeWriteAsBytes(_bytes('v1'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v1'));
    await snapshotProfileRollback(
      base,
      path,
      nextFiles: (main: _bytes('v2'), xray: null, endpoints: null),
      nextVariants: {'wireguard-0': _bytes('wg v2')},
      connectedAt: DateTime(2026, 11, 11, 12, 30),
    );
    await File(path).safeWriteAsBytes(_bytes('v2'));
    await File('$path.simple.wireguard-0.txt').safeWriteAsBytes(_bytes('wg v2'));
    await recoverRollbackRotations(await appPath.profilesPath);
    final live = base.copyWith(
      label: 'Broken',
      url: 'https://sub.example.invalid/broken',
      sendDeviceHeaders: true,
      subscriptionVariants: const [],
    );
    final testDb = await _seedDatabase(live);
    addTearDown(testDb.close);
    final setup = _RecordingRollbackSetupAction();
    final container = _container(live, id, setup, _DbProfiles([live]));
    addTearDown(container.dispose);

    final action = container.read(profilesActionProvider.notifier);
    expect(await action.rollbackProfile(id), isTrue);

    expect(await File(path).readAsString(), 'v1');
    expect(await File('$path.simple.wireguard-0.txt').readAsString(), 'wg v1');
    final restored = container.read(profilesProvider).single;
    expect(restored.label, 'Working');
    expect(restored.sendDeviceHeaders, isFalse);
    expect(restored.subscriptionVariants, [variant]);
    expect(setup.applyDebounceCount, 1);
    expect(setup.reapplyCount, 1);
  });
}
