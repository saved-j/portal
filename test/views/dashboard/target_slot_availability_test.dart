import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/path.dart';
import 'package:fl_clash/core/subscription_health.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/app_paths.dart';
import '../../helpers/test_profiles.dart';

void main() {
  test('no mode is offered from stale documents when no subscription slot is selected', () async {
    final container = ProviderContainer(overrides: [
      engineFormatStatusProvider.overrideWith(
        (ref) async => (status: EngineFormatStatus.ok, reason: ''),
      ),
      xrayServersProvider.overrideWith(
        (ref) async => const <XrayServerConfig>[],
      ),
    ]);
    addTearDown(container.dispose);
    await container.read(engineFormatStatusProvider.future);
    final availability = container.read(portalAvailabilityProvider);
    expect(availability.engine.available, isFalse);
    expect(availability.xray.available, isFalse);
  });

  test('Network A does not disable the separately selected X-Ray B', () async {
    final container = ProviderContainer(
      overrides: [
        engineFormatStatusProvider.overrideWith(
          (ref) async => (status: EngineFormatStatus.ok, reason: ''),
        ),
        xrayServersProvider.overrideWith(
          (ref) async => const <XrayServerConfig>[],
        ),
        selectedModeHealthProvider(
          Mode.rule,
        ).overrideWith((ref) async => const FormatHealth(1, null)),
        selectedModeHealthProvider(
          Mode.global,
        ).overrideWith((ref) async => const FormatHealth(2, null)),
      ],
    );
    addTearDown(container.dispose);
    container.read(currentProfileIdProvider.notifier).value = 1;
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 1,
      simpleProfileId: 2,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    await container.read(selectedModeHealthProvider(Mode.rule).future);
    await container.read(selectedModeHealthProvider(Mode.global).future);
    final availability = container.read(portalAvailabilityProvider);
    expect(availability.engine.available, isTrue);
    expect(availability.xray.available, isTrue);
  });

  test(
    'a Simple-only subscription cannot borrow a previous Mihomo document',
    () async {
      final container = ProviderContainer(
        overrides: [
          engineFormatStatusProvider.overrideWith(
            (ref) async => (status: EngineFormatStatus.ok, reason: ''),
          ),
          xrayServersProvider.overrideWith(
            (ref) async => const <XrayServerConfig>[],
          ),
          selectedModeHealthProvider(Mode.rule).overrideWith(
            (ref) async => const FormatHealth(0, FormatProblem.missing),
          ),
          selectedModeHealthProvider(
            Mode.global,
          ).overrideWith((ref) async => const FormatHealth(2, null)),
        ],
      );
      addTearDown(container.dispose);
      container.read(currentProfileIdProvider.notifier).value = 1;
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: null,
        simpleProfileId: 2,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      await container.read(selectedModeHealthProvider(Mode.rule).future);
      await container.read(selectedModeHealthProvider(Mode.global).future);
      final availability = container.read(portalAvailabilityProvider);
      expect(availability.engine.available, isFalse);
      expect(availability.engine.reason, 'portal-network-subscription-required');
      expect(availability.xray.available, isTrue);
    },
  );

  test(
    'saved X-Ray body from B enables Simple while current A has no X-Ray',
    () async {
      final scratch = Platform.environment['TMPDIR'];
      if (scratch == null) throw StateError('TMPDIR is required for this test');
      final root = await Directory(scratch).createTemp('portal-target-format-');
      await useAppPaths(root);
      final first = Profile.normal(
        url: 'https://example.invalid/a',
      ).copyWith(id: 1);
      final second = Profile.normal(
        url: 'https://example.invalid/b',
      ).copyWith(id: 2);
      final a = File(await appPath.getProfilePath('1'));
      await a.parent.create(recursive: true);
      await a.writeAsString('''
proxies:
  - name: Network A
    type: vless
    server: a.example.invalid
    port: 443
    uuid: 00000000-0000-0000-0000-000000000000
rules:
  - MATCH,Network A
''');
      final b = File('${await appPath.getProfilePath('2')}.xray.txt');
      await b.writeAsString(
        jsonEncode({
          'outbounds': [
            {
              'tag': 'Simple B',
              'protocol': 'vless',
              'settings': {
                'vnext': [
                  {
                    'address': 'b.example.invalid',
                    'port': 443,
                    'users': [
                      {'id': '00000000-0000-0000-0000-000000000000'},
                    ],
                  },
                ],
              },
            },
          ],
        }),
      );
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([first, second])),
        ],
      );
      addTearDown(container.dispose);
      container.listen(currentProfileIdProvider, (_, _) {});
      container.read(currentProfileIdProvider.notifier).value = 1;
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 1,
        simpleProfileId: 2,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      final engine = await container.read(
        selectedModeHealthProvider(Mode.rule).future,
      );
      final xray = await container.read(
        selectedModeHealthProvider(Mode.global).future,
      );
      expect(engine.usable, isTrue);
      expect(xray.usable, isTrue);
      expect(container.read(currentProfileIdProvider), 1);
    },
  );
}
