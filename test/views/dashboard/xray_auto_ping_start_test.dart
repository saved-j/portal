import 'dart:async';

import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

const _servers = [
  XrayServerConfig(
    name: 'Node',
    protocol: 'socks',
    config: {
      'outbounds': [
        {
          'protocol': 'socks',
          'settings': {
            'servers': [
              {'address': 'localhost', 'port': 1080},
            ],
          },
        },
      ],
    },
  ),
];

void main() {
  Future<ProviderContainer> mount(
    WidgetTester tester, {
    required Future<List<XrayServerConfig>> servers,
    required Future<void> Function(List<XrayServerConfig>) sweep,
    bool enabled = true,
    Mode mode = Mode.global,
    Future<({bool ok, String message, String rows})> Function()? observation,
  }) async {
    const profile = Profile(
      id: 1,
      type: ProfileType.url,
      url: 'https://example.invalid/sub',
      autoUpdateDuration: Duration.zero,
    );
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        xrayServersProvider.overrideWith((ref) => servers),
        xrayStartupSweepProvider.overrideWithValue(sweep),
        xrayObservatoryReaderProvider.overrideWithValue(
          observation ?? () async => (ok: false, message: '', rows: ''),
        ),
        profilePortalRowsProvider.overrideWith((ref) async => const []),
        profilePortalGroupsProvider.overrideWith((ref) async => const []),
        portalNoteIndexProvider.overrideWith(
          (ref) async => const PortalNoteIndex.empty(),
        ),
        viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.listen(currentProfileIdProvider, (_, _) {});
    container.listen(appSettingProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = 1;
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 1,
      simpleProfileId: 1,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: mode));
    if (!enabled) {
      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(portalPingXrayEnabled: false));
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: PortalServerList(showFilterStrip: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets(
    'cold start sweeps when subscription arrives, once across rebuilds',
    (tester) async {
      final ready = Completer<List<XrayServerConfig>>();
      var calls = 0;
      final container = await mount(
        tester,
        servers: ready.future,
        sweep: (servers) async {
          expect(servers, _servers);
          calls++;
        },
      );
      expect(calls, 0);
      expect(container.read(autoPingProvider).enabled, isTrue);
      expect(
        container.read(autoPingProvider).interval,
        const Duration(seconds: 120),
      );
      expect(
        container.read(appSettingProvider).portalPingXrayAlgorithm,
        PingAlgorithm.native,
      );
      ready.complete(_servers);
      await tester.pumpAndSettle();
      expect(calls, 1);
      container.read(portalSortProvider.notifier).cycle();
      await tester.pumpAndSettle();
      expect(calls, 1);
      container
          .read(appSettingProvider.notifier)
          .update(
            (s) => s.copyWith(portalPingXrayAlgorithm: PingAlgorithm.normal),
          );
      await tester.pumpAndSettle();
      expect(calls, 2);
    },
  );

  testWidgets('Off suppresses startup; enabling it starts the waiting list', (
    tester,
  ) async {
    var calls = 0;
    final container = await mount(
      tester,
      enabled: false,
      servers: Future.value(_servers),
      sweep: (_) async {
        calls++;
      },
    );
    expect(calls, 0);
    container.read(autoPingProvider.notifier).setEnabled(true);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('Mihomo never starts the Xray sweep', (tester) async {
    var calls = 0;
    await mount(
      tester,
      mode: Mode.rule,
      servers: Future.value(_servers),
      sweep: (_) async {
        calls++;
      },
    );
    expect(calls, 0);
  });

  testWidgets('Off during an observatory read cancels the pending launch', (
    tester,
  ) async {
    var calls = 0;
    final answer = Completer<({bool ok, String message, String rows})>();
    final container = await mount(
      tester,
      servers: Future.value(_servers),
      observation: () => answer.future,
      sweep: (_) async {
        calls++;
      },
    );
    container.read(autoPingProvider.notifier).setEnabled(false);
    answer.complete((ok: false, message: '', rows: ''));
    await tester.pumpAndSettle();
    expect(calls, 0);
    container.read(autoPingProvider.notifier).setEnabled(true);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets(
    'an observer sample is imported without suppressing unmeasured rows',
    (tester) async {
      var calls = 0;
      final container = await mount(
        tester,
        servers: Future.value(_servers),
        observation: () async => (
          ok: true,
          message: '',
          rows: '{"rows":[{"tag":"node:Node","alive":true,"delay":42}]}',
        ),
        sweep: (_) async {
          calls++;
        },
      );
      expect(calls, 1);
      expect(container.read(tcpDelayProvider)['Node']?.first, 42);
      expect(container.read(tcpDelayProvider.notifier).isFresh('Node'), isTrue);
    },
  );
}
