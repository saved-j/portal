import 'package:fl_clash/common/system.dart' show system;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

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

void main() {
  testWidgets('desktop tiles take the touch gestures: tap on, hold off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final profile = Profile.normal(url: 'https://example.invalid/tiles');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        groupsProvider.overrideWithValue([
          _group('Alpha', 'Server A'),
          _group('Beta', 'Server B'),
        ]),
        portalAvailabilityProvider.overrideWith((ref) => (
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
        )),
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

    final alpha = find.text('Alpha');
    expect(alpha, findsOneWidget);
    final beta = find.text('Beta');
    // Both filters start inside the portal: the panel routes them to their own server.
    expect(container.read(portalBypassProvider), isEmpty);

    // A first tap on an unselected tile only selects it: the highlight moves and the
    // group is stored, but the route stays put. The first tile is the default-active
    // one, so Beta is the unselected tile here.
    TutorialBus.last.value = null;
    await tester.tapAt(tester.getCenter(beta));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalGroupProvider), 'Beta');
    expect(container.read(portalPendingProvider)['Beta'], isNull);
    expect(container.read(portalBypassProvider), isEmpty);
    expect(TutorialBus.last.value, isNull);

    // Tapping the now-selected, already-on tile is a no-op: it stays enabled and the
    // tour must not hear a state change that did not happen.
    await tester.tapAt(tester.getCenter(beta));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalBypassProvider), isEmpty);
    expect(container.read(currentProfileProvider)?.selectedMap['Beta'], isNull);
    expect(TutorialBus.last.value, isNull);

    // Selecting Alpha again (it is unselected now) moves the highlight back without
    // touching the route.
    await tester.tapAt(tester.getCenter(alpha));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalGroupProvider), 'Alpha');
    expect(container.read(portalBypassProvider), isEmpty);

    // Holding the selected tile is what turns it off, as on touch.
    await tester.longPress(alpha);
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalBypassProvider)['Alpha'], 'Server A');
    expect(container.read(currentProfileProvider)?.selectedMap['Alpha'], 'DIRECT');
    expect(TutorialBus.last.value, TutorialEvent.chipHeld);

    // And a tap on the now-off selected tile turns it back on: a real transition, so the
    // tour hears chipActivated.
    TutorialBus.last.value = null;
    await tester.tapAt(tester.getCenter(alpha));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalBypassProvider).containsKey('Alpha'), isFalse);
    expect(container.read(currentProfileProvider)?.selectedMap['Alpha'], 'Server A');
    expect(TutorialBus.last.value, TutorialEvent.chipActivated);

    // A double tap cycles the tile appearance and leaves the bypass alone, including a
    // filter that is currently off.
    await tester.longPress(beta);
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalBypassProvider)['Beta'], 'Server B');

    final appearanceBeforeDoubleTap = container.read(portalDisplayProvider);
    await tester.tapAt(tester.getCenter(beta));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(tester.getCenter(beta));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalDisplayProvider), isNot(appearanceBeforeDoubleTap));
    expect(container.read(portalBypassProvider)['Beta'], 'Server B');

    // After the double tap Beta is still off and unselected: the tap that follows only
    // selects it, and the tap after that enables it. The first filter stays on.
    await tester.tapAt(tester.getCenter(beta));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalGroupProvider), 'Beta');
    expect(container.read(portalBypassProvider).containsKey('Beta'), isTrue);
    await tester.tapAt(tester.getCenter(beta));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalBypassProvider).containsKey('Beta'), isFalse);
    expect(container.read(portalBypassProvider).containsKey('Alpha'), isFalse);

    // TV keeps its own control: Select toggles the tile, a hold is not needed.
    system.setTVForTesting(true);
    addTearDown(() => system.setTVForTesting(false));
    await tester.pump();
    Focus.of(tester.element(alpha)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(container.read(portalBypassProvider)['Alpha'], 'Server A');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(container.read(portalBypassProvider).containsKey('Alpha'), isFalse);

    // The separate TV controls are untouched: Select still opens the filter list.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isFalse);
    final editor = find.byKey(tutorialKeys[TutorialTarget.filters]!);
    Focus.of(tester.element(editor)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 350));
    expect(navigator.canPop(), isTrue, reason: 'TV select must open filters');
    navigator.pop();
    await tester.pump(const Duration(milliseconds: 350));

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('first tap on an unselected off tile selects it without routing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final profile = Profile.normal(url: 'https://example.invalid/select-first');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        groupsProvider.overrideWithValue([
          _group('Alpha', 'Server A'),
          // A filter the panel routes to DIRECT is off; it still has a real member
          // to come back to, so a later tap is a real activation.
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
        portalAvailabilityProvider.overrideWith((ref) => (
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
        )),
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

    final beta = find.text('Beta');
    expect(beta, findsOneWidget);

    // The first tap on an unselected tile only selects it: the route must not move.
    TutorialBus.last.value = null;
    await tester.tapAt(tester.getCenter(beta));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalGroupProvider), 'Beta');
    expect(
      container.read(portalPendingProvider)['Beta'],
      isNull,
      reason: 'a first tap must not enable the filter',
    );
    expect(
      container.read(currentProfileProvider)?.selectedMap['Beta'],
      isNull,
      reason: 'a first tap must not rewrite the route',
    );
    expect(TutorialBus.last.value, isNull);

    // The next tap on the already-selected tile is the activation.
    await tester.tapAt(tester.getCenter(beta));
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(portalPendingProvider)['Beta'], 'Server B');
    expect(
      container.read(currentProfileProvider)?.selectedMap['Beta'],
      'Server B',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
