import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_profiles.dart';

/// A full engine document, or a WireGuard-shaped body with no routing rules.
String _engine({bool withRules = true}) =>
    'proxies:\n'
    '  - name: n\n'
    '    type: ss\n'
    '    server: 1.1.1.1\n'
    '    port: 443\n'
    '    cipher: aes-128-gcm\n'
    '    password: secret\n'
    'proxy-groups:\n'
    '  - name: GLOBAL\n'
    '    type: select\n'
    '    proxies: [n]\n'
    '${withRules ? 'rules:\n  - MATCH,GLOBAL\n' : ''}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = scratchTempDir('network_slot_autoassign_test');
    await useAppPaths(tempDir);
  });

  tearDownAll(() => trashDir(tempDir));

  Profile profile(int id) => Profile.normal(
    label: 'profile $id',
    url: 'https://example.invalid/subscription/$id',
    sendDeviceHeaders: false,
  ).copyWith(id: id);

  Future<void> writeMain(Profile profile, String body) async {
    final path = await appPath.getProfilePath(profile.id.toString());
    await File(path).parent.create(recursive: true);
    await File(path).writeAsString(body);
  }

  ProviderContainer newContainer() {
    final container = ProviderContainer(
      overrides: [profilesProvider.overrideWith(() => TestProfiles())],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('a healthy engine document claims the free Network slot', () async {
    final imported = profile(31);
    await writeMain(imported, _engine());
    final container = newContainer();

    await container
        .read(profilesActionProvider.notifier)
        .selectDefaultNetworkProfileForTesting(imported);

    final slots = container.read(portalProfileSlotsProvider);
    expect(slots.networkProfileId, 31);
    // The Simple default stays the separate, existing assignment.
    expect(slots.simpleProfileId, isNull);
  });

  test('a manual Network choice is never overridden', () async {
    final imported = profile(32);
    await writeMain(imported, _engine());
    final container = newContainer();
    container.read(portalProfileSlotsProvider.notifier).selectNetwork(99);

    await container
        .read(profilesActionProvider.notifier)
        .selectDefaultNetworkProfileForTesting(imported);

    expect(container.read(portalProfileSlotsProvider).networkProfileId, 99);
  });

  test('a document without routing rules leaves the Network slot free',
      () async {
    final imported = profile(33);
    await writeMain(imported, _engine(withRules: false));
    final container = newContainer();

    await container
        .read(profilesActionProvider.notifier)
        .selectDefaultNetworkProfileForTesting(imported);

    expect(container.read(portalProfileSlotsProvider).networkProfileId, isNull);
  });

  test('a later import into a non-empty library leaves a free slot free',
      () async {
    final imported = profile(35);
    await writeMain(imported, _engine());
    final container = newContainer();

    await container
        .read(profilesActionProvider.notifier)
        .selectDefaultNetworkProfileForTesting(
          imported,
          libraryWasEmpty: false,
        );

    // A null slot after the first import may be a deliberate clear: never
    // resurrect it from a later import.
    expect(container.read(portalProfileSlotsProvider).networkProfileId, isNull);
  });

  test('a missing saved file leaves the Network slot free', () async {
    final imported = profile(34);
    final container = newContainer();

    await container
        .read(profilesActionProvider.notifier)
        .selectDefaultNetworkProfileForTesting(imported);

    expect(container.read(portalProfileSlotsProvider).networkProfileId, isNull);
  });
}
