import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_profiles.dart';

Profile _profile(int id) => Profile(
  id: id,
  type: ProfileType.url,
  url: 'https://example.invalid/subscription/$id',
  label: 'Subscription $id',
  autoUpdateDuration: Duration.zero,
);

void main() {
  test('mode changes use the subscription chosen for that mode', () {
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(
          () => TestProfiles([_profile(11), _profile(22)]),
        ),
        safeModeProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    container.read(currentProfileIdProvider.notifier).value = 11;
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 11,
      simpleProfileId: 22,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    final setup = container.read(setupActionProvider.notifier);

    setup.changeMode(Mode.global);
    expect(container.read(patchClashConfigProvider).mode, Mode.global);
    expect(container.read(currentProfileProvider)?.id, 22);

    setup.changeMode(Mode.rule);
    expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    expect(container.read(currentProfileProvider)?.id, 11);
  });

  test(
    'Network mode is unavailable without a chosen Mihomo subscription',
    () async {
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([_profile(22)])),
          safeModeProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      container.read(currentProfileIdProvider.notifier).value = 22;
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.global));
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: null,
        simpleProfileId: 22,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));

      final result = await container
          .read(setupActionProvider.notifier)
          .pickMode(Mode.rule);
      expect(result.ok, isFalse);
      expect(container.read(patchClashConfigProvider).mode, Mode.global);
      expect(container.read(currentProfileIdProvider), 22);
    },
  );

  test(
    'Simple mode is unavailable without a selected compatible subscription',
    () async {
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([_profile(11)])),
          safeModeProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      container.read(currentProfileIdProvider.notifier).value = 11;
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 11,
        simpleProfileId: null,
        simpleProfileFormat: null,
        simpleProfileVariantId: null,
      ));

      final result = await container
          .read(setupActionProvider.notifier)
          .pickMode(Mode.global);
      expect(result.ok, isFalse);
      expect(container.read(patchClashConfigProvider).mode, Mode.rule);
      expect(container.read(currentProfileIdProvider), 11);
    },
  );

  test(
    'mode switch refuses a slot whose subscription has disappeared',
    () async {
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([_profile(11)])),
          safeModeProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      container.read(currentProfileIdProvider.notifier).value = 11;
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 11,
        simpleProfileId: 22,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));

      final result = await container
          .read(setupActionProvider.notifier)
          .pickMode(Mode.global);
      expect(result.ok, isFalse);
      expect(container.read(currentProfileIdProvider), 11);
      expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    },
  );

  test('direct mode changes cannot enter Simple without its own slot', () {
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([_profile(11)])),
        safeModeProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    container.read(currentProfileIdProvider.notifier).value = 11;
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 11,
      simpleProfileId: null,
      simpleProfileFormat: null,
      simpleProfileVariantId: null,
    ));

    container.read(setupActionProvider.notifier).changeMode(Mode.global);
    expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    expect(container.read(currentProfileIdProvider), 11);
  });

  test('direct mode changes cannot enter Network without a Mihomo slot', () {
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([_profile(22)])),
        safeModeProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    container.read(currentProfileIdProvider.notifier).value = 22;
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: null,
      simpleProfileId: 22,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));

    container.read(setupActionProvider.notifier).changeMode(Mode.rule);
    expect(container.read(patchClashConfigProvider).mode, Mode.global);
    expect(container.read(currentProfileIdProvider), 22);
  });
}
