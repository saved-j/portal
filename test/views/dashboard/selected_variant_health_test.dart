import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/core/wireguard_import.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/app_paths.dart';
import '../../helpers/scratch_temp.dart';
import '../../helpers/test_profiles.dart';

SubscriptionVariant _variant(String id, int count, String ua) =>
    SubscriptionVariant(
      id: id,
      format: SimplePortalFormat.xray,
      userAgent: ua,
      serverCount: count,
    );

String _vless(String host, String name) =>
    'vless://3e1c25a7-1c2d-4cb4-bd12-e9e1305682ce@$host:443?type=ws#$name\n';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    tempDir = scratchTempDir('selected_variant_health_test');
    await useAppPaths(tempDir);
  });

  tearDownAll(() => trashDir(tempDir));

  Profile profile(int id) =>
      Profile.normal(url: 'https://example.invalid/b').copyWith(
        id: id,
        subscriptionVariants: [
          _variant('xray-0', 3, 'Happ/2.9.1'),
          _variant('xray-1', 9, 'v2rayNG/1.8.5'),
        ],
      );

  Future<FormatHealth> readHealth({
    required int profileId,
    required String variantId,
    bool writeSecondary = true,
    String secondaryBody = '',
    int primaryServers = 1,
  }) async {
    final main = await appPath.getProfilePath(profileId.toString());
    await File(main).parent.create(recursive: true);
    // Primary is always a valid, runnable document.
    await File('$main.xray.txt').writeAsString(
      List.generate(primaryServers, (i) => _vless('p$i.example', 'P$i')).join(),
    );
    if (writeSecondary) {
      await File('$main.simple.xray-1.txt').writeAsString(
        secondaryBody.isEmpty ? _vless('b.example', 'B') : secondaryBody,
      );
    }

    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile(profileId)])),
      ],
    );
    addTearDown(container.dispose);
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: null,
      simpleProfileId: profileId,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: variantId,
    ));
    return container.read(selectedModeHealthProvider(Mode.global).future);
  }

  test('the selected secondary variant body is the health source', () async {
    // Primary carries two servers; the selected secondary carries one. The
    // dashboard must read the selected document, not the primary.
    final health = await readHealth(
      profileId: 21,
      variantId: 'xray-1',
      primaryServers: 2,
      secondaryBody: _vless('b.example', 'B'),
    );

    expect(health.usable, isTrue);
    expect(health.serverCount, 1);
  });

  test(
    'a selected secondary whose file is missing reads as unusable',
    () async {
      final health = await readHealth(
        profileId: 22,
        variantId: 'xray-1',
        writeSecondary: false,
      );

      expect(health.usable, isFalse);
      expect(health.problem, FormatProblem.missing);
    },
  );

  test(
    'a selected secondary whose file is corrupt reads as unusable',
    () async {
      final health = await readHealth(
        profileId: 23,
        variantId: 'xray-1',
        secondaryBody: 'not a runnable document',
      );

      expect(health.usable, isFalse);
      expect(health.problem, isNotNull);
    },
  );

  test('a deleted selected variant is not borrowed from the primary', () async {
    final health = await readHealth(profileId: 24, variantId: 'xray-deleted');

    expect(health.usable, isFalse);
    expect(health.problem, FormatProblem.missing);
  });

  test('a selected WireGuard variant uses its own saved document', () async {
    const id = 25;
    final main = await appPath.getProfilePath('$id');
    await File(main).parent.create(recursive: true);
    await File(main).writeAsString(
      'proxies:\n  - name: M\n    type: ss\n    server: m.example\n'
      '    port: 443\n    cipher: aes-128-gcm\n    password: secret\n'
      'proxy-groups:\n  - name: GLOBAL\n    type: select\n'
      '    proxies: [M]\nrules:\n  - MATCH,GLOBAL\n',
    );
    final privateKey = base64Encode(List<int>.filled(32, 1));
    final publicKey = base64Encode(List<int>.filled(32, 2));
    final wg = wireGuardProfileYaml(
      '[Interface]\nPrivateKey = $privateKey\nAddress = 10.9.0.2/32\n'
      '[Peer]\nPublicKey = $publicKey\nEndpoint = wg.example:51820\n'
      'AllowedIPs = 0.0.0.0/0\n',
    );
    await File('$main.simple.wireguard-0.txt').writeAsString(wg);
    final p = Profile.normal(url: 'https://example.invalid/wg').copyWith(
      id: id,
      subscriptionVariants: [
        const SubscriptionVariant(
          id: 'wireguard-0',
          format: SimplePortalFormat.wireguard,
          userAgent: 'v2rayNG/1.8.5',
          serverCount: 1,
        ),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([p])),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(portalProfileSlotsProvider.notifier)
        .selectSimple(
          id,
          SimplePortalFormat.wireguard,
          variantId: 'wireguard-0',
        );
    final health = await container.read(
      selectedModeHealthProvider(Mode.global).future,
    );
    expect(health.usable, isTrue);
    expect(health.serverCount, 1);
  });
}
