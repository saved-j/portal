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

Finder get _ok => find.widgetWithText(FilledButton, 'OK');

int _indexOf(List<TutorialStep> steps, int number) =>
    steps.indexWhere((step) => step.number == number);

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

  test('Android ends on the tile page; desktop ends on exceptions; first run starts fresh and resumes', () {
    const desktopNumbers = [1, 3, 4, 2, 5, 6, 7, 10];
    const androidNumbers = [1, 3, 4, 2, 5, 6, 7, 10, 8];
    expect(
      tutorialStepsFor(isAndroid: false, engineAvailable: true)
          .map((s) => s.number)
          .toList(),
      desktopNumbers,
    );
    expect(
      tutorialStepsFor(isAndroid: true, engineAvailable: true)
          .map((s) => s.number)
          .toList(),
      androidNumbers,
    );
    for (final isAndroid in [false, true]) {
      final visible = tutorialStepsFor(
        isAndroid: isAndroid,
        engineAvailable: true,
      );
      expect(visible.last.number, isAndroid ? 8 : tutorialExceptionsStep);
      expect(
        visible.where((s) => s.number == tutorialExceptionsStep),
        hasLength(1),
      );
      expect(
        visible.where((s) => s.number == 8).length,
        isAndroid ? 1 : 0,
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
      expect(
        tutorialStartStep(
          seen: false,
          version: tutorialVersion,
          step: 3,
          visibleSteps: visible.length,
        ),
        3,
        reason: 'an unfinished first-run tour resumes at its stored step',
      );
      expect(
        tutorialStartStep(
          seen: true,
          version: tutorialVersion - 1,
          step: 3,
          visibleSteps: visible.length,
        ),
        0,
        reason: 'a completed tour has no automatic upgrade-only page',
      );
    }
    // Even without a runnable engine, the Android tile page remains last.
    expect(
      tutorialStepsFor(isAndroid: true, engineAvailable: false)
          .map((s) => s.number)
          .toList(),
      [tutorialExceptionsStep, 8],
    );
    expect(
      tutorialStepsFor(isAndroid: false, engineAvailable: false)
          .map((s) => s.number)
          .toList(),
      [tutorialExceptionsStep],
    );
  });

  testWidgets('Android final tile page finishes with OK without adding the tile', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    final container = _container();
    addTearDown(container.dispose);
    final settingsSub = container.listen(appSettingProvider, (_, _) {});
    addTearDown(settingsSub.close);
    final visible = tutorialStepsFor(
      isAndroid: true,
      engineAvailable: true,
    );
    expect(visible.last.number, 8);
    var done = 0;
    await _pumpTour(
      tester,
      container,
      fromStep: visible.length - 1,
      onDone: () => done++,
    );

    expect(find.text('Tile in the shade'), findsOneWidget);
    expect(find.text('9 of 9'), findsOneWidget);
    expect(_ok, findsOneWidget);
    expect(done, 0);

    await tester.tap(_ok);
    await tester.pump();

    final settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isTrue);
    expect(settings.tutorialVersion, tutorialVersion);
    expect(settings.tutorialStep, 0);
    expect(done, 1);

    await _teardownTour(tester, container);
  });

  testWidgets('Android Later on exceptions advances to the final tile page, then OK finishes', (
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
    final exceptionsIndex = _indexOf(visible, tutorialExceptionsStep);
    expect(exceptionsIndex, visible.length - 2);
    var done = 0;
    await _pumpTour(
      tester,
      container,
      fromStep: exceptionsIndex,
      onDone: () => done++,
    );

    expect(find.text('Adding exceptions'), findsOneWidget);
    expect(find.text('8 of 9'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Later'));
    await tester.pump();

    expect(done, 0, reason: 'Android still has the final tile page ahead');
    expect(find.text('Tile in the shade'), findsOneWidget);
    expect(find.text('9 of 9'), findsOneWidget);
    expect(_ok, findsOneWidget);
    expect(container.read(vpnSettingProvider).accessControlProps, initial);
    var settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isFalse);
    expect(settings.tutorialStep, visible.length - 1);

    await tester.tap(_ok);
    await tester.pump();

    settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isTrue);
    expect(settings.tutorialVersion, tutorialVersion);
    expect(settings.tutorialStep, 0);
    expect(done, 1);

    await _teardownTour(tester, container);
  });

  testWidgets('Android Add on exceptions merges the preset and advances to the final tile page', (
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
    final exceptionsIndex = _indexOf(visible, tutorialExceptionsStep);
    var done = 0;
    await _pumpTour(
      tester,
      container,
      fromStep: exceptionsIndex,
      onDone: () => done++,
    );

    // The regions are ticked by the owner; Russia is the one this test wants.
    await tester.ensureVisible(find.text('Russia'));
    await tester.pump();
    await tester.tap(find.text('Russia'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pump();

    expect(done, 0, reason: 'Android still has the final tile page ahead');
    final props = container.read(vpnSettingProvider).accessControlProps;
    expect(props.enable, isTrue);
    expect(props.mode, AccessControlMode.rejectSelected);
    expect(props.acceptList, isEmpty);
    expect(props.rejectList, contains('Existing'));
    for (final name in russiaPresetNames(AccessPlatform.android)) {
      expect(props.rejectList, contains(name));
    }
    expect(props.rejectList, [...props.rejectList]..sort());
    expect(find.text('Tile in the shade'), findsOneWidget);
    expect(find.text('9 of 9'), findsOneWidget);
    expect(_ok, findsOneWidget);
    var settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isFalse);
    expect(settings.tutorialStep, visible.length - 1);

    await tester.tap(_ok);
    await tester.pump();

    settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isTrue);
    expect(settings.tutorialVersion, tutorialVersion);
    expect(settings.tutorialStep, 0);
    expect(done, 1);

    await _teardownTour(tester, container);
  });

  testWidgets('Android opening Access from exceptions advances to the final tile page, then OK finishes', (
    tester,
  ) async {
    system.setAndroidForTesting(true);
    final container = _container();
    addTearDown(container.dispose);
    final settingsSub = container.listen(appSettingProvider, (_, _) {});
    addTearDown(settingsSub.close);
    final visible = tutorialStepsFor(
      isAndroid: true,
      engineAvailable: true,
    );
    final exceptionsIndex = _indexOf(visible, tutorialExceptionsStep);
    var done = 0;
    await _pumpTour(
      tester,
      container,
      fromStep: exceptionsIndex,
      onDone: () => done++,
    );

    expect(find.text('Adding exceptions'), findsOneWidget);
    container.read(currentPageLabelProvider.notifier).toPage(PageLabel.access);
    await tester.pump();

    expect(done, 0, reason: 'open Access must advance, not finish, on Android');
    expect(find.text('Tile in the shade'), findsOneWidget);
    expect(find.text('9 of 9'), findsOneWidget);
    expect(container.read(appSettingProvider).tutorialSeen, isFalse);

    await tester.tap(_ok);
    await tester.pump();

    final settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isTrue);
    expect(settings.tutorialVersion, tutorialVersion);
    expect(settings.tutorialStep, 0);
    expect(done, 1);

    await _teardownTour(tester, container);
  });

  testWidgets('desktop exceptions page finishes the tour on Later and on Add', (
    tester,
  ) async {
    system.setAndroidForTesting(false);
    for (final accept in [false, true]) {
      final container = _container();
      addTearDown(container.dispose);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final visible = tutorialStepsFor(
        isAndroid: false,
        engineAvailable: true,
      );
      expect(visible.last.number, tutorialExceptionsStep);
      var done = 0;
      await _pumpTour(
        tester,
        container,
        fromStep: visible.length - 1,
        onDone: () => done++,
      );
      expect(find.text('Adding exceptions'), findsOneWidget);
      expect(find.text('8 of 8'), findsOneWidget);

      if (accept) {
        await tester.ensureVisible(find.text('Russia'));
        await tester.pump();
        await tester.tap(find.text('Russia'));
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      } else {
        await tester.tap(find.widgetWithText(TextButton, 'Later'));
      }
      await tester.pump();

      expect(done, 1);
      final settings = container.read(appSettingProvider);
      expect(settings.tutorialSeen, isTrue);
      expect(settings.tutorialVersion, tutorialVersion);
      expect(settings.tutorialStep, 0);
      if (accept) {
        expect(
          container.read(vpnSettingProvider).accessControlProps.enable,
          isTrue,
        );
      }
      await _teardownTour(tester, container);
    }
  });
}
