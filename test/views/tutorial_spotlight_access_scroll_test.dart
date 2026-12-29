// Behavioral tests for the stages 4/5 real-control spotlight and the
// automatic reveal of the Access control before the exceptions lesson.
//
//   flutter test test/views/tutorial_spotlight_access_scroll_test.dart

import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/ui/icons/glyph.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show
        PortalFilterStrip,
        PortalModeSwitch,
        portalAvailabilityProvider,
        portalBypassProvider,
        portalFiltersProvider,
        portalGroupProvider;
import 'package:fl_clash/views/proxies/common.dart';
import 'package:fl_clash/views/proxies/list.dart' show ListHeader, ProxiesListView;
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter/material.dart' as material show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_paths.dart';
import '../helpers/hand_over.dart' show pixelAt;
import '../helpers/scratch_temp.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

Group _group(String name, List<String> servers, {String? now}) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: now ?? servers.first,
  all: [
    for (final server in servers) Proxy(name: server, type: 'ss'),
    const Proxy(name: 'DIRECT', type: 'Direct'),
  ],
);

Profile _profile() => const Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://sub.example.com/tour-spotlight',
  label: 'P1',
  autoUpdateDuration: Duration.zero,
);

class _Ips extends OutboundIpProbe {
  @override
  void refresh(Iterable<String> targets) {}

  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState({
    routedOutbound: ProbeEntry(
      phase: ProbePhase.fresh,
      value: IpInfo(ip: '203.0.113.9', countryCode: 'GB'),
    ),
  });
}

class _RecordingSetupAction extends SetupAction {
  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) {
    ref.read(runTimeProvider.notifier).value = running ? 1 : null;
    return Future.value(true);
  }
}

class _TestSystemAction extends SystemAction {
  @override
  Future<List<Package>> getPackages() async => ref.read(packagesProvider);

  @override
  Future<bool> isInstalledAppsPermissionGranted() async => true;

  @override
  Future<bool> requestInstalledAppsPermission() async => true;
}

class _PageSlot extends StatelessWidget {
  const _PageSlot({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      pages: [MaterialPage(child: child)],
      onDidRemovePage: (_) {},
    );
  }
}

class _DashboardPage extends StatelessWidget {
  const _DashboardPage();

  @override
  Widget build(BuildContext context) {
    final chipHeight =
        44 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PortalModeSwitch(),
              const SizedBox(height: 12),
              SizedBox(height: chipHeight, child: const PortalFilterStrip()),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpotlightShell extends ConsumerWidget {
  const _SpotlightShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = ref.watch(currentPageLabelProvider);
    final mobile = ref.watch(navigationStateProvider).viewMode == ViewMode.mobile;
    Widget page(Widget child) => mobile ? child : _PageSlot(child: child);
    return Stack(
      children: [
        Offstage(
          offstage: label == PageLabel.proxies,
          child: page(const _DashboardPage()),
        ),
        Offstage(
          offstage: label != PageLabel.proxies,
          child: page(const ProxiesView()),
        ),
      ],
    );
  }
}

NavigationItem _navItem(PageLabel label, Glyph glyph) => NavigationItem(
  glyph: glyph,
  label: label,
  builder: (_) => const SizedBox.shrink(),
);

ProviderContainer _spotlightContainer(
  List<Group> groups, {
  ViewMode viewMode = ViewMode.desktop,
}) {
  final profile = _profile().copyWith(currentGroupName: groups.first.name);
  final container = ProviderContainer(
    overrides: [
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      groupsProvider.overrideWithValue(groups),
      currentGroupsStateProvider.overrideWithValue(GroupsState(value: groups)),
      portalAvailabilityProvider.overrideWith(
        (ref) => (
          engine: (available: true, strikes: const FeedStrikes(), reason: ''),
          xray: (available: true, strikes: const FeedStrikes(), reason: ''),
        ),
      ),
      navigationStateProvider.overrideWithValue(
        NavigationState(
          pageLabel: PageLabel.dashboard,
          navigationItems: [
            _navItem(PageLabel.dashboard, AppGlyphs.dashboard),
            _navItem(PageLabel.proxies, AppGlyphs.proxies),
          ],
          viewMode: viewMode,
          locale: null,
          currentIndex: 0,
        ),
      ),
    ],
  );
  globalState.container = container;
  container
      .read(patchClashConfigProvider.notifier)
      .update((state) => state.copyWith(mode: Mode.rule));
  container
      .read(appSettingProvider.notifier)
      .update((state) => state.copyWith(portalPingRulesEnabled: false));
  return container;
}

class _ScrollOnlyHost extends StatelessWidget {
  const _ScrollOnlyHost({required this.controller});

  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        controller: controller,
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 220),
            SizedBox(
              height: 48,
              child: Center(
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    key: tutorialKeys[TutorialTarget.accessControl],
                    onPressed: () {},
                    icon: const Icon(Icons.apps),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 1600),
          ],
        ),
      ),
    );
  }
}

ProviderContainer _accessShellContainer({
  required Group portal,
  required Size size,
  required ViewMode viewMode,
}) {
  final profile = _profile();
  final container = ProviderContainer(
    overrides: [
      initProvider.overrideWithBuild((_, _) => true),
      panelLogoPathProvider.overrideWith((_, _) async => null),
      profilesProvider.overrideWith(() => TestProfiles([profile])),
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
      systemActionProvider.overrideWith(_TestSystemAction.new),
      suspendProvider.overrideWithValue(false),
      viewSizeProvider.overrideWithBuild((_, _) => size),
      portalAvailabilityProvider.overrideWith(
        (ref) => (
          engine: (available: true, strikes: const FeedStrikes(), reason: ''),
          xray: (available: true, strikes: const FeedStrikes(), reason: ''),
        ),
      ),
      navigationStateProvider.overrideWithValue(
        NavigationState(
          pageLabel: PageLabel.dashboard,
          navigationItems: [
            _navItem(PageLabel.dashboard, AppGlyphs.dashboard),
            _navItem(PageLabel.access, AppGlyphs.appsList),
          ],
          viewMode: viewMode,
          locale: null,
          currentIndex: 0,
        ),
      ),
    ],
  );
  globalState.container = container;
  container.listen(currentProfileIdProvider, (_, _) {});
  container.read(currentProfileIdProvider.notifier).value = profile.id;
  container.listen(groupsProvider, (_, _) {});
  container.read(groupsProvider.notifier).value = indexGroupMembers([portal]);
  container.read(portalEngineRowsProvider.notifier).remember(
    profileId: '${profile.id}',
    group: portal,
  );
  container.read(packagesProvider.notifier).value = const [
    Package(
      packageName: 'com.example.browser',
      label: 'Browser',
      system: false,
      internet: true,
      lastUpdateTime: 0,
    ),
  ];
  container
      .read(patchClashConfigProvider.notifier)
      .update((state) => state.copyWith(mode: Mode.rule));
  container.read(portalGroupProvider.notifier).pick(portal.name);
  container
      .read(appSettingProvider.notifier)
      .update(
        (state) => state.copyWith(
          portalPingRulesEnabled: false,
          portalPingXrayEnabled: false,
        ),
      );
  return container;
}

