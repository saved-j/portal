import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/dashboard/portal_gateway.dart';
import 'package:fl_clash/views/dashboard/portal_visual_focus.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('step 7 frames only the visible rows below the pinned header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 700);
    tester.view.devicePixelRatio = 1;
    TutorialBus.last.value = null;
    final scroll = ScrollController();
    var portalScreenOpened = 0;
    final container = ProviderContainer(
      overrides: [
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          ),
        ),
      ],
    );
    globalState.container = container;
    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 100,
                  width: 400,
                  height: 640,
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: Column(
                      key: tutorialKeys[TutorialTarget.autoPingColumn],
                      children: [
                        for (var i = 0; i < 30; i++)
                          SizedBox(height: 60, child: Text('Server $i')),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 190,
                  child: ColoredBox(
                    key: tutorialKeys[TutorialTarget.chipStrip],
                    color: Colors.blue,
                    child: Center(
                      child: TextButton(
                        onPressed: () => portalScreenOpened++,
                        child: const Text('Portals screen'),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 20,
                  right: 20,
                  child: SizedBox(
                    key: tutorialKeys[TutorialTarget.autoPing],
                    width: 48,
                    height: 48,
                  ),
                ),
                const PortalTutorial(fromStep: 6, onDone: _noop),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      TutorialBus.fire(TutorialEvent.pingAllStarted);
      await tester.pump(const Duration(milliseconds: 100));
      Rect hole() {
        final paint = tester.widget<CustomPaint>(
          find.byKey(tutorialSpotlightKey),
        );
        return (paint.painter as dynamic).hole as Rect;
      }

      expect(hole().top, greaterThanOrEqualTo(184));
      expect(hole().bottom, lessThanOrEqualTo(646));
      final before = hole();
      scroll.jumpTo(310);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        hole(),
        before,
        reason: 'rows under the header must not drag the frame',
      );
      await tester.tapAt(const Offset(400, 95));
      await tester.pump();
      expect(
        portalScreenOpened,
        0,
        reason:
            'the pinned Portals action must stay masked during ping practice',
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      scroll.dispose();
      container.dispose();
      TutorialBus.last.value = null;
      tester.view.reset();
    }
  });
  testWidgets('a portal connected during step 7 lights and keeps animating', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    TutorialBus.last.value = null;
    final container = ProviderContainer(
      overrides: [
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          ),
        ),
      ],
    );
    globalState.container = container;
    late StateSetter update;
    var running = false;
    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            child: PortalVisualFocusScope(
              child: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return Column(
                    children: [
                      PortalGatewayCore(
                        isStart: running,
                        suspended: false,
                        runTime: running ? 1 : null,
                      ),
                      Builder(
                        builder: (context) => TextButton(
                          key: const Key('launch-step-7'),
                          onPressed: () =>
                              showPortalTutorial(context, fromStep: 6),
                          child: const Text('Tour'),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const Key('launch-step-7')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tourIsShowing, isTrue);
      update(() => running = true);
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.byType(ImageFiltered),
        findsNothing,
        reason: 'the tutorial must not blur a newly connected gateway',
      );
      double turn() {
        final paints = tester.widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(PortalGatewayCore),
            matching: find.byType(CustomPaint),
          ),
        );
        for (final paint in paints) {
          final painter = paint.painter;
          if (painter != null &&
              painter.runtimeType.toString() == '_GatewayPainter') {
            return (painter as dynamic).turn as double;
          }
        }
        throw StateError('gateway painter missing');
      }

      final before = turn();
      await tester.pump(const Duration(milliseconds: 400));
      expect(turn(), greaterThan(before));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      TutorialBus.last.value = null;
      tester.view.reset();
    }
  });

  testWidgets(
    'step 7 hold-bolt never softlocks when target disappears off screen',
    (tester) async {
      tester.view.physicalSize = const Size(800, 700);
      tester.view.devicePixelRatio = 1;
      TutorialBus.last.value = null;
      final container = ProviderContainer(
        overrides: [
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
      double? boltTop;
      var offstage = false;
      late StateSetter rebuild;
      var doneCount = 0;
      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: TestApp(
              locale: const Locale('en'),
              child: StatefulBuilder(
                builder: (context, setState) {
                  rebuild = setState;
                  return Stack(
                    children: [
                      if (boltTop != null)
                        Positioned(
                          top: boltTop,
                          right: 20,
                          child: Offstage(
                            offstage: offstage,
                            child: SizedBox.square(
                              key: tutorialKeys[TutorialTarget.autoPing],
                              dimension: 48,
                            ),
                          ),
                        ),
                      PortalTutorial(
                        fromStep: 6,
                        onDone: () => doneCount++,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        void expectEscape() {
          expect(find.byKey(tutorialSpotlightKey), findsNothing);
          expect(find.byKey(tutorialCloseKey).hitTestable(), findsOneWidget);
        }

        // The bolt can be unavailable even on first entering this lesson.
        expectEscape();
        rebuild(() => boltTop = 20);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(tutorialSpotlightKey), findsOneWidget);
        // User taps the bolt, then holds two rows -> _stepStarted becomes true.
        TutorialBus.fire(TutorialEvent.pingAllStarted);
        await tester.pump(const Duration(milliseconds: 100));
        TutorialBus.fire(TutorialEvent.pingRowHeld);
        await tester.pump();
        TutorialBus.fire(TutorialEvent.pingRowHeld);
        await tester.pump();
        // Tap OK to enter _holdingBolt stage.
        await tester.tap(find.text('OK'));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byKey(tutorialSpotlightKey), findsOneWidget);
        rebuild(() => offstage = true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expectEscape();
        // Both a mounted bolt with finite off-screen coordinates and a removed
        // one must leave the exit usable after practice has started.
        rebuild(() {
          offstage = false;
          boltTop = -100;
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expectEscape();
        rebuild(() => boltTop = null);
        await tester.pump(const Duration(milliseconds: 100));
        expectEscape();
        await tester.tap(find.byKey(tutorialCloseKey));
        await tester.pump();
        expect(doneCount, 1);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        TutorialBus.last.value = null;
        tester.view.reset();
      }
    },
  );
}

void _noop() {}
