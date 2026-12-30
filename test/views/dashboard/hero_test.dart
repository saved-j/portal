
import 'dart:async';
import 'package:flutter/rendering.dart' show MatrixUtils, RenderSliver;
import 'dart:ui' show PointerDeviceKind, SemanticsAction;

import '../../helpers/scratch_temp.dart';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/core/xray_subscription.dart' show XrayServerConfig;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/portal_runtime.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/portal_window_visual.dart';
import 'package:fl_clash/views/views.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/focus.dart';
import 'package:fl_clash/ui/portal_palette.dart';
import 'package:fl_clash/ui/liquid_glass.dart';
import 'package:fl_clash/ui/loading.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter/services.dart';
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/profiles/add.dart';
import 'package:fl_clash/views/profiles/subscription_share.dart';
import '../../helpers/pairing.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/dashboard/portal_direct_bus.dart';
import 'package:fl_clash/views/dashboard/portal_filter_circuit.dart';
import 'package:fl_clash/views/dashboard/portal_filter_flow.dart';
import 'package:fl_clash/views/dashboard/portal_gateway.dart';
import 'package:fl_clash/views/dashboard/portal_stage.dart';
import 'package:fl_clash/views/dashboard/portal_visual_focus.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart'
    show
        TutorialBus,
        tourSimulatesSimple,
        tutorialScreenClosed,
        tutorialScreenCloser,
        tutorialScreenOpened;
import 'package:fl_clash/views/dashboard/widgets/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart' show CommonTargetIcon;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/app_paths.dart';
import '../../helpers/glyph_finders.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';
import '../../helpers/tooltip_finders.dart';

const _ip = '203.0.113.9';

class _RecordingSetupAction extends SetupAction {
  final requests = <bool>[];

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) {
    requests.add(running);
    ref.read(runTimeProvider.notifier).value = running ? 1 : null;
    return Future.value(true);
  }
}

class _Ips extends OutboundIpProbe {
  final refreshed = <String>[];

  @override
  void refresh(Iterable<String> targets) {
    refreshed.addAll(targets);
  }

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

Profile _profile({Map<String, String> headers = const {}}) => Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://sub.example.com/abc',
  label: 'P1',
  autoUpdateDuration: Duration.zero,
  providerHeaders: headers,
);

Group _group(
  String name,
  List<String> proxies, {
  String? now,
  String icon = '',
}) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: now,
  icon: icon,
  all: [for (final proxy in proxies) Proxy(name: proxy, type: 'ss')],
);

/// The DIRECT aggregate card inside the circuit: the only DIRECT readout left
/// on the dashboard. It is a corner card, not part of the header buttons'
/// semantics or gesture targets.
Finder _directLabel() => find.descendant(
  of: find.byType(PortalFilterCircuit),
  matching: find.text('Direct'),
);

/// The DIRECT aggregate card's own box.
Finder _directCard() => find.ancestor(
  of: find.text('Direct'),
  matching: find.byType(Container),
).first;

Finder _connectionsButton() => find.ancestor(
  of: find.byGlyph(AppGlyphs.connections),
  matching: find.byType(IconButton),
);

/// A real one-pixel PNG icon a panel ships for a group.
const _icon =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

