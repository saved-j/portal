import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/hero.dart' show tourScrollLocked;
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

ProviderContainer _container() {
  return ProviderContainer(
    overrides: [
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
  required VoidCallback onDone,
  bool upgradeOnly = false,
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
            PortalTutorial(
              fromStep: fromStep,
              upgradeOnly: upgradeOnly,
              onDone: onDone,
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _teardownTour(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  container.dispose();
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  setUp(() {
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    TutorialBus.last.value = null;
  });

  tearDown(() {
    system.setAndroidForTesting(null);
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tourResetTiles.value = 0;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    TutorialBus.last.value = null;
  });

  test('upgraded owner starts only on the exceptions page; new owner starts at page one', () {
    for (final isAndroid in [false, true]) {
      final visible = tutorialStepsFor(
        isAndroid: isAndroid,
        engineAvailable: true,
      );
      // The exceptions page is last, so starting on the last index plays it alone.
      expect(visible.last.number, tutorialExceptionsStep);
      expect(visible.where((s) => s.number == tutorialExceptionsStep), hasLength(1));

      expect(
        tutorialStartStep(
          seen: true,
          version: tutorialVersion - 1,
          step: 3,
          visibleSteps: visible.length,
        ),
        visible.length - 1,
      );
      expect(
        tutorialStartStep(
          seen: false,
          version: 1,
          step: 0,
          visibleSteps: visible.length,
        ),
        0,
      );
    }
    expect(
      tutorialStepsFor(isAndroid: false, engineAvailable: true)
          .map((s) => s.number)
          .toList(),
      [1, 3, 4, 2, 5, 6, 7, 10],
    );
    expect(
      tutorialStepsFor(isAndroid: true, engineAvailable: true)
          .map((s) => s.number)
          .toList(),
      [1, 3, 4, 2, 5, 6, 7, 8, 10],
    );
  });

  testWidgets('an old-version owner sees only the new exceptions page', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    final container = _container();
    addTearDown(container.dispose);
    container.read(appSettingProvider.notifier).update(
      (state) => state.copyWith(
        tutorialSeen: true,
        tutorialVersion: tutorialVersion - 1,
        tutorialStep: 3,
      ),
    );
    final visible = tutorialStepsFor(
      isAndroid: true,
      engineAvailable: true,
    );
    final start = tutorialStartStep(
      seen: true,
      version: tutorialVersion - 1,
      step: 3,
      visibleSteps: visible.length,
    );
    var done = 0;
    await _pumpTour(
      tester,
      container,
      fromStep: start,
      onDone: () => done++,
    );

    expect(find.text('Adding exceptions'), findsOneWidget);
    expect(find.text('Portal network'), findsNothing);
    expect(
      find.text('${start + 1} of ${visible.length}'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextButton, 'Later'), findsOneWidget);

    await _teardownTour(tester, container);
    expect(done, 0);
  });

  testWidgets(
    'an upgraded owner stays on the exceptions page whatever index the caller passed',
    (tester) async {
      system.setAndroidForTesting(true);
      final container = _container();
      addTearDown(container.dispose);
      // The hero can compute its index while the engine list is still short (1);
      // the overlay must resolve the upgraded owner onto the last page itself.
      await _pumpTour(
        tester,
        container,
        fromStep: 1,
        upgradeOnly: true,
        onDone: () {},
      );

      expect(find.text('Adding exceptions'), findsOneWidget);
      expect(find.text('Portal network'), findsNothing);
      expect(find.text('9 of 9'), findsOneWidget);

      await _teardownTour(tester, container);
    },
  );

  testWidgets('a new owner walks the full tour that includes the exceptions page', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    final container = _container();
    addTearDown(container.dispose);
    final visible = tutorialStepsFor(
      isAndroid: true,
      engineAvailable: true,
    );
    expect(visible.last.number, tutorialExceptionsStep);
    final start = tutorialStartStep(
      seen: false,
      version: 1,
      step: 0,
      visibleSteps: visible.length,
    );
    expect(start, 0);
    await _pumpTour(tester, container, fromStep: start, onDone: () {});

    expect(find.text('Portal network'), findsOneWidget);
    expect(find.text('1 of ${visible.length}'), findsOneWidget);
    expect(find.text('Adding exceptions'), findsNothing);

    await _teardownTour(tester, container);
  });

  testWidgets('accepting merges the Russian preset and enables access control', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    final container = _container();
    addTearDown(container.dispose);
    final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
    addTearDown(vpnSub.close);
    final settingsSub = container.listen(appSettingProvider, (_, _) {});
    addTearDown(settingsSub.close);
    const initial = AccessControlProps(
      enable: false,
      rejectList: ['Existing'],
    );
    container.read(vpnSettingProvider.notifier).update(
      (state) => state.copyWith(accessControlProps: initial),
    );
    final visible = tutorialStepsFor(
      isAndroid: true,
      engineAvailable: true,
    );
    var done = 0;
    await _pumpTour(
      tester,
      container,
      fromStep: visible.length - 1,
      onDone: () => done++,
    );

    // The regions are ticked by the owner; Russia is the one this test wants.
    await tester.ensureVisible(find.text('Russia'));
    await tester.pump();
    await tester.tap(find.text('Russia'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pump();

    final props = container.read(vpnSettingProvider).accessControlProps;
    expect(props.enable, isTrue);
    expect(props.mode, AccessControlMode.rejectSelected);
    expect(props.acceptList, isEmpty);
    expect(props.rejectList, contains('Existing'));
    for (final name in russiaPresetNames(AccessPlatform.android)) {
      expect(props.rejectList, contains(name));
    }
    expect(props.rejectList, [...props.rejectList]..sort());
    final settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isTrue);
    expect(settings.tutorialVersion, tutorialVersion);
    expect(settings.tutorialStep, 0);
    expect(done, 1);

    await _teardownTour(tester, container);
  });

  testWidgets('declining the exceptions page changes nothing', (tester) async {
    system.setAndroidForTesting(true);
    final container = _container();
    addTearDown(container.dispose);
    final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
    addTearDown(vpnSub.close);
    final settingsSub = container.listen(appSettingProvider, (_, _) {});
    addTearDown(settingsSub.close);
    const initial = AccessControlProps(
      enable: false,
      rejectList: ['Existing'],
    );
    container.read(vpnSettingProvider.notifier).update(
      (state) => state.copyWith(accessControlProps: initial),
    );
    final visible = tutorialStepsFor(
      isAndroid: true,
      engineAvailable: true,
    );
    var done = 0;
    await _pumpTour(
      tester,
      container,
      fromStep: visible.length - 1,
      onDone: () => done++,
    );

    await tester.tap(find.widgetWithText(TextButton, 'Later'));
    await tester.pump();

    expect(container.read(vpnSettingProvider).accessControlProps, initial);
    final settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isTrue);
    expect(settings.tutorialVersion, tutorialVersion);
    expect(settings.tutorialStep, 0);
    expect(done, 1);

    await _teardownTour(tester, container);
  });
}