Future<void> _pumpSpotlightApp(
  WidgetTester tester,
  ProviderContainer container, {
  Size size = const Size(1100, 800),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: const Locale('en'),
        homeBuilder: (child) => textScale == 1.0
            ? child
            : MediaQuery(
                data: MediaQueryData(
                  size: size,
                  devicePixelRatio: 1.0,
                  textScaler: TextScaler.linear(textScale),
                ),
                child: child,
              ),
        child: const _SpotlightShell(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _startTour(WidgetTester tester, {required int fromStep}) async {
  final origin = tester.element(
    find.byKey(tutorialKeys[TutorialTarget.globe]!),
  );
  unawaited(showPortalTutorial(origin, fromStep: fromStep));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _disposeSpotlight(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
  container.dispose();
  tourIsShowing = false;
  tourSimulatesSimple.value = false;
  tourScrollLocked.value = false;
  tutorialScreenOpened.value = 0;
  tutorialScreenClosed.value = 0;
  tutorialScreenCloser = null;
  tutorialAccessLessonActive.value = false;
  tourResetTiles.value = 0;
  TutorialBus.last.value = null;
  await tester.pump(const Duration(milliseconds: 1));
}

Finder _spotlightPaint() => find.byWidgetPredicate((widget) {
  if (widget is! CustomPaint) return false;
  final painter = widget.painter;
  if (painter == null) return false;
  return painter.runtimeType.toString() == '_HolePainter' &&
      (painter as dynamic).hole != null;
});

Rect _spotlightHole(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(_spotlightPaint());
  final dynamic painter = paint.painter;
  return painter.hole as Rect;
}

Rect _rectOfKey(WidgetTester tester, GlobalKey key) {
  final box = key.currentContext?.findRenderObject();
  expect(box, isA<RenderBox>(), reason: 'target must be mounted');
  final renderBox = box! as RenderBox;
  expect(renderBox.hasSize, isTrue);
  return renderBox.localToGlobal(Offset.zero) & renderBox.size;
}

({Finder finder, Rect rect, String name}) _filterSwitchAtHole(
  WidgetTester tester,
  Rect hole,
) {
  final seen = <String>[];
  for (final element in find.byType(Switch).evaluate()) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    seen.add('$rect');
    if ((rect.center - hole.center).distance > 1.0) continue;
    final finder = find.byElementPredicate((candidate) => candidate == element);
    final header = find.ancestor(of: finder, matching: find.byType(ListHeader));
    final name = tester.widget<ListHeader>(header).group.name;
    return (finder: finder, rect: rect, name: name);
  }
  fail('no visible Switch matches the spotlight hole $hole; switches=$seen');
}

({Finder finder, Rect rect, String groupName}) _powerButtonAtHole(
  WidgetTester tester,
  Rect hole,
) {
  for (final iconElement in find.byWidgetPredicate(
    (widget) => widget is Icon && widget.icon == material.Icons.power_settings_new,
  ).evaluate()) {
    final iconFinder = find.byElementPredicate(
      (candidate) => candidate == iconElement,
    );
    final buttonFinder = find.ancestor(
      of: iconFinder,
      matching: find.byType(IconButton),
    );
    final buttonElements = buttonFinder.evaluate();
    if (buttonElements.isEmpty) continue;
    final box = buttonElements.first.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if ((rect.center - hole.center).distance > 1.0) continue;
    final headerFinder = find.ancestor(
      of: buttonFinder,
      matching: find.byType(ListHeader),
    );
    final header = tester.widget<ListHeader>(headerFinder);
    return (finder: buttonFinder, rect: rect, groupName: header.group.name);
  }
  fail('no visible power button matches the spotlight hole $hole');
}

bool _rectInsideHole(Rect rect, Rect hole) {
  const tolerance = 0.5;
  return rect.left >= hole.left - tolerance &&
      rect.top >= hole.top - tolerance &&
      rect.right <= hole.right + tolerance &&
      rect.bottom <= hole.bottom + tolerance;
}

Future<void> _expectPaintedArrow(WidgetTester tester, Rect hole) async {
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final right = width - hole.right >= hole.left;
  final arrowPoint = Offset(
    right ? hole.right + 28 : hole.left - 28,
    hole.center.dy,
  );
  expect(
    await pixelAt(tester, arrowPoint),
    const Color(0xFFFFD400),
    reason: 'the yellow arrow must be painted above the opened route',
  );
}

void main() {
  setUp(() {
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tutorialAccessLessonActive.value = false;
    tourResetTiles.value = 0;
    TutorialBus.last.value = null;
    tutorialTileLesson.value = false;
    tutorialTilePicked.value = null;
  });

  tearDown(() {
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tutorialAccessLessonActive.value = false;
    tourResetTiles.value = 0;
    TutorialBus.last.value = null;
    tutorialTileLesson.value = false;
    tutorialTilePicked.value = null;
    system.setAndroidForTesting(null);
  });

  for (final viewMode in [ViewMode.mobile, ViewMode.desktop]) {
    testWidgets(
      'stage 4 scrolls to the last reordered filter and paints its arrow in $viewMode',
      (tester) async {
        system.setAndroidForTesting(viewMode == ViewMode.mobile);
        final home = scratchTempDir('tutorial-filter-spotlight');
        addTearDown(() => trashDir(home));
        await useAppPaths(home);
        final groups = [
          for (var i = 0; i < 80; i++)
            _group(
              i % 7 == 1 ? 'Filter $i with a longer, wrapping label' : 'Filter $i',
              ['Node $i'],
            ),
        ];
        final container = _spotlightContainer(
          groups,
          viewMode: viewMode,
        );
        addTearDown(container.dispose);
        final order = groups.map((group) => group.name).toList().reversed.toList();
        container.read(portalFiltersProvider.notifier).reorder(order);
        await _pumpSpotlightApp(tester, container, size: const Size(390, 844));
        await _startTour(tester, fromStep: 3);
        await tester.longPress(find.byKey(tutorialKeys[TutorialTarget.globe]!));
        await tester.pumpAndSettle();

        expect(tutorialScreenOpened.value, 1);
        expect(find.byKey(tutorialSpotlightKey), findsOneWidget,
            reason: 'a root route must not cover the spotlight');
        final hole = _spotlightHole(tester);
        final hit = _filterSwitchAtHole(tester, hole);
        expect(hit.name, order.last,
            reason: 'the lesson must point at the last filter in saved order');
        expect(_rectInsideHole(hit.rect, hole), isTrue);
        await _expectPaintedArrow(tester, hole);

        final list = find.byType(ProxiesListView);
        final scrollable = tester.state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        );
        expect(scrollable.position.pixels, greaterThan(0));
        expect(scrollable.position.extentAfter, closeTo(0, 0.5));

        await tester.tapAt(hole.center);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(tutorialSpotlightKey), findsNothing);
        expect(container.read(portalFiltersProvider).hidden, {order.last});
        expect(container.read(portalBypassProvider), isEmpty);
        await tester.dragFrom(const Offset(195, 320), const Offset(0, 300));
        await tester.pumpAndSettle();
        expect(scrollable.position.extentAfter, greaterThan(0),
            reason: 'automatic reveal must not keep forcing the list to its end');
        expect(find.byKey(tutorialSpotlightKey), findsNothing,
            reason: 'scrolling must not restore this stage’s dismissed mask');
        expect(tester.takeException(), isNull);
        await _disposeSpotlight(tester, container);
      },
    );
  }

  testWidgets('globe hold and eye share visibility, ordering and Back', (tester) async {
    system.setAndroidForTesting(true);
    final container = _spotlightContainer([
      for (final name in ['Alpha', 'Beta', 'Gamma']) _group(name, ['Node $name']),
    ], viewMode: ViewMode.mobile);
    addTearDown(container.dispose);
    container.read(portalGroupProvider.notifier).pick('Alpha');
    await _pumpSpotlightApp(tester, container, size: const Size(340, 620));
    final globe = find.byKey(tutorialKeys[TutorialTarget.globe]!);
    await tester.longPress(globe);
    await tester.pumpAndSettle();
    expect(container.read(currentPageLabelProvider), PageLabel.proxies);
    final portals = tester.state(find.byType(ProxiesView));
    final handles = find.byType(FilterDragHandle);
    expect(handles, findsNWidgets(3));
    final first = tester.getCenter(handles.first);
    final last = tester.getCenter(handles.last);
    await tester.timedDragFrom(
      last,
      first - last - const Offset(0, 12),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(container.read(portalFiltersProvider).order, ['Gamma', 'Alpha', 'Beta']);
    final alphaSwitch = find.descendant(
      of: find.byWidgetPredicate((w) => w is ListHeader && w.group.name == 'Alpha'),
      matching: find.byType(Switch),
    );
    await tester.tap(alphaSwitch);
    await tester.pumpAndSettle();
    expect(container.read(portalFiltersProvider).hidden, {'Alpha'});
    expect(container.read(portalBypassProvider), isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PortalFilterSwitch), findsNothing);
    expect(tester.state(find.byType(ProxiesView)), same(portals));
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(alphaSwitch).value, isFalse);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(PortalFilterSwitch), findsNothing);
    expect(tester.state(find.byType(ProxiesView)), same(portals));
    container.read(currentPageLabelProvider.notifier).toPage(PageLabel.dashboard);
    await tester.pumpAndSettle();
    expect(container.read(portalGroupProvider), 'Gamma');
    expect(tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).where((c) => c.selected), hasLength(1));
    expect(find.text('Alpha'), findsNothing);
    await _disposeSpotlight(tester, container);
  });

  testWidgets('stage 4 dismisses its spotlight on the first screen tap even outside a switch',
      (tester) async {
    final container = _spotlightContainer([
      for (var i = 0; i < 30; i++) _group('Arbitrary $i', ['Node $i']),
    ]);
    addTearDown(container.dispose);
    await _pumpSpotlightApp(tester, container);
    await _startTour(tester, fromStep: 3);
    await tester.longPress(find.byKey(tutorialKeys[TutorialTarget.globe]!));
    await tester.pumpAndSettle();
    expect(_spotlightPaint(), findsOneWidget);
    await tester.tap(find.text('Portals').first);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_spotlightPaint(), findsNothing);
    expect(container.read(portalFiltersProvider).hidden, isEmpty);
    await tester.dragFrom(const Offset(300, 300), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(_spotlightPaint(), findsNothing,
        reason: 'scrolling after a tap outside the switch must not restore the mask');
    await _disposeSpotlight(tester, container);
  });

  testWidgets(
    'stage 4 frames the last switch of a short list and a tap through the hole toggles only visibility',
    (tester) async {
      // Names deliberately unrelated to any country/panel convention: selection
      // must come from a visible registered control, never a hardcoded name.
      final groups = [
        _group('Zeta', ['Zeta Node']),
        _group('Omega', ['Omega Node']),
        _group('Kappa', ['Kappa Node']),
      ];
      final container = _spotlightContainer(groups);
      addTearDown(container.dispose);

      await _pumpSpotlightApp(tester, container);
      await _startTour(tester, fromStep: 3);
      expect(find.byKey(tutorialCardKey), findsOneWidget);
      final globe = find.byKey(tutorialKeys[TutorialTarget.globe]!);
      await tester.tap(globe);
      await tester.pump();
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard,
          reason: 'a short tap must not open routing under the visibility hint');
      await tester.longPress(globe);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(_spotlightPaint(), findsOneWidget);
      final hole = _spotlightHole(tester);
      final hit = _filterSwitchAtHole(tester, hole);
      expect(hit.name, groups.last.name);
      expect(find.byType(ProxiesView), findsOneWidget);
      expect(find.byTooltip('Portals'), findsNothing);
      expect(container.read(currentPageLabelProvider), PageLabel.proxies);
      expect(
        _rectInsideHole(hit.rect, hole),
        isTrue,
        reason: 'the cutout must match the real switch hitbox',
      );
      expect(hole.center.dx, closeTo(hit.rect.center.dx, 0.5));
      expect(hole.center.dy, closeTo(hit.rect.center.dy, 0.5));

      // No shadow state yet; one real tap at the hole centre must reach the
      // actual Switch and change only that filter's hidden flag.
      expect(container.read(portalFiltersProvider).hidden, isEmpty);
      final stepBefore = container.read(appSettingProvider).tutorialStep;
      await tester.tapAt(hole.center);
      await tester.pump(const Duration(milliseconds: 100));

      final hidden = container.read(portalFiltersProvider).hidden;
      expect(hidden, {hit.name});
      expect(_spotlightPaint(), findsNothing,
          reason: 'the spotlight is a one-shot hint, not a persistent mask');
      await tester.drag(find.byType(Switch).first, const Offset(0, -100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_spotlightPaint(), findsNothing,
          reason: 'scrolling must not restore a dismissed spotlight');
      expect(find.byType(Switch), findsWidgets,
          reason: 'filter mode stays open after the visibility toggle');
      expect(container.read(appSettingProvider).tutorialStep, stepBefore);
      expect(find.widgetWithText(FilledButton, 'OK'), findsOneWidget,
          reason: 'one toggle still unlocks the hint OK');
      expect(
        container.read(portalBypassProvider).containsKey(hit.name),
        isFalse,
        reason: 'stage 4 teaches visibility, not the tunnel bypass',
      );

      await _disposeSpotlight(tester, container);
    },
  );

  testWidgets(
    'stage 4 follows a scrolled switch or picks another visible one without trapping scrolling',
    (tester) async {
      final names = [
        'Zeta',
        'Omega',
        'Kappa',
        'Theta',
        'Lambda',
        'Sigma',
        'Delta',
        'Gamma',
      ];
      final groups = [
        for (final name in names) _group(name, ['$name Node']),
      ];
      final container = _spotlightContainer(groups);
      addTearDown(container.dispose);
      await _pumpSpotlightApp(tester, container, size: const Size(450, 560));
      await _startTour(tester, fromStep: 3);
      await tester.longPress(find.byKey(tutorialKeys[TutorialTarget.globe]!));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));

      final beforeHole = _spotlightHole(tester);
      final firstHit = _filterSwitchAtHole(tester, beforeHole);
      expect(firstHit.name, names.last);

      // Scroll the real list: the spotlight must not block the drag.
      await tester.drag(
        find.byType(ProxiesListView),
        const Offset(0, 180),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      expect(_spotlightPaint(), findsOneWidget);

      final afterHole = _spotlightHole(tester);
      final secondHit = _filterSwitchAtHole(tester, afterHole);
      expect(_rectInsideHole(secondHit.rect, afterHole), isTrue);
      // Either the first switch moved and the cutout followed it, or the
      // cutout selected another visible switch; both are safe.
      if (secondHit.name == firstHit.name) {
        expect(
          secondHit.rect.center.dy,
          greaterThan(firstHit.rect.center.dy + 20),
          reason: 'the cutout must follow the scrolled real hitbox',
        );
      } else {
        expect(names, contains(secondHit.name));
      }
      expect(
        (secondHit.rect.center - afterHole.center).distance,
        lessThan(0.5),
      );

      // The switch under the moved cutout still answers a real tap.
      await tester.tapAt(afterHole.center);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        container.read(portalFiltersProvider).hidden,
        contains(secondHit.name),
      );

      await _disposeSpotlight(tester, container);
    },
  );

  for (final viewMode in [ViewMode.mobile, ViewMode.desktop]) {
    for (final initiallyOff in [false, true]) {
      testWidgets('stage 5 enables the first usable filter and leaves it ON ($viewMode, initiallyOff=$initiallyOff)', (tester) async {
        final home = scratchTempDir('tutorial-filter-power');
        addTearDown(() => trashDir(home));
        await useAppPaths(home);
        system.setAndroidForTesting(viewMode == ViewMode.mobile);
        const inert = Group(
          type: GroupType.Selector, name: 'Inert', hidden: false,
          now: 'DIRECT', all: [Proxy(name: 'DIRECT', type: 'Direct')],
        );
        final omega = Group(
          type: GroupType.Selector, name: 'Omega', hidden: false,
          now: initiallyOff ? 'DIRECT' : 'Node',
          all: const [Proxy(name: 'Node', type: 'ss'), Proxy(name: 'DIRECT', type: 'Direct')],
        );
        final container = _spotlightContainer([
          inert, omega, _group('Zeta', ['Zeta Node']),
        ], viewMode: viewMode);
        addTearDown(container.dispose);
        await _pumpSpotlightApp(tester, container, size: const Size(390, 844));
        await _startTour(tester, fromStep: 4);
        expect(find.byKey(tutorialCloseKey), findsOneWidget);
        expect(container.read(selectedProxyNameProvider('Omega')), 'DIRECT');
        expect(container.read(selectedProxyNameProvider('Zeta')), 'Zeta Node');
        await tester.tap(find.byKey(tutorialKeys[TutorialTarget.globe]!));
        await tester.pumpAndSettle();
        expect(find.byKey(tutorialCloseKey), findsNothing);
        expect(find.widgetWithText(FilledButton, 'OK'), findsNothing);
        final hole = _spotlightHole(tester);
        final hit = _powerButtonAtHole(tester, hole);
        expect(hit.groupName, 'Omega');
        expect(_rectInsideHole(hit.rect, hole), isTrue);
        await _expectPaintedArrow(tester, hole);

        await tester.tapAt(hole.center);
        await tester.pump(const Duration(milliseconds: 100));
        expect(container.read(selectedProxyNameProvider('Omega')), 'Node');
        expect(container.read(portalBypassProvider).containsKey('Omega'), isFalse);
        expect(_spotlightPaint(), findsNothing);
        expect(find.byKey(tutorialCloseKey), findsNothing);
        final ok = find.widgetWithText(FilledButton, 'OK');
        expect(ok, findsOneWidget, reason: 'the very first tap unlocks OK');
        await tester.tap(ok);
        await tester.pumpAndSettle();
        expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
        expect(container.read(selectedProxyNameProvider('Omega')), 'Node');
        expect(container.read(selectedProxyNameProvider('Zeta')), 'Zeta Node');
        expect(container.read(appSettingProvider).tutorialStep, 6);
        expect(find.byKey(tutorialCloseKey), findsOneWidget,
            reason: 'the next stage starts with its own close button');
        expect(tester.takeException(), isNull);
        await _disposeSpotlight(tester, container);
      });
    }
  }

  testWidgets('stage 5 blocks unrelated toolbar actions and still advances',
      (tester) async {
    final container = _spotlightContainer([_group('Alpha', ['Node'])]);
    addTearDown(container.dispose);
    await _pumpSpotlightApp(tester, container, size: const Size(390, 844));
    await _startTour(tester, fromStep: 4);
    await tester.tap(find.byKey(tutorialKeys[TutorialTarget.globe]!));
    await tester.pumpAndSettle();
    expect(find.byType(ProxiesView), findsOneWidget);
    expect(find.byTooltip('Test every delay'), findsNothing);
    expect(find.byTooltip('Filters'), findsNothing);
    expect(find.byTooltip('Search'), findsNothing);
    final hole = _spotlightHole(tester);
    await tester.tapAt(const Offset(345, 45));
    await tester.pump(const Duration(milliseconds: 100));
    expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    expect(find.byKey(tutorialScreenHintKey), findsOneWidget);
    await tester.tapAt(hole.center);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(FilledButton, 'OK'));
    await tester.pumpAndSettle();
    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(container.read(appSettingProvider).tutorialStep, 6);
    expect(find.byKey(tutorialCloseKey), findsOneWidget);
    expect(tutorialPortalsLessonActive.value, isFalse);
    expect(tester.takeException(), isNull);
    await _disposeSpotlight(tester, container);
  });

  testWidgets('disposing the Portals lesson restores normal toolbar controls',
      (tester) async {
    final container = _spotlightContainer([_group('Alpha', ['Node'])]);
    addTearDown(container.dispose);
    await _pumpSpotlightApp(tester, container);
    await _startTour(tester, fromStep: 4);
    await tester.tap(find.byKey(tutorialKeys[TutorialTarget.globe]!));
    await tester.pumpAndSettle();
    expect(tutorialPortalsLessonActive.value, isTrue);
    await _disposeSpotlight(tester, container);
    expect(tutorialPortalsLessonActive.value, isFalse);
  });

  testWidgets('stage 5 reveals the first filter when the list retained an old scroll position', (tester) async {
    final groups = [for (var i = 0; i < 50; i++) _group('Filter $i', ['Node $i'])];
    final container = _spotlightContainer(groups);
    addTearDown(container.dispose);
    await _pumpSpotlightApp(tester, container, size: const Size(390, 844));
    final list = find.byKey(proxiesListStoreKey, skipOffstage: false);
    final scrollable = tester.state<ScrollableState>(find.descendant(
      of: list, matching: find.byType(Scrollable, skipOffstage: false),
      skipOffstage: false,
    ).first);
    scrollable.position.jumpTo(600);
    await tester.pump();
    expect(scrollable.position.pixels, greaterThan(0));
    await _startTour(tester, fromStep: 4);
    await tester.tap(find.byKey(tutorialKeys[TutorialTarget.globe]!));
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, 0);
    final hit = _powerButtonAtHole(tester, _spotlightHole(tester));
    expect(hit.groupName, groups.first.name);
    expect(container.read(selectedProxyNameProvider(hit.groupName)), 'DIRECT');
    expect(tester.takeException(), isNull);
    await _disposeSpotlight(tester, container);
  });

  for (final dismissWithBack in [false, true]) {
    testWidgets('stage 7 holds the real bolt and advances after its period menu closes (back=$dismissWithBack)', (tester) async {
      system.setAndroidForTesting(true);
      final container = _spotlightContainer([
        _group('Alpha', ['Node']),
      ], viewMode: ViewMode.mobile);
      addTearDown(container.dispose);
      await _pumpSpotlightApp(tester, container, size: const Size(390, 844));
      await _startTour(tester, fromStep: 6);
      expect(find.byKey(tutorialCloseKey), findsOneWidget);
      expect(tester.getRect(find.byKey(tutorialCloseKey)).overlaps(
        _rectOfKey(tester, tutorialKeys[TutorialTarget.autoPing]!),
      ), isFalse, reason: 'close must not cover the real lightning button');
      // Holding early opens a usable menu but cannot skip the tap lesson.
      await tester.longPress(find.byKey(tutorialKeys[TutorialTarget.autoPing]!));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byKey(tutorialSpotlightKey), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('7 of 9'), findsOneWidget);
      expect(find.byKey(tutorialCloseKey), findsNothing);
      // The core's request notification starts the existing row practice.
      TutorialBus.fire(TutorialEvent.pingAllStarted);
      await tester.pump();
      TutorialBus.fire(TutorialEvent.pingRowHeld);
      await tester.pump();
      TutorialBus.fire(TutorialEvent.pingRowHeld);
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'OK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Now hold the lightning button'), findsOneWidget);
      expect(find.byKey(tutorialCloseKey), findsNothing);
      await tester.longPress(find.byKey(tutorialKeys[TutorialTarget.autoPing]!));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.byKey(tutorialCardKey), findsNothing);
      expect(find.byKey(tutorialSpotlightKey), findsNothing);
      expect(find.text('Adding exceptions'), findsNothing);
      if (dismissWithBack) {
        await tester.binding.handlePopRoute();
      } else {
        final l = await AppLocalizations.load(const Locale('en'));
        await tester.tap(find.widgetWithText(TextButton, l.confirm));
      }
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Adding exceptions'), findsOneWidget);
      expect(container.read(appSettingProvider).tutorialStep, 8);
      expect(find.byKey(tutorialCloseKey), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _disposeSpotlight(tester, container);
    });
  }

  testWidgets(
    'an arbitrary global page label change never advances or completes an opensScreen lesson',
    (tester) async {
      final groups = [
        _group('Zeta', ['Zeta Node']),
        _group('Omega', ['Omega Node']),
        _group('Kappa', ['Kappa Node']),
      ];
      final container = _spotlightContainer(groups);
      addTearDown(container.dispose);
      await _pumpSpotlightApp(tester, container);
      await _startTour(tester, fromStep: 3);
      final stepBefore = container.read(appSettingProvider).tutorialStep;
      expect(tutorialScreenOpened.value, 0);

      // Changing the page label alone is not a screen the tour opened.
      container
          .read(currentPageLabelProvider.notifier)
          .toPage(PageLabel.proxies);
      await tester.pump(const Duration(milliseconds: 100));
      container
          .read(currentPageLabelProvider.notifier)
          .toPage(PageLabel.dashboard);
      await tester.pump(const Duration(milliseconds: 100));

      expect(tutorialScreenOpened.value, 0);
      expect(tutorialScreenClosed.value, 0);
      expect(container.read(appSettingProvider).tutorialStep, stepBefore);

      await _disposeSpotlight(tester, container);
    },
  );

  testWidgets(
    'stage 4 keeps its real-switch cutout aligned at narrow width with enlarged text',
    (tester) async {
      final groups = [
        _group('Zeta', ['Zeta Node']),
        _group('Omega', ['Omega Node']),
        _group('Kappa', ['Kappa Node']),
      ];
      final container = _spotlightContainer(groups);
      addTearDown(container.dispose);
      await _pumpSpotlightApp(
        tester,
        container,
        size: const Size(340, 620),
        textScale: 1.5,
      );
      await _startTour(tester, fromStep: 3);
      await tester.longPress(find.byKey(tutorialKeys[TutorialTarget.globe]!));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(_spotlightPaint(), findsOneWidget);
      final hole = _spotlightHole(tester);
      final hit = _filterSwitchAtHole(tester, hole);
      expect(_rectInsideHole(hit.rect, hole), isTrue);
      await tester.tapAt(hole.center);
      await tester.pump(const Duration(milliseconds: 100));
      expect(container.read(portalFiltersProvider).hidden, {hit.name});
      expect(tester.takeException(), isNull);

      await _disposeSpotlight(tester, container);
    },
  );

  testWidgets(
    'stage 5 keeps its real-power cutout aligned at narrow width with enlarged text',
    (tester) async {
      const inert = Group(
        type: GroupType.Selector,
        name: 'Inert',
        hidden: false,
        now: 'DIRECT',
        all: [Proxy(name: 'DIRECT', type: 'Direct')],
      );
      const omega = Group(
        type: GroupType.Selector,
        name: 'Omega',
        hidden: false,
        now: 'Node',
        all: [
          Proxy(name: 'Pool', type: 'URLTest'),
          Proxy(name: 'Node', type: 'ss'),
          Proxy(name: 'DIRECT', type: 'Direct'),
        ],
      );
      final zeta = _group('Zeta', ['Zeta Node']);
      final container = _spotlightContainer([inert, omega, zeta]);
      addTearDown(container.dispose);
      await _pumpSpotlightApp(
        tester,
        container,
        size: const Size(360, 720),
        textScale: 1.4,
      );
      await _startTour(tester, fromStep: 4);
      await tester.tap(find.byKey(tutorialKeys[TutorialTarget.globe]!));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(_spotlightPaint(), findsOneWidget);
      final hole = _spotlightHole(tester);
      final hit = _powerButtonAtHole(tester, hole);
      expect(hit.groupName, isNot('Inert'));
      expect(_rectInsideHole(hit.rect, hole), isTrue);
      expect(tester.getRect(find.byKey(tutorialScreenHintKey)).overlaps(hit.rect), isFalse);
      expect(find.descendant(
        of: find.byKey(tutorialScreenHintKey), matching: find.byType(SingleChildScrollView),
      ), findsOneWidget, reason: 'long instructions remain readable without covering the target');
      await tester.tapAt(hole.center);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        container.read(selectedProxyNameProvider(hit.groupName)),
        'Node',
      );
      expect(tester.takeException(), isNull);

      await _disposeSpotlight(tester, container);
    },
  );

  testWidgets(
    'stage 4 spotlight leaves Back reachable and advances only after the real screen closes',
    (tester) async {
      final groups = [
        _group('Zeta', ['Zeta Node']),
        _group('Omega', ['Omega Node']),
        _group('Kappa', ['Kappa Node']),
      ];
      final container = _spotlightContainer(groups);
      addTearDown(container.dispose);
      await _pumpSpotlightApp(tester, container);
      await _startTour(tester, fromStep: 3);
      await tester.longPress(find.byKey(tutorialKeys[TutorialTarget.globe]!));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_spotlightPaint(), findsOneWidget);
      final back = find.byTooltip('Back');
      expect(back, findsOneWidget,
          reason: 'the spotlight mask must not swallow the Back control');
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(PortalFilterSwitch), findsNothing);
      expect(find.byKey(tutorialCardKey), findsOneWidget);
      expect(container.read(appSettingProvider).tutorialStep, 5);
      expect(tester.takeException(), isNull);

      await _disposeSpotlight(tester, container);
    },
  );

  testWidgets(
    'stage 5 follows a scrolled power button or picks another visible one safely',
    (tester) async {
      const inert = Group(
        type: GroupType.Selector,
        name: 'Inert',
        hidden: false,
        now: 'DIRECT',
        all: [Proxy(name: 'DIRECT', type: 'Direct')],
      );
      final groups = [
        for (final name in ['Zeta', 'Omega', 'Kappa', 'Theta', 'Lambda', 'Sigma'])
          _group(name, ['$name Node']),
      ];
      final container = _spotlightContainer([inert, ...groups]);
      addTearDown(container.dispose);
      await _pumpSpotlightApp(tester, container, size: const Size(900, 520));
      await _startTour(tester, fromStep: 4);
      await tester.tap(find.byKey(tutorialKeys[TutorialTarget.globe]!));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 100));

      final beforeHole = _spotlightHole(tester);
      final firstHit = _powerButtonAtHole(tester, beforeHole);
      expect(_rectInsideHole(firstHit.rect, beforeHole), isTrue);

      final scrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(proxiesListStoreKey),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(scrollable.position.pixels, 0);
      // Start above the bottom lesson card, on the real list.
      await tester.dragFrom(const Offset(450, 210), const Offset(0, -160));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      expect(scrollable.position.pixels, greaterThan(0));
      expect(_spotlightPaint(), findsOneWidget);
      final afterHole = _spotlightHole(tester);
      final secondHit = _powerButtonAtHole(tester, afterHole);
      expect(_rectInsideHole(secondHit.rect, afterHole), isTrue);
      if (secondHit.groupName == firstHit.groupName) {
        expect(
          secondHit.rect.center.dy,
          lessThanOrEqualTo(firstHit.rect.center.dy + 0.5),
          reason: 'the cutout follows the scrolled hitbox or a pinned header',
        );
      } else {
        expect(
          [inert, ...groups].map((g) => g.name),
          contains(secondHit.groupName),
        );
      }

      await tester.tapAt(afterHole.center);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        container.read(selectedProxyNameProvider(secondHit.groupName)),
        secondHit.groupName == groups.first.name ? 'Zeta Node' : 'DIRECT',
      );
      expect(tester.takeException(), isNull);

      await _disposeSpotlight(tester, container);
    },
  );

  testWidgets(
    'step 10 resets the wide dashboard scroll before framing the pinned Access button',
    (tester) async {
      system.setAndroidForTesting(false);
      final servers = [for (var i = 0; i < 30; i++) 'Wide Node $i'];
      final portal = Group(
        type: GroupType.Selector,
        name: 'Portal',
        hidden: false,
        now: 'Wide Node 0',
        all: [for (final server in servers) Proxy(name: server, type: 'ss')],
      );
      const size = Size(1280, 800);
      final container = _accessShellContainer(
        portal: portal,
        size: size,
        viewMode: ViewMode.desktop,
      );
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      final visible = tutorialStepsFor(
        isAndroid: false,
        engineAvailable: true,
      );
      final exceptionsIndex = visible.indexWhere(
        (step) => step.number == tutorialExceptionsStep,
      );
      final l = await AppLocalizations.load(const Locale('en'));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tourIsShowing = true;
      tourScrollLocked.value = true;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            locale: Locale('en'),
            child: Stack(children: [_LessonShell()]),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(heroScroll.hasClients, isTrue);
      heroScroll.jumpTo(heroScroll.position.maxScrollExtent);
      await tester.pump(const Duration(milliseconds: 50));
      expect(heroScroll.position.pixels, greaterThan(0));
      final targetBefore = _rectOfKey(
        tester,
        tutorialKeys[TutorialTarget.accessControl]!,
      );
      expect(targetBefore.top, greaterThanOrEqualTo(0));
      expect(targetBefore.bottom, lessThanOrEqualTo(size.height));

      var done = 0;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Stack(
              children: [
                const _LessonShell(),
                PortalTutorial(
                  fromStep: exceptionsIndex,
                  onDone: () => done++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(find.byKey(tutorialCardKey), findsOneWidget);
      expect(
        heroScroll.position.pixels,
        closeTo(0, 0.5),
        reason: 'entering exceptions resets the dashboard even when the header is pinned',
      );
      final target = _rectOfKey(
        tester,
        tutorialKeys[TutorialTarget.accessControl]!,
      );
      final hole = _spotlightHole(tester);
      expect(hole.center.dx, closeTo(target.center.dx, 0.5));
      expect(hole.center.dy, closeTo(target.center.dy, 0.5));

      await tester.tap(find.byKey(tutorialKeys[TutorialTarget.accessControl]!));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(AccessView), findsOneWidget);
      expect(find.textContaining(l.intelligentSelected), findsOneWidget);
      expect(find.byKey(tutorialCardKey), findsNothing);
      expect(_spotlightPaint(), findsNothing);
      expect(done, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      tourIsShowing = false;
      tourSimulatesSimple.value = false;
      tourScrollLocked.value = false;
      tutorialScreenOpened.value = 0;
      tutorialScreenClosed.value = 0;
      tutorialScreenCloser = null;
      tutorialAccessLessonActive.value = false;
      TutorialBus.last.value = null;
      system.setAndroidForTesting(null);
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'step 10 resets a partly clipped mobile Access button only on entry',
    (tester) async {
      system.setAndroidForTesting(true);
      final portal = _group('Portal', [
        for (var i = 0; i < 30; i++) 'Node $i',
      ]);
      const size = Size(450, 900);
      final container = _accessShellContainer(
        portal: portal,
        size: size,
        viewMode: ViewMode.mobile,
      );
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tourIsShowing = true;
      tourScrollLocked.value = true;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            locale: Locale('en'),
            child: Stack(children: [_LessonShell()]),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(heroScroll.hasClients, isTrue);
      final key = tutorialKeys[TutorialTarget.accessControl]!;
      final initial = _rectOfKey(tester, key);
      heroScroll.jumpTo(initial.bottom - 12);
      await tester.pump();
      final clipped = _rectOfKey(tester, key);
      expect(clipped.top, lessThan(0));
      expect(clipped.bottom, greaterThan(0));

      final exceptionsIndex = tutorialStepsFor(
        isAndroid: true,
        engineAvailable: true,
      ).indexWhere((step) => step.number == tutorialExceptionsStep);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Stack(children: [
              const _LessonShell(),
              PortalTutorial(fromStep: exceptionsIndex, onDone: () {}),
            ]),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(tutorialCardKey), findsNothing,
          reason: 'measure only after the post-frame scroll');
      await tester.pump(const Duration(milliseconds: 100));
      expect(heroScroll.position.pixels, closeTo(0, 0.5));
      expect(find.byKey(tutorialCardKey), findsOneWidget);
      final target = _rectOfKey(tester, key);
      expect(target.top, greaterThanOrEqualTo(0));
      expect(target.bottom, lessThanOrEqualTo(size.height));
      expect(_rectInsideHole(target, _spotlightHole(tester)), isTrue);

      heroScroll.jumpTo(32);
      await tester.pump(const Duration(milliseconds: 100));
      expect(heroScroll.position.pixels, closeTo(32, 0.5),
          reason: 'scrolling after the reveal is not overridden');
      expect(tester.takeException(), isNull);
      await _disposeSpotlight(tester, container);
    },
  );

  testWidgets(
    'step 10 keeps a scroll-only target reachable and stays clean under pause, resume and dispose',
    (tester) async {
      system.setAndroidForTesting(false);
      final groups = [
        _group('Zeta', ['Zeta Node']),
        _group('Omega', ['Omega Node']),
        _group('Kappa', ['Kappa Node']),
      ];
      final visible = tutorialStepsFor(
        isAndroid: false,
        engineAvailable: true,
      );
      final exceptionsIndex = visible.indexWhere(
        (step) => step.number == tutorialExceptionsStep,
      );
      var frameTicks = 0;
      await runZoned(() async {
        ProviderContainer? container;
        try {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          container = _spotlightContainer(groups);
          final controller = ScrollController(initialScrollOffset: 520);
          addTearDown(controller.dispose);
          tester.view.physicalSize = const Size(430, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: TestApp(
                locale: const Locale('en'),
                child: Stack(
                  children: [
                    _ScrollOnlyHost(controller: controller),
                    PortalTutorial(
                      fromStep: exceptionsIndex,
                      onDone: () {},
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 60));
          expect(find.byKey(tutorialCardKey), findsNothing);
          expect(controller.offset, greaterThan(0));

          for (final state in [
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.paused,
            AppLifecycleState.detached,
          ]) {
            tester.binding.handleAppLifecycleStateChanged(state);
            final stoppedAt = frameTicks;
            await tester.pump(const Duration(seconds: 1));
            expect(
              frameTicks,
              stoppedAt,
              reason: 'no timer wakeups while $state during Access reveal',
            );
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
            await tester.pump(const Duration(milliseconds: 60));
          }

          // The fallback scrollable brings the real Access button on screen;
          // only then the card and highlight are drawn.
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 60));
          expect(tester.takeException(), isNull);
          expect(find.byKey(tutorialCardKey), findsOneWidget);
          final target = _rectOfKey(
            tester,
            tutorialKeys[TutorialTarget.accessControl]!,
          );
          expect(target.top, greaterThanOrEqualTo(0));
          expect(target.bottom, lessThanOrEqualTo(900));
          final hole = _spotlightHole(tester);
          expect(hole.center.dx, closeTo(target.center.dx, 0.5));
          expect(hole.center.dy, closeTo(target.center.dy, 0.5));
          expect(controller.offset, lessThan(520));

          await tester.pumpWidget(const SizedBox.shrink());
          final disposedAt = frameTicks;
          await tester.pump(const Duration(seconds: 1));
          expect(frameTicks, disposedAt);
        } finally {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pumpWidget(const SizedBox.shrink());
          container?.dispose();
          tourIsShowing = false;
          tourSimulatesSimple.value = false;
          tourScrollLocked.value = false;
          tutorialScreenOpened.value = 0;
          tutorialScreenClosed.value = 0;
          tutorialScreenCloser = null;
          tutorialAccessLessonActive.value = false;
          TutorialBus.last.value = null;
          system.setAndroidForTesting(null);
          await tester.pump(const Duration(milliseconds: 1));
        }
      }, zoneSpecification: ZoneSpecification(
        createPeriodicTimer: (self, parent, zone, duration, callback) {
          return parent.createPeriodicTimer(zone, duration, (timer) {
            if (duration == const Duration(milliseconds: 16)) frameTicks++;
            callback(timer);
          });
        },
      ));
    },
  );

  testWidgets(
    'step 10 with no Access target falls back to the safe card without looping or throwing',
    (tester) async {
      system.setAndroidForTesting(false);
      final groups = [
        _group('Zeta', ['Zeta Node']),
        _group('Omega', ['Omega Node']),
        _group('Kappa', ['Kappa Node']),
      ];
      final visible = tutorialStepsFor(
        isAndroid: false,
        engineAvailable: true,
      );
      final exceptionsIndex = visible.indexWhere(
        (step) => step.number == tutorialExceptionsStep,
      );
      final container = _spotlightContainer(groups);
      addTearDown(container.dispose);
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Stack(
              children: [
                const Scaffold(body: SizedBox.expand()),
                PortalTutorial(
                  fromStep: exceptionsIndex,
                  onDone: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);
      expect(find.byKey(tutorialCardKey), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      expect(find.byKey(tutorialCardKey), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      await _disposeSpotlight(tester, container);
    },
  );

  testWidgets(
    'step 7 scrolled dashboard reveals the real Access button before guidance and opens the non-dim lesson',
    (tester) async {
      system.setAndroidForTesting(true);
      final home = scratchTempDir('tutorial-access-scroll');
      addTearDown(() => trashDir(home));
      await useAppPaths(home);

      final servers = [for (var i = 0; i < 11; i++) 'Node $i'];
      final portal = Group(
        type: GroupType.Selector,
        name: 'Portal',
        hidden: false,
        now: 'Node 0',
        all: [for (final server in servers) Proxy(name: server, type: 'ss')],
      );
      final profile = _profile();
      final container = ProviderContainer(
        overrides: [
          initProvider.overrideWithBuild((_, _) => true),
          panelLogoPathProvider.overrideWith((_, _) async => null),
          profilesProvider.overrideWith(() => TestProfiles([profile])),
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
          systemActionProvider.overrideWith(_TestSystemAction.new),
          suspendProvider.overrideWithValue(false),
          viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
          portalAvailabilityProvider.overrideWith(
            (ref) => (
              engine: (available: true, strikes: const FeedStrikes(), reason: ''),
              xray: (available: true, strikes: const FeedStrikes(), reason: ''),
            ),
          ),
          navigationStateProvider.overrideWithValue(
            NavigationState(
              pageLabel: PageLabel.dashboard,
              navigationItems: [
                _navItem(PageLabel.dashboard, AppGlyphs.dashboard),
                _navItem(PageLabel.access, AppGlyphs.appsList),
              ],
              viewMode: ViewMode.mobile,
              locale: null,
              currentIndex: 0,
            ),
          ),
        ],
      );
      globalState.container = container;
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      container.listen(currentProfileIdProvider, (_, _) {});
      container.read(currentProfileIdProvider.notifier).value = profile.id;
      container.listen(groupsProvider, (_, _) {});
      container.read(groupsProvider.notifier).value = indexGroupMembers([portal]);
      container.read(portalEngineRowsProvider.notifier).remember(
        profileId: '${profile.id}',
        group: portal,
      );
      container.read(packagesProvider.notifier).value = const [
        Package(
          packageName: 'com.example.browser',
          label: 'Browser',
          system: false,
          internet: true,
          lastUpdateTime: 0,
        ),
      ];
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.read(portalGroupProvider.notifier).pick('Portal');
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              portalPingRulesEnabled: false,
              portalPingXrayEnabled: false,
            ),
          );

      final visible = tutorialStepsFor(
        isAndroid: true,
        engineAvailable: true,
      );
      final step7Index = visible.indexWhere((step) => step.number == 7);
      expect(step7Index, isNonNegative);
      final exceptionsIndex = visible.indexWhere(
        (step) => step.number == tutorialExceptionsStep,
      );
      var done = 0;
      final l = await AppLocalizations.load(const Locale('en'));

      tester.view.physicalSize = const Size(450, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tourIsShowing = true;
      tourScrollLocked.value = true;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Stack(
              children: [
                const _LessonShell(),
                PortalTutorial(
                  fromStep: step7Index,
                  onDone: () => done++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Move stage 7 to its OK through the existing gesture contract. The
      // bolt's own reveal scrolls the narrow dashboard to the ping list, which
      // leaves the Access button far above the screen.
      TutorialBus.fire(TutorialEvent.pingAllStarted);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 520));
      final scrolledTarget = _rectOfKey(
        tester,
        tutorialKeys[TutorialTarget.accessControl]!,
      );
      expect(
        scrolledTarget.bottom,
        lessThan(0),
        reason: 'fixture: Access must be offscreen after the stage 7 scroll',
      );
      TutorialBus.fire(TutorialEvent.pingRowHeld);
      await tester.pump();
      TutorialBus.fire(TutorialEvent.pingRowHeld);
      await tester.pump();
      final ok = find.widgetWithText(FilledButton, 'OK');
      expect(ok, findsOneWidget);
      await tester.tap(ok);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      // The row practice now leads to the bolt hold before Access.
      await tester.pump(const Duration(milliseconds: 300));
      TutorialBus.fire(TutorialEvent.pingPeriodOpened);
      await tester.pump();
      TutorialBus.fire(TutorialEvent.pingPeriodClosed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      // While the dashboard is still scrolling back, no arrow/card is drawn.
      expect(find.byKey(tutorialCardKey), findsNothing);
      expect(_spotlightPaint(), findsNothing);
      expect(container.read(appSettingProvider).tutorialStep,
          greaterThanOrEqualTo(step7Index + 1));

      // The scroll settles and the real Access button is onscreen before the
      // card and highlight appear.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      expect(heroScroll.position.pixels, closeTo(0, 0.5),
          reason: 'transitioning from the ping lesson resets the dashboard');
      expect(find.byKey(tutorialCardKey), findsOneWidget);
      final target = _rectOfKey(
        tester,
        tutorialKeys[TutorialTarget.accessControl]!,
      );
      expect(target.top, greaterThanOrEqualTo(0));
      expect(target.bottom, lessThanOrEqualTo(900));
      expect(_spotlightPaint(), findsOneWidget);
      final hole = _spotlightHole(tester);
      expect(hole.center.dx, closeTo(target.center.dx, 0.5));
      expect(hole.center.dy, closeTo(target.center.dy, 0.5));
      final card = tester.getRect(find.byKey(tutorialCardKey));
      expect(card.overlaps(target), isFalse);
      expect(card.top, greaterThanOrEqualTo(0));
      expect(card.bottom, lessThanOrEqualTo(900));
      expect(
        container.read(appSettingProvider).tutorialStep,
        exceptionsIndex + 1,
      );

      // Tapping the real Access button opens the real page with its own
      // non-dimming guidance; the tour neither dims nor advances prematurely.
      await tester.tap(find.byKey(tutorialKeys[TutorialTarget.accessControl]!));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(container.read(currentPageLabelProvider), PageLabel.access);
      expect(find.byType(AccessView), findsOneWidget);
      expect(find.textContaining(l.intelligentSelected), findsOneWidget);
      expect(find.byKey(tutorialCardKey), findsNothing);
      expect(_spotlightPaint(), findsNothing);
      expect(find.text('Tile in the shade'), findsNothing);
      expect(done, 0);
      expect(
        container.read(appSettingProvider).tutorialStep,
        exceptionsIndex + 1,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      tourIsShowing = false;
      tourSimulatesSimple.value = false;
      tourScrollLocked.value = false;
      tutorialScreenOpened.value = 0;
      tutorialScreenClosed.value = 0;
      tutorialScreenCloser = null;
      tutorialAccessLessonActive.value = false;
      tutorialTileLesson.value = false;
      tutorialTilePicked.value = null;
      TutorialBus.last.value = null;
      system.setAndroidForTesting(null);
      await tester.pump(const Duration(milliseconds: 1));
    },
  );
}

class _LessonShell extends ConsumerWidget {
  const _LessonShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(currentPageLabelProvider);
    return Stack(
      children: [
        Offstage(
          offstage: page != PageLabel.dashboard,
          child: const Scaffold(body: SafeArea(child: HeroDashboard())),
        ),
        if (page == PageLabel.access)
          const Scaffold(body: SafeArea(child: AccessView())),
      ],
    );
  }
}