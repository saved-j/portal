import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
  });

  group('AppSetting provider', () {
    test('default value is defaultAppSettingProps', () {
      final value = container.read(appSettingProvider);
      expect(value.onlyStatisticsProxy, false);
      expect(value.autoLaunch, false);
      expect(value.closeConnections, true);
      expect(value.tabAnimation, TabAnimation.fade);
    });

    test('can update state', () {
      container
          .read(appSettingProvider.notifier)
          .update((_) => const AppSettingProps(autoLaunch: true));
      final value = container.read(appSettingProvider);
      expect(value.autoLaunch, true);
    });
  });

  group('WindowSetting provider', () {
    test('default value has zero dimensions', () {
      final value = container.read(windowSettingProvider);
      expect(value.width, 0);
      expect(value.height, 0);
    });

    test('can update state', () {
      container
          .read(windowSettingProvider.notifier)
          .update((_) => const WindowProps(width: 1024, height: 768));
      final value = container.read(windowSettingProvider);
      expect(value.width, 1024);
      expect(value.height, 768);
    });
  });

  group('VpnSetting provider', () {
    test('default value has enable true', () {
      final value = container.read(vpnSettingProvider);
      expect(value.enable, true);
      expect(value.systemProxy, false);
    });

    test('can update state', () {
      container
          .read(vpnSettingProvider.notifier)
          .update((_) => const VpnProps(enable: false));
      expect(container.read(vpnSettingProvider).enable, false);
    });
  });

  group('NetworkSetting provider', () {
    test('default values', () {
      final value = container.read(networkSettingProvider);
      expect(value.systemProxy, false);
      expect(value.bypassDomain, defaultBypassDomain);
    });

    test('can update state', () {
      container
          .read(networkSettingProvider.notifier)
          .update((_) => const NetworkProps(systemProxy: false));
      expect(container.read(networkSettingProvider).systemProxy, false);
    });
  });

  group('ThemeSetting provider', () {
    test('default value is dark mode', () {
      final value = container.read(themeSettingProvider);
      expect(value.primaryColor, null);
    });

    test('can update state', () {
      container
          .read(themeSettingProvider.notifier)
          .update((_) => const ThemeProps(primaryColor: 0xFF123456));
      expect(container.read(themeSettingProvider).primaryColor, 0xFF123456);
    });
  });

  group('CurrentProfileId provider', () {
    test('default is null', () {
      expect(container.read(currentProfileIdProvider), null);
    });

    test('can set profile id', () {
      container.read(currentProfileIdProvider.notifier).update((_) => 42);
      expect(container.read(currentProfileIdProvider), 42);
    });
  });

  group('DavSetting provider', () {
    test('default is null', () {
      expect(container.read(davSettingProvider), null);
    });

    test('can update WebDAV settings', () {
      const davProps = DAVProps(
        uri: 'https://dav.example.com',
        user: 'user',
        password: 'secret',
      );

      container.read(davSettingProvider.notifier).update((_) => davProps);

      expect(container.read(davSettingProvider), davProps);
      expect(container.read(configProvider).davProps?.password, 'secret');
    });
  });

  group('ExcludeSSIDs provider', () {
    test('reorders with final insertion index semantics', () {
      container
          .read(excludeSSIDsProvider.notifier)
          .update((_) => ['Home', 'Office', 'Cafe', 'Hotel']);

      container.read(excludeSSIDsProvider.notifier).update((value) {
        return value.copyAndReorder(1, 3);
      });

      expect(container.read(excludeSSIDsProvider), [
        'Home',
        'Cafe',
        'Hotel',
        'Office',
      ]);
    });
  });

  group('HotKeyActions provider', () {
    test('default is empty list', () {
      expect(container.read(hotKeyActionsProvider), isEmpty);
    });

    test('can update hotkey actions', () {
      const actions = [
        HotKeyAction(
          action: HotAction.start,
          key: 1,
          modifiers: {KeyboardModifier.control},
        ),
      ];

      container.read(hotKeyActionsProvider.notifier).update((_) => actions);

      expect(container.read(hotKeyActionsProvider), actions);
    });
  });

  group('ProxiesStyleSetting provider', () {
    test('default values', () {
      final value = container.read(proxiesStyleSettingProvider);
      expect(value.type, ProxiesType.list);
    });

    test('can update state', () {
      container
          .read(proxiesStyleSettingProvider.notifier)
          .update(
            (_) => const ProxiesStyleProps(sortType: ProxiesSortType.delay),
          );
      expect(
        container.read(proxiesStyleSettingProvider).sortType,
        ProxiesSortType.delay,
      );
    });
  });

  group('configProvider (composite)', () {
    test('composes all sub-providers with defaults', () {
      final config = container.read(configProvider);
      expect(config.appSettingProps.onlyStatisticsProxy, false);
      expect(config.windowProps.width, 0);
      expect(config.vpnProps.enable, true);
      expect(config.networkProps.systemProxy, false);
      expect(config.currentProfileId, null);
      expect(config.hotKeyActions, isEmpty);
      expect(config.patchClashConfig, const PatchClashConfig());
      expect(config.excludeSSIDs, isEmpty);
    });

    test('reflects updated sub-provider values', () {
      container.read(currentProfileIdProvider.notifier).update((_) => 99);
      container
          .read(patchClashConfigProvider.notifier)
          .update((_) => const PatchClashConfig(mixedPort: 7890));
      container
          .read(excludeSSIDsProvider.notifier)
          .update((_) => ['Office Wi-Fi']);

      final config = container.read(configProvider);
      expect(config.currentProfileId, 99);
      expect(config.patchClashConfig.mixedPort, 7890);
      expect(config.excludeSSIDs, ['Office Wi-Fi']);
    });
  });

  group('boot mode reconciliation', () {
    test('legacy selected profile migrates to a compatible remaining subscription', () async {
      final profiles = [
        Profile.normal(url: 'https://example.invalid/old').copyWith(id: 11),
        Profile.normal(url: 'https://example.invalid/simple').copyWith(id: 22),
      ];
      container.read(currentProfileIdProvider.notifier).value = 11;
      await migrateLegacyPortalSlots(container, profiles, (profile) async => (
        network: false,
        simple: profile.id == 22 ? SimplePortalFormat.xray : null,
      ));
      reconcilePortalMode(container, profiles.map((profile) => profile.id));
      expect(container.read(portalProfileSlotsProvider).simpleProfileId, 22);
      expect(container.read(portalProfileSlotsProvider).networkProfileId, isNull);
      expect(container.read(patchClashConfigProvider).mode, Mode.global);
      expect(container.read(currentProfileIdProvider), 22);
    });

    test('a surviving Simple slot replaces a stale saved Network mode and legacy ID', () {
      container.read(currentProfileIdProvider.notifier).value = 11;
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 11,
        simpleProfileId: 22,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      container.read(patchClashConfigProvider.notifier).update(
        (config) => config.copyWith(mode: Mode.rule),
      );

      reconcilePortalMode(container, [22]);

      expect(container.read(patchClashConfigProvider).mode, Mode.global);
      expect(container.read(currentProfileIdProvider), 22);
    });
  });

  group('writeConfig', () {
    test('choosing another Simple subscription never switches the active core', () {
      final ref = container.read(Provider<Ref>((ref) => ref));
      writeConfig(
        ref,
        const Config(
          themeProps: ThemeProps(),
          currentProfileId: 11,
          networkProfileId: 11,
          simpleProfileId: 11,
          simpleProfileFormat: SimplePortalFormat.xray,
          simpleProfileVariantId: null,
        ),
      );
      container.read(portalProfileSlotsProvider.notifier).selectSimple(
        22,
        SimplePortalFormat.xray,
      );
      final saved = container.read(configProvider);
      expect(saved.networkProfileId, 11);
      expect(saved.simpleProfileId, 22);
      expect(saved.simpleProfileFormat, SimplePortalFormat.xray);
      expect(saved.currentProfileId, 11);
    });

    test('choosing Network subscription leaves the Simple slot and core intact', () {
      final ref = container.read(Provider<Ref>((ref) => ref));
      writeConfig(
        ref,
        const Config(
          themeProps: ThemeProps(),
          currentProfileId: 22,
          networkProfileId: 11,
          simpleProfileId: 22,
          simpleProfileFormat: SimplePortalFormat.xray,
          simpleProfileVariantId: null,
        ),
      );
      container.read(portalProfileSlotsProvider.notifier).selectNetwork(33);
      final saved = container.read(configProvider);
      expect(saved.networkProfileId, 33);
      expect(saved.simpleProfileId, 22);
      expect(saved.simpleProfileFormat, SimplePortalFormat.xray);
      expect(saved.currentProfileId, 22);
    });

    test('deleting a dual-format subscription clears both slots', () {
      final ref = container.read(Provider<Ref>((ref) => ref));
      writeConfig(
        ref,
        const Config(
          themeProps: ThemeProps(),
          currentProfileId: 11,
          networkProfileId: 11,
          simpleProfileId: 11,
          simpleProfileFormat: SimplePortalFormat.xray,
          simpleProfileVariantId: null,
        ),
      );
      container.read(portalProfileSlotsProvider.notifier).forgetProfile(11);
      final saved = container.read(configProvider);
      expect(saved.networkProfileId, isNull);
      expect(saved.simpleProfileId, isNull);
      expect(saved.simpleProfileFormat, isNull);
    });

    test('deleting the Network subscription preserves the separate Simple slot', () {
      final ref = container.read(Provider<Ref>((ref) => ref));
      writeConfig(
        ref,
        const Config(
          themeProps: ThemeProps(),
          currentProfileId: 11,
          networkProfileId: 11,
          simpleProfileId: 22,
          simpleProfileFormat: SimplePortalFormat.xray,
          simpleProfileVariantId: null,
        ),
      );
      container.read(portalProfileSlotsProvider.notifier).forgetProfile(11);
      final saved = container.read(configProvider);
      expect(saved.networkProfileId, isNull);
      expect(saved.simpleProfileId, 22);
      expect(saved.simpleProfileFormat, SimplePortalFormat.xray);
    });

    test('restores distinct portal slots without replacing the active profile', () {
      final ref = container.read(Provider<Ref>((ref) => ref));
      writeConfig(
        ref,
        const Config(
          themeProps: ThemeProps(),
          currentProfileId: 11,
          networkProfileId: 11,
          simpleProfileId: 22,
          simpleProfileFormat: SimplePortalFormat.xray,
          simpleProfileVariantId: null,
        ),
      );
      final saved = container.read(configProvider);
      expect(saved.networkProfileId, 11);
      expect(saved.simpleProfileId, 22);
      expect(saved.simpleProfileFormat, SimplePortalFormat.xray);
      expect(saved.currentProfileId, 11);
    });

    test('restores an open controller with the secret it was given', () {
      final ref = container.read(Provider<Ref>((ref) => ref));

      writeConfig(
        ref,
        const Config(
          themeProps: ThemeProps(),
          patchClashConfig: PatchClashConfig(
            externalController: '127.0.0.1:9091',
          ),
        ),
      );

      final restored = container.read(patchClashConfigProvider);
      expect(restored.externalController, '127.0.0.1:9091');
      expect(restored.secret, isEmpty);
    });
  });

  group('buildConfigOverrides', () {
    test('produces correct overrides', () {
      const config = Config(
        themeProps: ThemeProps(),
        currentProfileId: 7,
        networkProfileId: 7,
        simpleProfileId: 8,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      );
      final overrides = buildConfigOverrides(config);
      expect(overrides.length, 12);

      final overrideContainer = ProviderContainer(overrides: overrides);
      addTearDown(overrideContainer.dispose);

      expect(overrideContainer.read(currentProfileIdProvider), 7);
      expect(overrideContainer.read(portalProfileSlotsProvider), (
        networkProfileId: 7,
        simpleProfileId: 8,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      expect(
        overrideContainer.read(patchClashConfigProvider),
        config.patchClashConfig,
      );
      expect(overrideContainer.read(excludeSSIDsProvider), config.excludeSSIDs);
      expect(
        overrideContainer.read(appSettingProvider).onlyStatisticsProxy,
        false,
      );
    });
  });
}
