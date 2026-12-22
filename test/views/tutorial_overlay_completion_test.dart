import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/app_glyphs.dart';
import 'package:fl_clash/ui/icons/glyph.dart';
import 'package:fl_clash/views/access.dart';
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
  Future<List<Package>> getPackages() async => const [];

  @override
  Future<bool> isInstalledAppsPermissionGranted() async => true;

  @override
  Future<bool> requestInstalledAppsPermission() async => true;
}

NavigationItem _navItem(PageLabel label, Glyph glyph) => NavigationItem(
  glyph: glyph,
  label: label,
  builder: (_) => const SizedBox.shrink(),
);

class _CompletionHome extends ConsumerWidget {
  const _CompletionHome();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(currentPageLabelProvider);
    return Scaffold(
      body: Stack(
        children: [
          const Center(child: Text('Desktop dashboard remains mounted')),
          if (page == PageLabel.access)
            const Positioned.fill(child: AccessView()),
        ],
      ),
    );
  }
}

void main() {
  testWidgets('desktop root overlay completes the last ping lesson without a Navigator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    TutorialBus.last.value = null;
    tutorialAccessLessonActive.value = false;
    final container = ProviderContainer(overrides: [
      systemActionProvider.overrideWith(_TestSystemAction.new),
      portalAvailabilityProvider.overrideWith((ref) => (
        engine: (available: true, strikes: const FeedStrikes(), reason: ''),
        xray: (available: true, strikes: const FeedStrikes(), reason: ''),
      )),
      navigationStateProvider.overrideWithValue(
        NavigationState(
          pageLabel: PageLabel.dashboard,
          navigationItems: [
            _navItem(PageLabel.dashboard, AppGlyphs.dashboard),
            _navItem(PageLabel.access, AppGlyphs.appsList),
          ],
          viewMode: ViewMode.desktop,
          locale: null,
          currentIndex: 0,
        ),
      ),
    ]);
    globalState.container = container;
    // The desktop app keeps settings alive after the tutorial overlay is removed.
    final settingsSubscription = container.listen(appSettingProvider, (_, _) {});
    container.read(appSettingProvider.notifier).update((state) => state.copyWith(
      tutorialSeen: false,
      tutorialStep: 6,
      tutorialVersion: 0,
    ));
    var completed = 0;
    late final OverlayEntry tutorial;
    tutorial = OverlayEntry(builder: (context) => PortalTutorial(
      fromStep: 6,
      onDone: () {
        completed++;
        tutorial.remove();
      },
    ));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          AppUiLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.delegate.supportedLocales,
        home: const _CompletionHome(),
        builder: (context, child) => wrapAppScopes(context, Overlay(
          initialEntries: [OverlayEntry(builder: (_) => child!), tutorial],
        )),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PortalTutorial), findsOneWidget);
    expect(Navigator.maybeOf(tester.element(find.byType(PortalTutorial))), isNull);
    final ok = find.widgetWithText(FilledButton, 'OK');
    expect(ok, findsNothing);
    TutorialBus.fire(TutorialEvent.pingAllStarted);
    await tester.pump();
    expect(ok, findsNothing);
    TutorialBus.fire(TutorialEvent.pingRowHeld);
    await tester.pump();
    expect(ok, findsNothing);
    TutorialBus.fire(TutorialEvent.pingRowHeld);
    await tester.pump();
    expect(ok, findsOneWidget);
    await tester.tap(ok);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Now hold the lightning button'), findsOneWidget);
    TutorialBus.fire(TutorialEvent.pingPeriodOpened);
    await tester.pump();
    TutorialBus.fire(TutorialEvent.pingPeriodClosed);
    await tester.pump();
    // The exceptions page follows the ping lesson; its action enters the real
    // Access screen first, and closing that screen finishes the tour.
    expect(find.widgetWithText(TextButton, 'Later'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pump();
    expect(find.byType(AccessView), findsOneWidget);
    expect(completed, 0);
    expect(find.text('Tile in the shade'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'OK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(completed, 1);
    expect(find.byType(PortalTutorial), findsNothing);
    expect(find.text('Desktop dashboard remains mounted'), findsOneWidget);
    final settings = container.read(appSettingProvider);
    expect(settings.tutorialSeen, isTrue);
    expect(settings.tutorialStep, 0);
    expect(settings.tutorialVersion, tutorialVersion);
    await tester.pumpWidget(const SizedBox.shrink());
    settingsSubscription.close();
    container.dispose();
    TutorialBus.last.value = null;
    await tester.pump(const Duration(milliseconds: 1));
  });
}
