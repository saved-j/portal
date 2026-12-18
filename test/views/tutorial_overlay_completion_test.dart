import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets('desktop root overlay completes the last ping lesson without a Navigator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    TutorialBus.last.value = null;
    final container = ProviderContainer(overrides: [
      portalAvailabilityProvider.overrideWith((ref) => (
        engine: (available: true, strikes: const FeedStrikes(), reason: ''),
        xray: (available: true, strikes: const FeedStrikes(), reason: ''),
      )),
    ]);
    globalState.container = container;
    // The desktop app keeps settings alive after the tutorial overlay is removed.
    final settingsSubscription = container.listen(appSettingProvider, (_, __) {});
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
        home: const Scaffold(body: Text('Desktop dashboard remains mounted')),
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
    // The exceptions page follows the ping lesson; declining finishes the tour.
    expect(find.widgetWithText(TextButton, 'Later'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Later'));
    await tester.pump();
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
