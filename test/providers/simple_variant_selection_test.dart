import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_profiles.dart';

SubscriptionVariant _variant(String id, int count) => SubscriptionVariant(
  id: id,
  format: SimplePortalFormat.xray,
  userAgent: 'ua-$id',
  serverCount: count,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('portal profile slots carry the chosen Simple variant', () {
    test('selectSimple stores and clearSimple clears the variant id', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(portalProfileSlotsProvider.notifier);
      notifier.selectSimple(1, SimplePortalFormat.xray, variantId: 'xray-1');
      var slots = container.read(portalProfileSlotsProvider);
      expect(slots.simpleProfileId, 1);
      expect(slots.simpleProfileFormat, SimplePortalFormat.xray);
      expect(slots.simpleProfileVariantId, 'xray-1');

      notifier.clearSimple(1, SimplePortalFormat.xray);
      slots = container.read(portalProfileSlotsProvider);
      expect(slots.simpleProfileId, isNull);
      expect(slots.simpleProfileVariantId, isNull);
    });

    test('selectNetwork keeps the Simple variant id', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(portalProfileSlotsProvider.notifier);
      notifier.selectSimple(1, SimplePortalFormat.xray, variantId: 'xray-1');
      notifier.selectNetwork(2);
      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.networkProfileId, 2);
      expect(slots.simpleProfileId, 1);
      expect(slots.simpleProfileVariantId, 'xray-1');
    });

    test('forgetProfile clears the variant id for the forgotten profile', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(portalProfileSlotsProvider.notifier);
      notifier.selectSimple(1, SimplePortalFormat.xray, variantId: 'xray-1');
      notifier.forgetProfile(1);
      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.simpleProfileId, isNull);
      expect(slots.simpleProfileVariantId, isNull);
    });

    test('the Config round-trip keeps the variant id', () {
      const config = Config(
        themeProps: ThemeProps(),
        simpleProfileId: 1,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: 'xray-1',
      );
      final restored = Config.fromJson(
        jsonDecode(jsonEncode(config.toJson())) as Map<String, Object?>,
      );
      expect(restored.simpleProfileId, 1);
      expect(restored.simpleProfileFormat, SimplePortalFormat.xray);
      expect(restored.simpleProfileVariantId, 'xray-1');
    });
  });

  group('first-import default selection', () {
    test('chooses the greatest runnable variant without a manual choice', () {
      final profile = Profile.normal(url: 'https://example.invalid/sub')
          .copyWith(
            id: 7,
            subscriptionVariants: [
              _variant('xray-0', 3),
              _variant('xray-1', 9),
            ],
          );
      final container = ProviderContainer(
        overrides: [profilesProvider.overrideWith(() => TestProfiles())],
      );
      addTearDown(container.dispose);
      final action = container.read(profilesActionProvider.notifier);

      action.selectDefaultSimpleVariantForTesting(profile);

      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.simpleProfileId, 7);
      expect(slots.simpleProfileVariantId, 'xray-1');
    });

    test('a larger WireGuard variant becomes the first-import default', () {
      final profile = Profile.normal(url: 'https://example.invalid/sub')
          .copyWith(
            id: 77,
            subscriptionVariants: [
              _variant('xray-0', 3),
              const SubscriptionVariant(
                id: 'wireguard-0',
                format: SimplePortalFormat.wireguard,
                userAgent: 'WireGuard/1.0',
                serverCount: 7,
              ),
            ],
          );
      final container = ProviderContainer(
        overrides: [profilesProvider.overrideWith(() => TestProfiles())],
      );
      addTearDown(container.dispose);
      container
          .read(profilesActionProvider.notifier)
          .selectDefaultSimpleVariantForTesting(profile);
      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.simpleProfileId, 77);
      expect(slots.simpleProfileFormat, SimplePortalFormat.wireguard);
      expect(slots.simpleProfileVariantId, 'wireguard-0');
    });

    test('never overrides a manual choice already made', () {
      final profile = Profile.normal(url: 'https://example.invalid/sub')
          .copyWith(
            id: 8,
            subscriptionVariants: [
              _variant('xray-0', 3),
              _variant('xray-1', 9),
            ],
          );
      final container = ProviderContainer(
        overrides: [profilesProvider.overrideWith(() => TestProfiles())],
      );
      addTearDown(container.dispose);
      container
          .read(portalProfileSlotsProvider.notifier)
          .selectSimple(9, SimplePortalFormat.xray, variantId: 'xray-0');
      final action = container.read(profilesActionProvider.notifier);

      action.selectDefaultSimpleVariantForTesting(profile);

      final slots = container.read(portalProfileSlotsProvider);
      expect(slots.simpleProfileId, 9);
      expect(slots.simpleProfileVariantId, 'xray-0');
    });
  });

  group('SetupAction reads the selected variant body', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = scratchTempDir('simple_variant_selection_test');
      await useAppPaths(tempDir);
    });

    tearDownAll(() => trashDir(tempDir));

    Future<String?> readSelectedBody({
      required int profileId,
      required String selectedVariantId,
    }) async {
      final profile = Profile.normal(url: 'https://example.invalid/sub')
          .copyWith(
            id: profileId,
            subscriptionVariants: [
              _variant(ProfileExtension.primaryXrayVariantId, 3),
              _variant('xray-1', 9),
            ],
          );
      final main = await appPath.getProfilePath(profileId.toString());
      await File(main).parent.create(recursive: true);
      await File('$main.xray.txt').writeAsString('PRIMARY BODY');
      await File('$main.simple.xray-1.txt').writeAsString('SECONDARY BODY');

      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          setupActionProvider.overrideWith(SetupAction.new),
        ],
      );
      addTearDown(container.dispose);
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: null,
        simpleProfileId: profile.id,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: selectedVariantId,
      ));

      final action = container.read(setupActionProvider.notifier);
      return action.selectedSimpleBodyForTesting();
    }

    test('the chosen variant document is read on next start', () async {
      expect(
        await readSelectedBody(profileId: 41, selectedVariantId: 'xray-1'),
        'SECONDARY BODY',
      );
    });

    test('the primary variant is read when chosen', () async {
      expect(
        await readSelectedBody(
          profileId: 42,
          selectedVariantId: ProfileExtension.primaryXrayVariantId,
        ),
        'PRIMARY BODY',
      );
    });

    test('a deleted variant is not borrowed for the next start', () async {
      expect(
        await readSelectedBody(profileId: 43, selectedVariantId: 'xray-gone'),
        isNull,
      );
    });

    test('server rows use the same selected variant as the next start', () async {
      final profile = Profile.normal(url: 'https://example.invalid/sub')
          .copyWith(
            id: 44,
            subscriptionVariants: [
              _variant(ProfileExtension.primaryXrayVariantId, 1),
              _variant('xray-1', 2),
            ],
          );
      final base = jsonDecode(
        File('test/fixtures/xray_happ.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final primary = {...base, 'remarks': 'Primary'};
      final secondary = [
        {...base, 'remarks': 'Second'},
        {...base, 'remarks': 'Third'},
      ];
      final main = await appPath.getProfilePath(profile.id.toString());
      await File(main).parent.create(recursive: true);
      await File('$main.xray.txt').writeAsString(jsonEncode(primary));
      final selectedBody = jsonEncode(secondary);
      await File('$main.simple.xray-1.txt').writeAsString(selectedBody);

      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          setupActionProvider.overrideWith(SetupAction.new),
        ],
      );
      addTearDown(container.dispose);
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: null,
        simpleProfileId: profile.id,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: 'xray-1',
      ));

      expect(
        await container
            .read(setupActionProvider.notifier)
            .selectedSimpleBodyForTesting(),
        selectedBody,
      );
      final rows = await container.read(xrayServersProvider.future);
      expect(rows.map((server) => server.name), ['Second', 'Third']);
      expect(rows.first.config, secondary.first);
    });
  });
}
