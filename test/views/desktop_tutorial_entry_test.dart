import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/tools.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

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
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    expect(tourIsShowing, isFalse);
  });

  testWidgets('desktop manual replay of a completed old tour starts on page one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tourIsShowing = false;
    tourSimulatesSimple.value = false;
    TutorialBus.last.value = null;

    final profile = Profile.normal(url: 'https://example.invalid/desktop-replay');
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
    expect(find.text('Portal network'), findsOneWidget);
    expect(find.text('1 of 8'), findsOneWidget);
    expect(find.text('Adding exceptions'), findsNothing);

    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    expect(tourIsShowing, isFalse);
    tourSimulatesSimple.value = false;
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
