import 'package:fl_clash/ui/dialog.dart';
import 'package:fl_clash/ui/liquid_glass.dart';
import 'package:fl_clash/views/dashboard/widgets/auto_exclusion_tutorial.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

/// The hint the parent passes, exactly as it is written for the owner.
const hint =
    'Исключите сервера из конкурса за первое место. Например, если в вашей '
    'подписке есть РФ-сервер, его стоит исключить, чтобы он не выбирался '
    'автоматически, даже если у него будет самая низкая задержка.';

/// A page hosting the tutorial over a scrollable list with a subscription
/// info card, as the dashboard will.
class _TutorialHarness extends StatelessWidget {
  const _TutorialHarness({
    required this.anchorKey,
    this.anchorLink,
    required this.saved,
    required this.discarded,
    required this.stateKey,
    this.glass = false,
    this.controller,
    this.topSpacer = 300,
  });

  final GlobalKey? anchorKey;
  final LayerLink? anchorLink;
  final List<String> saved;
  final List<String> discarded;
  final GlobalKey<AutoExclusionTutorialState> stateKey;
  final bool glass;
  final ScrollController? controller;
  final double topSpacer;

  @override
  Widget build(BuildContext context) {
    Widget card() => Container(
      height: 120,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: Border.all(),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Center(child: Text('Subscription info')),
    );
    final anchorCard = anchorLink == null
        ? card()
        : CompositedTransformTarget(link: anchorLink!, child: card());
    final tutorial = AutoExclusionTutorial(
      key: stateKey,
      hint: hint,
      anchorKey: anchorKey,
      anchorLink: anchorLink,
      onSave: () => saved.add('saved'),
      onDiscard: () => discarded.add('discarded'),
    );
    return TestApp(
      locale: const Locale('en'),
      child: Stack(
        children: [
          Positioned.fill(
            child: ListView(
              controller: controller,
              children: [
                SizedBox(height: topSpacer),
                if (anchorKey != null)
                  Container(
                    key: anchorKey,
                    height: 120,
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      border: Border.all(),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Center(child: Text('Subscription info')),
                  )
                else
                  anchorCard,
                for (var i = 0; i < 12; i++)
                  SizedBox(height: 80, child: Text('server row $i')),
              ],
            ),
          ),
          if (glass)
            LiquidGlassScope(enabled: true, child: tutorial)
          else
            tutorial,
        ],
      ),
    );
  }
}

