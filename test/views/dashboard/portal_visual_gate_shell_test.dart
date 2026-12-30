import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/portal_window_visual.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/dashboard.dart';
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/dashboard/portal_filter_circuit.dart';
import 'package:fl_clash/views/dashboard/portal_visual_focus.dart';
import 'package:fl_clash/views/dashboard/widgets/connection_stats.dart';
import 'package:fl_clash/views/dashboard/widgets/core_status_button.dart';
import 'package:fl_clash/views/dashboard/widgets/current_outbound.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/views.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';
import '../../helpers/tooltip_finders.dart';

const _ip = '203.0.113.9';

class _RecordingSetupAction extends SetupAction {
  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) {
    ref.read(runTimeProvider.notifier).value = running ? 1 : null;
    return Future.value(true);
  }
}

class _Ips extends OutboundIpProbe {
  @override
  void refresh(Iterable<String> targets) {}

  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState({
    routedOutbound: ProbeEntry(
      phase: ProbePhase.fresh,
      value: IpInfo(ip: _ip, countryCode: 'GB'),
    ),
  });

  @override
  void watch(String target) {}

  @override
  void unwatch(String target) {}
}

Profile _profile() => const Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://sub.example.com/abc',
  label: 'P1',
  autoUpdateDuration: Duration.zero,
);

Group _group(String name, List<String> proxies, {String? now}) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: now,
  all: [for (final proxy in proxies) Proxy(name: proxy, type: 'ss')],
);

/// Counts every widget build and RenderObject paint inside one real dashboard
/// subtree, plus timers created in a zone. This is the strict counter: it
/// watches the production page shell, not a mock wrapper.
class _SubtreeAudit {
  Element? root;
  int builds = 0;
  int paints = 0;
  final Map<String, int> buildTypes = {};
  final Set<RenderObject> _paintObjects = Set<RenderObject>.identity();

  void attach(Element rootElement) {
    root = rootElement;
    _paintObjects.clear();
    void collect(Element element) {
      final renderObject = element.renderObject;
      if (renderObject != null) _paintObjects.add(renderObject);
      element.visitChildren(collect);
    }

    collect(rootElement);
    debugOnRebuildDirtyWidget = (element, _) {
      if (_within(element)) {
        builds++;
        final name = element.widget.runtimeType.toString();
        buildTypes[name] = (buildTypes[name] ?? 0) + 1;
      }
    };
    debugOnProfilePaint = (renderObject) {
      if (_paintObjects.contains(renderObject)) paints++;
    };
  }

  bool _within(Element element) {
    final tracked = root;
    if (tracked == null) return false;
    if (identical(element, tracked)) return true;
    var inside = false;
    element.visitAncestorElements((ancestor) {
      if (identical(ancestor, tracked)) {
        inside = true;
        return false;
      }
      return true;
    });
    return inside;
  }

  void reset() {
    builds = 0;
    paints = 0;
    buildTypes.clear();
  }

  void dispose() {
    debugOnRebuildDirtyWidget = null;
    debugOnProfilePaint = null;
  }
}

class _ShellHarness {
  _ShellHarness({
    required this.themeStyle,
    this.running = true,
    this.widgets = const [],
  });

  final ThemeStyle themeStyle;
  final bool running;
  final List<DashboardWidget> widgets;
  late final ProviderContainer container;

