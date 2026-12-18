// Renders the tour at three text scales and writes one PNG per desktop step.
//
// The old test advanced with `find.text('Далее')` and broke silently when that
// button was absent — and it is ALWAYS absent: the current card has no Next
// button (`tutorialNext` is defined but unused in lib/). It also called
// `showPortalTutorial`, which returns `SizedBox.shrink()` in a test host (no
// runnable engine ⇒ `_steps` is empty) and leaves the global `tourIsShowing`
// flag set after unmount, so the later scales captured the bare fixture with no
// tutorial at all.
//
// This test drives each step deterministically with `PortalTutorial(fromStep:)`
// over a labelled mock page (a test fixture, not the device UI), asserts the
// overlay and the card are really rendered and that the card names THIS step
// and no other, then captures the golden. The walk order is read from the
// owner-approved `tutorialSteps` manifest, never a hardcoded count.
//
//   flutter test test/tour_shots_test.dart --update-goldens
//
// The scale is forced through MediaQuery, the same channel the system uses when
// the owner raises the font size.

import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart'
    show portalAvailabilityProvider;
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A deterministic, explicitly-labelled test fixture that carries the same
/// `tutorialKeys` the real working screen carries, so the tour's focus frame is
/// measured here rather than guessed from a phone screenshot.
class _ShotPage extends StatelessWidget {
  const _ShotPage();

  static const _servers = [
    ('DE', 'Германия', 96),
    ('PL', 'Польша', 112),
    ('EE', 'Эстония', 134),
    ('FI', 'Финляндия', 158),
    ('NL', 'Нидерланды', 171),
    ('US', 'США', 208),
    ('JP', 'Япония', 226),
    ('SG', 'Сингапур', 241),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'portal-connect',
                key: tutorialKeys[TutorialTarget.modeLabel],
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Wrap(
                key: tutorialKeys[TutorialTarget.modeSwitch],
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: const [
                  Switch(value: true, onChanged: null),
                  Text('Portal network'),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                key: tutorialKeys[TutorialTarget.filters],
                height: 36,
                child: ListView(
                  key: tutorialKeys[TutorialTarget.chipStrip],
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final name in const [
                      'Auto',
                      'Auto Europe',
                      'Auto USA',
                      'Auto Asia',
                    ])
                      Padding(
                        key: name == 'Auto'
                            ? tutorialKeys[TutorialTarget.chip]
                            : null,
                        padding: const EdgeInsets.only(right: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF23262B),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Text(name),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  key: tutorialKeys[TutorialTarget.autoPingColumn],
                  children: [
                    for (final s in _servers)
                      ListTile(
                        dense: true,
                        title: Text('${s.$1} ${s.$2}'),
                        subtitle: const Text('VLESS'),
                        trailing: Text('${s.$3} ms'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    key: tutorialKeys[TutorialTarget.start],
                    onPressed: () {},
                    child: const Text('Open portal'),
                  ),
                  IconButton(
                    key: tutorialKeys[TutorialTarget.autoPing],
                    onPressed: () {},
                    icon: const Icon(Icons.bolt),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The tour with a runnable engine, so every non-Android step is teachable.
/// Without this override `_steps` is empty (no network subscription in a test
/// host) and `PortalTutorial.build` returns `SizedBox.shrink()`.
ProviderContainer _newContainer() => ProviderContainer(
  overrides: [
    portalAvailabilityProvider.overrideWith(
      (ref) => (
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
      ),
    ),
  ],
);

Future<void> _pumpStep(
  WidgetTester tester,
  double scale,
  int stepIndex,
  ProviderContainer container,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.delegate.supportedLocales,
        locale: const Locale('ru'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Stack(
          children: [
            const _ShotPage(),
            PortalTutorial(
              key: ValueKey(stepIndex),
              fromStep: stepIndex,
              onDone: () {},
            ),
          ],
        ),
      ),
    ),
  );
  // A fixed advance, not pumpAndSettle: the tour's follow timer re-measures the
  // frame every 16 ms and would keep pumpAndSettle from ever settling.
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // The test host's default font is Ahem, which draws every Cyrillic glyph
    // as an identical block — goldens would be unreadable. Load the app's own
    // bundled font (assets/fonts/JetBrainsMono-Regular.ttf, a Cyrillic-capable
    // monospace) under the default 'Roboto' family so the text is legible.
    final loader = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf'));
    await loader.load();
  });

  // The tour as this desktop host walks it: every step that is not Android-only.
  // Read from the owner-approved `tutorialSteps` manifest, not a hardcoded count.
  final steps = tutorialSteps.where((step) => !step.androidOnly).toList();

  test('tour manifest: 8 desktop steps, in owner-approved order', () {
    expect(
      steps.map((s) => s.number).toList(),
      const [1, 3, 4, 2, 5, 6, 7, 10],
    );
  });

  for (final scale in [1.0, 2.0, 3.0]) {
    final tag = scale.toStringAsFixed(0);
    testWidgets('tour pages at text scale $scale', (tester) async {
      tester.view.physicalSize = const Size(824, 1830);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      for (var index = 0; index < steps.length; index++) {
        final page = index + 1;
        final step = steps[index];
        final container = _newContainer();
        await _pumpStep(tester, scale, index, container);

        // The overlay and its card are really there, not an empty SizedBox.
        expect(
          find.byType(PortalTutorial),
          findsOneWidget,
          reason: 'page $page: the tutorial overlay must be mounted',
        );
        expect(
          find.byKey(tutorialCardKey),
          findsOneWidget,
          reason: 'page $page: the tutorial card must be rendered',
        );

        // The card names this step and this step only, so a capture that merely
        // repeats the previous page cannot pass silently.
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PortalTutorial)),
        );
        expect(
          find.text(step.title(l10n)),
          findsOneWidget,
          reason: 'page $page: the card must show the title of step ${step.number}',
        );
        expect(
          find.text('$page из ${steps.length}'),
          findsOneWidget,
          reason: 'page $page: the step counter must read $page of ${steps.length}',
        );
        for (final other in steps) {
          if (identical(other, step)) continue;
          expect(
            find.text(other.title(l10n)),
            findsNothing,
            reason: 'page $page: the card must not show the title of step ${other.number}',
          );
        }

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/tour_${tag}x_$page.png'),
        );

        // Clean reset between pages: unmount (disposes the follow timer and the
        // drift stream), dispose the container, flush zero-duration timers.
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump();
      }
    });
  }
}
