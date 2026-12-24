import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/hero.dart' show tourScrollLocked;
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show PortalModeSwitch, portalAvailabilityProvider;
import 'package:fl_clash/views/dashboard/widgets/simple_mode_intro.dart'
    show simpleModeIntroCloseKey, simpleModeIntroKey;
import 'package:fl_clash/views/tools.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

/// Answers a mode switch the way the real setup action does, but without a core:
/// the mode is the only thing these tests need to see move.
class _RecordingSetupAction extends SetupAction {
  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    ref.read(runTimeProvider.notifier).value = running ? 1 : null;
    return Future.value(true);
  }
}

void main() {
  testWidgets('desktop Settings opens the tutorial on the dashboard manually', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final profile = Profile.normal(url: 'https://example.invalid/desktop-tour');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        // A desktop with a runnable Mihomo subscription: the tour has pages to teach.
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
    container.read(currentPageLabelProvider.notifier).toPage(PageLabel.tools);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          includeNavigatorKey: false,
          locale: Locale('en'),
          child: Scaffold(
            body: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    key: GlobalObjectKey(PageLabel.dashboard),
                    child: Text('Dashboard tour target'),
                  ),
                ),
                Expanded(child: ToolsView()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tourIsShowing, isFalse, reason: 'desktop must not auto-launch');
    final entry = find.text('Tutorial');
    expect(entry, findsOneWidget);
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(tourIsShowing, isTrue);
    expect(find.byType(PortalTutorial), findsOneWidget);
    // The network is already on: the replay starts on the first network lesson
    // and never forces the simple portal back to teach the switch.
    expect(find.text('Tap to enable a filter'), findsOneWidget);
    expect(find.text('Portal network'), findsNothing);
    expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    expect(tourSimulatesSimple.value, isFalse);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    expect(tourIsShowing, isFalse);
  });

  testWidgets(
    'desktop manual replay of a completed tour starts on the first network lesson',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tourIsShowing = false;
      tourSimulatesSimple.value = false;
      TutorialBus.last.value = null;

      final profile = Profile.normal(
        url: 'https://example.invalid/desktop-replay',
      );
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles([profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
          portalAvailabilityProvider.overrideWith(
            (ref) => (
              engine: (available: true, strikes: const FeedStrikes(), reason: ''),
              xray: (available: true, strikes: const FeedStrikes(), reason: ''),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final settingsSub = container.listen(appSettingProvider, (_, _) {});
      addTearDown(settingsSub.close);
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.read(appSettingProvider.notifier).update(
        (state) => state.copyWith(
          tutorialSeen: true,
          tutorialVersion: tutorialVersion - 1,
          tutorialStep: 3,
        ),
      );
      globalState.container = container;
      container.read(currentPageLabelProvider.notifier).toPage(PageLabel.tools);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          includeNavigatorKey: false,
          locale: Locale('en'),
          child: Scaffold(
            body: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    key: GlobalObjectKey(PageLabel.dashboard),
                    child: Text('Dashboard tour target'),
                  ),
                ),
                Expanded(child: ToolsView()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tourIsShowing, isFalse, reason: 'desktop must not auto-launch');
    final entry = find.text('Tutorial');
    expect(entry, findsOneWidget);
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(tourIsShowing, isTrue);
    expect(find.byType(PortalTutorial), findsOneWidget);
    // The replay belongs to the enabled mode: the network walk starts on its
    // first network lesson, not on the switch page that teaches entering it.
    expect(find.text('Tap to enable a filter'), findsOneWidget);
    expect(find.text('2 of 8'), findsOneWidget);
    expect(find.text('Portal network'), findsNothing);
    expect(find.text('Adding exceptions'), findsNothing);
    expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    expect(tourSimulatesSimple.value, isFalse);

    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    expect(tourIsShowing, isFalse);
    tourSimulatesSimple.value = false;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('desktop Settings in the simple mode replays the simple intro', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    tourScrollLocked.value = false;

    final profile = Profile.normal(
      url: 'https://example.invalid/desktop-simple-replay',
    );
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        setupActionProvider.overrideWith(_RecordingSetupAction.new),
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
        .update((state) => state.copyWith(mode: Mode.global));
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: profile.id,
      simpleProfileId: profile.id,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    container.read(appSettingProvider.notifier).update(
      (state) => state.copyWith(
        portalPingRulesEnabled: false,
        portalPingXrayEnabled: false,
        portalSimpleIntroSeen: true,
      ),
    );
    container.read(currentPageLabelProvider.notifier).toPage(PageLabel.tools);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          includeNavigatorKey: false,
          locale: Locale('en'),
          child: Scaffold(
            body: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    key: GlobalObjectKey(PageLabel.dashboard),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: PortalModeSwitch(),
                    ),
                  ),
                ),
                Expanded(child: ToolsView()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The intro is marked seen: nothing may open on its own before the tap.
    expect(find.byKey(simpleModeIntroKey), findsNothing);
    final entry = find.text('Tutorial');
    expect(entry, findsOneWidget);
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    // The simple mode owns its intro: the walk is not opened over it.
    expect(tourIsShowing, isFalse);
    expect(find.byType(PortalTutorial), findsNothing);
    expect(find.byKey(simpleModeIntroKey), findsOneWidget);
    expect(container.read(patchClashConfigProvider).mode, Mode.global);

    await tester.tap(find.byKey(simpleModeIntroCloseKey));
    await tester.pumpAndSettle();
    expect(find.byKey(simpleModeIntroKey), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('a tour with no runnable engine renders nothing instead of crashing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // No portalAvailabilityProvider override: the engine is unavailable, so the tour has no
    // page to teach and must not index past the empty step list (the RangeError).
    final profile = Profile.normal(url: 'https://example.invalid/empty-tour');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(
          locale: const Locale('en'),
          child: Stack(
            children: [
              const Scaffold(body: SizedBox.expand()),
              PortalTutorial(fromStep: 0, onDone: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.byType(PortalTutorial), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