void main() {
  late ProviderContainer container;

  setUpAll(() async {
    final home = scratchTempDir('hero');
    addTearDown(() => trashDir(home));
    await useAppPaths(home);
  });

  void setUp_({
    List<Profile> profiles = const [],
    List<Group> groups = const [],
    List<XrayServerConfig>? xrayServers,
    bool running = false,
    bool suspended = false,
    String? logoPath,
    DateTime Function()? clock,
    FakeTransport? pairing,
    bool projectionReady = false,
    Size size = const Size(450, 900),
  }) {
    container = ProviderContainer(
      overrides: [
        initProvider.overrideWithBuild((_, _) => true),
        if (pairing != null) pairingTransportProvider.overrideWithValue(pairing),
        panelLogoPathProvider.overrideWith((_, _) async => logoPath),
        profilesProvider.overrideWith(() => TestProfiles(profiles)),
        // Only DashboardView tests need the file-backed readiness projections;
        // the other Hero fixtures exercise the live view directly.
        if (projectionReady) ...[
          profilePortalRowsProvider.overrideWith((ref) async => const []),
          profilePortalGroupsProvider.overrideWith((ref) async => groups),
        ],
        if (xrayServers != null)
          xrayServersProvider.overrideWith((ref) async => xrayServers),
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
        suspendProvider.overrideWithValue(suspended),
        viewSizeProvider.overrideWithBuild((_, _) => size),
        // The working screen's engine controls (filter strip, mode reasons) read
        // availability from the selected subscription's document. The tests seed the
        // groups directly, so treat both modes as usable: the strip then shows its
        // chips instead of the "unusable format" sentence.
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
        portalFilterClockProvider.overrideWithValue(clock ?? DateTime.now),
      ],
    );
    globalState.container = container;
    addTearDown(container.dispose);
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value =
        profiles.firstOrNull?.id;
    container.listen(groupsProvider, (_, _) {});
    container.read(groupsProvider.notifier).value = indexGroupMembers(groups);
    // No background ping loop in tests: the periodic timer would outlive the widget
    // tree and fail the pending-timer invariant.
    container.read(appSettingProvider.notifier).update(
      (s) => s.copyWith(
        portalPingRulesEnabled: false,
        portalPingXrayEnabled: false,
        // Dashboard layout fixtures represent returning users; first-run
        // onboarding is exercised in tutorial_first_launch_entry_test.dart.
        tutorialSeen: true,
      ),
    );
    if (running) {
      container.read(runTimeProvider.notifier).value = 1;
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    Widget? child,
    String locale = 'en',
    Size size = const Size(450, 900),
    bool reducedMotion = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final content = child ?? const PortalVisualFocusScope(
      child: Scaffold(body: HeroDashboard()),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: Locale(locale),
          child: reducedMotion
              ? Builder(
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(disableAnimations: true),
                    child: content,
                  ),
                )
              : content,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'remaining Simple subscription keeps the work screen after legacy selection is cleared',
    (tester) async {
      setUp_(profiles: [_profile()]);
      container.read(currentProfileIdProvider.notifier).value = null;
      container
          .read(portalProfileSlotsProvider.notifier)
          .selectSimple(1, SimplePortalFormat.xray);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.global));
      await pump(tester);
      expect(find.byType(AddProfileForm), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  const spaceDashboard = PortalVisualFocusScope(
    child: Scaffold(body: HeroDashboard(space: true)),
  );

  testWidgets('first phone screen keeps vanilla order and unfolds a compact QR below the form', (tester) async {
    final transport = FakeTransport();
    setUp_(pairing: transport);
    await pump(tester, child: spaceDashboard, size: const Size(360, 640));
    await tester.pump();
    await tester.pump();
    final brand = find.byType(PortalGatewayCore);
    final form = find.byType(AddProfileForm);
    final qr = find.byKey(const ValueKey('receive-subscription-qr'));
    final scan = find.byKey(const ValueKey('scan-subscription-qr'));
    final toggle = find.byKey(const Key('receive-qr-toggle'));
    final getLink = find.text('No subscription? Get one here');
    expect(brand, findsOneWidget);
    expect(toggle.hitTestable(), findsOneWidget);
    expect(qr, findsNothing);
    expect(scan, findsNothing);
    expect(transport.session, isNull);
    expect(tester.getRect(form).contains(tester.getCenter(toggle)), isTrue);
    expect(tester.getRect(getLink).top - tester.getRect(form).bottom, inInclusiveRange(40, 75));
    final portal = tester.widget<PortalGatewayCore>(brand);
    expect(portal.isStart, isFalse);
    expect(portal.suspended, isFalse);
    expect(portal.runTime, isNull);
    expect(portal.spaceHeight, portal.size);
    final wall = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is PortalWallPainter,
      ),
    );
    expect(wall.left, closeTo(0, .01));
    expect(wall.right, closeTo(360, .01));
    final name = tester.getRect(find.text(appName));
    expect(tester.getRect(brand).bottom, lessThan(name.top));
    expect(tester.getRect(form).top - name.bottom, closeTo(24, .5));
    final anchor = tester.getRect(form).bottom;
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final opening = tester.getSize(find.byType(SubscriptionReceiver)).height;
    expect(tester.getRect(form).bottom, closeTo(anchor, .5));
    await tester.pumpAndSettle();
    expect(tester.getRect(form).bottom, closeTo(anchor, .5));
    expect(opening, inExclusiveRange(0, tester.getSize(find.byType(SubscriptionReceiver)).height));
    expect(tester.getSize(qr).width, lessThanOrEqualTo(144));
    expect(tester.getRect(form).bottom, lessThan(tester.getRect(qr).top));
    expect(tester.getRect(qr).bottom, lessThan(tester.getRect(scan).top));
    final panel = tester.getRect(find.byType(ReceiveSubscriptionPanel));
    for (final link in [
      find.text('No subscription? Get one here'),
      find.byTooltip('💳 Subscribe'),
    ]) {
      expect(tester.getRect(link).top, greaterThan(panel.bottom));
    }
    expect(tester.getRect(scan).width, lessThanOrEqualTo(320));
    await tester.ensureVisible(scan);
    await tester.pumpAndSettle();
    expect(scan.hitTestable(), findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(qr, findsNothing);
    expect(transport.session!.closed, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('first TV screen receives below logo without a scan action', (tester) async {
    system.setTVForTesting(true);
    addTearDown(() => system.setTVForTesting(false));
    setUp_(pairing: FakeTransport());
    await pump(tester, child: spaceDashboard, size: const Size(1280, 720));
    await tester.pump();
    await tester.pump();
    final brand = find.byType(PortalGatewayCore);
    final qr = find.byKey(const ValueKey('receive-subscription-qr'));
    expect(brand, findsOneWidget);
    expect(qr, findsOneWidget);
    expect(tester.getRect(brand).bottom, lessThan(tester.getRect(qr).top));
    expect(find.byKey(const ValueKey('scan-subscription-qr')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('empty screen presents brand before the subscription form', (tester) async {
    setUp_();
    await pump(tester, locale: 'ru', size: const Size(800, 1200));
    final brand = find.byType(PortalGatewayCore);
    final form = find.byType(AddProfileForm);
    expect(brand, findsOneWidget);
    expect(tester.getRect(brand).bottom, lessThan(tester.getRect(form).top));
    expect(tester.widget<PortalGatewayCore>(brand).isStart, isFalse);
    expect(tester.widget<PortalGatewayCore>(brand).spaceHeight, isNull);
    expect(tester.getSize(brand).width, 300);
    final link = find.text('Если подписки нет — можно взять тут');
    expect(link.hitTestable(), findsOneWidget);
    expect(tester.getRect(link).top - tester.getRect(form).bottom, inInclusiveRange(40, 75));
    expect(tester.getRect(brand).top, greaterThan(150));
    expect(find.byType(ReceiveSubscriptionPanel), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('empty screen offers separate web and Telegram links', (tester) async {
    setUp_();
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      launcher,
      (call) async {
        expect(call.method, 'launch');
        final args = call.arguments as Map<dynamic, dynamic>;
        expect(args['useWebView'], isFalse);
        opened.add(args['url'] as String);
        return true;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(launcher, null));
    await pump(tester, child: spaceDashboard, size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byTooltip('💳 Subscribe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No subscription? Get one here'));
    await tester.pump();
    expect(opened, ['https://web.portal-connect.io']);
    await tester.tap(find.byTooltip('💳 Subscribe'));
    await tester.pump();
    expect(opened, [
      'https://web.portal-connect.io',
      'https://t.me/portalconnect_bot',
    ]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'Space uses the same add-profile screen before adding a subscription',
    (tester) async {
      setUp_();
      await pump(tester, child: spaceDashboard, size: const Size(320, 640));
      expect(find.byType(AddProfileForm), findsOneWidget);
      expect(find.byGlyph(AppGlyphs.settings), findsNothing);
      expect(find.text(appName), findsOneWidget);
      expect(find.byMaterialUiTooltip('Open portal'), findsNothing);
      expect(find.byType(PortalGatewayCore), findsOneWidget);
      expect(find.byType(ReceiveSubscriptionPanel), findsNothing);
      expect(find.byKey(const Key('receive-qr-toggle')).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  for (final running in [false, true]) {
    testWidgets(
      'Windows hero exposes the ${running ? 'close' : 'open'} action once',
      (tester) async {
        setUp_(profiles: [_profile()], running: running);
        if (running) {
          container.read(totalTrafficProvider.notifier).value =
              const Traffic(up: 1258291, down: 300000);
        }
        await pump(tester, locale: 'ru');
        final action = running ? 'Закрыть портал' : 'Открыть портал';
        final gateway = find.byType(PortalGatewayCore);
        final button = tester.getSemantics(gateway).getSemanticsData();
        expect(button.flagsCollection.isButton, isTrue);
        expect(button.hasAction(SemanticsAction.tap), isTrue);
        expect(button.label.split('\n').first, action);
        expect(action.allMatches(button.label), hasLength(1));
        if (running) {
          expect(button.label, contains('↓ 293KB · ↑ 1.2MB'));
        }
        expect(button.tooltip, isEmpty);

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getCenter(gateway));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text(action, findRichText: true), findsOneWidget);
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await tester.pump(const Duration(milliseconds: 1));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  testWidgets(
    'Space toggles through the gateway and keeps the timer and plan card',
    (tester) async {
      setUp_(profiles: [_profile()]);
      await pump(tester, child: spaceDashboard);
      final plan = find.byType(PortalPlanCard);
      final gateway = find.byType(PortalGatewayCore);
      final planRect = tester.getRect(plan);
      for (final label in ['Open portal', 'Close portal']) {
        expect(find.byMaterialUiTooltip(label), findsOneWidget);
        expect(find.text(label), findsNothing);
        expect(tester.getRect(plan), planRect);
        expect(
          find.descendant(of: plan, matching: find.text('— / —')),
          findsOneWidget,
        );
        final timer = tester.getRect(find.text('00:00:00'));
        expect(timer.top, greaterThan(tester.getRect(gateway).bottom));
        expect(timer.bottom, lessThan(planRect.top));
        await tester.tap(gateway);
        await tester.pump();
        await tester.pump();
      }
      expect(find.byMaterialUiTooltip('Open portal'), findsOneWidget);
      expect(container.read(isStartProvider), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'Space omits the profile title but keeps header actions, flag and selected П',
    (tester) async {
      setUp_(
        profiles: [
          _profile(headers: const {'flclashx-servicename': 'Trial'}),
        ],
        running: true,
        groups: [
          _group('Europe', [
            '🇩🇪 Germany',
            '🇳🇱 Netherlands',
          ], now: '🇩🇪 Germany'),
        ],
      );
      container
          .read(patchClashConfigProvider.notifier)
          .update((s) => s.copyWith(mode: Mode.rule));
      await pump(tester, child: spaceDashboard, size: const Size(432, 910.5));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Trial'), findsNothing);
      final apps = tester.getRect(find.byGlyph(AppGlyphs.appsList));
      final connections = tester.getRect(_connectionsButton());
      expect(apps.center.dx, lessThan(connections.center.dx));
      final portal = tester.getRect(find.byType(PortalGatewayCore));
      expect(portal.center.dx, closeTo(216, 1));
      expect(portal.size, const Size.square(168));
      expect(portal.top, greaterThan(apps.bottom));
      expect(portal.top, greaterThan(connections.bottom));
      final plan = tester.getRect(find.byType(PortalPlanCard));
      expect(plan.top, greaterThan(portal.bottom));
      final selector = tester.getRect(
        find.byKey(tutorialKeys[TutorialTarget.modeSwitch]!),
      );
      expect(selector.top, greaterThan(plan.bottom));
      expect(find.text('Simple\nmode'), findsOneWidget);
      expect(find.text('Portal\nnetwork'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      final strip = tester.getRect(
        find.byKey(tutorialKeys[TutorialTarget.chipStrip]!),
      );
      expect(strip.top, greaterThan(selector.bottom));
      final row = find.widgetWithText(ListTile, '🇩🇪 Germany');
      expect(tester.getRect(row).top, greaterThanOrEqualTo(strip.bottom));
      expect(
        find.descendant(of: row, matching: find.byGlyph(AppGlyphs.globe)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: row,
          matching: find.image(
            const AssetImage('assets/images/portal_glyph.png'),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text('SS')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'Space large text and a long protocol leave room for the country on a narrow phone',
    (tester) async {
      const size = Size(320, 640);
      const protocol = 'vless + reality + grpc';
      setUp_(
        size: size,
        profiles: [_profile()],
        running: true,
        groups: [
          _group('Europe', ['🇩🇪 Germany'], now: '🇩🇪 Germany').copyWith(
            all: const [Proxy(name: '🇩🇪 Germany', type: protocol)],
          ),
        ],
      );
      container
          .read(patchClashConfigProvider.notifier)
          .update((s) => s.copyWith(mode: Mode.rule));
      await pump(
        tester,
        size: size,
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: spaceDashboard,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      // The server sliver is lazily mounted when it enters the viewport.
      heroScroll.jumpTo(heroScroll.position.maxScrollExtent);
      await tester.pump();
      final row = find.widgetWithText(ListTile, '🇩🇪 Germany');
      expect(
        tester
            .getSize(
              find.descendant(of: row, matching: find.text('🇩🇪 Germany')),
            )
            .width,
        greaterThan(64),
      );
      expect(
        find.descendant(of: row, matching: find.text(protocol.toUpperCase())),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'Space full circuit and a plan announcement leave the desktop list reachable',
    (tester) async {
      const size = Size(1024, 720);
      final now = DateTime.now();
      final names = [for (var i = 0; i < 16; i++) 'Filter$i'];
      setUp_(
        size: size,
        running: true,
        clock: () => now,
        profiles: [
          _profile(headers: const {'announce': 'Maintenance\nMonday\nEvening'}),
        ],
        groups: [
          for (final name in names) _group(name, ['Node A'], now: 'Node A'),
        ],
      );
      container
          .read(patchClashConfigProvider.notifier)
          .update((s) => s.copyWith(mode: Mode.rule));
      final flow = container.read(portalFlowProvider.notifier);
      for (final (index, name) in names.indexed) {
        flow.onRequest(
          TrackerInfo(
            id: name,
            start: now,
            metadata: const Metadata(),
            chains: [index < 10 ? 'Node A' : 'DIRECT', name],
            rule: 'MATCH',
            rulePayload: '',
          ),
          now.subtract(const Duration(seconds: 1)),
        );
        flow.onTraffic({name: (upload: 4096, download: 2048)}, now);
      }
      // Classic reserves the bottom-right slot for DIRECT and keeps
      // excess ordinary filters accessible through the chip strip.
      final circuit = find.byType(PortalFilterCircuit);
      Future<List<String>> visibleNames(Widget? child) async {
        await pump(tester, child: child, size: size);
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.takeException(), isNull);
        expect(_directLabel(), findsOneWidget);
        expect(tester.getSize(circuit).height, PortalCircuitLayout.height);
        final strip = find.byKey(tutorialKeys[TutorialTarget.chipStrip]!);
        for (final name in names) {
          expect(
            find.descendant(of: strip, matching: find.text(name)),
            findsOneWidget,
          );
        }
        return [
          for (final name in names)
            if (find
                .descendant(of: circuit, matching: find.text(name))
                .evaluate()
                .isNotEmpty)
              name,
        ];
      }

      final classic = await visibleNames(null);
      expect(classic, containsAll([...names.take(5), ...names.skip(10)]));
      expect(await visibleNames(spaceDashboard), classic);
      final row = find.widgetWithText(ListTile, 'Node A');
      await tester.ensureVisible(row);
      await tester.pump();
      expect(row.hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('off gateway keeps action accessible but shows a timer below', (tester) async {
    setUp_(profiles: [_profile()]);
    await pump(tester);
    expect(find.text('00:00:00'), findsOneWidget);
    expect(find.text('Open portal'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the dashboard shows no DIRECT readout before the portal starts', (tester) async {
    setUp_(profiles: [_profile()]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    // Not running: the corner rows and their DIRECT aggregate card are absent;
    // the connections icon stands alone in the header.
    expect(find.byType(PortalFilterCircuit), findsNothing);
    expect(find.text('Direct'), findsNothing);
    expect(_connectionsButton(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('network gateway uses actual subscription filter names in corner rows', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Panel Filter', ['Node A'], now: 'Node A'),
      _group('Other Filter', ['Node B'], now: 'Node B'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    final now = DateTime.now();
    final flow = container.read(portalFlowProvider.notifier);
    flow.onRequest(TrackerInfo(
      id: 'real', start: now, metadata: const Metadata(),
      chains: const ['Node A', 'Panel Filter'], rule: 'MATCH', rulePayload: '',
    ), now.subtract(const Duration(seconds: 1)));
    flow.onTraffic({'real': (upload: 4096, download: 0)}, now);
    await pump(tester);
    final circuit = find.byType(PortalFilterCircuit);
    expect(circuit, findsOneWidget);
    // The DIRECT aggregate card lives inside the circuit now, not in the header.
    expect(find.descendant(of: circuit, matching: find.text('DIRECT')), findsNothing);
    expect(find.descendant(of: circuit, matching: find.text('Direct')), findsOneWidget);
    expect(find.descendant(of: circuit, matching: find.text('Panel Filter')), findsOneWidget);
    expect(find.descendant(of: circuit, matching: find.text('Other Filter')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('plan card follows the five-row circuit without a sixth reserved slot', (tester) async {
    setUp_(profiles: [_profile()], running: true);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    final circuit = tester.getRect(find.byType(PortalFilterCircuit));
    final plan = tester.getRect(find.byType(PortalPlanCard));
    expect(plan.top - circuit.top, PortalCircuitLayout.height + 12);
    // The gateway's 168-px square starts at the circuit's top; the plan
    // is close under it instead of reserving an unseen sixth row.
    expect(plan.top - (circuit.top + 168), lessThanOrEqualTo(60));
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'connections icon stays a separate header button beside the DIRECT card',
    (tester) async {
      setUp_(
        profiles: [_profile()],
        running: true,
        groups: [
          _group('Panel Filter', ['Node A'], now: 'Node A'),
        ],
      );
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      final now = DateTime.now();
      final flow = container.read(portalFlowProvider.notifier);
      flow.onRequest(
        TrackerInfo(
          id: 'real',
          start: now,
          metadata: const Metadata(),
          chains: const ['DIRECT', 'Panel Filter'],
          rule: 'MATCH',
          rulePayload: '',
        ),
        now.subtract(const Duration(seconds: 1)),
      );
      flow.onTraffic({'real': (upload: 4096, download: 2048)}, now);
      await pump(tester);

      final button = _connectionsButton();
      expect(button, findsOneWidget);
      expect(tester.widget<IconButton>(button).tooltip, 'Connections');
      expect(
        find.descendant(of: button, matching: find.text('Direct')),
        findsNothing,
      );
      expect(
        find.descendant(of: button, matching: find.text('6.0 KB/s')),
        findsNothing,
      );
      expect(tester.getSemantics(button).label, isNot(contains('Direct')));
      // The DIRECT readout is the circuit's bottom-right aggregate card: the
      // aggregate rate plus the one service row feeding it.
      expect(_directLabel(), findsOneWidget);
      final circuitRect = tester.getRect(find.byType(PortalFilterCircuit));
      final directRect = tester.getRect(_directCard());
      expect(directRect.center.dx, greaterThan(circuitRect.center.dx));
      expect(directRect.center.dy, greaterThan(circuitRect.center.dy));
      expect(find.text('6.0 KB/s'), findsOneWidget);
      final busPaint = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is PortalDirectBusPainter,
      );
      expect(busPaint, findsOneWidget);
      final geometry =
          (tester.widget<CustomPaint>(busPaint).painter! as PortalDirectBusPainter)
              .geometry;
      // The DIRECT wire drops down from the card, then runs right to the
      // viewport edge; no wire enters any header button anymore.
      final lane = geometry.rightLanes.single;
      expect(lane.slot.direct, isTrue);
      expect(lane.path, hasLength(3));
      expect(lane.path[1].dy, greaterThan(lane.path.first.dy));
      expect(lane.path[2].dx, closeTo(geometry.overlayWidth, 0.1));
      for (final point in lane.path) {
        for (final hub in [
          geometry.settingsRect,
          geometry.appsRect,
          geometry.connectionsRect,
          geometry.subscriptionsRect,
        ]) {
          expect(hub.contains(point), isFalse);
        }
      }

      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('the bottom-right DIRECT card shows the aggregate rate and connections still opens', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Panel Filter', ['Node A'], now: 'Node A'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    final now = DateTime.now();
    final flow = container.read(portalFlowProvider.notifier);
    flow.onRequest(TrackerInfo(
      id: 'real', start: now, metadata: const Metadata(),
      chains: const ['DIRECT', 'Panel Filter'], rule: 'MATCH', rulePayload: '',
    ), now.subtract(const Duration(seconds: 1)));
    flow.onTraffic({'real': (upload: 4096, download: 2048)}, now);
    await pump(tester);
    // The bottom-right DIRECT card shows one aggregate rate; the service
    // row contributes to it without displaying a separate rate.
    expect(_directLabel(), findsOneWidget);
    expect(find.text('6.0 KB/s'), findsOneWidget);
    final circuitRect = tester.getRect(find.byType(PortalFilterCircuit));
    final directRect = tester.getRect(_directCard());
    expect(directRect.center.dx, greaterThan(circuitRect.center.dx));
    expect(directRect.center.dy, greaterThan(circuitRect.center.dy));
    // A tap still opens the connections destination: the pushed page on a
    // phone, the root page switch on a desktop.
    await tester.tap(_connectionsButton());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // The double-tap deadline delays the tap by 300 ms, so the push lands at
    // the end of the advance and the entrance builds on the next frames.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final opened = find.byType(ConnectionFeedsView).evaluate().isNotEmpty ||
        container.read(currentPageLabelProvider) == PageLabel.connections;
    expect(opened, isTrue);
    // Close the opened destination so its poll timers do not outlive the test.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    if (navigator.canPop()) {
      navigator.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the DIRECT card rate expires to zero after the direct flow goes idle', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    var now = DateTime.now();
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Panel Filter', ['Node A'], now: 'Node A'),
    ], clock: () => now);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    final flow = container.read(portalFlowProvider.notifier);
    flow.onRequest(TrackerInfo(
      id: 'real', start: now, metadata: const Metadata(),
      chains: const ['DIRECT', 'Panel Filter'], rule: 'MATCH', rulePayload: '',
    ), now.subtract(const Duration(seconds: 1)));
    flow.onTraffic({'real': (upload: 4096, download: 2048)}, now);
    await pump(tester);
    // Live: only the aggregate card footer shows the rate.
    expect(find.text('6.0 KB/s'), findsOneWidget);

    // The wire goes silent. After the live window expires, the existing
    // one-second circuit refresh must bring the DIRECT card to an honest
    // zero — no new traffic event, no new timer.
    now = now.add(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0.0 KB/s'), findsOneWidget);
    expect(find.text('6.0 KB/s'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('a hidden wide dashboard skips header and bus work on traffic and reopens with latest rates', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    final now = DateTime.now();
    var clockNow = now;
    setUp_(
      profiles: [_profile()],
      running: true,
      groups: [
        _group('Panel Filter', ['Node A'], now: 'Node A', icon: _icon),
      ],
      clock: () => clockNow,
      size: const Size(1280, 800),
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    String sessionText(Traffic traffic) =>
        '↓ ${traffic.down.traffic.show} · ↑ ${traffic.up.traffic.show}';
    const initialTotal = Traffic(up: 1258291, down: 300000);
    const nextTotal = Traffic(up: 2500000, down: 600000);
    final flow = container.read(portalFlowProvider.notifier);
    flow.onRequest(
      TrackerInfo(
        id: 'direct-a',
        start: now,
        metadata: const Metadata(),
        chains: const ['DIRECT', 'Panel Filter'],
        rule: 'MATCH',
        rulePayload: '',
      ),
      now.subtract(const Duration(seconds: 1)),
    );
    flow.onTraffic({'direct-a': (upload: 4096, download: 2048)}, now);
    container.read(totalTrafficProvider.notifier).value = initialTotal;
    container.read(requestsProvider.notifier).addRequest(
      TrackerInfo(
        id: 'direct-a',
        start: now,
        metadata: const Metadata(),
        chains: const ['DIRECT', 'Panel Filter'],
        rule: 'MATCH',
        rulePayload: '',
      ),
    );
    container
        .read(trafficsProvider.notifier)
        .addTraffic(const Traffic(up: 4096, down: 2048));

    try {
      await pump(tester, size: const Size(1280, 800));
      // Let the dashboard's one-shot entry animations settle so the frame
      // count below measures only the gated motion clocks.
      await tester.pump(const Duration(milliseconds: 600));
      // Full wide hero: dedicated strip, DIRECT card and connect live with
      // real data.
      expect(find.byType(PortalFilterStrip), findsOneWidget);
      expect(find.text('6.0 KB/s'), findsOneWidget);
      expect(find.text(sessionText(initialTotal)), findsOneWidget);
      expect(find.text('1 · 6 KB/s'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      // Hiding closes the gate. Let the gate-driven rebuild settle, then watch
      // only for hidden traffic work.
      container.read(portalWindowVisualProvider.notifier).setVisible(false);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.transientCallbackCount, 0);
      portalHeroProbe.reset();
      portalDirectBusProbe.reset();

      // Traffic keeps arriving while hidden: none of the header controls or
      // the bus may rebuild or paint, and the visible snapshot stays frozen.
      clockNow = now.add(const Duration(seconds: 1));
      flow.onTraffic({
        'direct-a': (upload: 4096 + 8192, download: 2048 + 4096),
      }, clockNow);
      container.read(totalTrafficProvider.notifier).value = nextTotal;
      container.read(requestsProvider.notifier).addRequest(
        TrackerInfo(
          id: 'direct-b',
          start: clockNow,
          metadata: const Metadata(),
          chains: const ['DIRECT', 'Panel Filter'],
          rule: 'MATCH',
          rulePayload: '',
        ),
      );
      container
          .read(trafficsProvider.notifier)
          .addTraffic(const Traffic(up: 20480, down: 10240));
      container.read(portalRowsRefreshProvider.notifier).bump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(portalHeroProbe.connectBuilds, 0,
          reason: 'hidden traffic must not rebuild the connect button');
      expect(portalDirectBusProbe.builds, 0,
          reason: 'hidden traffic must not rebuild the bus overlay');
      expect(portalDirectBusProbe.measures, 0,
          reason: 'hidden traffic must not measure the bus');
      expect(portalDirectBusProbe.paints, 0,
          reason: 'hidden traffic must not repaint the bus');
      expect(tester.binding.transientCallbackCount, 0);

      // Reopen: the dashboard reads the latest DIRECT, session and live rates.
      portalDirectBusProbe.reset();
      portalHeroProbe.reset();
      container.read(portalWindowVisualProvider.notifier).setVisible(true);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(portalHeroProbe.connectBuilds, greaterThan(0));
      expect(portalDirectBusProbe.builds, greaterThan(0));
      expect(find.text('12.0 KB/s'), findsOneWidget);
      expect(find.text(sessionText(nextTotal)), findsOneWidget);
      expect(find.text('2 · 30 KB/s'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      // Minimized (visible false) follows the same hidden contract.
      container.read(portalWindowVisualProvider.notifier).setVisible(false);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.transientCallbackCount, 0);
      portalHeroProbe.reset();
      portalDirectBusProbe.reset();
      clockNow = clockNow.add(const Duration(seconds: 1));
      flow.onTraffic({
        'direct-a': (
          upload: 4096 + 8192 + 16384,
          download: 2048 + 4096 + 8192,
        ),
      }, clockNow);
      container
          .read(totalTrafficProvider.notifier)
          .value = const Traffic(up: 4200000, down: 900000);
      container
          .read(trafficsProvider.notifier)
          .addTraffic(const Traffic(up: 30720, down: 15360));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(portalHeroProbe.connectBuilds, 0,
          reason: 'minimized traffic must not rebuild the connect button');
      expect(portalDirectBusProbe.paints, 0,
          reason: 'minimized traffic must not repaint the bus');
      expect(tester.binding.transientCallbackCount, 0);

      container.read(portalWindowVisualProvider.notifier).setVisible(true);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('24.0 KB/s'), findsOneWidget);
      expect(
        find.text(
          sessionText(const Traffic(up: 4200000, down: 900000)),
        ),
        findsOneWidget,
      );
      expect(find.text('2 · 45 KB/s'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('reduced motion keeps visible dashboard data live and animation stopped', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    final now = DateTime.now();
    var clockNow = now;
    setUp_(
      profiles: [_profile()],
      running: true,
      groups: [
        _group('Panel Filter', ['Node A'], now: 'Node A', icon: _icon),
      ],
      clock: () => clockNow,
      size: const Size(1280, 800),
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    String sessionText(Traffic traffic) =>
        '↓ ${traffic.down.traffic.show} · ↑ ${traffic.up.traffic.show}';
    const initialTotal = Traffic(up: 1258291, down: 300000);
    const nextTotal = Traffic(up: 2500000, down: 600000);
    final flow = container.read(portalFlowProvider.notifier);
    flow.onRequest(
      TrackerInfo(
        id: 'direct-a',
        start: now,
        metadata: const Metadata(),
        chains: const ['DIRECT', 'Panel Filter'],
        rule: 'MATCH',
        rulePayload: '',
      ),
      now.subtract(const Duration(seconds: 1)),
    );
    flow.onTraffic({'direct-a': (upload: 4096, download: 2048)}, now);
    container.read(totalTrafficProvider.notifier).value = initialTotal;
    container.read(requestsProvider.notifier).addRequest(
      TrackerInfo(
        id: 'direct-a',
        start: now,
        metadata: const Metadata(),
        chains: const ['DIRECT', 'Panel Filter'],
        rule: 'MATCH',
        rulePayload: '',
      ),
    );
    container
        .read(trafficsProvider.notifier)
        .addTraffic(const Traffic(up: 4096, down: 2048));

    try {
      await pump(
        tester,
        size: const Size(1280, 800),
        reducedMotion: true,
      );
      // Let one-shot dashboard entry animations settle; reduced motion keeps
      // the continuous motion clocks stopped.
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.binding.transientCallbackCount, 0);
      expect(
        find.descendant(
          of: find.byType(PortalFilterCircuit),
          matching: find.text('6.0 KB/s'),
        ),
        findsOneWidget,
      );
      expect(find.text(sessionText(initialTotal)), findsOneWidget);
      expect(find.text('1 · 6 KB/s'), findsOneWidget);

      // The visible bus still measures geometry with motion disabled.
      final busPaint = find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter is PortalDirectBusPainter,
      );
      expect(busPaint, findsOneWidget);
      PortalDirectBusPainter busPainter() =>
          tester.widget<CustomPaint>(busPaint).painter! as PortalDirectBusPainter;
      final before = busPainter().geometry;
      expect(before.hasCards, isTrue);
      expect(
        before.width,
        closeTo(tester.getRect(find.byType(PortalFilterCircuit)).width, 0.01),
      );
      tester.view.physicalSize = const Size(1000, 800);
      container.read(viewSizeProvider.notifier).value = const Size(1000, 800);
      await tester.pump();
      await tester.pump();
      final after = busPainter().geometry;
      expect(after.width, isNot(closeTo(before.width, 0.01)),
          reason: 'bus geometry must follow a visible resize');
      expect(
        after.width,
        closeTo(tester.getRect(find.byType(PortalFilterCircuit)).width, 0.01),
      );
      expect(tester.binding.transientCallbackCount, 0);

      // Fresh traffic, session bytes, live rate and badge all reach the
      // visible controls while the animation gate stays closed.
      clockNow = now.add(const Duration(seconds: 1));
      flow.onTraffic({
        'direct-a': (upload: 4096 + 8192, download: 2048 + 4096),
      }, clockNow);
      container.read(totalTrafficProvider.notifier).value = nextTotal;
      container.read(portalConnectionsBadgeProvider.notifier).toggle();
      container.read(requestsProvider.notifier).addRequest(
        TrackerInfo(
          id: 'direct-b',
          start: clockNow,
          metadata: const Metadata(),
          chains: const ['DIRECT', 'Panel Filter'],
          rule: 'MATCH',
          rulePayload: '',
        ),
      );
      container
          .read(trafficsProvider.notifier)
          .addTraffic(const Traffic(up: 6144, down: 2048));
      await tester.pump();
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(PortalFilterCircuit),
          matching: find.text('12.0 KB/s'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _connectionsButton(), matching: find.text('2')),
        findsOneWidget,
      );
      final badge = tester.widget<Badge>(
        find.descendant(of: _connectionsButton(), matching: find.byType(Badge)).first,
      );
      expect(badge.isLabelVisible, isTrue);
      expect(find.text(sessionText(nextTotal)), findsOneWidget);
      expect(find.text('2 · 8 KB/s'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);

      // Button taps still toggle the shared running state without motion.
      final connect = find.byKey(tutorialKeys[TutorialTarget.start]!);
      expect(find.byMaterialUiTooltip('Close portal'), findsOneWidget);
      await tester.tap(connect);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byMaterialUiTooltip('Open portal'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.tap(connect);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byMaterialUiTooltip('Close portal'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('the bus packet ticker stops when the direct flow goes idle', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    var now = DateTime.now();
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Panel Filter', ['Node A'], now: 'Node A'),
    ]);
    final flow = container.read(portalFlowProvider.notifier);
    flow.onRequest(TrackerInfo(
      id: 'real', start: now, metadata: const Metadata(),
      chains: const ['DIRECT', 'Panel Filter'], rule: 'MATCH', rulePayload: '',
    ), now.subtract(const Duration(seconds: 1)));
    flow.onTraffic({'real': (upload: 4096, download: 2048)}, now);
    final settingsKey = GlobalKey();
    final appsKey = GlobalKey();
    final connectionsKey = GlobalKey();
    final subscriptionsKey = GlobalKey();
    final circuitKey = GlobalKey();
    try {
      await pump(tester, child: PortalVisualFocusScope(
        child: PortalDirectBusOverlay(
          settingsKey: settingsKey,
          appsKey: appsKey,
          connectionsKey: connectionsKey,
          subscriptionsKey: subscriptionsKey,
          circuitKey: circuitKey,
          subscriptionFilters: const ['Panel Filter'],
          clock: () => now,
          child: Column(
            children: [
              Row(children: [
                SizedBox(key: settingsKey, width: 48, height: 48),
                SizedBox(key: appsKey, width: 48, height: 48),
                const Spacer(),
                SizedBox(key: connectionsKey, width: 48, height: 48),
                SizedBox(key: subscriptionsKey, width: 48, height: 48),
              ]),
              const SizedBox(height: 8),
              PortalFilterCircuit(
                key: circuitKey,
                subscriptionFilters: const ['Panel Filter'],
                clock: () => now,
                child: const SizedBox(width: 168, height: 204),
              ),
            ],
          ),
        ),
      ));
      await tester.pump();
      // Live: both motion consumers run their packet tickers.
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      // Silent wire: the shared refresh must stop the bus packets together
      // with the circuit's own lanes, with no new traffic event.
      now = now.add(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('the session bytes stay visible above the group mark', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      const Group(
        type: GroupType.Selector,
        name: 'Auto',
        hidden: false,
        now: 'Node 0',
        icon: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
        all: [Proxy(name: 'Node 0', type: 'ss')],
      ),
    ]);
    container.read(totalTrafficProvider.notifier).value =
        const Traffic(up: 1258291, down: 300000);
    await pump(tester);
    // The session counter stays at the top of the lit portal, and the
    // group's own art stays in the centre.
    expect(find.text('↓ 293KB · ↑ 1.2MB'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PortalGatewayCore),
        matching: find.byType(CommonTargetIcon),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('tapping any blank space clears the visual focus only', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', ['Node 0'], now: 'Node 0'),
      _group('Beta', ['Node 1'], now: 'Node 1'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    container.read(portalGroupProvider.notifier).pick('Auto');
    container.read(portalFilterFocusProvider.notifier).select('Auto');
    await tester.pump();
    expect(container.read(portalFilterFocusProvider), 'Auto');
    // Blank header space between the remaining actions; no profile title is shown.
    final apps = tester.getRect(find.byGlyph(AppGlyphs.appsList));
    final connections = tester.getRect(_connectionsButton());
    await tester.tapAt(Offset((apps.right + connections.left) / 2, apps.center.dy));
    await tester.pump();
    // Visual focus cleared; the group selection never moved.
    expect(container.read(portalFilterFocusProvider), isNull);
    expect(container.read(portalGroupProvider), 'Auto');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the DIRECT card label follows the app locale', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Panel Filter', ['Node A'], now: 'Node A'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester, locale: 'ru');
    // The bottom-right aggregate card carries the localized label.
    expect(
      find.descendant(of: find.byType(PortalFilterCircuit), matching: find.text('Прямо')),
      findsOneWidget,
    );
    expect(find.text('Direct'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the connections button keeps the double-tap badge trick', (tester) async {
    setUp_(
      profiles: [_profile()],
      running: true,
      groups: [
        _group('Panel Filter', ['Node A'], now: 'Node A'),
      ],
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    expect(container.read(portalConnectionsBadgeProvider), isFalse);
    final button = _connectionsButton();
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalConnectionsBadgeProvider), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the DIRECT card has no button surface', (
    tester,
  ) async {
    setUp_(
      profiles: [_profile()],
      running: true,
      groups: [
        _group('Panel Filter', ['Node A'], now: 'Node A'),
      ],
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    // The DIRECT readout is a corner card: no ink well or icon button inside
    // it, and the connections icon remains the only header button.
    expect(_directLabel(), findsOneWidget);
    expect(find.descendant(of: _directCard(), matching: find.byType(InkWell)), findsNothing);
    expect(find.descendant(of: _directCard(), matching: find.byType(IconButton)), findsNothing);
    expect(_connectionsButton(), findsOneWidget);
    expect(tester.widget<IconButton>(_connectionsButton()).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the DIRECT card and connections button have separate semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    setUp_(
      profiles: [_profile()],
      running: true,
      groups: [
        _group('Panel Filter', ['Node A'], now: 'Node A'),
      ],
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    final data = tester.getSemantics(find.text('Direct')).getSemanticsData();
    expect(data.flagsCollection.isButton, isFalse);
    expect(data.label, contains('Direct'));
    final button = tester.getSemantics(_connectionsButton()).getSemanticsData();
    expect(button.flagsCollection.isButton, isTrue);
    expect(tester.widget<IconButton>(_connectionsButton()).tooltip, 'Connections');
    expect(button.label, isNot(contains('Direct')));
    expect(button.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('selecting a strip filter and tapping a corner card keeps the filter icon out of the portal', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', ['Node 0'], now: 'Node 0'),
      _group('Chat', ['Node 1'], now: 'Node 1', icon: _icon),
      _group('Panel Filter', ['Node A'], now: 'Node A', icon: _icon),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    final now = DateTime.now();
    final flow = container.read(portalFlowProvider.notifier);
    flow.onRequest(TrackerInfo(
      id: 'real', start: now, metadata: const Metadata(),
      chains: const ['Node A', 'Panel Filter'], rule: 'MATCH', rulePayload: '',
    ), now.subtract(const Duration(seconds: 1)));
    flow.onTraffic({'real': (upload: 4096, download: 0)}, now);
    await pump(tester);
    final portal = find.byType(PortalGatewayCore);
    // Default: no filter icon sits in the portal centre.
    expect(
      find.descendant(of: portal, matching: find.byType(CommonTargetIcon)),
      findsNothing,
    );
    // The owner taps a real strip chip: visual focus selects Chat. The
    // dedicated PortalFilterStrip is the wide layout's strip; the test
    // mirrors the owner's desktop window.
    tester.view.physicalSize = const Size(1280, 800);
    container.read(viewSizeProvider.notifier).value = const Size(1280, 800);
    // The filter's entrance is clipped to its own row; wait until the chip is visible.
    await tester.pump(const Duration(milliseconds: 300));
    final chip = find.descendant(
      of: find.byType(PortalFilterStrip),
      matching: find.text('Chat'),
    );
    expect(chip, findsOneWidget);
    await tester.ensureVisible(chip);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(tester.getCenter(chip));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(container.read(portalFilterFocusProvider), 'Chat');
    expect(
      find.descendant(of: portal, matching: find.byType(CommonTargetIcon)),
      findsNothing,
    );
    // Then the owner taps a different corner filter card: visual focus
    // moves to that card's chip, without moving the routing selection.
    final selectedGroup = container.read(portalGroupProvider);
    final card = find.descendant(
      of: find.byType(PortalFilterCircuit),
      matching: find.text('Panel Filter'),
    );
    expect(card, findsOneWidget);
    await tester.tap(card);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(container.read(portalFilterFocusProvider), 'Panel Filter',
        reason: 'a corner card tap must select its matching chip');
    expect(container.read(portalGroupProvider), selectedGroup);
    expect(
      find.descendant(of: portal, matching: find.byType(CommonTargetIcon)),
      findsNothing,
      reason: 'the selected filter icon must never appear in the portal centre',
    );
    // The connected art stays: the gateway is still lit.
    expect(tester.widget<PortalGatewayCore>(portal).isStart, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the simple-mode portal keeps its connected group mark', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', ['Node 0'], now: 'Node 0', icon: _icon),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    await pump(tester);
    final portal = find.byType(PortalGatewayCore);
    expect(tester.widget<PortalGatewayCore>(portal).isStart, isTrue);
    expect(
      find.descendant(of: portal, matching: find.byType(CommonTargetIcon)),
      findsOneWidget,
      reason: 'the simple-mode connected mark must stay',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the lit portal shows the session transferred bytes on top, elapsed below', (tester) async {
    setUp_(profiles: [_profile()], running: true);
    container.read(totalTrafficProvider.notifier).value =
        const Traffic(up: 1258291, down: 300000);
    await pump(tester);
    // Top: the session's download+upload from the core's own counters.
    expect(find.text('↓ 293KB · ↑ 1.2MB'), findsOneWidget);
    // Bottom: the elapsed time stays.
    expect(find.textContaining(RegExp(r'^00:')), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('reduced motion keeps live DIRECT card data and filter focus working with no ticks', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    final now = DateTime.now();
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', ['Node 0'], now: 'Node 0'),
      _group('Beta', ['Node 1'], now: 'Node 1'),
    ], clock: () => now);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    try {
      await pump(
        tester,
        child: const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: PortalVisualFocusScope(
            child: Scaffold(body: HeroDashboard()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.binding.transientCallbackCount, 0);

      final flow = container.read(portalFlowProvider.notifier);
      flow.onRequest(TrackerInfo(
        id: 'real', start: now, metadata: const Metadata(),
        chains: const ['DIRECT', 'Panel Filter'], rule: 'MATCH', rulePayload: '',
      ), now.subtract(const Duration(seconds: 1)));
      flow.onTraffic({'real': (upload: 8192, download: 4096)}, now);
      await tester.pump();
      expect(find.text('12.0 KB/s'), findsWidgets);
      expect(tester.binding.transientCallbackCount, 0);

      final betaChip = find.text('Beta');
      expect(betaChip, findsOneWidget);
      await tester.tapAt(tester.getCenter(betaChip));
      // onDoubleTap delays the single-tap recognizer until the double-tap timeout.
      await tester.pump(const Duration(milliseconds: 400));
      expect(container.read(portalFilterFocusProvider), 'Beta');
      // Let one-shot selection transitions finish, then prove no endless
      // decorative ticker is left running under reduced motion.
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    }
  });

  testWidgets('network portal never draws a filter icon, including after focus clears', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    setUp_(profiles: [_profile()], running: true, groups: [
      const Group(
        type: GroupType.Selector,
        name: 'Auto',
        hidden: false,
        now: 'Node 0',
        icon: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
        all: [Proxy(name: 'Node 0', type: 'ss')],
      ),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    expect(
      find.descendant(
        of: find.byType(PortalGatewayCore),
        matching: find.byType(CommonTargetIcon),
      ),
      findsNothing,
      reason: 'network mode leaves the portal centre free of filter icons',
    );
    container.read(portalFilterFocusProvider.notifier).select('Auto');
    await tester.pump();
    // Selected: the mark leaves; the portal still shows its connected art.
    expect(
      find.descendant(
        of: find.byType(PortalGatewayCore),
        matching: find.byType(CommonTargetIcon),
      ),
      findsNothing,
    );
    expect(find.byType(PortalGatewayCore), findsOneWidget);
    container.read(portalFilterFocusProvider.notifier).clear();
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(PortalGatewayCore),
        matching: find.byType(CommonTargetIcon),
      ),
      findsNothing,
      reason: 'clearing focus must not restore the network filter icon',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('tapping the strip blank space clears the visual focus only', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', ['Node 0'], now: 'Node 0'),
      _group('Beta', ['Node 1'], now: 'Node 1'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    tester.view.physicalSize = const Size(1280, 800);
    container.read(viewSizeProvider.notifier).value = const Size(1280, 800);
    await tester.pump();
    container.read(portalGroupProvider.notifier).pick('Auto');
    container.read(portalFilterFocusProvider.notifier).select('Auto');
    await tester.pump();
    expect(container.read(portalFilterFocusProvider), 'Auto');
    // Tap the strip's own blank area, right of the chips.
    final strip = find.byKey(tutorialKeys[TutorialTarget.chipStrip]!);
    final rect = tester.getRect(strip);
    await tester.tapAt(Offset(rect.right - 8, rect.center.dy));
    await tester.pump(const Duration(milliseconds: 400));
    // Visual focus cleared; the group selection never moved.
    expect(container.read(portalFilterFocusProvider), isNull);
    expect(container.read(portalGroupProvider), 'Auto');
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'on TV the header stays free of the DIRECT readout and the connections icon is pressable',
    (tester) async {
      system.setTVForTesting(true);
      addTearDown(() => system.setTVForTesting(false));
      setUp_(
        profiles: [_profile()],
        groups: [
          _group('Auto', ['Node 0'], now: 'Node 0'),
        ],
      );
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      await pump(tester);
      // The DIRECT readout lives in the circuit's aggregate card now; before
      // the portal runs nothing shows it, and the header keeps only the
      // connections icon, available to the TV remote as well as touch.
      expect(find.text('Direct'), findsNothing);
      expect(tester.widget<IconButton>(_connectionsButton()).onPressed, isNotNull);
      final connectionsInk = tester.widget<InkWell>(
        find.descendant(of: _connectionsButton(), matching: find.byType(InkWell)).first,
      );
      expect(connectionsInk.canRequestFocus, isTrue);
      expect(connectionsInk.onTap, isNotNull);
      expect(
        find.ancestor(
          of: _connectionsButton(),
          matching: find.byWidgetPredicate(
            (widget) => widget is ExcludeFocus && widget.excluding,
          ),
        ),
        findsNothing,
      );
      // The portal connect button is still reachable and interactive: no
      // exclusion above it, and a press still starts the portal.
      final connect = find.byKey(tutorialKeys[TutorialTarget.start]!);
      expect(connect, findsOneWidget);
      expect(
        find.ancestor(
          of: connect,
          matching: find.byWidgetPredicate(
            (widget) => widget is ExcludeFocus && widget.excluding,
          ),
        ),
        findsNothing,
      );
      // D-pad traversal: the portal button stays in the focus graph (its ink
      // well can request focus and nothing above it excludes it) and Select
      // still starts the portal.
      final ink = find
          .descendant(of: connect, matching: find.byType(InkWell))
          .first;
      final inkWell = tester.widget<InkWell>(ink);
      expect(
        inkWell.canRequestFocus,
        isTrue,
        reason: 'the portal button must stay in the D-pad traversal graph',
      );
      expect(inkWell.onTap, isNotNull);
      await tester.tap(connect);
      await tester.pump();
      final action =
          container.read(setupActionProvider.notifier) as _RecordingSetupAction;
      expect(action.requests, [true]);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'TV D-pad skips corner cards and DIRECT readout but reaches ordered server rows',
    (tester) async {
      system.setTVForTesting(true);
      addTearDown(() => system.setTVForTesting(false));
      final now = DateTime.now();
      setUp_(
        profiles: [_profile()],
        running: true,
        groups: [
          _group('Alpha', ['Node A', 'Node B', 'Node C'], now: 'Node A'),
          _group('Beta', ['Node D'], now: 'Node D'),
        ],
        size: const Size(1280, 900),
        clock: () => now,
      );
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.read(portalGroupProvider.notifier).pick('Alpha');
      final flow = container.read(portalFlowProvider.notifier);
      for (final (id, chain) in [
        ('alpha', ['Node A', 'Alpha']),
        ('beta', ['DIRECT', 'Beta']),
      ]) {
        flow.onRequest(
          TrackerInfo(
            id: id,
            start: now,
            metadata: const Metadata(),
            chains: chain,
            rule: 'MATCH',
            rulePayload: '',
          ),
          now.subtract(const Duration(seconds: 1)),
        );
        flow.onTraffic({id: (upload: 4096, download: 0)}, now);
      }
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RemoteFocusAdapter(
            enabled: system.isTV,
            child: TestApp(
              locale: const Locale('en'),
              child: FocusTraversalGroup(
                policy: PageTraversalPolicy(),
                child: const PageFocusScope(
                  child: PortalVisualFocusScope(
                    child: Scaffold(body: HeroDashboard()),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.descendant(of: find.byType(PortalFilterCircuit), matching: find.text('Direct')), findsOneWidget);
      final circuit = find.byType(PortalFilterCircuit);
      expect(
        find.descendant(of: circuit, matching: find.text('Alpha')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: circuit, matching: find.text('Beta')),
        findsOneWidget,
      );
      final excluded = find.byWidgetPredicate(
        (widget) => widget is ExcludeFocus && widget.excluding,
      );
      for (final label in ['Alpha', 'Beta']) {
        expect(
          find.ancestor(
            of: find.descendant(of: circuit, matching: find.text(label)),
            matching: excluded,
          ),
          findsOneWidget,
        );
      }
      // The DIRECT card carries no ink wells on TV; the connections icon
      // stays a real button.
      expect(
        find.descendant(of: _directCard(), matching: find.byType(InkWell)),
        findsNothing,
      );
      expect(tester.widget<IconButton>(_connectionsButton()).onPressed, isNotNull);
      final gateway = find.byType(PortalGatewayCore);
      Focus.of(tester.element(gateway)).requestFocus();
      await tester.pump();
      expect(Focus.of(tester.element(gateway)).hasFocus, isTrue);

      final seen = <String>[];
      for (var step = 0; step < 40 && seen.length < 3; step++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 100));
        final focused = find.byElementPredicate(
          (element) =>
              identical(element, FocusManager.instance.primaryFocus?.context),
        );
        expect(focused, findsOneWidget);
        expect(
          find.ancestor(
            of: focused,
            matching: find.byWidgetPredicate(
              (widget) => widget is ExcludeFocus && widget.excluding,
            ),
          ),
          findsNothing,
          reason: 'TV focus entered a corner card or the DIRECT card',
        );
        final row = find.ancestor(of: focused, matching: find.byType(ListTile));
        if (row.evaluate().isEmpty) continue;
        for (final node in ['Node A', 'Node B', 'Node C']) {
          if (find
                  .descendant(of: row.first, matching: find.text(node))
                  .evaluate()
                  .isNotEmpty &&
              !seen.contains(node)) {
            seen.add(node);
          }
        }
      }
      expect(seen, [
        'Node A',
        'Node B',
        'Node C',
      ], reason: 'D-pad must reach each server row from the portal in order');
      var gatewayReached = false;
      for (var step = 0; step < 12 && !gatewayReached; step++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump(const Duration(milliseconds: 100));
        final focused = find.byElementPredicate(
          (element) =>
              identical(element, FocusManager.instance.primaryFocus?.context),
        );
        expect(find.ancestor(of: focused, matching: excluded), findsNothing);
        gatewayReached = Focus.of(tester.element(gateway)).hasFocus;
      }
      expect(
        gatewayReached,
        isTrue,
        reason: 'the gateway must remain reachable by D-pad from server rows',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      final action =
          container.read(setupActionProvider.notifier) as _RecordingSetupAction;
      expect(action.requests, [false]);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('simple mode shows no corner rows even while the portal runs', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Panel Filter', ['Node A'], now: 'Node A'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    await pump(tester);
    expect(find.byType(PortalFilterCircuit), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the corner rows leave the dashboard when the portal stops', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Panel Filter', ['Node A'], now: 'Node A'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await pump(tester);
    expect(find.byType(PortalFilterCircuit), findsOneWidget);
    container.read(runTimeProvider.notifier).value = null;
    await tester.pump();
    expect(find.byType(PortalFilterCircuit), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  for (final space in [false, true]) {
    testWidgets('narrow network pins only filters (space=$space)', (
      tester,
    ) async {
      setUp_(
        profiles: [_profile()],
        running: true,
        groups: [
          _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
        ],
      );
      container
          .read(patchClashConfigProvider.notifier)
          .update((s) => s.copyWith(mode: Mode.rule));
      await pump(tester, child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(padding: const EdgeInsets.only(top: 32)),
          child: PortalVisualFocusScope(child: Scaffold(body: HeroDashboard(space: space))),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 400));
      final selector = find.byType(PortalModeSwitch);
      final strip = find.byKey(tutorialKeys[TutorialTarget.chipStrip]!);
      expect(selector, findsOneWidget);
      expect(strip, findsOneWidget);
      expect(find.byType(PinnedHeaderSliver), findsOneWidget);
      final selectorBefore = tester.getTopLeft(selector).dy;
      final stripBefore = tester.getTopLeft(strip).dy;
      expect(stripBefore, greaterThan(selectorBefore));
      heroScroll.jumpTo(150);
      await tester.pump();
      expect(tester.getTopLeft(selector).dy, closeTo(selectorBefore - 150, 1));
      expect(tester.getTopLeft(strip).dy, closeTo(stripBefore - 150, 1));
      heroScroll.jumpTo(650);
      await tester.pump();
      expect(selector, findsNothing);
      expect(strip, findsOneWidget);
      expect(tester.getTopLeft(strip).dy, inInclusiveRange(32, 48));
      expect(find.byKey(const ValueKey('portal-scroll-toggle')), findsOneWidget);
      heroScroll.jumpTo(0);
      await tester.pump();
      expect(tester.getTopLeft(selector).dy, closeTo(selectorBefore, 1));
      expect(find.byKey(const ValueKey('portal-scroll-toggle')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
    });

  }

  testWidgets('filter tiles keep their narrow-screen left edge at the wide breakpoint', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      for (var i = 0; i < 12; i++)
        _group('Filter $i', ['Node $i'], now: 'Node $i'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester, size: const Size(687, 800));
    await tester.pump(const Duration(milliseconds: 400));
    final strip = find.byKey(tutorialKeys[TutorialTarget.chipStrip]!);
    final stripElement = tester.element(find.byType(PortalFilterStrip));
    final narrow = tester.getRect(strip);
    await tester.drag(strip, const Offset(-160, 0));
    await tester.pump(const Duration(milliseconds: 600));
    final scroller = find.descendant(of: strip, matching: find.byType(Scrollable));
    final scrollState = tester.state<ScrollableState>(scroller);
    final offset = scrollState.position.pixels;
    expect(offset, greaterThan(0));
    tester.view.physicalSize = const Size(688, 800);
    container.read(viewSizeProvider.notifier).value = const Size(688, 800);
    await tester.pump();
    final wide = tester.getRect(strip);
    expect(tester.element(find.byType(PortalFilterStrip)), same(stripElement));
    expect(wide.left, closeTo(narrow.left, .1));
    expect(wide.width, closeTo(narrow.width + 1, .1));
    expect(tester.state<ScrollableState>(scroller), same(scrollState));
    expect(scrollState.position.pixels, closeTo(offset, 1),
        reason: 'pinning must not restart the tiles');
    expect(find.byType(PinnedHeaderSliver), findsNothing);
    tester.view.physicalSize = const Size(687, 800);
    container.read(viewSizeProvider.notifier).value = const Size(687, 800);
    await tester.pump();
    expect(tester.element(find.byType(PortalFilterStrip)), same(stripElement));
    expect(tester.getRect(strip), narrow);
    expect(scrollState.position.pixels, closeTo(offset, 1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('floating power control vanishes on the pinned hero frame', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester, size: const Size(687, 800));
    await tester.pump(const Duration(milliseconds: 400));
    heroScroll.jumpTo(650);
    await tester.pump(const Duration(milliseconds: 300));
    final fab = find.byKey(const ValueKey('portal-scroll-toggle'));
    expect(fab, findsOneWidget);
    expect(find.byType(PinnedHeaderSliver), findsWidgets);
    tester.view.physicalSize = const Size(688, 800);
    container.read(viewSizeProvider.notifier).value = const Size(688, 800);
    await tester.pump();
    expect(fab, findsNothing);
    expect(find.byType(PinnedHeaderSliver), findsNothing);
    tester.view.physicalSize = const Size(687, 800);
    container.read(viewSizeProvider.notifier).value = const Size(687, 800);
    await tester.pump();
    expect(find.byType(PinnedHeaderSliver), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('nested hero uses its actual width for both pinning and FAB', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    var width = 687.0;
    late StateSetter resize;
    await pump(tester, size: const Size(800, 800), child: Scaffold(
      body: StatefulBuilder(builder: (context, setState) {
        resize = setState;
        return Align(alignment: Alignment.topLeft, child: SizedBox(
          width: width, child: const PortalVisualFocusScope(child: HeroDashboard()),
        ));
      }),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    heroScroll.jumpTo(650);
    await tester.pump(const Duration(milliseconds: 300));
    final fab = find.byKey(const ValueKey('portal-scroll-toggle'));
    expect(find.byType(PinnedHeaderSliver), findsWidgets);
    expect(fab, findsOneWidget);
    resize(() => width = 688);
    await tester.pump();
    expect(find.byType(PinnedHeaderSliver), findsNothing);
    expect(fab, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('wide filter entrance stays in its own row below the mode selector', (tester) async {
    setUp_(profiles: [_profile()], running: true, size: const Size(1280, 800), groups: [
      _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester, child: spaceDashboard, size: const Size(1280, 800));
    await tester.pump(const Duration(milliseconds: 25));
    final clip = find.ancestor(
      of: find.byType(PortalFilterStrip), matching: find.byType(ClipRect),
    ).first;
    final gap = tester.getTopLeft(clip).dy -
        tester.getBottomLeft(find.byType(PortalModeSwitch)).dy;
    expect(gap, inInclusiveRange(4, 12));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('wide network strip sits tight above the first server row', (tester) async {
    setUp_(profiles: [_profile()], running: true, size: const Size(1280, 800), groups: [
      _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester, child: spaceDashboard, size: const Size(1280, 800));
    await tester.pump(const Duration(milliseconds: 600));
    final gap = tester.getTopLeft(find.widgetWithText(ListTile, 'Node 0')).dy -
        tester.getBottomLeft(find.byKey(tutorialKeys[TutorialTarget.chipStrip]!)).dy;
    expect(gap, inInclusiveRange(0, 12));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('wide simple selector sits tight above the first server row', (tester) async {
    setUp_(profiles: [_profile()], size: const Size(1280, 800), xrayServers: [
      for (var i = 0; i < 45; i++)
        XrayServerConfig(name: 'Node $i', protocol: 'socks', port: 1080 + i, config: const {}),
    ]);
    container.read(portalProfileSlotsProvider.notifier)
        .selectSimple(1, SimplePortalFormat.xray);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.global));
    container.read(appSettingProvider.notifier)
        .update((s) => s.copyWith(portalSimpleIntroSeen: true));
    await pump(tester, child: spaceDashboard, size: const Size(1280, 800));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(PortalFilterStrip), findsNothing);
    final gap = tester.getTopLeft(find.widgetWithText(ListTile, 'Node 0')).dy -
        tester.getBottomLeft(find.byType(PortalModeSwitch)).dy;
    expect(gap, inInclusiveRange(0, 12));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('mode changes keep one selector and the network strip', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
    ]);
    container.read(portalProfileSlotsProvider.notifier)
        .selectSimple(1, SimplePortalFormat.xray);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester, child: spaceDashboard);
    heroScroll.jumpTo(150);
    await tester.pump();
    expect(find.byType(PortalModeSwitch), findsOneWidget);
    expect(find.byType(PortalFilterStrip), findsOneWidget);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.global));
    await tester.pump();
    expect(find.byType(PortalModeSwitch), findsOneWidget);
    expect(find.byType(PortalFilterStrip), findsNothing);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await tester.pump();
    expect(find.byType(PortalFilterStrip), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('narrow controls scroll at large text scale', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Auto', [for (var i = 0; i < 20; i++) 'Node $i'], now: 'Node 0'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(
      tester,
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(4),
          ),
          child: spaceDashboard,
        ),
      ),
    );
    expect(find.byType(PortalModeSwitch), findsOneWidget);
    expect(find.byType(PortalFilterStrip), findsOneWidget);
    final before = tester.getTopLeft(find.byType(PortalModeSwitch)).dy;
    await tester.dragFrom(const Offset(225, 700), const Offset(0, -650));
    await tester.pump(const Duration(milliseconds: 350));
    expect(heroScroll.offset, greaterThan(0));
    expect(tester.getTopLeft(find.byType(PortalFilterStrip)).dy, lessThan(before));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('floating Portal toggle appears past hero and hides on return', (
    tester,
  ) async {
    setUp_(
      profiles: [_profile()],
      running: true,
      groups: [
        _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
      ],
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester, child: spaceDashboard);
    final fab = find.byKey(const ValueKey('portal-scroll-toggle'));
    expect(fab, findsNothing);
    await tester.dragFrom(const Offset(225, 700), const Offset(0, -650));
    await tester.pump(const Duration(milliseconds: 350));
    expect(fab, findsOneWidget);
    expect(tester.getRect(fab).right, greaterThan(375));
    expect(tester.getRect(fab).bottom, greaterThan(800));
    await tester.tap(fab);
    await tester.pump();
    expect(container.read(isStartProvider), isFalse);
    await tester.tap(fab);
    await tester.pump();
    expect(container.read(isStartProvider), isTrue);
    heroScroll.jumpTo(0);
    await tester.pump();
    expect(fab.hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(fab, findsNothing, reason: 'returning to hero hides the toggle');
    heroScroll.jumpTo(650);
    await tester.pump();
    expect(fab, findsOneWidget);
    tester.view.physicalSize = const Size(1280, 800);
    container.read(viewSizeProvider.notifier).value = const Size(1280, 800);
    await tester.pump();
    expect(fab, findsNothing, reason: 'wide layout never floats over fixed controls');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  Future<Finder> pumpScrollToggle(
    WidgetTester tester, {
    bool reducedMotion = false,
    bool suspended = false,
    String locale = 'en',
    LiquidGlassQuality? glassQuality,
  }) async {
    setUp_(
      profiles: [_profile()],
      running: true,
      suspended: suspended,
      groups: [
        _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
      ],
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(
      tester,
      child: glassQuality == null
          ? spaceDashboard
          : LiquidGlassScope(
              enabled: true,
              quality: glassQuality,
              child: spaceDashboard,
            ),
      locale: locale,
      reducedMotion: reducedMotion,
    );
    heroScroll.jumpTo(650);
    await tester.pump();
    return find.byKey(const ValueKey('portal-scroll-toggle'));
  }

  testWidgets(
    'scroll toggle ticks each second from the live session after Starting',
    (tester) async {
      final fab = await pumpScrollToggle(tester);
      final previous = portalRuntime.status.value;
      addTearDown(() => portalRuntime.status.value = previous);
      Finder clock(String time) =>
          find.descendant(of: fab, matching: find.text(time));
      portalRuntime.status.value = const PortalRuntimeStatus(
        generation: 2,
        phase: 'Starting',
      );
      await tester.pump();
      expect(tester.getSemantics(fab).value, 'Connecting…');
      expect(clock('00:00'), findsNothing);
      final elapsed = container.read(runTimeProvider.notifier);
      elapsed.value = 0;
      portalRuntime.status.value = const PortalRuntimeStatus(
        generation: 2,
        phase: 'Active',
        owner: PortalOwner.mihomo,
      );
      await tester.pump();
      expect(clock('00:00'), findsOneWidget);
      // Feed the same millisecond bank as SetupAction from Flutter's fake clock.
      // Nothing else (traffic, mode, owner or scroll) changes between ticks.
      final tick = Timer.periodic(const Duration(seconds: 1), (_) {
        elapsed.value = elapsed.value! + 1000;
      });
      try {
        for (final expected in ['00:01', '00:02', '00:03']) {
          await tester.pump(const Duration(seconds: 1));
          expect(tester.getSemantics(fab).value, contains('00:$expected'));
          expect(clock(expected), findsOneWidget);
        }
        elapsed.value = 3599000;
        await tester.pump();
        expect(clock('59:59'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        expect(clock('1:00:00'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        expect(clock('1:00:01'), findsOneWidget);
      } finally {
        tick.cancel();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 500));
      }
    },
  );

  double symbolScale(WidgetTester tester) {
    final box = tester.renderObject<RenderBox>(
      find.byKey(const ValueKey('portal-scroll-symbol')),
    );
    return box.getTransformTo(null).entry(0, 0);
  }

  testWidgets('scroll toggle grows, reverses and shrinks before removal', (
    tester,
  ) async {
    final fab = await pumpScrollToggle(tester);
    expect(symbolScale(tester), closeTo(.8, .001));
    await tester.pump(const Duration(milliseconds: 80));
    final entering = symbolScale(tester);
    expect(entering, inExclusiveRange(.8, 1.0));
    expect(tester.getRect(fab).size, const Size.square(48));
    await tester.pump(const Duration(milliseconds: 200));
    expect(symbolScale(tester), 1.0);
    heroScroll.jumpTo(0);
    await tester.pump();
    expect(fab.hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 80));
    final exiting = symbolScale(tester);
    expect(exiting, inExclusiveRange(.8, 1.0));
    heroScroll.jumpTo(650);
    await tester.pump();
    expect(symbolScale(tester), closeTo(exiting, .001));
    await tester.pump(const Duration(milliseconds: 60));
    expect(symbolScale(tester), greaterThan(exiting));
    heroScroll.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(fab, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('scroll toggle scales for phase and mode, not data ticks', (
    tester,
  ) async {
    final fab = await pumpScrollToggle(tester);
    await tester.pump(const Duration(milliseconds: 300));
    final symbol = find.byKey(const ValueKey('portal-scroll-symbol'));
    Future<void> checkPulse() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 96));
      expect(symbol, findsOneWidget);
      final shrunken = symbolScale(tester);
      expect(shrunken, inExclusiveRange(.8, 1.0));
      // The return leg gets its own first vsync after the dip completes.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expect(symbolScale(tester), inExclusiveRange(shrunken, 1.0));
      await tester.pump(const Duration(milliseconds: 55));
      expect(symbolScale(tester), 1.0);
    }

    await tester.tap(fab);
    await checkPulse();
    await tester.tap(fab);
    await checkPulse();
    container.read(runTimeProvider.notifier).value = 3723000;
    container.read(totalTrafficProvider.notifier).value = const Traffic(
      down: 2048,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(symbolScale(tester), 1.0);
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(portalSimpleIntroSeen: true));
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.global));
    await checkPulse();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('scroll toggle cancels the reveal when the dashboard is hidden', (
    tester,
  ) async {
    final fab = await pumpScrollToggle(tester);
    await tester.pump(const Duration(milliseconds: 60));
    final fade = tester
        .widget<LiquidGlassFade>(
          find.descendant(of: fab, matching: find.byType(LiquidGlassFade)).first,
        )
        .opacity;
    expect(fade.value, inExclusiveRange(0.0, 1.0));
    final window = container.read(portalWindowVisualProvider.notifier);
    window.setVisible(false);
    await tester.pump();
    await tester.pump();
    expect(fab, findsNothing);
    var ticks = 0;
    void count() => ticks++;
    fade.addListener(count);
    container.read(runTimeProvider.notifier).value = 61000;
    await tester.pump(const Duration(seconds: 1));
    expect(ticks, 0);
    fade.removeListener(count);
    window.setVisible(true);
    await tester.pump();
    await tester.pump();
    expect(symbolScale(tester), 1.0);
    expect(
      find.descendant(of: fab, matching: find.text('01:01')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets(
    'scroll toggle is just the gateway symbol with a compact connected clock',
    (tester) async {
      final fab = await pumpScrollToggle(tester);
      container.read(runTimeProvider.notifier).value = 3723000;
      container.read(totalTrafficProvider.notifier).value = const Traffic(
        down: 2048,
        up: 1024,
      );
      await tester.pump();
      Finder inside(String text) =>
          find.descendant(of: fab, matching: find.text(text));
      expect(
        tester
            .getSemantics(fab)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(tester.getSemantics(fab).label, 'Close portal');
      expect(
        tester.getSemantics(fab).value,
        'In the portal, 01:02:03, Download ${2048.traffic.show}, Upload ${1024.traffic.show}',
      );
      expect(tester.getSize(fab), const Size.square(48));
      final text = find.descendant(of: fab, matching: find.byType(Text));
      expect(text, findsOneWidget);
      expect(inside('1:02:03'), findsOneWidget);
      expect(
        find.descendant(of: fab, matching: find.byType(Tooltip)),
        findsNothing,
      );
      container.read(runTimeProvider.notifier).value = 3784000;
      container.read(totalTrafficProvider.notifier).value = const Traffic(
        down: 3072,
        up: 1024,
      );
      await tester.pump();
      expect(inside('1:03:04'), findsOneWidget);
      expect(
        tester.getSemantics(fab).value,
        contains('Download ${3072.traffic.show}'),
      );
      await tester.tap(fab);
      await tester.pump();
      expect(tester.getSemantics(fab).label, 'Open portal');
      expect(tester.getSemantics(fab).value, 'Portal is off');
      expect(text, findsNothing);
      expect(
        find.descendant(of: fab, matching: find.byGlyph(AppGlyphs.power)),
        findsOneWidget,
      );
      expect(tester.getSize(fab), const Size.square(48));
      heroScroll.jumpTo(heroScroll.position.maxScrollExtent);
      await tester.pump();
      expect(
        tester.getRect(find.widgetWithText(ListTile, 'Node 44')).bottom,
        lessThanOrEqualTo(tester.getRect(fab).top),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
    },
  );

  testWidgets(
    'scroll toggle follows the native transition, not the optimistic clock',
    (tester) async {
      final fab = await pumpScrollToggle(
          tester, glassQuality: LiquidGlassQuality.standard);
      final glass = find.descendant(of: fab, matching: find.byType(LiquidGlass));
      expect(glass, findsOneWidget);
      final spinner = find.descendant(
        of: fab,
        matching: find.byType(CommonCircleLoading),
      );
      final previous = portalRuntime.status.value;
      addTearDown(() => portalRuntime.status.value = previous);
      Future<void> publish(String phase) async {
        portalRuntime.status.value = PortalRuntimeStatus(
          generation: 2,
          phase: phase,
        );
        await tester.pump();
      }

      await publish('Starting');
      expect(glass, findsOneWidget);
      expect(spinner, findsOneWidget);
      expect(
        find.descendant(of: fab, matching: find.byType(Text)),
        findsNothing,
      );
      expect(tester.getSemantics(fab).value, 'Connecting…');
      expect(
        find.descendant(
          of: fab,
          matching: find.byKey(const ValueKey(PortalPowerPhase.starting)),
        ),
        findsOneWidget,
      );
      container.read(runTimeProvider.notifier).value = null;
      await tester.pump();
      await publish('Stopping');
      expect(glass, findsOneWidget);
      expect(spinner, findsOneWidget);
      expect(
        find.descendant(of: fab, matching: find.byType(Text)),
        findsNothing,
      );
      expect(tester.getSemantics(fab).value, 'Disconnecting…');
      expect(
        find.descendant(
          of: fab,
          matching: find.byKey(const ValueKey(PortalPowerPhase.stopping)),
        ),
        findsOneWidget,
      );
      await publish('Failed');
      expect(glass, findsOneWidget);
      expect(spinner, findsNothing);
      expect(tester.getSemantics(fab).value, 'Portal not responding');
      expect(tester.getSemantics(fab).label, 'Open portal');
      expect(
        find.descendant(of: fab, matching: find.byGlyph(AppGlyphs.warning)),
        findsOneWidget,
      );
      await tester.tap(fab);
      await tester.pump();
      expect(container.read(isStartProvider), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
    },
  );

  testWidgets('scroll toggle respects reduced motion and hidden data gates', (
    tester,
  ) async {
    final fab = await pumpScrollToggle(
      tester,
      locale: 'ru',
      reducedMotion: true,
      glassQuality: LiquidGlassQuality.standard,
    );
    expect(find.descendant(of: fab, matching: find.byType(LiquidGlass)),
        findsOneWidget);
    final window = container.read(portalWindowVisualProvider.notifier);
    final previous = portalRuntime.status.value;
    addTearDown(() => portalRuntime.status.value = previous);
    portalRuntime.status.value = const PortalRuntimeStatus(
      generation: 2,
      phase: 'Starting',
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getSemantics(fab).value, 'Подключение…');
    expect(symbolScale(tester), 1.0);
    heroScroll.jumpTo(0);
    await tester.pump();
    expect(fab, findsNothing);
    heroScroll.jumpTo(650);
    await tester.pump();
    expect(symbolScale(tester), 1.0);
    expect(
      find.descendant(
        of: fab,
        matching: find.byKey(const ValueKey(PortalPowerPhase.starting)),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: fab, matching: find.byType(CommonCircleLoading)),
      findsNothing,
    );
    window.setVisible(false);
    await tester.pump();
    await tester.pump();
    expect(fab, findsNothing);
    container.read(runTimeProvider.notifier).value = 65000;
    container.read(totalTrafficProvider.notifier).value = const Traffic(
      down: 4096,
    );
    portalRuntime.status.value = const PortalRuntimeStatus(
      generation: 2,
      phase: 'Active',
      owner: PortalOwner.mihomo,
    );
    await tester.pump();
    expect(fab, findsNothing);
    window.setVisible(true);
    await tester.pump();
    await tester.pump();
    expect(tester.getSemantics(fab).label, 'Закрыть портал');
    expect(tester.getSemantics(fab).value, contains('01:05'));
    expect(
      tester.getSemantics(fab).value,
      contains('Загрузка ${4096.traffic.show}'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('scroll toggle does not claim traffic while suspended', (
    tester,
  ) async {
    final fab = await pumpScrollToggle(
        tester, suspended: true, glassQuality: LiquidGlassQuality.standard);
    expect(find.descendant(of: fab, matching: find.byType(LiquidGlass)),
        findsOneWidget);
    expect(tester.getSemantics(fab).value, 'Suspended…');
    expect(
      find.descendant(of: fab, matching: find.byGlyph(AppGlyphs.wifiOff)),
      findsOneWidget,
    );
    expect(tester.getSemantics(fab).label, 'Close portal');
    expect(find.descendant(of: fab, matching: find.byType(Text)), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('scroll power button stays round in both states', (tester) async {
    final fab = await pumpScrollToggle(tester);
    await tester.pump(const Duration(milliseconds: 300));
    for (final running in [true, false]) {
      final disc = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('portal-power-disc')),
      );
      expect((disc.decoration as BoxDecoration).shape, BoxShape.circle);
      expect(find.descendant(of: fab, matching: find.byGlyph(AppGlyphs.power)), findsOneWidget);
      if (running) {
        await tester.tap(fab);
        await tester.pump();
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('off scroll power is glass without an opaque disc', (tester) async {
    setUp_(profiles: [_profile()], groups: [
      _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester, child: const LiquidGlassScope(
      enabled: true,
      child: PortalVisualFocusScope(child: Scaffold(body: HeroDashboard(space: true))),
    ));
    heroScroll.jumpTo(650);
    await tester.pump(const Duration(milliseconds: 400));
    final fab = find.byKey(const ValueKey('portal-scroll-toggle'));
    final disc = find.byKey(const ValueKey('portal-power-disc'));
    expect(find.descendant(of: fab, matching: find.byType(LiquidGlass)), findsOneWidget);
    final decoration = tester.widget<DecoratedBox>(disc).decoration as BoxDecoration;
    expect(decoration.color, Colors.transparent);
    expect(decoration.border!.top.color,
        const Color(0xFFFF7889).withValues(alpha: .65));
    expect(tester.getSize(fab), const Size.square(48));
    expect(tester.getSemantics(fab).label, 'Open portal');
    expect(find.descendant(of: fab, matching: find.byGlyph(AppGlyphs.power)),
        findsOneWidget);
    await tester.tap(fab);
    await tester.pump();
    expect(tester.getSemantics(fab).label, 'Close portal');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  for (final quality in LiquidGlassQuality.values) {
    for (final running in [false, true]) {
      testWidgets('scroll power uses $quality glass while running: $running',
          (tester) async {
        setUp_(profiles: [_profile()], running: running, groups: [
          _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'],
              now: 'Node 0'),
        ]);
        container.read(patchClashConfigProvider.notifier)
            .update((s) => s.copyWith(mode: Mode.rule));
        await pump(tester, child: LiquidGlassScope(
          enabled: true,
          quality: quality,
          child: spaceDashboard,
        ));
        heroScroll.jumpTo(650);
        await tester.pump(const Duration(milliseconds: 400));
        final fab = find.byKey(const ValueKey('portal-scroll-toggle'));
        final glass = find.descendant(of: fab, matching: find.byType(LiquidGlass));
        expect(glass, findsOneWidget);
        expect(tester.widget<LiquidGlass>(glass).style,
            LiquidGlassStyle.regular(Theme.of(tester.element(fab)).colorScheme));
        final disc = tester.widget<DecoratedBox>(
            find.byKey(const ValueKey('portal-power-disc')));
        final decoration = disc.decoration as BoxDecoration;
        expect(decoration.shape, BoxShape.circle);
        expect(decoration.color, Colors.transparent);
        expect(decoration.boxShadow, isNull,
            reason: 'glass owns the shadow outside its refracting pane');
        expect(tester.getSemantics(fab).label,
            running ? 'Close portal' : 'Open portal');
        expect(tester.getSize(fab), const Size.square(48));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 500));
      });
    }
  }

  testWidgets('scroll power keeps its non-glass surface when disabled',
      (tester) async {
    setUp_(profiles: [_profile()], groups: [
      _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester, child: const LiquidGlassScope(
      enabled: false,
      child: PortalVisualFocusScope(child: Scaffold(body: HeroDashboard(space: true))),
    ));
    heroScroll.jumpTo(650);
    await tester.pump(const Duration(milliseconds: 400));
    final fab = find.byKey(const ValueKey('portal-scroll-toggle'));
    expect(find.descendant(of: fab, matching: find.byType(LiquidGlass)), findsNothing);
    final disc = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('portal-power-disc')));
    expect((disc.decoration as BoxDecoration).color, const Color(0xFF171329));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('narrow simple selector stays pinned without a filter strip', (tester) async {
    setUp_(profiles: [_profile()], xrayServers: [
      for (var i = 0; i < 45; i++)
        XrayServerConfig(name: 'Node $i', protocol: 'socks', port: 1080 + i, config: const {}),
    ]);
    container.read(portalProfileSlotsProvider.notifier)
        .selectSimple(1, SimplePortalFormat.xray);
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.global));
    await pump(tester, child: spaceDashboard);
    await tester.pump(const Duration(milliseconds: 400));
    final selector = find.byType(PortalModeSwitch);
    expect(selector, findsOneWidget);
    expect(find.byType(PortalFilterStrip), findsNothing);
    final before = tester.getTopLeft(selector).dy;
    heroScroll.jumpTo(150);
    await tester.pump();
    expect(tester.getTopLeft(selector).dy, closeTo(before - 150, 1));
    heroScroll.jumpTo(650);
    await tester.pump();
    expect(selector, findsOneWidget);
    expect(tester.getTopLeft(selector).dy, inInclusiveRange(0, 24));
    expect(find.byType(PortalFilterStrip), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 500));
  });

  for (final introSeen in [true, false]) {
    testWidgets('scrolled Simple resize pins hero and hides FAB without a locked rebuild (intro seen: $introSeen)', (tester) async {
      setUp_(profiles: [_profile()], running: true, xrayServers: [
        for (var i = 0; i < 45; i++)
          XrayServerConfig(name: 'Node $i', protocol: 'socks', port: 1080 + i, config: const {}),
      ]);
      // The Simple intro has an independent seen flag and pauses the dashboard.
      container.read(appSettingProvider.notifier)
          .update((s) => s.copyWith(portalSimpleIntroSeen: introSeen));
      container.read(portalProfileSlotsProvider.notifier)
          .selectSimple(1, SimplePortalFormat.xray);
      container.read(patchClashConfigProvider.notifier)
          .update((s) => s.copyWith(mode: Mode.global));
      await pump(tester, child: spaceDashboard);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.dragFrom(const Offset(225, 700), const Offset(0, -650));
      await tester.pump(const Duration(milliseconds: 350));
      final fab = find.byKey(const ValueKey('portal-scroll-toggle'));
      expect(PortalOverlayPause.instance.isPaused, !introSeen);
      expect(fab, introSeen ? findsOneWidget : findsNothing);
      tester.view.physicalSize = const Size(1280, 800);
      container.read(viewSizeProvider.notifier).value = const Size(1280, 800);
      await tester.pump();
      expect(fab, findsNothing);
      expect(tester.getRect(find.byType(PortalGatewayCore).first).top,
          greaterThanOrEqualTo(0), reason: 'wide layout pins the hero');
      expect(find.byType(PortalModeSwitch), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
    });
  }

  testWidgets('wide simple mode omits the filter strip', (tester) async {
    setUp_(profiles: [_profile()], size: const Size(1280, 800));
    container.read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.global));
    await pump(tester, child: spaceDashboard, size: const Size(1280, 800));
    expect(find.byType(PortalModeSwitch), findsOneWidget);
    expect(find.byType(PortalFilterStrip), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  RenderSliver serverSliver(WidgetTester tester) =>
      tester.renderObject<RenderSliver>(find.byType(PortalServerList));

  Rect serverRect(WidgetTester tester) {
    final list = serverSliver(tester);
    return MatrixUtils.transformRect(list.getTransformTo(null), list.paintBounds);
  }

  testWidgets('desktop server scrolling keeps connection controls stationary', (
    tester,
  ) async {
    setUp_(
      profiles: [_profile()],
      running: true,
      groups: [
        _group('Auto', [for (var i = 0; i < 45; i++) 'Node $i'], now: 'Node 0'),
      ],
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    await pump(tester);
    tester.view.physicalSize = const Size(1280, 800);
    container.read(viewSizeProvider.notifier).value = const Size(1280, 800);
    await tester.pump();
    // Let the strip's initial entrance finish before measuring scroll stability.
    await tester.pump(const Duration(milliseconds: 400));
    final control = find.byType(PortalPlanCard);
    final mode = tester.getRect(find.byType(PortalModeSwitch));
    final list = serverRect(tester);
    expect(list.top, greaterThanOrEqualTo(mode.bottom));
    expect(list.width, greaterThan(1100));
    expect(list.left, closeTo(mode.left, 1));
    final before = tester.getTopLeft(control);
    final chipStrip = find.byKey(tutorialKeys[TutorialTarget.chipStrip]!);
    expect(chipStrip, findsOneWidget);
    final chipsBefore = tester.getTopLeft(chipStrip);
    final listBefore = serverSliver(tester).constraints.scrollOffset;
    await tester.dragFrom(
      Offset(list.center.dx, list.top + 120),
      const Offset(0, -420),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getTopLeft(chipStrip),
      chipsBefore,
      reason: 'Wide filter tiles stay above server scrolling.',
    );
    expect(
      tester.getTopLeft(control),
      before,
      reason: 'Scrolling servers must not move the connection controls.',
    );
    expect(
      serverSliver(tester).constraints.scrollOffset,
      greaterThan(listBefore),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('dashboard fills the available width across its layout breakpoint', (
    tester,
  ) async {
    setUp_(profiles: [_profile()]);
    await pump(tester);
    for (final width in <double>[450, 640, 687, 688, 1000]) {
      tester.view.physicalSize = Size(width, 800);
      container.read(viewSizeProvider.notifier).value = Size(width, 800);
      await tester.pump();
      final list = serverRect(tester);
      expect(list.width, closeTo(width - 32, 1), reason: 'window width $width');
      expect(list.left, closeTo(16, 1), reason: 'window width $width');
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('desktop settings shortcut selects the existing tools tab', (
    tester,
  ) async {
    setUp_(profiles: [_profile()]);
    navigationPort = navigation;
    addTearDown(() => navigationPort = null);
    await pump(tester);
    tester.view.physicalSize = const Size(1280, 800);
    container.read(viewSizeProvider.notifier).value = const Size(1280, 800);
    await tester.pump();
    await tester.tap(find.byGlyph(AppGlyphs.settings).first);
    await tester.pump();
    expect(container.read(currentPageLabelProvider), PageLabel.tools);
    expect(
      find.byType(ToolsView),
      findsNothing,
      reason:
          'The shortcut must not push a second Tools route over the dashboard.',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('portal network globe opens its existing sidebar destination', (
    tester,
  ) async {
    setUp_(
      profiles: [_profile()],
      groups: [
        _group('Auto', ['Node 0'], now: 'Node 0'),
      ],
    );
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(mode: Mode.rule));
    navigationPort = navigation;
    addTearDown(() => navigationPort = null);
    await pump(tester);
    tester.view.physicalSize = const Size(1280, 800);
    container.read(viewSizeProvider.notifier).value = const Size(1280, 800);
    await tester.pump();
    final globe = find.byKey(tutorialKeys[TutorialTarget.globe]!);
    expect(globe, findsOneWidget);
    await tester.tap(globe);
    await tester.pump();
    expect(container.read(currentPageLabelProvider), PageLabel.proxies);
    expect(find.byType(ProxiesView), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('offers to add a profile when there is none', (tester) async {
    setUp_();
    await pump(tester);

    // The empty screen carries the form, not a hidden "Add profile" gate, and no
    // portal connect control exists yet.
    expect(find.byType(AddProfileForm), findsOneWidget);
    expect(find.text(appName), findsOneWidget);
    expect(find.byMaterialUiTooltip('Open portal'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('names the service, its support page and the plan', (
    tester,
  ) async {
    setUp_(
      profiles: [
        _profile(
          headers: const {
            'flclashx-servicename': 'Proxeyed',
            'support-url': 'https://help.example.com',
          },
        ),
      ],
      groups: [
        _group('Auto', [
          '🇳🇱 Amsterdam',
          '🇩🇪 Berlin',
        ], now: '🇳🇱 Amsterdam'),
      ],
    );
    await pump(tester);

    // The title line is gone; the plan retains the service name and support
    // door, while the old Update door stays absent.
    expect(find.text('Proxeyed', findRichText: true), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PortalPlanCard),
        matching: find.textContaining('Proxeyed'),
      ),
      findsOneWidget,
    );
    expect(find.text(appName), findsNothing);
    expect(find.byTooltip('Support'), findsOneWidget);
    expect(find.byTooltip('Update'), findsNothing);
    expect(find.text(_ip), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('a bare subscription keeps the plan and omits the header title', (
    tester,
  ) async {
    setUp_(profiles: [_profile()]);
    await pump(tester);

    // Without a service name the plan shows its profile label; the header
    // remains title-free and no support door is offered without a URL.
    expect(find.text(appName), findsNothing);
    expect(find.byTooltip('Support'), findsNothing);
    expect(find.text('portal-connect', findRichText: true), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PortalPlanCard),
        matching: find.textContaining('P1'),
      ),
      findsOneWidget,
    );
    expect(find.byMaterialUiTooltip('Open portal'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the portal connect button toggles the shared running state', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    setUp_(profiles: [_profile()]);
    await pump(tester);
    final action =
        container.read(setupActionProvider.notifier) as _RecordingSetupAction;
    final connect = find.byKey(tutorialKeys[TutorialTarget.start]!);
    expect(connect, findsOneWidget);
    expect(find.byMaterialUiTooltip('Open portal'), findsOneWidget);

    await tester.tap(connect);
    await tester.pump();
    expect(action.requests, [true]);
    expect(find.byMaterialUiTooltip('Close portal'), findsOneWidget);

    await tester.tap(connect);
    await tester.pump();
    expect(action.requests, [true, false]);
    expect(find.byMaterialUiTooltip('Open portal'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the mode control is the segmented switch, not an app-bar button', (
    tester,
  ) async {
    setUp_(profiles: [_profile()]);
    await pump(tester);

    // The enhanced screen's mode lives in the segmented Simple/Portal Network
    // control, and the original app-bar "Outbound mode" button is not on it.
    expect(find.byType(PortalModeSwitch), findsOneWidget);
    expect(
      find.byKey(tutorialKeys[TutorialTarget.modeSwitch]!),
      findsOneWidget,
    );
    expect(find.byTooltip('Outbound mode: Rule'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'switching Portal Classic to Space and back keeps a live session',
    (tester) async {
      setUp_(profiles: [_profile()], running: true, projectionReady: true);
      container.listen(themeSettingProvider, (_, _) {});
      void select(ThemeStyle style) => container
          .read(themeSettingProvider.notifier)
          .update((state) => state.copyWith(style: style));
      select(ThemeStyle.enhanced);
      await pump(
        tester,
        child: const PortalVisualFocusScope(child: DashboardView()),
      );
      final gateway = find.byType(PortalGatewayCore);
      final classic = Theme.of(tester.element(gateway)).colorScheme;
      expect(tester.getSize(gateway), const Size.square(168));
      expect(find.text('Rules'), findsNothing);

      select(ThemeStyle.space);
      await tester.pump();
      await tester.pump();
      expect(find.text('Rules'), findsNothing);
      expect(find.byMaterialUiTooltip('Close portal'), findsOneWidget);
      expect(find.text('Simple\nmode'), findsOneWidget);
      expect(find.text('Portal\nnetwork'), findsOneWidget);
      expect(tester.getSize(gateway), const Size.square(168));
      expect(tester.widget<PortalGatewayCore>(gateway).spaceHeight, 168);
      expect(
        Theme.of(tester.element(gateway)).colorScheme.surface,
        PortalPalette.dashboard.surface,
      );

      select(ThemeStyle.enhanced);
      await tester.pump();
      await tester.pump();
      expect(find.text('Rules'), findsNothing);
      expect(find.text('Close portal'), findsNothing);
      expect(tester.getSize(gateway), const Size.square(168));
      expect(Theme.of(tester.element(gateway)).colorScheme, classic);
      expect(container.read(runTimeProvider), 1);
      expect(
        (container.read(setupActionProvider.notifier) as _RecordingSetupAction)
            .requests,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('the dashboard swaps its grid for the hero in enhanced style', (
    tester,
  ) async {
    setUp_(profiles: [_profile()], projectionReady: true);
    container.listen(themeSettingProvider, (_, _) {});
    container
        .read(themeSettingProvider.notifier)
        .update((state) => state.copyWith(style: ThemeStyle.enhanced));
    await pump(tester, child: const DashboardView());
    await tester.pump();

    expect(find.byType(HeroDashboard), findsOneWidget);
    expect(find.byType(CurrentOutboundCard), findsNothing);
    expect(find.byTooltip('Edit dashboard'), findsNothing);

    container
        .read(themeSettingProvider.notifier)
        .update((state) => state.copyWith(style: ThemeStyle.original));
    await tester.pump();
    await tester.pump();

    expect(find.byType(HeroDashboard), findsNothing);
    expect(find.byType(CurrentOutboundCard), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('dashboard controls share one focus scope and one window gate', (tester) async {
    setUp_(profiles: [_profile()], running: true, groups: [
      _group('Panel Filter', ['Node A'], now: 'Node A'),
    ]);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    try {
      await pump(tester);
      final scope = find.byType(PortalVisualFocusScope);
      expect(scope, findsOneWidget);
      expect(find.descendant(of: scope, matching: find.byType(PortalGatewayCore)), findsOneWidget);
      expect(find.descendant(of: scope, matching: find.byType(PortalFilterCircuit)), findsOneWidget);
      expect(find.byType(PortalVisualFocusScope), findsOneWidget);
      // Let the dashboard's one-shot entry animations settle so the count
      // below measures only the gated motion clocks.
      await tester.pump(const Duration(milliseconds: 600));
      // A connected portal animates even at zero traffic.
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      // Window blur through the provider WindowManager owns: both motion
      // consumers keep running until the window is actually minimized.
      container.read(portalWindowVisualProvider.notifier).setFocused(false);
      await tester.pump();
      expect(
        PortalVisualFocusScope.isActiveOf(tester.element(find.byType(PortalGatewayCore))),
        isTrue,
      );
      expect(
        PortalVisualFocusScope.isActiveOf(tester.element(find.byType(PortalFilterCircuit))),
        isTrue,
      );
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      container.read(portalWindowVisualProvider.notifier).setVisible(false);
      await tester.pump();
      expect(
        PortalVisualFocusScope.isActiveOf(tester.element(find.byType(PortalGatewayCore))),
        isFalse,
      );
      expect(tester.binding.transientCallbackCount, 0);
      container.read(portalWindowVisualProvider.notifier).setVisible(true);
      container.read(portalWindowVisualProvider.notifier).setFocused(true);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('Simple tutorial lock freezes the dashboard scroll beneath its mask', (
    tester,
  ) async {
    setUp_(profiles: [_profile()]);
    container.read(portalProfileSlotsProvider.notifier)
        .selectSimple(1, SimplePortalFormat.xray);
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.global));
    container.read(appSettingProvider.notifier).update(
      (settings) => settings.copyWith(portalSimpleIntroSeen: true),
    );
    tourScrollLocked.value = false;
    PortalOverlayPauseToken? pause;
    try {
      await pump(tester, size: const Size(360, 260));
      final page = find.descendant(
        of: find.byType(HeroDashboard),
        matching: find.byType(CustomScrollView),
      ).first;
      expect(tester.widget<CustomScrollView>(page).physics,
          isA<AlwaysScrollableScrollPhysics>());
      pause = PortalOverlayPause.instance.acquire();
      tourScrollLocked.value = true;
      await tester.pump();
      await tester.pump();
      expect(tester.widget<CustomScrollView>(page).physics,
          isA<NeverScrollableScrollPhysics>());
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: page, matching: find.byType(Scrollable)),
      );
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      await tester.drag(page, const Offset(0, -180));
      await tester.pump();
      expect(scroll.position.pixels, 0);
      pause.release();
      tourScrollLocked.value = false;
      await tester.pump();
      await tester.pump();
      expect(tester.widget<CustomScrollView>(page).physics,
          isA<AlwaysScrollableScrollPhysics>());
      await tester.drag(page, const Offset(0, -180));
      await tester.pump();
      expect(scroll.position.pixels, greaterThan(0));
    } finally {
      pause?.release();
      tourScrollLocked.value = false;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('an open tutorial keeps connected portal frames and circuit timer running', (tester) async {
    setUp_(running: true);
    TutorialBus.last.value = null;
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    final now = DateTime.now();
    final flow = container.read(portalFlowProvider.notifier);
    flow.onRequest(TrackerInfo(
      id: 'real',
      start: now,
      metadata: const Metadata(),
      chains: const ['Node A', 'Panel Filter'],
      rule: 'MATCH',
      rulePayload: '',
    ), now.subtract(const Duration(seconds: 1)));
    flow.onTraffic({'real': (upload: 4096, download: 0)}, now);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    var periodicCreated1s = 0;
    var periodicFired1s = 0;
    try {
      await runZoned(
        () async {
          await pump(tester, child: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 420,
                height: 600,
                child: PortalVisualFocusScope(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PortalGatewayCore(
                        isStart: true,
                        suspended: false,
                        runTime: 0,
                      ),
                      SizedBox(
                        height: PortalCircuitLayout.height,
                        child: PortalFilterCircuit(
                          subscriptionFilters: ['Panel Filter'],
                          child: SizedBox(width: 168, height: 204),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ));
          // Let the one-shot entry animations settle so the frame count
          // reflects only the gated motion clocks.
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.binding.transientCallbackCount, greaterThan(0));
          expect(periodicCreated1s, 1);
          await tester.pump(const Duration(seconds: 2));
          final firedBeforeTour = periodicFired1s;
          expect(firedBeforeTour, greaterThanOrEqualTo(1));

          await showPortalTutorial(
            tester.element(find.byType(PortalGatewayCore)),
            fromStep: 1,
          );
          await tester.pump();
          expect(find.byType(PortalTutorial), findsOneWidget);
          // The tour is a root OverlayEntry, not a route. A connected
          // portal must remain lit and keep its existing circuit clock.
          expect(PortalOverlayPause.instance.isPaused, isFalse);
          expect(tester.binding.transientCallbackCount, greaterThan(0));
          await tester.pump(const Duration(seconds: 3));
          expect(periodicFired1s, greaterThan(firedBeforeTour));
          expect(periodicCreated1s, 1);
          final firedDuringTour = periodicFired1s;

          await tester.tap(find.byKey(tutorialCloseKey));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.byType(PortalTutorial), findsNothing);
          expect(tester.binding.transientCallbackCount, greaterThan(0));
          expect(periodicCreated1s, 1);
          await tester.pump(const Duration(seconds: 2));
          expect(periodicFired1s, greaterThan(firedDuringTour));
        },
        zoneSpecification: ZoneSpecification(
          createPeriodicTimer: (zone, parent, zoneSpecification, duration, callback) {
            if (duration == const Duration(seconds: 1)) {
              periodicCreated1s++;
              return parent.createPeriodicTimer(zone, duration, (timer) {
                periodicFired1s++;
                callback(timer);
              });
            }
            return parent.createPeriodicTimer(zone, duration, callback);
          },
        ),
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('disposing an open connected tutorial leaves no pause lease', (tester) async {
    setUp_(running: true);
    TutorialBus.last.value = null;
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    container.read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    try {
      await pump(tester, child: const SizedBox(
        width: 200,
        height: 200,
        child: PortalVisualFocusScope(child: SizedBox()),
      ));
      await showPortalTutorial(
        tester.element(find.byType(PortalVisualFocusScope)),
        fromStep: 1,
      );
      await tester.pump();
      expect(find.byType(PortalTutorial), findsOneWidget);
      expect(PortalOverlayPause.instance.isPaused, isFalse);
      expect(PortalOverlayPause.instance.activeCount, 0);

      // Tearing down the open tour must not leave a stale visual pause for
      // the next dashboard; the tutorial never pauses a connected portal.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      expect(PortalOverlayPause.instance.isPaused, isFalse);
      expect(PortalOverlayPause.instance.activeCount, 0);
    } finally {
      tourIsShowing = false;
      tourSimulatesSimple.value = false;
      tourScrollLocked.value = false;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }
  });
}
