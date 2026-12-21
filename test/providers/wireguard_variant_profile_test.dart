import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/wireguard_import.dart';
import 'package:fl_clash/common/path.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:riverpod/riverpod.dart';
import 'package:yaml/yaml.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_profiles.dart';

class _MockCore extends Mock implements CoreHandlerInterface {}

const _state = SetupState(
  profileId: 5,
  profileLastUpdateDate: null,
  profileType: ProfileType.url,
  extendType: ExtendType.standard,
  rules: [],
  proxyGroups: [],
  addedRules: [],
  script: null,
  overrides: ProfileOverrides(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUpAll(() async {
    root = scratchTempDir('wireguard_variant_profile_test');
    await useAppPaths(root);
    await AppLocalizations.load(const Locale('en'));
    globalState.packageInfo = PackageInfo(
      appName: 'Portal',
      packageName: 'io.portal.xfc',
      version: '0.7.80',
      buildNumber: '180',
    );
  });
  tearDownAll(() => trashDir(root));

  test(
    'Simple mode applies the chosen WireGuard variant, not Mihomo main',
    () async {
      final privateKey = base64Encode(List<int>.filled(32, 1));
      final publicKey = base64Encode(List<int>.filled(32, 2));
      final document = wireGuardProfileYaml(
        '[Interface]\nPrivateKey = $privateKey\nAddress = 10.9.0.2/32\n'
        '[Peer]\nPublicKey = $publicKey\nEndpoint = wg.example:51820\n'
        'AllowedIPs = 0.0.0.0/0\n',
      );
      final main = await appPath.getProfilePath('5');
      await File(main).parent.create(recursive: true);
      await File(main).writeAsString('proxies:\n  - name: MIHOMO_ONLY\n');
      await File('$main.simple.wireguard-0.txt').writeAsString(document);
      final profile = Profile.normal(url: 'https://example.invalid/sub')
          .copyWith(
            id: 5,
            subscriptionVariants: [
              const SubscriptionVariant(
                id: 'wireguard-0',
                format: SimplePortalFormat.wireguard,
                userAgent: 'WireGuard/1.0',
                serverCount: 1,
              ),
            ],
          );
      final core = _MockCore();
      when(() => core.getConfig(any())).thenAnswer(
        (_) async => {
          'proxies': [
            {
              'name': 'MIHOMO_ONLY',
              'type': 'ss',
              'server': 'm.example',
              'port': 443,
            },
          ],
        },
      );
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          patchClashConfigProvider.overrideWithBuild(
            (_, _) => const PatchClashConfig(
              mode: Mode.global,
              tun: Tun(enable: false),
            ),
          ),
          setupActionProvider.overrideWith(SetupAction.new),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(portalProfileSlotsProvider.notifier)
          .selectSimple(
            5,
            SimplePortalFormat.wireguard,
            variantId: 'wireguard-0',
          );
      final built = await container
          .read(setupActionProvider.notifier)
          .getProfile(
            setupState: _state,
            patchConfig: const PatchClashConfig(
              mode: Mode.global,
              tun: Tun(enable: false),
            ),
          );
      final yaml = loadYaml(built.yaml) as Map;
      final proxies = yaml['proxies'] as List;
      expect(proxies, isNotEmpty);
      expect(
        proxies.any((node) => node is Map && node['type'] == 'wireguard'),
        isTrue,
      );
      expect(
        proxies.any((node) => node is Map && node['name'] == 'MIHOMO_ONLY'),
        isFalse,
      );
      if (Platform.isMacOS || Platform.isWindows) {
        container.read(vpnSettingProvider.notifier).value = const VpnProps(
          accessControlProps: AccessControlProps(
            enable: true,
            rejectList: ['Chat'],
          ),
        );
        final filtered = await container
            .read(setupActionProvider.notifier)
            .getProfile(
              setupState: _state,
              patchConfig: const PatchClashConfig(
                mode: Mode.global,
                findProcessMode: FindProcessMode.off,
              ),
            );
        final config = loadYaml(filtered.yaml) as Map;
        expect(config['mode'], 'rule');
        expect(config['find-process-mode'], 'strict');
        expect(config['rules'], ['PROCESS-NAME,Chat,DIRECT', 'MATCH,GLOBAL']);
      }
      verifyNever(() => core.getConfig(any()));
      verifyNever(() => core.getProfileBase(any()));
    },
  );

  test(
    'a missing chosen WireGuard file never borrows the Mihomo main',
    () async {
      final profile = Profile.normal(url: 'https://example.invalid/sub')
          .copyWith(
            id: 5,
            subscriptionVariants: [
              const SubscriptionVariant(
                id: 'wireguard-missing',
                format: SimplePortalFormat.wireguard,
                userAgent: 'WireGuard/1.0',
                serverCount: 1,
              ),
            ],
          );
      final core = _MockCore();
      final container = ProviderContainer(
        overrides: [
          coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          setupActionProvider.overrideWith(SetupAction.new),
        ],
      );
      addTearDown(container.dispose);
      container
          .read(portalProfileSlotsProvider.notifier)
          .selectSimple(
            5,
            SimplePortalFormat.wireguard,
            variantId: 'wireguard-missing',
          );
      await expectLater(
        container
            .read(setupActionProvider.notifier)
            .getProfile(
              setupState: _state,
              patchConfig: const PatchClashConfig(mode: Mode.global),
            ),
        throwsFormatException,
      );
      verifyNever(() => core.getConfig(any()));
      verifyNever(() => core.getProfileBase(any()));
    },
  );
}
