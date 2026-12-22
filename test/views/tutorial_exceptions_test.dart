import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/ui/icons/glyph.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/dashboard/hero.dart' show tourScrollLocked;
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

class _TestSystemAction extends SystemAction {
  @override
  Future<List<Package>> getPackages() async => ref.read(packagesProvider);

  @override
  Future<bool> isInstalledAppsPermissionGranted() async => true;

  @override
  Future<bool> requestInstalledAppsPermission() async => true;
}

final _packages = [
  const Package(
    packageName: 'com.example.browser',
    label: 'Browser',
    system: false,
    internet: true,
    lastUpdateTime: 0,
  ),
  const Package(
    packageName: 'com.example.chat',
    label: 'Chat',
    system: false,
    internet: true,
    lastUpdateTime: 0,
  ),
];

NavigationItem _navItem(PageLabel label, Glyph glyph) => NavigationItem(
  glyph: glyph,
  label: label,
  builder: (_) => const SizedBox.shrink(),
);

/// Shows the real Access page after the root destination switch, with the
/// dashboard fixture kept mounted underneath as the real shell does.
class _AccessShell extends ConsumerWidget {
  const _AccessShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(currentPageLabelProvider);
    return Stack(
      children: [
        Offstage(
          offstage: page != PageLabel.dashboard,
          child: const Scaffold(body: SizedBox.expand()),
        ),
        if (page == PageLabel.access)
          const Scaffold(body: SafeArea(child: AccessView())),
      ],
    );
  }
}

ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [
      systemActionProvider.overrideWith(_TestSystemAction.new),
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
  container.read(packagesProvider.notifier).value = _packages;
  return container;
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
            const _AccessShell(),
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
    tutorialAccessLessonActive.value = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    TutorialBus.last.value = null;
  });

  tearDown(() {
    system.setAndroidForTesting(null);
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tutorialAccessLessonActive.value = false;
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
        visible
            .firstWhere((s) => s.number == tutorialExceptionsStep)
            .opensScreen,
        isTrue,
        reason: 'the exceptions lesson is taught on the real Access screen',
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

  testWidgets(
    'Android Later skips Access and Add opens its real lesson',
    (tester) async {
      system.setAndroidForTesting(true);
      for (final button in ['Later', 'Add']) {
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

        expect(find.text('Adding exceptions'), findsOneWidget);
        expect(find.text('8 of 9'), findsOneWidget);
        final trigger = button == 'Later'
            ? find.widgetWithText(TextButton, 'Later')
            : find.widgetWithText(FilledButton, 'Add');
        await tester.tap(trigger);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        if (button == 'Later') {
          expect(find.byType(AccessView), findsNothing);
          expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
          expect(tutorialScreenOpened.value, 0);
          expect(tutorialAccessLessonActive.value, isFalse);
          expect(container.read(vpnSettingProvider).accessControlProps, initial);
          expect(find.text('9 of 9'), findsOneWidget);
          expect(done, 0);
          await tester.tap(_ok);
          await tester.pump();
          expect(done, 1);
          expect(container.read(appSettingProvider).tutorialSeen, isTrue);
          await _teardownTour(tester, container);
          continue;
        }

        expect(find.byType(AccessView), findsOneWidget);
        expect(container.read(currentPageLabelProvider), PageLabel.access);
        expect(find.text('Tile in the shade'), findsNothing);
        expect(find.byKey(tutorialCardKey), findsNothing);
        expect(done, 0, reason: 'opening Access must not advance the tour');
        expect(container.read(appSettingProvider).tutorialSeen, isFalse);
        expect(
          container.read(vpnSettingProvider).accessControlProps,
          initial,
          reason: 'the card action must not merge presets by itself',
        );
        final l = await AppLocalizations.load(const Locale('en'));
        expect(find.textContaining(l.intelligentSelected), findsOneWidget);

        // Closing the real Access page completes the lesson and shows the
        // Android tile page once.
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
        expect(find.text('Tile in the shade'), findsOneWidget);
        expect(find.text('9 of 9'), findsOneWidget);
        expect(_ok, findsOneWidget);
        expect(done, 0);
        expect(container.read(appSettingProvider).tutorialStep, visible.length - 1);

        await tester.tap(_ok);
        await tester.pump();
        final settings = container.read(appSettingProvider);
        expect(settings.tutorialSeen, isTrue);
        expect(settings.tutorialVersion, tutorialVersion);
        expect(settings.tutorialStep, 0);
        expect(done, 1);

        await _teardownTour(tester, container);
      }
    },
  );

  testWidgets(
    'desktop Later finishes immediately and Add waits for Access to close',
    (tester) async {
      system.setAndroidForTesting(false);
      final l = await AppLocalizations.load(const Locale('en'));
      for (final button in ['Later', 'Add']) {
        final container = _container();
        addTearDown(container.dispose);
        final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
        addTearDown(vpnSub.close);
        final settingsSub = container.listen(appSettingProvider, (_, _) {});
        addTearDown(settingsSub.close);
        const initial = AccessControlProps(enable: false, rejectList: ['Existing']);
        container.read(vpnSettingProvider.notifier).update(
          (state) => state.copyWith(accessControlProps: initial),
        );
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

        final trigger = button == 'Later'
            ? find.widgetWithText(TextButton, 'Later')
            : find.widgetWithText(FilledButton, 'Add');
        await tester.tap(trigger);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        if (button == 'Later') {
          expect(find.byType(AccessView), findsNothing);
          expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
          expect(tutorialScreenOpened.value, 0);
          expect(tutorialAccessLessonActive.value, isFalse);
          expect(container.read(vpnSettingProvider).accessControlProps, initial);
          expect(done, 1);
          expect(container.read(appSettingProvider).tutorialSeen, isTrue);
          await _teardownTour(tester, container);
          continue;
        }

        expect(find.byType(AccessView), findsOneWidget);
        expect(done, 0, reason: 'desktop finishes only after Access closes');
        expect(find.textContaining(l.intelligentSelected), findsOneWidget);
        expect(
          container.read(vpnSettingProvider).accessControlProps,
          initial,
        );

        await tester.tap(find.widgetWithText(FilledButton, l.tutorialOk));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
        expect(find.byType(AccessView), findsNothing);
        expect(done, 1);
        final settings = container.read(appSettingProvider);
        expect(settings.tutorialSeen, isTrue);
        expect(settings.tutorialVersion, tutorialVersion);
        expect(settings.tutorialStep, 0);
        expect(
          container.read(vpnSettingProvider).accessControlProps,
          initial,
        );
        await _teardownTour(tester, container);
      }
    },
  );
}
