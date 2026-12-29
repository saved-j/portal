import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/core/portal_document.dart';
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/portal_runtime.dart';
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
    port: 1080,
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
  XrayServerConfig(
    name: 'Other',
    protocol: 'socks',
    port: 1081,
    config: {
      'outbounds': [
        {
          'protocol': 'socks',
          'settings': {
            'servers': [
              {'address': 'localhost', 'port': 1081},
            ],
          },
        },
      ],
    },
  ),
];

class _RecordingSetup extends SetupAction {
  final documents = <Map<String, dynamic>>[];
  Completer<void>? pending;
  bool failNext = false;

  @override
  Future<PortalRuntimeAnswer> startPortalChild(String document) async {
    documents.add(jsonDecode(document) as Map<String, dynamic>);
    await pending?.future;
    if (failNext) {
      failNext = false;
      return const PortalRuntimeAnswer(
        ok: false,
        reason: 'test node refused',
        status: PortalRuntimeStatus.unknown(),
      );
    }
    return const PortalRuntimeAnswer(
      ok: true,
      status: PortalRuntimeStatus(
        generation: 1,
        phase: 'Active',
        owner: PortalOwner.xray,
      ),
    );
  }
}

void main() {
  Future<ProviderContainer> mount(
    WidgetTester tester, {
    required Future<List<XrayServerConfig>> servers,
    required Future<void> Function(List<XrayServerConfig>) sweep,
    bool enabled = true,
    bool lazy = false,
    bool autoSelect = false,
    Mode mode = Mode.global,
    _RecordingSetup? setup,
    Future<void> Function(List<XrayServerConfig>)? intervalSweep,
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
        xrayIntervalSweepProvider.overrideWithValue(intervalSweep ?? sweep),
        if (setup != null) setupActionProvider.overrideWith(() => setup),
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
    // Explicit stored interval: it must survive the platform defaults.
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(portalPingXrayInterval: 600));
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
    if (autoSelect) {
      container.read(autoPingProvider.notifier).setAutoSelectEnabled(true);
    }
    if (!enabled) {
      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(portalPingXrayEnabled: false));
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Scaffold(body: lazy
              ? const CustomScrollView(slivers: [
                  PortalServerList(sliver: true, showFilterStrip: false),
                ])
              : const PortalServerList(showFilterStrip: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('a distant server is built only near the viewport', (tester) async {
    final servers = List.generate(500, (i) => XrayServerConfig(
      name: 'node-$i', config: _servers.first.config, protocol: 'socks',
    ));
    var calls = 0;
    await mount(tester, servers: Future.value(servers), lazy: true,
        sweep: (_) async { calls++; });
    expect(find.byKey(const ValueKey('xray:node-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('xray:node-499'), skipOffstage: false), findsNothing);
    final state = tester.state<ScrollableState>(find.byType(Scrollable).first);
    state.position.jumpTo(state.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('xray:node-499')), findsOneWidget);
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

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
        const Duration(seconds: 600),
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
    final delays = container.read(tcpDelayProvider.notifier);
    delays.record('Node', 90);
    delays.record('Other', 10);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('xray:Node'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('xray:Other'))).dy),
    );
    container.read(autoPingProvider.notifier).setEnabled(true);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(container.read(portalSortProvider), PortalSort.subscription);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('xray:Node'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('xray:Other'))).dy),
    );
    expect(container.read(portalSelectionProvider).xray, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('auto ping pauses while hidden and resumes once', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var calls = 0;
    await mount(tester, servers: Future.value(_servers),
        sweep: (_) async { calls++; });
    expect(calls, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(seconds: 1201));
    expect(calls, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 601));
    await tester.pumpAndSettle();
    expect(calls, 2);
    await tester.pumpWidget(const SizedBox.shrink());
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

  testWidgets('ping without AUTO records readings but does not change server', (
    tester,
  ) async {
    var sweeps = 0;
    final container = await mount(
      tester,
      servers: Future.value(_servers),
      sweep: (_) async {
        sweeps++;
        globalState.container.read(tcpDelayProvider.notifier).record('Node', 80);
        globalState.container.read(tcpDelayProvider.notifier).record('Other', 20);
      },
    );
    expect(container.read(appSettingProvider).portalXrayAutoSelectEnabled, isFalse);
    expect(sweeps, 1);
    expect(container.read(tcpDelayProvider)['Other']?.first, 20);
    expect(container.read(portalSelectionProvider).xray, isNot('Other'));
    await tester.pump(const Duration(seconds: 600));
    await tester.pumpAndSettle();
    expect(sweeps, greaterThan(1));
    expect(container.read(portalSelectionProvider).xray, isNot('Other'));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('AUTO picks the fastest live child again every interval', (
    tester,
  ) async {
    var nodeDelay = 80;
    var otherDelay = 20;
    var otherAlive = true;
    var sweeps = 0;
    final setup = _RecordingSetup();
    final container = await mount(
      tester,
      servers: Future.value(_servers),
      autoSelect: true,
      setup: setup,
      observation: () async => (
        ok: true,
        message: '',
        rows: jsonEncode({
          'rows': [
            {'tag': 'node:Node', 'alive': true, 'delay': nodeDelay},
            {'tag': 'node:Other', 'alive': otherAlive, 'delay': otherDelay},
            {'tag': 'node:Not in this subscription', 'alive': true, 'delay': 1},
          ],
        }),
      ),
      sweep: (_) async => sweeps++,
    );
    expect(container.read(portalSelectionProvider).xray, 'Other');
    expect(
      setup.documents,
      isEmpty,
      reason: 'closed portal only stores a pick',
    );

    container.read(runTimeProvider.notifier).value = 1;
    nodeDelay = 10;
    await tester.pump(const Duration(seconds: 600));
    await tester.pumpAndSettle();
    expect(container.read(portalSelectionProvider).xray, 'Node');
    expect(setup.documents, hasLength(1));
    final selected = (setup.documents.single['outbounds'] as List)
        .cast<Map>()
        .singleWhere((outbound) => outbound['tag'] == portalSelectedTag);
    expect(selected['settings']['servers'][0]['port'], 1080);

    // Equal RTTs retain the selected node; a repeated winner is not restarted.
    otherDelay = 10;
    await tester.pump(const Duration(seconds: 600));
    await tester.pumpAndSettle();
    expect(setup.documents, hasLength(1));

    // An unreachable node must not win even if its reported RTT is lower.
    otherDelay = -1;
    otherAlive = false;
    await tester.pump(const Duration(seconds: 600));
    await tester.pumpAndSettle();
    expect(container.read(portalSelectionProvider).xray, 'Node');
    expect(setup.documents, hasLength(1));

    otherAlive = true;
    otherDelay = 1;
    await tester.pump(const Duration(seconds: 600));
    await tester.pumpAndSettle();
    expect(container.read(portalSelectionProvider).xray, 'Other');
    expect(setup.documents, hasLength(2));
    expect(sweeps, 1, reason: 'the running observatory supplies interval data');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'closed AUTO follows interval changes and ignores failed samples',
    (tester) async {
      var calls = 0;
      var sample = 0;
      late ProviderContainer container;
      container = await mount(
        tester,
        servers: Future.value(_servers),
        autoSelect: true,
        sweep: (_) async {},
        intervalSweep: (_) async {
          calls++;
          final delay = container.read(tcpDelayProvider.notifier);
          if (sample == 0) {
            delay.record('Node', 30);
            delay.record('Other', 10);
          } else if (sample == 1) {
            delay.record('Node', 5);
            delay.record('Other', null);
          } else {
            delay.record('Node', null);
            delay.record('Other', -1);
          }
        },
      );
      container
          .read(autoPingProvider.notifier)
          .setInterval(const Duration(seconds: 30));
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(container.read(portalSelectionProvider).xray, 'Other');
      sample = 1;
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(calls, 2, reason: 'interval is shorter than the two-minute cache');
      expect(container.read(portalSelectionProvider).xray, 'Node');
      sample = 2;
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(container.read(portalSelectionProvider).xray, 'Node');
      container.read(autoPingProvider.notifier).setEnabled(false);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 5));
      expect(calls, 3);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final change in ['off', 'mode', 'profile']) {
    testWidgets('$change cancels an interval selection awaiting ping results', (
      tester,
    ) async {
      final pending = Completer<void>();
      var calls = 0;
      late ProviderContainer container;
      container = await mount(
        tester,
        servers: Future.value(_servers),
        sweep: (_) async {},
        intervalSweep: (_) async {
          calls++;
          container.read(tcpDelayProvider.notifier).record('Other', 8);
          await pending.future;
        },
      );
      await tester.pump(const Duration(seconds: 600));
      expect(calls, 1);
      switch (change) {
        case 'off':
          container.read(autoPingProvider.notifier).setEnabled(false);
        case 'mode':
          container
              .read(patchClashConfigProvider.notifier)
              .update((s) => s.copyWith(mode: Mode.rule));
        case 'profile':
          container.read(currentProfileIdProvider.notifier).value = 2;
      }
      pending.complete();
      await tester.pumpAndSettle();
      expect(container.read(portalSelectionProvider).xray, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('failed AUTO restart restores the previously confirmed server', (
    tester,
  ) async {
    final setup = _RecordingSetup()..failNext = true;
    late ProviderContainer container;
    container = await mount(
      tester,
      servers: Future.value(_servers),
      autoSelect: true,
      setup: setup,
      sweep: (_) async {},
      intervalSweep: (_) async {
        container.read(tcpDelayProvider.notifier).record('Other', 10);
      },
    );
    container.read(portalSelectionProvider.notifier).pickXray('Node');
    container.read(runTimeProvider.notifier).value = 1;
    await tester.pump(const Duration(seconds: 600));
    await tester.pumpAndSettle();
    expect(setup.documents, hasLength(2));
    expect(container.read(portalSelectionProvider).xray, 'Node');
    final restored = (setup.documents.last['outbounds'] as List)
        .cast<Map>()
        .singleWhere((outbound) => outbound['tag'] == portalSelectedTag);
    expect(restored['settings']['servers'][0]['port'], 1080);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Off during an accepted restart keeps the actual child selection',
    (tester) async {
      final setup = _RecordingSetup()..pending = Completer<void>();
      late ProviderContainer container;
      container = await mount(
        tester,
        servers: Future.value(_servers),
        autoSelect: true,
        setup: setup,
        sweep: (_) async {},
        intervalSweep: (_) async {
          container.read(tcpDelayProvider.notifier).record('Other', 10);
        },
      );
      container.read(portalSelectionProvider.notifier).pickXray('Node');
      container.read(runTimeProvider.notifier).value = 1;
      await tester.pump(const Duration(seconds: 600));
      await tester.pump();
      expect(setup.documents, hasLength(1));
      expect(container.read(portalSelectionProvider).xray, 'Node');
      container.read(autoPingProvider.notifier).setEnabled(false);
      await tester.pumpAndSettle();
      setup.pending!.complete();
      await tester.pumpAndSettle();
      expect(container.read(portalSelectionProvider).xray, 'Other');
      expect(container.read(appSettingProvider).portalPingXrayEnabled, isFalse);
      await tester.pump(const Duration(seconds: 600));
      expect(setup.documents, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
