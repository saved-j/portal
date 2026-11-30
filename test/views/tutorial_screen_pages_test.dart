// The two pages of the tour that open a screen of their own, walked the way a desktop walks
// them: the working screen lives in a per-page Navigator (`_NavigationPage` in `pages/home.dart`),
// the tour is drawn in the window's root overlay, and the pages are opened by the REAL controls —
// the sliders of `PortalFilterStrip` and the rules label of `PortalModeSwitch`.
//
// These are integration tests, not gate tests: they fail when the tour stops moving even though
// the screen opened, the power was pressed and the hint's OK was pressed.
//
//   flutter test test/views/tutorial_screen_pages_test.dart

import 'dart:async';

import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/views/dashboard/hero.dart' show tourScrollLocked;
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

Group _group(String name, String server) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: server,
  all: [
    Proxy(name: server, type: 'ss'),
    const Proxy(name: 'DIRECT', type: 'Direct'),
  ],
);

/// The screen the filter page opens: the real editor.
class _EditorProbe extends StatelessWidget {
  const _EditorProbe();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// The screen the server-list page opens on a desktop: the real list, stood in for by a page that
/// only has to be there and hold the power the hint counts.
class _ProxiesPage extends StatelessWidget {
  const _ProxiesPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => TutorialBus.fire(TutorialEvent.filterToggled),
          child: const Text('power'),
        ),
      ),
    );
  }
}

/// One page of the window's shell with the Navigator `_NavigationPage` gives it on a desktop:
/// every page owns a navigator of its own, so a route opened from a page is not on the window's.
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

/// The working screen, built from the dashboard's own controls.
class _DashboardPage extends StatelessWidget {
  const _DashboardPage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PortalModeSwitch(),
              SizedBox(height: 12),
              SizedBox(height: 44, child: PortalFilterStrip()),
              _EditorProbe(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Shell extends ConsumerWidget {
  const _Shell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = ref.watch(currentPageLabelProvider);
    // Both pages stay mounted, as the real shell keeps them.
    return Stack(
      children: [
        Offstage(
          offstage: label == PageLabel.proxies,
          child: const _PageSlot(child: _DashboardPage()),
        ),
        Offstage(
          offstage: label != PageLabel.proxies,
          child: const _PageSlot(child: _ProxiesPage()),
        ),
      ],
    );
  }
}

ProviderContainer _container(Profile profile) {
  return ProviderContainer(
    overrides: [
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      groupsProvider.overrideWithValue([
        _group('Alpha', 'Server A'),
        _group('Beta', 'Server B'),
      ]),
      portalAvailabilityProvider.overrideWith(
        (ref) => (
          engine: (available: true, strikes: const FeedStrikes(), reason: ''),
          xray: (available: true, strikes: const FeedStrikes(), reason: ''),
        ),
      ),
      // A desktop window: the server list is one of the root destinations, so the label tap
      // switches the page instead of pushing a route.
      navigationStateProvider.overrideWithValue(
        NavigationState(
          pageLabel: PageLabel.dashboard,
          navigationItems: [
            NavigationItem(
              glyph: AppGlyphs.dashboard,
              label: PageLabel.dashboard,
              builder: (_) => const SizedBox.shrink(),
            ),
            NavigationItem(
              glyph: AppGlyphs.proxies,
              label: PageLabel.proxies,
              builder: (_) => const SizedBox.shrink(),
              modes: const [
                NavigationItemMode.mobile,
                NavigationItemMode.desktop,
              ],
            ),
          ],
          viewMode: ViewMode.desktop,
          locale: null,
          currentIndex: 0,
        ),
      ),
    ],
  );
}

Future<void> _pumpApp(WidgetTester tester, ProviderContainer container) async {
  globalState.container = container;
  container
      .read(patchClashConfigProvider.notifier)
      .update((state) => state.copyWith(mode: Mode.rule));
  // The auto-ping period is a real periodic timer; these pages are about leaving a screen.
  container
      .read(appSettingProvider.notifier)
      .update((state) => state.copyWith(portalPingRulesEnabled: false));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const TestApp(
        locale: Locale('ru'),
        child: _Shell(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _startTour(WidgetTester tester, {required int fromStep}) async {
  // Opened from the dashboard's own context, as the Settings item does; the overlay is the
  // window's, which is where `Overlay.of(..., rootOverlay: true)` puts the tour.
  final origin = tester.element(
    find.byKey(tutorialKeys[TutorialTarget.filters]!),
  );
  unawaited(showPortalTutorial(origin, fromStep: fromStep));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Finder _pageLabel(String text) => find.text(text);

Finder get _ok => find.widgetWithText(FilledButton, 'ОК');

void main() {
  setUp(() {
    tourIsShowing = false;
    TutorialBus.last.value = null;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
  });

  tearDown(() {
    tourIsShowing = false;
    TutorialBus.last.value = null;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tourResetTiles.value = 0;
  });

  testWidgets('the filter-list page (4 of 7) advances when its OK is pressed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = _container(
      Profile.normal(url: 'https://example.invalid/tour-filter'),
    );
    addTearDown(container.dispose);

    await _pumpApp(tester, container);
    await _startTour(tester, fromStep: 3);

    // The owner is on the filter-list page, and it is the fourth page he reads: seven pages on
    // a desktop, the quick-settings one is Android only.
    expect(_pageLabel('4 из 7'), findsOneWidget);
    expect(find.text('Список фильтров'), findsOneWidget);

    // The real sliders open the real list, on the dashboard's own navigator.
    await tester.tap(find.byKey(tutorialKeys[TutorialTarget.filters]!));
    await tester.pumpAndSettle();
    expect(find.text('Фильтры'), findsWidgets, reason: 'the editor did not open');
    expect(find.byKey(tutorialCardKey), findsNothing);

    // One filter toggled: the hint offers its OK.
    TutorialBus.fire(TutorialEvent.filterToggled);
    await tester.pump();
    await tester.pump();
    expect(_ok, findsOneWidget, reason: 'the hint must offer OK after a toggle');

    await tester.tap(_ok);
    await tester.pumpAndSettle();

    // The list is gone and the tour moved on to the fifth page.
    expect(find.text('Фильтры'), findsNothing);
    expect(_pageLabel('5 из 7'), findsOneWidget);
  });

  testWidgets(
    'the server-list page (5 of 7) advances on a desktop, where the list is a destination',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = _container(
        Profile.normal(url: 'https://example.invalid/tour-list'),
      );
      addTearDown(container.dispose);

      await _pumpApp(tester, container);
      await _startTour(tester, fromStep: 4);

      expect(_pageLabel('5 из 7'), findsOneWidget);
      expect(find.text('Все фильтры сразу'), findsOneWidget);

      // The real label switches the page to the list — no route is pushed.
      await tester.tap(find.byKey(tutorialKeys[TutorialTarget.modeLabel]!));
      await tester.pumpAndSettle();
      expect(container.read(currentPageLabelProvider), PageLabel.proxies);
      expect(find.byType(_ProxiesPage), findsOneWidget);
      expect(find.byKey(tutorialCardKey), findsNothing);

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('power'));
        await tester.pump();
      }
      await tester.pump();
      expect(_ok, findsOneWidget, reason: 'three toggles unlock OK');

      await tester.tap(_ok);
      await tester.pumpAndSettle();

      // OK leaves the destination the page opened and the tour moves on to the sixth page.
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(find.byType(_ProxiesPage), findsNothing);
      expect(_pageLabel('6 из 7'), findsOneWidget);
    },
  );
}
