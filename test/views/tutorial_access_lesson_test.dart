// Behavioural tests for the exceptions lesson: the real Access control opens the
// real apps list, the tour steps aside without dimming or advancing, guidance
// lives on that screen, and the final Android tile page appears only afterwards.
//
//   flutter test test/views/tutorial_access_lesson_test.dart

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
    show portalAvailabilityProvider;
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_paths.dart';
import '../helpers/scratch_temp.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

const _ip = '203.0.113.9';

class _RecordingSetupAction extends SetupAction {
  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) {
    ref.read(runTimeProvider.notifier).value = running ? 1 : null;
    return Future.value(true);
  }
}

class _Ips extends OutboundIpProbe {
  @override
  void refresh(Iterable<String> targets) {}

  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState({
    routedOutbound: ProbeEntry(
      phase: ProbePhase.fresh,
      value: IpInfo(ip: _ip, countryCode: 'GB'),
    ),
  });
}

class _TestSystemAction extends SystemAction {
  int loads = 0;

  @override
  Future<List<Package>> getPackages() async {
    loads++;
    return ref.read(packagesProvider);
  }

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
  const Package(
    packageName: 'ru.sberbankmobile',
    label: 'Sber',
    system: false,
    internet: true,
    lastUpdateTime: 0,
  ),
  const Package(
    packageName: 'com.tencent.mm',
    label: 'WeChat',
    system: false,
    internet: true,
    lastUpdateTime: 0,
  ),
];

Profile _profile() => const Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://sub.example.com/tour-access',
  label: 'P1',
  autoUpdateDuration: Duration.zero,
);

/// The real dashboard's hero header + the real Access page, switched through the
/// same root destination provider the app uses on a phone.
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

NavigationItem _navItem(PageLabel label, Glyph glyph) => NavigationItem(
  glyph: glyph,
  label: label,
  builder: (_) => const SizedBox.shrink(),
);

