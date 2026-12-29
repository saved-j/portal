// The state machine behind the tour's gesture pages, driven the way the owner's hand drives it:
// by firing the real control events and reading the OK that appears. R-065 (three double taps),
// R-067 (four routing-rule interactions) and R-068/R-069 (two distinct ping lessons, kept on the
// desktop) live here because a gate unit test cannot see when the tour fails to move.
//
//   flutter test test/views/tutorial_gestures_test.dart

import 'dart:async';

import 'package:fl_clash/common/system.dart' show system;

import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/hero.dart' show tourScrollLocked;
import 'package:fl_clash/views/dashboard/portal_visual_focus.dart'
    show PortalOverlayPause, PortalOverlayPauseToken, PortalVisualFocusScope;
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show
        PortalFilterStrip,
        portalAvailabilityProvider,
        portalBypassProvider,
        portalGroupProvider,
        portalPendingProvider;
import 'package:fl_clash/views/proxies/list.dart' show ListHeader;
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

void _noop() {}

Group _group(String name, String server) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: server,
  all: [Proxy(name: server, type: 'ss')],
);

ProviderContainer _container() {
  final profile = Profile.normal(url: 'https://example.invalid/tour-gestures');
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
    ],
  );
}

Future<void> _pumpTour(
  WidgetTester tester,
  ProviderContainer container, {
  required int fromStep,
  VoidCallback? onDone,
}) async {
  globalState.container = container;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: const Locale('en'),
        child: Stack(
          children: [
            const Scaffold(body: SizedBox.expand()),
            // Exercise the gesture gates with both step-7 targets present,
            // not the escape path for a missing control.
            if (fromStep == 6) ...[
              SizedBox.square(
                key: tutorialKeys[TutorialTarget.autoPing],
                dimension: 48,
              ),
              Positioned(
                top: 80,
                child: SingleChildScrollView(
                  child: SizedBox(
                    key: tutorialKeys[TutorialTarget.autoPingColumn],
                    width: 240,
                    height: 160,
                  ),
                ),
              ),
            ],
            PortalTutorial(fromStep: fromStep, onDone: onDone ?? () {}),
          ],
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

Finder get _ok => find.widgetWithText(FilledButton, 'OK');

void main() {
  setUp(() {
    tourIsShowing = false;
    TutorialBus.last.value = null;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialTileLesson.value = false;
    tutorialTilePicked.value = null;
  });

  tearDown(() {
    tourIsShowing = false;
    TutorialBus.last.value = null;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tourResetTiles.value = 0;
    tourSimulatesSimple.value = false;
    tutorialTileLesson.value = false;
    tutorialTilePicked.value = null;
  });

  for (var stage = 0; stage < 9; stage++) {
    testWidgets('stage ${stage + 1} offers a working close on its first screen', (tester) async {
      system.setAndroidForTesting(true);
      addTearDown(() => system.setAndroidForTesting(null));
      final container = _container();
      addTearDown(container.dispose);
      container.listen(appSettingProvider, (_, _) {});
      var closed = 0;
      await _pumpTour(tester, container, fromStep: stage, onDone: () => closed++);
      await tester.pump();
      expect(find.byKey(tutorialSpotlightKey), findsOneWidget);
      expect(find.byKey(tutorialCloseKey).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(tutorialCloseKey));
      await tester.pump();
      expect(closed, 1);
      expect(container.read(appSettingProvider).tutorialSeen, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('network-mode page one never offers an already-on confirmation', (tester) async {
    final container = _container();
    addTearDown(container.dispose);
    container.read(patchClashConfigProvider.notifier).update(
      (state) => state.copyWith(mode: Mode.rule),
    );
    await _pumpTour(tester, container, fromStep: 0);
    expect(find.text('1 of 8'), findsOneWidget);
    expect(find.textContaining('BEST of BOTH worlds'), findsOneWidget);
    expect(find.textContaining('already active'), findsNothing);
    expect(_ok, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('simple-mode switch lesson still waits for the real mode change', (tester) async {
    final container = _container();
    addTearDown(container.dispose);
    container.read(patchClashConfigProvider.notifier).update(
      (state) => state.copyWith(mode: Mode.global),
    );
    await _pumpTour(tester, container, fromStep: 0);
    expect(find.text('Portal network'), findsOneWidget);
    expect(find.text('1 of 8'), findsOneWidget);
    expect(find.textContaining('BEST of BOTH worlds'), findsOneWidget);
    expect(_ok, findsNothing);

    container.read(patchClashConfigProvider.notifier).update(
      (state) => state.copyWith(mode: Mode.rule),
    );
    TutorialBus.fire(TutorialEvent.modeChanged);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('1 of 8'), findsOneWidget);
    expect(find.textContaining('Swipe left and right'), findsOneWidget);
    expect(_ok, findsOneWidget);
    await tester.tap(_ok);
    await tester.pump();
    expect(find.text('2 of 8'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('close does not return on the second screen of stage 1', (tester) async {
    final container = _container();
    addTearDown(container.dispose);
    await _pumpTour(tester, container, fromStep: 0);
    expect(find.byKey(tutorialCloseKey), findsOneWidget);
    TutorialBus.fire(TutorialEvent.modeChanged);
    await tester.pump();
    expect(find.byKey(tutorialCloseKey), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(tutorialSpotlightKey), findsOneWidget);
    expect(find.byKey(tutorialCloseKey), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tour frame timer stops outside resumed lifecycle and on dispose',
      (tester) async {
    final container = _container();
    var frameTicks = 0;
    await runZoned(() async {
      try {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await _pumpTour(tester, container, fromStep: 2);
        expect(frameTicks, greaterThan(0));
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.detached,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
          final stoppedAt = frameTicks;
          await tester.pump(const Duration(seconds: 1));
          expect(frameTicks, stoppedAt, reason: 'No timer wakeups while $state');
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await tester.pump(const Duration(milliseconds: 64));
          expect(frameTicks, greaterThan(stoppedAt));
        }
        await tester.pumpWidget(const SizedBox.shrink());
        final disposedAt = frameTicks;
        await tester.pump(const Duration(seconds: 1));
        expect(frameTicks, disposedAt);
      } finally {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      }
    }, zoneSpecification: ZoneSpecification(
      createPeriodicTimer: (self, parent, zone, duration, callback) {
        return parent.createPeriodicTimer(zone, duration, (timer) {
          if (duration == const Duration(milliseconds: 16)) frameTicks++;
          callback(timer);
        });
      },
    ));
  });

  testWidgets('tutorial filter strip keeps ballistic motion after the finger lifts', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal(url: 'https://example.invalid/strip-fling');
    final container = ProviderContainer(overrides: [
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      groupsProvider.overrideWithValue([
        for (var i = 0; i < 16; i++) _group('Filter $i', 'Server $i'),
      ]),
      portalAvailabilityProvider.overrideWith((ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          )),
    ]);
    globalState.container = container;
    container.read(patchClashConfigProvider.notifier).update(
      (state) => state.copyWith(mode: Mode.rule),
    );
    PortalOverlayPauseToken? pause;
    try {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Stack(children: [
            PortalVisualFocusScope(child: Scaffold(body: PortalFilterStrip())),
            PortalTutorial(fromStep: 1, onDone: _noop),
          ]),
        ),
      ));
      pause = PortalOverlayPause.instance.acquire();
      await tester.pump(const Duration(seconds: 1));
      final strip = find.byKey(tutorialKeys[TutorialTarget.chipStrip]!);
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: strip, matching: find.byType(Scrollable)),
      );
      expect(scroll.position.maxScrollExtent, greaterThan(300));
      await tester.fling(strip, const Offset(-110, 0), 1800);
      final atRelease = scroll.position.pixels;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(scroll.position.pixels, greaterThan(atRelease));
    } finally {
      pause?.release();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    }
  });

  testWidgets('tutorial stage 2.2 repaints an enabled filter on the tap', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal(url: 'https://example.invalid/toggle-repaint');
    final container = ProviderContainer(overrides: [
      profilesProvider.overrideWith(() => TestProfiles([profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      groupsProvider.overrideWithValue([
        _group('Alpha', 'Server A'),
        const Group(
          type: GroupType.Selector,
          name: 'Beta',
          hidden: false,
          now: 'DIRECT',
          all: [Proxy(name: 'DIRECT', type: 'Direct'), Proxy(name: 'Server B', type: 'ss')],
        ),
      ]),
      portalAvailabilityProvider.overrideWith((ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          )),
    ]);
    globalState.container = container;
    container.read(patchClashConfigProvider.notifier).update(
      (state) => state.copyWith(mode: Mode.rule),
    );
    PortalOverlayPauseToken? pause;
    try {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Stack(children: [
            PortalVisualFocusScope(child: Scaffold(body: PortalFilterStrip())),
            PortalTutorial(fromStep: 1, onDone: _noop),
          ]),
        ),
      ));
      pause = PortalOverlayPause.instance.acquire();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      final beta = find.text('Beta');
      final chip = find.ancestor(of: beta, matching: find.byType(ChoiceChip));
      double opacity() => tester.widget<Opacity>(
        find.ancestor(of: chip, matching: find.byType(Opacity)).first,
      ).opacity;
      expect(opacity(), 0.45);
      await tester.tap(beta, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(container.read(portalGroupProvider), 'Beta');
      expect(tutorialTilePicked.value?.name, 'Beta');
      await tester.tap(beta, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(container.read(portalPendingProvider)['Beta'], 'Server B');
      expect(opacity(), 1);
      expect(find.text('Server B'), findsOneWidget);
    } finally {
      pause?.release();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    }
  });

  testWidgets('stage 3 advances only after three double taps', (tester) async {
    final container = _container();
    addTearDown(container.dispose);
    // Index 2 is the appearance page (number 4) in the desktop walk order.
    await _pumpTour(tester, container, fromStep: 2);
    expect(find.text('3 of 8'), findsOneWidget);

    // Two double taps cycle the appearance twice and keep the page put.
    TutorialBus.fire(TutorialEvent.chipDoubleTapped);
    await tester.pump();
    TutorialBus.fire(TutorialEvent.chipDoubleTapped);
    await tester.pump();
    expect(find.text('3 of 8'), findsOneWidget);

    // A single tap is the enable gesture, not a double tap: it never advances this page.
    TutorialBus.fire(TutorialEvent.chipActivated);
    await tester.pump();
    expect(find.text('3 of 8'), findsOneWidget);

    // The third real double tap moves the page on.
    TutorialBus.fire(TutorialEvent.chipDoubleTapped);
    await tester.pump();
    expect(find.text('4 of 8'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('stage 5 counts expand, ping and server pick beside the power toggle', (
    tester,
  ) async {
    final container = _container();
    addTearDown(container.dispose);
    // Index 4 is the routing-rules page (number 5), which opens a screen.
    await _pumpTour(tester, container, fromStep: 4);
    tutorialScreenPushed(() {});
    await tester.pump();
    await tester.pump();

    expect(_ok, findsNothing);
    // The first real interaction unlocks OK; further practice remains possible.
    TutorialBus.fire(TutorialEvent.filterExpanded);
    await tester.pump();
    expect(_ok, findsOneWidget, reason: 'the first interaction unlocks OK');
    TutorialBus.fire(TutorialEvent.groupPinged);
    await tester.pump();
    expect(_ok, findsOneWidget, reason: 'OK stays available after the first interaction');
    TutorialBus.fire(TutorialEvent.serverSelected);
    await tester.pump();
    await tester.pump();
    expect(_ok, findsOneWidget, reason: 'further practice keeps OK available');

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('stage 7 requires tap, row practice, then the bolt period menu', (
    tester,
  ) async {
    final container = _container();
    addTearDown(container.dispose);
    await _pumpTour(tester, container, fromStep: 6);
    expect(_ok, findsNothing);

    // A hold before the bolt is not part of the server lesson.
    TutorialBus.fire(TutorialEvent.pingRowHeld);
    await tester.pump();
    expect(_ok, findsNothing);

    TutorialBus.fire(TutorialEvent.pingAllStarted);
    await tester.pump();
    expect(_ok, findsNothing, reason: 'the bolt must not introduce a first OK');
    expect(find.textContaining('Hold a row'), findsOneWidget);

    TutorialBus.fire(TutorialEvent.pingRowHeld);
    await tester.pump();
    expect(_ok, findsNothing, reason: 'one hold does not unlock OK');
    TutorialBus.fire(TutorialEvent.pingRowHeld);
    await tester.pump();
    expect(_ok, findsOneWidget, reason: 'two holds unlock OK before results');
    expect(find.byKey(tutorialCloseKey), findsNothing);
    await tester.tap(_ok);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_ok, findsNothing);
    expect(find.textContaining('Now hold the lightning button'), findsOneWidget);
    expect(find.text('7 of 8'), findsOneWidget);
    expect(find.byKey(tutorialCloseKey), findsNothing);
    TutorialBus.fire(TutorialEvent.pingAllStarted);
    await tester.pump();
    expect(find.textContaining('Now hold the lightning button'), findsOneWidget);
    // An unrelated close cannot finish the stage before its menu was opened.
    TutorialBus.fire(TutorialEvent.pingPeriodClosed);
    await tester.pump();
    expect(find.text('7 of 8'), findsOneWidget);
    TutorialBus.fire(TutorialEvent.pingPeriodOpened);
    await tester.pump();
    expect(find.byKey(tutorialSpotlightKey), findsNothing);
    expect(find.byKey(tutorialCloseKey), findsNothing);
    TutorialBus.fire(TutorialEvent.pingPeriodClosed);
    await tester.pump();
    expect(find.text('8 of 8'), findsOneWidget);
    expect(find.byKey(tutorialCloseKey), findsOneWidget);


    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('stage 3 tap/hold counts three real state changes, holds included', (
    tester,
  ) async {
    final container = _container();
    addTearDown(container.dispose);
    // Index 1 is the tap/hold page (number 3) in the desktop walk order.
    await _pumpTour(tester, container, fromStep: 1);
    expect(find.text('2 of 8'), findsOneWidget);

    // A hold and a tap are two state changes: the page stays put.
    TutorialBus.fire(TutorialEvent.chipHeld);
    await tester.pump();
    TutorialBus.fire(TutorialEvent.chipActivated);
    await tester.pump();
    expect(find.text('2 of 8'), findsOneWidget);

    // The third real state change moves the page on.
    TutorialBus.fire(TutorialEvent.chipHeld);
    await tester.pump();
    expect(find.text('3 of 8'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('holding an already-DIRECT tile never fires a tap/hold state change', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = _container();
    addTearDown(container.dispose);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: PortalFilterStrip()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final alpha = find.text('Alpha');
    expect(alpha, findsOneWidget);

    // The first hold takes the tile out of the portal: a real state change fires chipHeld.
    TutorialBus.last.value = null;
    await tester.longPress(alpha, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(TutorialBus.last.value, TutorialEvent.chipHeld);
    expect(container.read(portalBypassProvider).containsKey('Alpha'), isTrue);

    // Holding the same, already-DIRECT tile again changes nothing and must not fire.
    TutorialBus.last.value = null;
    await tester.longPress(alpha, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(TutorialBus.last.value, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('tapping an already-on tile never fires a tap/hold state change', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = _container();
    addTearDown(container.dispose);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: PortalFilterStrip()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final alpha = find.text('Alpha');
    expect(alpha, findsOneWidget);
    // Alpha already routes to its own server: repeated taps change nothing and must not count.
    for (var i = 0; i < 3; i++) {
      TutorialBus.last.value = null;
      await tester.tapAt(tester.getCenter(alpha));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        TutorialBus.last.value,
        isNull,
        reason: 'tap $i on an on tile is a no-op',
      );
    }

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('tapping a default-DIRECT tile with no fallback never fires', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal(url: 'https://example.invalid/no-fallback');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        groupsProvider.overrideWithValue([
          const Group(
            type: GroupType.Selector,
            name: 'Lone',
            hidden: false,
            now: 'DIRECT',
            all: [Proxy(name: 'DIRECT', type: 'Direct')],
          ),
        ]),
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: PortalFilterStrip()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final lone = find.text('Lone');
    expect(lone, findsOneWidget);
    TutorialBus.last.value = null;
    await tester.tapAt(tester.getCenter(lone));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      TutorialBus.last.value,
      isNull,
      reason: 'no fallback server means no route change',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the Portals filter header body tap counts as an expand/collapse', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = _container();
    addTearDown(container.dispose);
    const group = Group(
      name: 'Selector',
      type: GroupType.Selector,
      hidden: false,
      now: 'Proxy 1',
      all: [Proxy(name: 'Proxy 1', type: 'ss')],
    );
    final changed = <String>[];
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Scaffold(
            body: ListHeader(
              key: const ValueKey('header-under-test'),
              group: group,
              onChange: (name) => changed.add(name),
              isExpand: false,
              unfolded: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    TutorialBus.last.value = null;
    await tester.tap(find.text('Selector', findRichText: true));
    await tester.pump();

    expect(changed, ['Selector'], reason: 'the header body tap toggles the fold');
    expect(TutorialBus.last.value, TutorialEvent.filterExpanded);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('desktop fromStep past the filtered list clamps to the last page', (
    tester,
  ) async {
    final container = _container();
    addTearDown(container.dispose);
    // The quick-settings step is Android-only, so a desktop has eight pages (indices 0-7).
    // fromStep: 8 must clamp to the last page instead of indexing past the filtered list.
    await _pumpTour(tester, container, fromStep: 8);
    expect(tester.takeException(), isNull);
    expect(find.text('8 of 8'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('stage 3 first tap selects an off tile, the next tap activates it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final profile = Profile.normal(url: 'https://example.invalid/select-then-on');
    tutorialTilePicked.value = (name: 'Beta', on: true);
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        groupsProvider.overrideWithValue([
          _group('Alpha', 'Server A'),
          // A filter the panel routes to DIRECT is off. It still has a real member to
          // come back to, so the second tap is a real activation.
          const Group(
            type: GroupType.Selector,
            name: 'Beta',
            hidden: false,
            now: 'DIRECT',
            all: [
              Proxy(name: 'DIRECT', type: 'Direct'),
              Proxy(name: 'Server B', type: 'ss'),
            ],
          ),
        ]),
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Stack(
            children: [
              const Scaffold(body: PortalFilterStrip()),
              PortalTutorial(fromStep: 1, onDone: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    // Let the strip's own arrival finish, so the tiles sit under the finger.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2 of 8'), findsOneWidget);
    expect(
      tutorialTilePicked.value,
      isNull,
      reason: 'entering the lesson must clear a previous tile selection',
    );
    final stepBefore = container.read(appSettingProvider).tutorialStep;

    // The first tap only selects the tile: the filter is still off and nothing enabled it.
    await tester.tap(find.text('Beta'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalGroupProvider), 'Beta');
    expect(
      container.read(appSettingProvider).portalGroupRules,
      'Beta',
      reason: 'the selection is stored with the dashboard pick',
    );
    expect(
      container.read(appSettingProvider).tutorialStep,
      stepBefore,
      reason: 'a selection is not a state change and is not written as progress',
    );
    expect(
      container.read(portalPendingProvider).containsKey('Beta'),
      isFalse,
      reason: 'selection must not enable the filter',
    );
    expect(
      TutorialBus.last.value,
      isNull,
      reason: 'selection must not report an activation',
    );
    expect(
      container.read(portalBypassProvider).containsKey('Beta'),
      isFalse,
      reason: 'selection must not rewrite the route',
    );
    expect(
      find.text('The filter is off. Tap the tile to switch it back on.'),
      findsOneWidget,
      reason: 'the card now asks for the gesture the off tile needs',
    );
    expect(
      find.text('2 of 8'),
      findsOneWidget,
      reason: 'a selection is not a state change and must not advance the page',
    );

    // The second tap is the activation the hint asked for.
    await tester.tap(find.text('Beta'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalPendingProvider)['Beta'], 'Server B');
    expect(
      find.text('The filter is on. Hold it to switch it off.'),
      findsOneWidget,
      reason: 'an activated tile now shows the hold gesture',
    );
    expect(find.text('2 of 8'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('stage 3 first tap selects an on tile, the hold disables it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tutorialTilePicked.value = (name: 'Alpha', on: false);
    final container = _container();
    addTearDown(container.dispose);
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    // Open on the second tile, so tapping Alpha is a real selection move.
    container.read(portalGroupProvider.notifier).pick('Beta');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Stack(
            children: [
              const Scaffold(body: PortalFilterStrip()),
              PortalTutorial(fromStep: 1, onDone: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    // Let the strip's own arrival finish, so the tiles sit under the finger.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('2 of 8'), findsOneWidget);
    expect(tutorialTilePicked.value, isNull);
    final stepBefore = container.read(appSettingProvider).tutorialStep;

    // The first tap only selects the tile: Alpha keeps its server, nothing is disabled.
    await tester.tap(find.text('Alpha'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalGroupProvider), 'Alpha');
    expect(
      container.read(appSettingProvider).portalGroupRules,
      'Alpha',
      reason: 'the selection is stored with the dashboard pick',
    );
    expect(
      container.read(appSettingProvider).tutorialStep,
      stepBefore,
      reason: 'a selection is not a state change and is not written as progress',
    );
    expect(
      container.read(portalBypassProvider).containsKey('Alpha'),
      isFalse,
      reason: 'selection must not disable the filter',
    );
    expect(
      container.read(portalPendingProvider).containsKey('Alpha'),
      isFalse,
      reason: 'selection must not rewrite the route',
    );
    expect(
      find.text('The filter is on. Hold it to switch it off.'),
      findsOneWidget,
      reason: 'an on tile is taught the hold gesture',
    );
    expect(
      find.text('2 of 8'),
      findsOneWidget,
      reason: 'a selection is not a state change and must not advance the page',
    );

    // The hold is the disable the hint asked for.
    await tester.longPress(find.text('Alpha'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalBypassProvider).containsKey('Alpha'), isTrue);
    expect(
      find.text('The filter is off. Tap the tile to switch it back on.'),
      findsOneWidget,
      reason: 'a disabled tile now shows the tap gesture',
    );
    expect(find.text('2 of 8'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
