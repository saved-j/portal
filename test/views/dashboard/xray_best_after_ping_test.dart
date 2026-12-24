import 'dart:async';

import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_profiles.dart';

const _servers = [
  XrayServerConfig(name: 'Current', protocol: 'socks', port: 1, config: {}),
  XrayServerConfig(name: 'Next', protocol: 'socks', port: 2, config: {}),
  XrayServerConfig(name: 'Fastest', protocol: 'socks', port: 3, config: {}),
  XrayServerConfig(name: 'Cached', protocol: 'socks', port: 4, config: {}),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late Completer<void> measured;
  late Map<String, int?> results;
  late List<String> picks;
  var sweeps = 0;

  void mount({List<XrayServerConfig> servers = _servers}) {
    measured = Completer<void>();
    results = {'Current': 80, 'Next': 60, 'Fastest': 20, 'Not in list': 1};
    picks = [];
    sweeps = 0;
    container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        xrayServersProvider.overrideWith((ref) async => servers),
        xrayManualSweepProvider.overrideWithValue((list, {onRequest}) async {
          expect(list, servers);
          sweeps++;
          onRequest?.call();
          await measured.future;
          for (final entry in results.entries) {
            container
                .read(tcpDelayProvider.notifier)
                .record(entry.key, entry.value);
          }
        }),
        xrayServerSelectionProvider.overrideWithValue((server) async {
          picks.add(server.name);
          container
              .read(portalSelectionProvider.notifier)
              .pickXray(server.name);
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(appSettingProvider, (_, _) {});
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = 1;
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.global));
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(portalPingXrayEnabled: false));
    container.read(portalSelectionProvider.notifier).pickXray('Current');
    container.read(tcpDelayProvider.notifier).record('Cached', 1);
  }

  test(
    'a press waits for fresh ping and chooses fastest, not next or cached',
    () async {
      mount();
      var requests = 0;
      final done = container.read(xrayBestAfterPingProvider)(
        onRequest: () => requests++,
      );
      await pumpEventQueue();
      expect(sweeps, 1);
      expect(requests, 1);
      expect(picks, isEmpty);
      expect(container.read(autoPingProvider).enabled, isFalse);

      measured.complete();
      await done;
      expect(picks, ['Fastest']);
      expect(container.read(portalSelectionProvider).xray, 'Fastest');
    },
  );

  test(
    'saved server exclusion removes the fastest from the AUTO winner',
    () async {
      mount();
      container
          .read(appSettingProvider.notifier)
          .update(
            (s) => s.copyWith(
              portalAutoExcludedNodes: {
                '1': ['Fastest'],
              },
            ),
          );
      measured.complete();
      await container.read(xrayBestAfterPingProvider)();
      expect(picks, ['Next']);
    },
  );

  test('a repeated press shares the pending ping', () async {
    mount();
    final action = container.read(xrayBestAfterPingProvider);
    final first = action();
    final second = action();
    await pumpEventQueue();
    expect(sweeps, 1);
    measured.complete();
    await Future.wait([first, second]);
    expect(picks, ['Fastest']);
  });

  test('equal fastest delays keep the current server', () async {
    mount();
    results = {'Next': 20, 'Fastest': 20, 'Current': 20};
    measured.complete();
    await container.read(xrayBestAfterPingProvider)();
    expect(picks, isEmpty);
  });

  test('failed or missing measurements never select a cached winner', () async {
    mount();
    results = {'Current': null, 'Next': -1, 'Fastest': 0};
    measured.complete();
    await container.read(xrayBestAfterPingProvider)();
    expect(picks, isEmpty);
  });

  test('AUTO ignores RU and CN flags despite lower measured delays', () async {
    final countryServers = [
      const XrayServerConfig(
        name: '🇷🇺 Россия',
        protocol: 'socks',
        config: {},
      ),
      const XrayServerConfig(name: '🇨🇳 中国', protocol: 'socks', config: {}),
      const XrayServerConfig(
        name: '🇪🇪 Estonia',
        protocol: 'socks',
        config: {},
      ),
    ];
    mount(servers: countryServers);
    results = {'🇷🇺 Россия': 1, '🇨🇳 中国': 2, '🇪🇪 Estonia': 60};
    measured.complete();
    await container.read(xrayBestAfterPingProvider)();
    expect(picks, ['🇪🇪 Estonia']);
  });

  test('the explicit empty exclusion list allows RU again', () async {
    final countryServers = [
      const XrayServerConfig(
        name: '🇷🇺 Россия',
        protocol: 'socks',
        config: {},
      ),
      const XrayServerConfig(
        name: '🇪🇪 Estonia',
        protocol: 'socks',
        config: {},
      ),
    ];
    mount(servers: countryServers);
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(portalAutoExcludedCountries: []));
    results = {'🇷🇺 Россия': 1, '🇪🇪 Estonia': 60};
    measured.complete();
    await container.read(xrayBestAfterPingProvider)();
    expect(picks, ['🇷🇺 Россия']);
  });

  test(
    'an empty list cannot select a reported node from another list',
    () async {
      mount(servers: []);
      measured.complete();
      await container.read(xrayBestAfterPingProvider)();
      expect(picks, isEmpty);
      expect(sweeps, 0);
    },
  );

  test('ambiguous names do not win', () async {
    mount(servers: [..._servers, _servers[2]]);
    measured.complete();
    await container.read(xrayBestAfterPingProvider)();
    expect(picks, ['Next']);
  });

  for (final change in ['profile', 'mode', 'selection', 'algorithm', 'list']) {
    test('changing $change while pinging cancels the pending choice', () async {
      mount();
      final done = container.read(xrayBestAfterPingProvider)();
      await pumpEventQueue();
      switch (change) {
        case 'profile':
          container.read(currentProfileIdProvider.notifier).value = 2;
        case 'mode':
          container
              .read(patchClashConfigProvider.notifier)
              .update((s) => s.copyWith(mode: Mode.rule));
        case 'selection':
          container.read(portalSelectionProvider.notifier).pickXray('Next');
        case 'algorithm':
          container
              .read(appSettingProvider.notifier)
              .update(
                (s) =>
                    s.copyWith(portalPingXrayAlgorithm: PingAlgorithm.normal),
              );
        case 'list':
          container.invalidate(xrayServersProvider);
      }
      measured.complete();
      await done;
      expect(picks, isEmpty);
    });
  }
}