ProviderContainer _container(_TestSystemAction systemAction) {
  final container = ProviderContainer(
    overrides: [
      initProvider.overrideWithBuild((_, _) => true),
      panelLogoPathProvider.overrideWith((_, _) async => null),
      profilesProvider.overrideWith(() => TestProfiles([_profile()])),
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
      systemActionProvider.overrideWith(() => systemAction),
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
  container.listen(currentProfileIdProvider, (_, _) {});
  container.read(currentProfileIdProvider.notifier).value = 1;
  container.listen(groupsProvider, (_, _) {});
  container.read(groupsProvider.notifier).value = indexGroupMembers([]);
  container.read(packagesProvider.notifier).value = _packages;
  container.read(appSettingProvider.notifier).update(
    (s) => s.copyWith(
      portalPingRulesEnabled: false,
      portalPingXrayEnabled: false,
      tutorialSeen: false,
      tutorialVersion: tutorialVersion,
      tutorialStep: _exceptionsIndex(),
    ),
  );
  return container;
}

int _exceptionsIndex() {
  final visible = tutorialStepsFor(isAndroid: true, engineAvailable: true);
  return visible.indexWhere((step) => step.number == tutorialExceptionsStep);
}

Future<void> _pumpLesson(
  WidgetTester tester,
  ProviderContainer container, {
  bool android = true,
  int? fromStep,
  VoidCallback? onDone,
}) async {
  system.setAndroidForTesting(android);
  tester.view.physicalSize = const Size(450, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Keep the dashboard's own first-launch hook from pushing a second tour while
  // this test mounts the overlay directly and walks it from the exceptions page.
  tourIsShowing = true;
  tourScrollLocked.value = true;
  final visible = tutorialStepsFor(isAndroid: android, engineAvailable: true);
  final exceptionsIndex = visible.indexWhere(
    (step) => step.number == tutorialExceptionsStep,
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: const Locale('en'),
        child: Stack(
          children: [
            const _LessonShell(),
            PortalTutorial(
              fromStep: fromStep ?? exceptionsIndex,
              onDone: onDone ?? () {},
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _cleanupLesson(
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
  system.setAndroidForTesting(null);
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _openAccessFromHero(WidgetTester tester) async {
  await tester.tap(find.byKey(tutorialKeys[TutorialTarget.accessControl]!));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Finder _saveButton(AppLocalizations l) => find.byTooltip(l.save);

void main() {
  late ProviderContainer container;
  late _TestSystemAction systemAction;

  setUpAll(() async {
    final home = scratchTempDir('tutorial-access-lesson');
    addTearDown(() => trashDir(home));
    await useAppPaths(home);
  });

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
  });

  tearDown(() {
    system.setAndroidForTesting(null);
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;
    tutorialScreenOpened.value = 0;
    tutorialScreenClosed.value = 0;
    tutorialScreenCloser = null;
    tutorialAccessLessonActive.value = false;
    tourResetTiles.value = 0;
    TutorialBus.last.value = null;
  });

  testWidgets(
    'real Access opens the apps list without dimming or advancing, with tappable controls and guidance',
    (tester) async {
      systemAction = _TestSystemAction();
      container = _container(systemAction);
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      const initial = AccessControlProps(
        enable: true,
        rejectList: ['Existing'],
      );
      container.read(vpnSettingProvider.notifier).update(
        (state) => state.copyWith(accessControlProps: initial),
      );
      final settingsStep = container.read(appSettingProvider).tutorialStep;
      final l = await AppLocalizations.load(const Locale('en'));

      await _pumpLesson(tester, container);

      expect(find.text('Adding exceptions'), findsOneWidget);
      expect(find.text('8 of 9'), findsOneWidget);

      await _openAccessFromHero(tester);

      expect(container.read(currentPageLabelProvider), PageLabel.access);
      expect(find.byType(AccessView), findsOneWidget);
      // The root tutorial did not advance to the final tile page or draw its mask.
      expect(find.text('Tile in the shade'), findsNothing);
      expect(find.byKey(tutorialCardKey), findsNothing);
      expect(find.text('8 of 9'), findsNothing);
      expect(container.read(appSettingProvider).tutorialStep, settingsStep);
      expect(container.read(appSettingProvider).tutorialSeen, isFalse);
      // Non-dimming guidance lives on the real apps screen.
      final guidance = find.textContaining(l.intelligentSelected);
      expect(guidance, findsOneWidget);
      expect(find.textContaining('ONLY for the selected apps'), findsOneWidget);
      expect(find.text(l.presetRegionChina), findsOneWidget);
      expect(find.text(l.presetRegionRussia), findsOneWidget);
      // Manual settings stay untouched; country presets are not auto-checked.
      expect(
        container.read(accessControlStateProvider).rejectList,
        ['Existing'],
      );
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        ['Existing'],
      );
      expect(find.byIcon(Icons.check_box_outline_blank), findsNWidgets(2));

      // Guidance offers the region presets through the Access draft only.
      await tester.tap(find.text(l.presetRegionRussia));
      await tester.pump();
      await tester.tap(find.text(l.presetRegionChina));
      await tester.pump();
      final draft = container.read(accessControlStateProvider);
      expect(draft.rejectList, containsAll(russiaPresetNames(AccessPlatform.android)));
      expect(draft.rejectList, containsAll(chinaPresetNames(AccessPlatform.android)));
      expect(draft.acceptList, isEmpty);
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        ['Existing'],
        reason: 'guidance changes the draft and is not persisted until Save',
      );

      // A real app checkbox is tappable under the guidance.
      await tester.tap(find.text('Browser'));
      await tester.pump();
      expect(
        container.read(accessControlStateProvider).rejectList,
        contains('com.example.browser'),
      );

      // Bottom Allow/Deny selector is tappable under the guidance.
      await tester.tap(find.textContaining(l.accessControlAllow).last);
      await tester.pump();
      expect(
        container.read(accessControlStateProvider).mode,
        AccessControlMode.acceptSelected,
      );
      await tester.tap(find.textContaining(l.accessControlDeny).last);
      await tester.pump();
      expect(
        container.read(accessControlStateProvider).mode,
        AccessControlMode.rejectSelected,
      );
      expect(find.textContaining(l.intelligentSelected), findsOneWidget);

      await _cleanupLesson(tester, container);
    },
  );

  testWidgets(
    'closing the access lesson via Back/Save returns to the dashboard and only then shows the final tile page',
    (tester) async {
      systemAction = _TestSystemAction();
      container = _container(systemAction);
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      const initial = AccessControlProps(enable: true);
      container.read(vpnSettingProvider.notifier).update(
        (state) => state.copyWith(accessControlProps: initial),
      );
      final visible = tutorialStepsFor(isAndroid: true, engineAvailable: true);
      var done = 0;
      final l = await AppLocalizations.load(const Locale('en'));

      await _pumpLesson(tester, container, onDone: () => done++);
      await _openAccessFromHero(tester);

      // Selecting an app and saving through the real Access action.
      await tester.tap(find.text('Browser'));
      await tester.pump();
      await tester.tap(_saveButton(l));
      await tester.pump();
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        ['com.example.browser'],
      );
      // Still on Access: Save does not advance the lesson.
      expect(find.byType(AccessView), findsOneWidget);
      expect(find.text('Tile in the shade'), findsNothing);
      expect(done, 0);

      // Back after saving closes the page and advances exactly one step.
      await _back(tester);
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(find.byType(AccessView), findsNothing);
      expect(find.text('Tile in the shade'), findsOneWidget);
      expect(find.text('9 of 9'), findsOneWidget);
      expect(done, 0);
      expect(container.read(appSettingProvider).tutorialStep, visible.length - 1);
      expect(find.textContaining(l.intelligentSelected), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, 'OK'));
      await tester.pump();
      final settings = container.read(appSettingProvider);
      expect(done, 1);
      expect(settings.tutorialSeen, isTrue);
      expect(settings.tutorialVersion, tutorialVersion);
      expect(settings.tutorialStep, 0);

      await _cleanupLesson(tester, container);
    },
  );

  testWidgets(
    'cancelling the save prompt keeps the access lesson active and non-dimming; discarding leaves presets unapplied',
    (tester) async {
      systemAction = _TestSystemAction();
      container = _container(systemAction);
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      const initial = AccessControlProps(enable: true, rejectList: ['Existing']);
      container.read(vpnSettingProvider.notifier).update(
        (state) => state.copyWith(accessControlProps: initial),
      );
      final visible = tutorialStepsFor(isAndroid: true, engineAvailable: true);
      final exceptionsIndex = visible.indexWhere(
        (step) => step.number == tutorialExceptionsStep,
      );
      final l = await AppLocalizations.load(const Locale('en'));

      await _pumpLesson(tester, container);
      await _openAccessFromHero(tester);

      await tester.tap(find.text(l.presetRegionRussia));
      await tester.pump();
      expect(
        container.read(accessControlStateProvider).rejectList,
        containsAll(russiaPresetNames(AccessPlatform.android)),
      );

      // Back with unsaved changes shows the save dialog; dismissing it (null)
      // keeps the owner on the access lesson with its guidance still up.
      await _back(tester);
      expect(find.text(l.saveChanges), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(container.read(currentPageLabelProvider), PageLabel.access);
      expect(find.byType(AccessView), findsOneWidget);
      expect(find.textContaining(l.intelligentSelected), findsOneWidget);
      expect(find.text('Tile in the shade'), findsNothing);
      expect(container.read(appSettingProvider).tutorialStep, exceptionsIndex);
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        ['Existing'],
      );
      // Underlying controls remain usable after the cancelled dialog.
      await tester.tap(find.text('Chat'));
      await tester.pump();
      expect(
        container.read(accessControlStateProvider).rejectList,
        contains('com.example.chat'),
      );

      // Leaving without saving must not apply the preset to saved settings,
      // and then the Android tile lesson appears.
      await _back(tester);
      expect(find.text(l.saveChanges), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, l.cancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(find.text('Tile in the shade'), findsOneWidget);
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        ['Existing'],
      );

      await _cleanupLesson(tester, container);
    },
  );

  testWidgets(
    'Later skips and Add enters the apps list without persisting presets',
    (tester) async {
      systemAction = _TestSystemAction();
      final l = await AppLocalizations.load(const Locale('en'));
      for (final button in ['Later', 'Add']) {
        container = _container(systemAction);
        addTearDown(container.dispose);
        final settingsSub = container.listen(appSettingProvider, (_, _) {});
        addTearDown(settingsSub.close);
        final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
        addTearDown(vpnSub.close);
        const initial = AccessControlProps(enable: false, rejectList: ['Existing']);
        container.read(vpnSettingProvider.notifier).update(
          (state) => state.copyWith(accessControlProps: initial),
        );
        await _pumpLesson(tester, container);
        final trigger = button == 'Later'
            ? find.widgetWithText(TextButton, 'Later')
            : find.widgetWithText(FilledButton, 'Add');
        expect(trigger, findsOneWidget);
        await tester.tap(trigger);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        if (button == 'Later') {
          expect(find.byType(AccessView), findsNothing);
          expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
          expect(container.read(vpnSettingProvider).accessControlProps, initial);
          expect(find.text('9 of 9'), findsOneWidget);
          expect(tutorialAccessLessonActive.value, isFalse);
          await _cleanupLesson(tester, container);
          continue;
        }
        expect(find.byType(AccessView), findsOneWidget);
        expect(container.read(currentPageLabelProvider), PageLabel.access);
        expect(find.text('Tile in the shade'), findsNothing);
        expect(find.textContaining(l.intelligentSelected), findsOneWidget);
        expect(
          container.read(vpnSettingProvider).accessControlProps.rejectList,
          ['Existing'],
        );
        expect(
          container.read(vpnSettingProvider).accessControlProps.enable,
          isFalse,
        );

        // Closing the list advances to the final tile page exactly once.
        await _back(tester);
        expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
        expect(find.text('Tile in the shade'), findsOneWidget);
        expect(find.text('9 of 9'), findsOneWidget);
        await _cleanupLesson(tester, container);
      }
    },
  );

  testWidgets(
    'desktop exceptions lesson finishes only after the real Access page closes',
    (tester) async {
      systemAction = _TestSystemAction();
      container = _container(systemAction);
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      final vpnSub = container.listen(vpnSettingProvider, (_, _) {});
      addTearDown(vpnSub.close);
      container.read(vpnSettingProvider.notifier).update(
        (state) => state.copyWith(
          accessControlProps: const AccessControlProps(enable: true),
        ),
      );
      final visible = tutorialStepsFor(isAndroid: false, engineAvailable: true);
      final exceptionsIndex = visible.indexWhere(
        (step) => step.number == tutorialExceptionsStep,
      );
      var done = 0;
      final l = await AppLocalizations.load(const Locale('en'));
      // Draft a manual exception, then finish through the guidance OK button.
      await _pumpLesson(
        tester,
        container,
        android: false,
        fromStep: exceptionsIndex,
        onDone: () => done++,
      );
      expect(find.text('8 of 8'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(AccessView), findsOneWidget);
      expect(find.textContaining(l.intelligentSelected), findsOneWidget);
      expect(done, 0);
      expect(
        container.read(vpnSettingProvider).accessControlProps.rejectList,
        isEmpty,
        reason: 'Add must not merge a preset on its own',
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
      await _cleanupLesson(tester, container);
    },
  );
}
