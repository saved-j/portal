import 'dart:io';

import '../../helpers/scratch_temp.dart';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/views/views.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/profiles/add.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/dashboard/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/app_paths.dart';
import '../../helpers/glyph_finders.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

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

Group _group(String name, List<String> proxies, {String? now}) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: now,
  all: [for (final proxy in proxies) Proxy(name: proxy, type: 'ss')],
);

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
    bool running = false,
    String? logoPath,
  }) {
    container = ProviderContainer(
      overrides: [
        initProvider.overrideWithBuild((_, _) => true),
        panelLogoPathProvider.overrideWith((_, _) async => logoPath),
        profilesProvider.overrideWith(() => TestProfiles(profiles)),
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
        viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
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
      ),
    );
    if (running) {
      container.read(runTimeProvider.notifier).value = 1;
    }
  }

  Future<void> pump(WidgetTester tester, {Widget? child}) async {
    tester.view.physicalSize = const Size(450, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: child ?? const Scaffold(body: HeroDashboard()),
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
    final control = find.byType(PortalPlanCard);
    final mode = tester.getRect(find.byType(PortalModeSwitch));
    final list = tester.getRect(find.byType(PortalServerList));
    expect(list.top, greaterThanOrEqualTo(mode.bottom));
    expect(list.width, greaterThan(1100));
    expect(list.left, closeTo(mode.left, 1));
    final before = tester.getTopLeft(control);
    final chipStrip = find.byKey(tutorialKeys[TutorialTarget.chipStrip]!);
    expect(chipStrip, findsOneWidget);
    final chipsBefore = tester.getTopLeft(chipStrip);
    final listBefore = tester.getTopLeft(find.byType(PortalServerList));
    await tester.dragFrom(
      Offset(list.center.dx, list.top + 120),
      const Offset(0, -420),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getTopLeft(chipStrip),
      chipsBefore,
      reason: 'Wide filter tiles must remain pinned above server scrolling.',
    );
    expect(
      tester.getTopLeft(control),
      before,
      reason: 'Scrolling servers must not move the connection controls.',
    );
    expect(
      tester.getTopLeft(find.byType(PortalServerList)).dy,
      lessThan(listBefore.dy),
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
      final list = tester.getRect(find.byType(PortalServerList));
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
    final globe = find.byKey(tutorialKeys[TutorialTarget.modeLabel]!);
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
    expect(find.byTooltip('Open portal'), findsNothing);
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

    // The service name sits in the header and the plan card; the app's own name
    // yields to it. The support door is on the plan card, the "Update" door is gone.
    expect(find.text('Proxeyed', findRichText: true), findsWidgets);
    expect(find.text(appName), findsNothing);
    expect(find.byTooltip('Support'), findsOneWidget);
    expect(find.byTooltip('Update'), findsNothing);
    expect(find.text(_ip), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the app name stands in and the support button stays away', (
    tester,
  ) async {
    setUp_(profiles: [_profile()]);
    await pump(tester);

    // A bare subscription has no service name, so the header falls back to the
    // portal's own label, and without a support-url there is no support door.
    expect(find.text(appName), findsNothing);
    expect(find.byTooltip('Support'), findsNothing);
    expect(find.text('portal-connect', findRichText: true), findsOneWidget);
    expect(find.byTooltip('Open portal'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the portal connect button toggles the shared running state', (
    tester,
  ) async {
    setUp_(profiles: [_profile()]);
    await pump(tester);
    final action =
        container.read(setupActionProvider.notifier) as _RecordingSetupAction;
    final connect = find.byKey(tutorialKeys[TutorialTarget.start]!);
    expect(connect, findsOneWidget);
    expect(find.byTooltip('Open portal'), findsOneWidget);

    await tester.tap(connect);
    await tester.pump();
    expect(action.requests, [true]);
    expect(find.byTooltip('Close portal'), findsOneWidget);

    await tester.tap(connect);
    await tester.pump();
    expect(action.requests, [true, false]);
    expect(find.byTooltip('Open portal'), findsOneWidget);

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

  testWidgets('the dashboard swaps its grid for the hero in enhanced style', (
    tester,
  ) async {
    setUp_(profiles: [_profile()]);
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
}
