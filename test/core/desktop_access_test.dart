import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/desktop/xray_child.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_profiles.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const deny = AccessControlProps(enable: true, rejectList: ['Chat: Beta']);
  const allow = AccessControlProps(
    enable: true,
    mode: AccessControlMode.acceptSelected,
    acceptList: ['Chat.exe'],
  );

  Map profile(AccessControlProps access, {bool tun = false}) {
    final config = DesktopXrayChild.bridgeProfile(
      10001,
      mixedPort: 10002,
      accessRules: buildDesktopAccessRules(access, strictWhitelist: true),
      tun: Tun(enable: tun),
      ipv6: true,
      bypassPrivateRoute: true,
    );
    return loadPlainYaml(yaml.encode(config)) as Map;
  }

  test('Simple uses a loopback mixed port and a single SOCKS outbound', () {
    final config = profile(deny);
    expect(config['mode'], 'rule');
    expect(config['find-process-mode'], 'strict');
    expect(config['allow-lan'], isFalse);
    expect(config['mixed-port'], 10002);
    expect(config['tun'], isNull);
    expect(config['proxies'], [
      {
        'name': 'portal-xray',
        'type': 'socks5',
        'server': '127.0.0.1',
        'port': 10001,
        'udp': true,
      },
    ]);
    expect((config['rules'] as List).reversed.take(2), [
      'MATCH,portal-xray',
      'PROCESS-NAME,Chat: Beta,DIRECT',
    ]);
  });

  test('TUN bypasses Xray itself before applying the allow list', () {
    final config = profile(allow, tun: true);
    expect(config['tun']['auto-route'], isTrue);
    expect(config['tun']['auto-detect-interface'], isTrue);
    expect(config['tun']['route-exclude-address'], contains('10.0.0.0/8'));
    expect(config['dns']['enable'], isTrue);
    final child = Platform.isWindows ? 'xray.exe' : 'xray';
    expect(
      config['rules'],
      containsAllInOrder([
        'PROCESS-NAME,$child,DIRECT',
        r'PROCESS-NAME-REGEX,^$,DIRECT',
        r'PROCESS-NAME-REGEX,^(?!Chat\.exe$).*$,DIRECT',
        'MATCH,portal-xray',
      ]),
    );
    expect(
      profile(allow.copyWith(acceptList: []))['rules'],
      containsAllInOrder(['MATCH,DIRECT', 'MATCH,portal-xray']),
    );
  });

  test(
    'only an acknowledged bridge for the live child can receive traffic',
    () {
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(TestProfiles.new),
          desktopXrayPortProvider.overrideWithValue(10001),
          simpleAccessRulesProvider.overrideWithValue(
            buildDesktopAccessRules(deny),
          ),
        ],
      );
      globalState.container = container;
      addTearDown(container.dispose);
      container
          .read(patchClashConfigProvider.notifier)
          .update((s) => s.copyWith(mode: Mode.global));
      container.read(coreStatusProvider.notifier).value = CoreStatus.connected;
      container.read(runTimeProvider.notifier).value = 1;
      container.read(authorizedTunEnableProvider.notifier).value =
          TunAuthorizationState.authorized;
      final proxy = container.listen(proxyStateProvider, (_, _) {});
      expect(proxy.read().isStart, isFalse);
      expect(container.read(shouldPatchSystemDnsProvider), isFalse);
      final bridge = container.read(desktopBridgeProvider.notifier);
      bridge.value = (inlet: 9999, mixed: 10002);
      expect(proxy.read().isStart, isFalse);
      bridge.value = (inlet: 10001, mixed: 10002);
      expect(proxy.read().isStart, isTrue);
      expect(proxy.read().port, 10002);
      expect(container.read(shouldPatchSystemDnsProvider), isTrue);
      container.read(coreStatusProvider.notifier).value =
          CoreStatus.disconnected;
      expect(proxy.read().isStart, isFalse);
      container.read(coreStatusProvider.notifier).value = CoreStatus.connected;
      expect(proxy.read().isStart, isFalse);
      // A WireGuard slot has its own engine listener and no child.
      container
          .read(portalProfileSlotsProvider.notifier)
          .selectSimple(5, SimplePortalFormat.wireguard);
      expect(proxy.read().isStart, isTrue);
      expect(proxy.read().systemProxy, isTrue);
      expect(proxy.read().port, defaultMixedPort);
    },
  );
}
