import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart' show portalAvailabilityProvider;
import 'package:fl_clash/views/tutorial/quick_settings_guide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

void main() {
  for (final scale in [1.0, 3.0]) {
    testWidgets('final tile guide keeps immediate completion available at scale $scale',
        (tester) async {
      final originalAndroid = system.isAndroid;
      system.setAndroidForTesting(true);
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      final container = ProviderContainer(overrides: [
        portalAvailabilityProvider.overrideWith((ref) => (
              engine: (available: true, strikes: const FeedStrikes(), reason: ''),
              xray: (available: true, strikes: const FeedStrikes(), reason: ''),
            )),
      ]);
      globalState.container = container;
      // Keep the settings provider alive as the application shell does.
      container.listen(appSettingProvider, (_, _) {});
      var done = 0;
      try {
        final steps = tutorialStepsFor(isAndroid: true, engineAvailable: true);
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: TestApp(
            locale: const Locale('en'),
            homeBuilder: (child) => MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 740),
                padding: const EdgeInsets.only(top: 24, bottom: 24),
                textScaler: TextScaler.linear(scale),
              ),
              child: child,
            ),
            child: Stack(children: [
              const Scaffold(body: SizedBox.expand()),
              PortalTutorial(fromStep: steps.length - 1, onDone: () => done++),
            ]),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(QuickSettingsGuide), findsOneWidget);
        final ok = find.widgetWithText(FilledButton, 'OK');
        expect(ok.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (scale == 1) {
          final art = tester.getRect(find.byKey(QuickSettingsGuide.illustrationKey));
          final card = tester.getRect(find.byKey(tutorialCardKey));
          expect(art.top, greaterThanOrEqualTo(card.top));
          expect(art.bottom, lessThanOrEqualTo(tester.getRect(ok).top));
        }
        // Completion must not wait for a full animation or actual tile addition.
        await tester.tap(ok);
        await tester.pump();
        expect(done, 1);
        expect(container.read(appSettingProvider).tutorialSeen, isTrue);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        system.setAndroidForTesting(originalAndroid);
        tester.view.reset();
      }
    });
  }
}