  Future<void> pump(WidgetTester tester) async {
    navigationPort = navigation;
    addTearDown(() => navigationPort = null);
    final profile = _profile();
    final groups = [
      _group('Panel Filter', ['Node A', 'Node B'], now: 'Node A'),
    ];
    const size = Size(450, 900);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    container = ProviderContainer(
      overrides: [
        initProvider.overrideWithBuild((_, _) => true),
        panelLogoPathProvider.overrideWith((_, _) async => null),
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        // This lifecycle fixture seeds live groups without a profile file. The
        // dashboard readiness gate needs the corresponding completed projections.
        profilePortalRowsProvider.overrideWith((ref) async => const []),
        profilePortalGroupsProvider.overrideWith((ref) async => groups),
        outboundIpProbeProvider.overrideWith(_Ips.new),
        ipQualityProvider.overrideWith(
          (_, ip) async => IpQuality(
            ip: ip,
            source: IpQualitySource.ipInfo,
            type: IpType.residential,
            organization: 'Example',
            asn: 64500,
          ),
        ),
        setupActionProvider.overrideWith(_RecordingSetupAction.new),
        suspendProvider.overrideWithValue(false),
        viewSizeProvider.overrideWithBuild((_, _) => size),
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (
              available: true,
              strikes: const FeedStrikes(),
              reason: '',
            ),
            xray: (
              available: true,
              strikes: const FeedStrikes(),
              reason: '',
            ),
          ),
        ),
        portalFilterClockProvider.overrideWithValue(DateTime.now),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = profile.id;
    container.listen(groupsProvider, (_, _) {});
    container.read(groupsProvider.notifier).value = indexGroupMembers(groups);
    container.read(patchClashConfigProvider.notifier).update(
      (state) => state.copyWith(mode: Mode.rule),
    );
    container.read(themeSettingProvider.notifier).update(
      (state) => state.copyWith(style: themeStyle),
    );
    container.read(appSettingProvider.notifier).update(
      (state) => state.copyWith(
        portalPingRulesEnabled: false,
        portalPingXrayEnabled: false,
        tutorialSeen: true,
        dashboardWidgetsChosen: widgets.isNotEmpty,
        dashboardWidgets: widgets.isEmpty
            ? state.dashboardWidgets
            : widgets,
      ),
    );
    if (running) {
      container.read(runTimeProvider.notifier).value = 1;
    }
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(includeNavigatorKey: false, child: HomePage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }
}

class _TimerRecorder {
  final created = <Duration>[];
  final fired = <Duration>[];

  Future<T> run<T>(Future<T> Function() body) {
    return runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        createTimer: (zone, parent, zoneSpecification, duration, callback) {
          created.add(duration);
          return parent.createTimer(zone, duration, () {
            fired.add(duration);
            callback();
          });
        },
        createPeriodicTimer:
            (zone, parent, zoneSpecification, duration, callback) {
              created.add(duration);
              return parent.createPeriodicTimer(zone, duration, (timer) {
                fired.add(duration);
                callback(timer);
              });
            },
      ),
    );
  }
}