void main() {
  Future<void> pumpHarness(
    WidgetTester tester, {
    GlobalKey? anchorKey,
    LayerLink? anchorLink,
    List<String>? saved,
    List<String>? discarded,
    GlobalKey<AutoExclusionTutorialState>? stateKey,
    bool glass = false,
    ScrollController? controller,
    double topSpacer = 300,
  }) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _TutorialHarness(
        anchorKey: anchorKey,
        anchorLink: anchorLink,
        saved: saved ?? <String>[],
        discarded: discarded ?? <String>[],
        stateKey: stateKey ?? GlobalKey<AutoExclusionTutorialState>(),
        glass: glass,
        controller: controller,
        topSpacer: topSpacer,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('dims the screen and floats the hint above the card', (
    tester,
  ) async {
    final anchorKey = GlobalKey();
    await pumpHarness(tester, anchorKey: anchorKey);

    expect(find.byKey(autoExclusionTutorialDimKey), findsOneWidget);
    expect(find.byKey(autoExclusionTutorialHintKey), findsOneWidget);
    expect(find.text(hint), findsOneWidget);

    final card = tester.getRect(find.byKey(anchorKey));
    final hintRect = tester.getRect(find.byKey(autoExclusionTutorialHintKey));
    // The explanation floats above the card and never covers it.
    expect(hintRect.bottom, moreOrLessEquals(card.top - 12, epsilon: 0.5));
    expect(hintRect.top, lessThan(card.top));
    expect(hintRect.overlaps(card), isFalse);
  });

  testWidgets('pins the OK button to the screen bottom-right', (tester) async {
    final anchorKey = GlobalKey();
    await pumpHarness(tester, anchorKey: anchorKey);

    final ok = tester.getRect(find.byKey(autoExclusionTutorialOkKey));
    expect(ok.right, moreOrLessEquals(400 - 16, epsilon: 0.5));
    expect(ok.bottom, moreOrLessEquals(700 - 16, epsilon: 0.5));
  });

  testWidgets('the hint moves with the card when the list scrolls', (
    tester,
  ) async {
    final anchorKey = GlobalKey();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpHarness(tester, anchorKey: anchorKey, controller: controller);

    final cardBefore = tester.getRect(find.byKey(anchorKey));
    final hintBefore = tester.getRect(find.byKey(autoExclusionTutorialHintKey));

    await tester.drag(find.byType(ListView), const Offset(0, -120));
    await tester.pumpAndSettle();

    final cardAfter = tester.getRect(find.byKey(anchorKey));
    final hintAfter = tester.getRect(find.byKey(autoExclusionTutorialHintKey));
    expect(cardAfter.top, lessThan(cardBefore.top));
    // The hint's bottom edge tracks the card's top by the same amount the
    // list scrolled (its height may change as the room above shrinks).
    expect(
      cardBefore.top - cardAfter.top,
      moreOrLessEquals(hintBefore.bottom - hintAfter.bottom, epsilon: 0.1),
    );
    expect(hintAfter.bottom, lessThanOrEqualTo(cardAfter.top - 12 + 0.5));
    expect(hintAfter.overlaps(cardAfter), isFalse);
  });

  testWidgets('measures the card through a LayerLink and falls back below', (
    tester,
  ) async {
    final link = LayerLink();
    await pumpHarness(tester, anchorLink: link, topSpacer: 0);

    final card = tester.getRect(find.byType(CompositedTransformTarget));
    final hintRect = tester.getRect(find.byKey(autoExclusionTutorialHintKey));
    // No room above a card at the very top: the hint sits below it instead.
    expect(hintRect.top, moreOrLessEquals(card.bottom + 12, epsilon: 0.5));
    expect(hintRect.overlaps(card), isFalse);
  });

  testWidgets('OK saves and exits without any prompt', (tester) async {
    final saved = <String>[];
    final discarded = <String>[];
    final anchorKey = GlobalKey();
    await pumpHarness(
      tester,
      anchorKey: anchorKey,
      saved: saved,
      discarded: discarded,
    );

    await tester.tap(find.byKey(autoExclusionTutorialOkKey));
    await tester.pumpAndSettle();

    expect(saved, ['saved']);
    expect(discarded, isEmpty);
    expect(find.byType(CommonDialog), findsNothing);
  });

  testWidgets('back asks to save and saving keeps the changes', (tester) async {
    final saved = <String>[];
    final discarded = <String>[];
    final anchorKey = GlobalKey();
    final stateKey = GlobalKey<AutoExclusionTutorialState>();
    await pumpHarness(
      tester,
      anchorKey: anchorKey,
      saved: saved,
      discarded: discarded,
      stateKey: stateKey,
    );

    final pending = stateKey.currentState!.confirmExit();
    await tester.pumpAndSettle();
    expect(find.text('Save the changes?'), findsOneWidget);

    await tester.tap(find.byKey(autoExclusionTutorialBackSaveKey));
    await tester.pumpAndSettle();

    expect(await pending, isTrue);
    expect(saved, ['saved']);
    expect(discarded, isEmpty);
  });

  testWidgets('back asks to save and discarding drops the changes', (
    tester,
  ) async {
    final saved = <String>[];
    final discarded = <String>[];
    final anchorKey = GlobalKey();
    final stateKey = GlobalKey<AutoExclusionTutorialState>();
    await pumpHarness(
      tester,
      anchorKey: anchorKey,
      saved: saved,
      discarded: discarded,
      stateKey: stateKey,
    );

    final pending = stateKey.currentState!.confirmExit();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(autoExclusionTutorialBackDiscardKey));
    await tester.pumpAndSettle();

    expect(await pending, isTrue);
    expect(saved, isEmpty);
    expect(discarded, ['discarded']);
  });

  testWidgets('dismissing the back question stays and changes nothing', (
    tester,
  ) async {
    final saved = <String>[];
    final discarded = <String>[];
    final anchorKey = GlobalKey();
    final stateKey = GlobalKey<AutoExclusionTutorialState>();
    await pumpHarness(
      tester,
      anchorKey: anchorKey,
      saved: saved,
      discarded: discarded,
      stateKey: stateKey,
    );

    final pending = stateKey.currentState!.confirmExit();
    await tester.pumpAndSettle();

    // A tap outside the dialog dismisses it without an answer.
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();

    expect(await pending, isFalse);
    expect(saved, isEmpty);
    expect(discarded, isEmpty);
  });

  testWidgets('a system back press asks the same question', (tester) async {
    final saved = <String>[];
    final discarded = <String>[];
    final anchorKey = GlobalKey();
    final stateKey = GlobalKey<AutoExclusionTutorialState>();
    await pumpHarness(
      tester,
      anchorKey: anchorKey,
      saved: saved,
      discarded: discarded,
      stateKey: stateKey,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Save the changes?'), findsOneWidget);

    await tester.tap(find.byKey(autoExclusionTutorialBackDiscardKey));
    await tester.pumpAndSettle();

    expect(discarded, ['discarded']);
    // The overlay stays up; the host removes it once the answer is handled.
    expect(find.byKey(autoExclusionTutorialHintKey), findsOneWidget);
  });

  testWidgets('the OK button is liquid glass only when transparency is on', (
    tester,
  ) async {
    final anchorKey = GlobalKey();
    await pumpHarness(tester, anchorKey: anchorKey);
    expect(
      find.descendant(
        of: find.byKey(autoExclusionTutorialOkKey),
        matching: find.byType(LiquidGlass),
      ),
      findsNothing,
    );

    await pumpHarness(tester, anchorKey: anchorKey, glass: true);
    expect(
      find.descendant(
        of: find.byKey(autoExclusionTutorialOkKey),
        matching: find.byType(LiquidGlass),
      ),
      findsOneWidget,
    );
  });
}