void main() {
  testWidgets(
    'real Hero under HomePage: Android inactive blocks further builds, paints, listener work and timers',
    (tester) async {
      final harness = _ShellHarness(themeStyle: ThemeStyle.enhanced);
      await harness.pump(tester);
      expect(find.byType(HeroDashboard), findsOneWidget);
      expect(find.byType(PortalVisualFocusScope), findsOneWidget);
      expect(find.byType(DashboardView), findsOneWidget);

      final audit = _SubtreeAudit()
        ..attach(tester.element(find.byType(DashboardView)));
      try {

      // The page gate closes on Android inactive.
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.inactive,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(audit.builds, greaterThan(0), reason: 'transition itself');
      expect(tester.binding.transientCallbackCount, 0);
      audit.reset();

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(audit.builds, 0, reason: '${audit.buildTypes}');
      expect(audit.paints, 0);

      // Native group/isStart updates and traffic-like writes must not reach
      // the hidden dashboard.
      var rowsWrites = 0;
      final rowsSub = harness.container.listen(portalEngineRowsProvider, (_, _) {
        rowsWrites++;
      });
      addTearDown(rowsSub.close);
      final timers = _TimerRecorder();
      await timers.run(() async {
        harness.container.read(groupsProvider.notifier).value =
            indexGroupMembers([
              _group('Panel Filter', ['Node C', 'Node D'], now: 'Node C'),
            ]);
        harness.container.read(runTimeProvider.notifier).value = null;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
      });
      expect(audit.builds, 0, reason: '${audit.buildTypes}');
      expect(audit.paints, 0);
      // Riverpod's provider scheduler uses a zero-duration refresh timer for
      // invalidated providers even when no widget is listening; only real
      // (positive-duration) UI timers count as visual work.
      expect(
        timers.created.where((duration) => duration > Duration.zero),
        isEmpty,
        reason: '${timers.created}',
      );
      expect(rowsWrites, 0, reason: 'UI cache listener ran while hidden');
      expect(tester.binding.transientCallbackCount, 0);

      // Resume: the same dashboard is alive and reads the latest value.
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(HeroDashboard), findsOneWidget);
      expect(find.text('Node C', findRichText: true), findsWidgets);
      } finally {
        audit.dispose();
      }
    },
  );

  testWidgets(
    'real Hero under HomePage: desktop minimize paints nothing and blocks provider updates until reopen',
    (tester) async {
      final harness = _ShellHarness(themeStyle: ThemeStyle.enhanced);
      await harness.pump(tester);
      final audit = _SubtreeAudit()
        ..attach(tester.element(find.byType(DashboardView)));
      try {

      harness.container.read(portalWindowVisualProvider.notifier).setVisible(
        false,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.binding.transientCallbackCount, 0);
      audit.reset();

      await tester.pump(const Duration(seconds: 2));
      expect(audit.builds, 0, reason: '${audit.buildTypes}');
      expect(audit.paints, 0);

      final timers = _TimerRecorder();
      await timers.run(() async {
        harness.container.read(groupsProvider.notifier).value =
            indexGroupMembers([
              _group('Panel Filter', ['Node C'], now: 'Node C'),
            ]);
        harness.container.read(runTimeProvider.notifier).value = null;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
      });
      expect(audit.builds, 0, reason: '${audit.buildTypes}');
      expect(audit.paints, 0);
      // Riverpod's provider scheduler uses a zero-duration refresh timer for
      // invalidated providers even when no widget is listening; only real
      // (positive-duration) UI timers count as visual work.
      expect(
        timers.created.where((duration) => duration > Duration.zero),
        isEmpty,
        reason: '${timers.created}',
      );
      expect(tester.binding.transientCallbackCount, 0);

      harness.container.read(portalWindowVisualProvider.notifier).setVisible(
        true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Node C', findRichText: true), findsWidgets);
      expect(find.byMaterialUiTooltip('Open portal'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      harness.container.read(runTimeProvider.notifier).value = 1;
      await tester.pump();
      expect(find.byMaterialUiTooltip('Close portal'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      } finally {
        audit.dispose();
      }
    },
  );

  testWidgets(
    'real Classic under HomePage: Android inactive stops UI listeners, timers, builds and paints and resumes with latest',
    (tester) async {
      final harness = _ShellHarness(
        themeStyle: ThemeStyle.original,
        running: false,
        widgets: const [
          DashboardWidget.currentOutbound,
          DashboardWidget.connectionStats,
          DashboardWidget.networkSpeed,
        ],
      );
      await harness.pump(tester);
      expect(find.byType(DashboardView), findsOneWidget);
      expect(find.byType(HeroDashboard), findsNothing);
      expect(find.byType(CoreStatusButton), findsOneWidget);
      expect(find.byType(CurrentOutboundCard), findsOneWidget);
      expect(find.byType(ConnectionStatsCard), findsOneWidget);

      final audit = _SubtreeAudit()
        ..attach(tester.element(find.byType(DashboardView)));
      try {

      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.inactive,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.binding.transientCallbackCount, 0);
      audit.reset();

      await tester.pump(const Duration(milliseconds: 100));
      expect(audit.builds, 0, reason: '${audit.buildTypes}');
      expect(audit.paints, 0);

      final timers = _TimerRecorder();
      await timers.run(() async {
        // Listener-driven UI without ref.watch: core status hold timer.
        harness.container.read(coreStatusProvider.notifier).value =
            CoreStatus.connecting;
        // Throttled count timer in ConnectionStatsCard.
        harness.container.read(requestCountProvider.notifier).value = 987;
        // ProbeStartHold timer via proxied route.
        harness.container.read(runTimeProvider.notifier).value = 1;
        // Provider-watched parents / cards.
        harness.container.read(groupsProvider.notifier).value =
            indexGroupMembers([
              _group('Panel Filter', ['Node C'], now: 'Node C'),
            ]);
        harness.container
            .read(appSettingProvider.notifier)
            .update(
              (state) => state.copyWith(
                dashboardWidgets: const [
                  DashboardWidget.currentOutbound,
                  DashboardWidget.connectionStats,
                ],
              ),
            );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
      });
      expect(audit.builds, 0, reason: '${audit.buildTypes}');
      expect(audit.paints, 0);
      // Riverpod's provider scheduler uses a zero-duration refresh timer for
      // invalidated providers even when no widget is listening; only real
      // (positive-duration) UI timers count as visual work.
      expect(
        timers.created.where((duration) => duration > Duration.zero),
        isEmpty,
        reason: '${timers.created}',
      );
      expect(
        timers.fired.where((duration) => duration > Duration.zero),
        isEmpty,
        reason: '${timers.fired}',
      );
      expect(tester.binding.transientCallbackCount, 0);

      // Resume: rehydrate latest state and update the UI once visible.
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.byKey(const ValueKey(CoreStatus.connecting)),
        findsOneWidget,
        reason: 'Core status listener must rehydrate latest on resume',
      );
      expect(
        find.descendant(
          of: find.byType(ConnectionStatsCard),
          matching: find.text('987'),
        ),
        findsOneWidget,
        reason: 'Throttled count must show latest value on resume',
      );
      } finally {
        audit.dispose();
      }
    },
  );

  testWidgets(
    'real Classic under HomePage: desktop minimize blocks provider updates and timers until reopen',
    (tester) async {
      final harness = _ShellHarness(
        themeStyle: ThemeStyle.original,
        running: false,
        widgets: const [
          DashboardWidget.currentOutbound,
          DashboardWidget.connectionStats,
          DashboardWidget.networkSpeed,
        ],
      );
      await harness.pump(tester);
      final audit = _SubtreeAudit()
        ..attach(tester.element(find.byType(DashboardView)));
      try {

      harness.container.read(portalWindowVisualProvider.notifier).setVisible(
        false,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.binding.transientCallbackCount, 0);
      audit.reset();

      await tester.pump(const Duration(seconds: 2));
      expect(audit.builds, 0, reason: '${audit.buildTypes}');
      expect(audit.paints, 0);

      final timers = _TimerRecorder();
      await timers.run(() async {
        harness.container.read(coreStatusProvider.notifier).value =
            CoreStatus.connecting;
        harness.container.read(requestCountProvider.notifier).value = 432;
        harness.container.read(runTimeProvider.notifier).value = 1;
        harness.container.read(groupsProvider.notifier).value =
            indexGroupMembers([
              _group('Panel Filter', ['Node C'], now: 'Node C'),
            ]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
      });
      expect(audit.builds, 0, reason: '${audit.buildTypes}');
      expect(audit.paints, 0);
      // Riverpod's provider scheduler uses a zero-duration refresh timer for
      // invalidated providers even when no widget is listening; only real
      // (positive-duration) UI timers count as visual work.
      expect(
        timers.created.where((duration) => duration > Duration.zero),
        isEmpty,
        reason: '${timers.created}',
      );
      expect(tester.binding.transientCallbackCount, 0);

      harness.container.read(portalWindowVisualProvider.notifier).setVisible(
        true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const ValueKey(CoreStatus.connecting)), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ConnectionStatsCard),
          matching: find.text('432'),
        ),
        findsOneWidget,
      );
      } finally {
        audit.dispose();
      }
    },
  );
}
