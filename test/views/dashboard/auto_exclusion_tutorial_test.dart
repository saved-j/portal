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
/// info card and a server list, as the dashboard will.
class _TutorialHarness extends StatelessWidget {
  const _TutorialHarness({
    required this.anchorKey,
    this.anchorLink,
    required this.serverListKey,
    required this.saved,
    required this.discarded,
    required this.stateKey,
    this.glass = false,
    this.controller,
    this.topSpacer = 300,
    this.checkbox,
  });

  final GlobalKey? anchorKey;
  final LayerLink? anchorLink;
  final GlobalKey? serverListKey;
  final List<String> saved;
  final List<String> discarded;
  final GlobalKey<AutoExclusionTutorialState> stateKey;
  final bool glass;
  final ScrollController? controller;
  final double topSpacer;
  final ValueNotifier<bool>? checkbox;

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
    Widget serverRow(int index) {
      final checked = checkbox;
      if (index == 2 && checked != null) {
        return SizedBox(
          height: 80,
          child: Row(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: checked,
                builder: (context, value, _) => Material(
                  type: MaterialType.transparency,
                  child: Checkbox(
                    key: const ValueKey('harness-server-checkbox'),
                    value: value,
                    onChanged: (next) => checked.value = next ?? false,
                  ),
                ),
              ),
              Expanded(child: Text('server row $index')),
            ],
          ),
        );
      }
      return SizedBox(height: 80, child: Text('server row $index'));
    }

    final tutorial = AutoExclusionTutorial(
      key: stateKey,
      hint: hint,
      anchorKey: anchorKey,
      anchorLink: anchorLink,
      serverListKey: serverListKey,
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
                Column(
                  key: serverListKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (var i = 0; i < 12; i++) serverRow(i)],
                ),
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

AutoExclusionDimPainter _dimPainter(WidgetTester tester) =>
    tester.widget<CustomPaint>(find.byKey(autoExclusionTutorialDimKey)).painter!
        as AutoExclusionDimPainter;

void _expectRect(Rect actual, Rect expected, {double epsilon = 0.5}) {
  expect(actual.left, moreOrLessEquals(expected.left, epsilon: epsilon));
  expect(actual.top, moreOrLessEquals(expected.top, epsilon: epsilon));
  expect(actual.right, moreOrLessEquals(expected.right, epsilon: epsilon));
  expect(actual.bottom, moreOrLessEquals(expected.bottom, epsilon: epsilon));
}

void main() {
  Future<void> pumpHarness(
    WidgetTester tester, {
    GlobalKey? anchorKey,
    LayerLink? anchorLink,
    GlobalKey? serverListKey,
    List<String>? saved,
    List<String>? discarded,
    GlobalKey<AutoExclusionTutorialState>? stateKey,
    bool glass = false,
    ScrollController? controller,
    double topSpacer = 300,
    ValueNotifier<bool>? checkbox,
  }) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _TutorialHarness(
        anchorKey: anchorKey,
        anchorLink: anchorLink,
        serverListKey: serverListKey ?? GlobalKey(),
        saved: saved ?? <String>[],
        discarded: discarded ?? <String>[],
        stateKey: stateKey ?? GlobalKey<AutoExclusionTutorialState>(),
        glass: glass,
        controller: controller,
        topSpacer: topSpacer,
        checkbox: checkbox,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'dims the screen and frames the visible server list, not the card',
    (tester) async {
      final anchorKey = GlobalKey();
      final serverListKey = GlobalKey();
      await pumpHarness(
        tester,
        anchorKey: anchorKey,
        serverListKey: serverListKey,
      );

      expect(find.byKey(autoExclusionTutorialDimKey), findsOneWidget);
      expect(find.byKey(autoExclusionTutorialHintKey), findsOneWidget);
      expect(find.text(hint), findsOneWidget);

      final dimRect = tester.getRect(find.byKey(autoExclusionTutorialDimKey));
      _expectRect(dimRect, const Rect.fromLTWH(0, 0, 400, 700));

      final card = tester.getRect(find.byKey(anchorKey));
      final list = tester.getRect(find.byKey(serverListKey));
      const viewport = Rect.fromLTRB(16, 16, 384, 684);
      final expectedHole = list.intersect(viewport).inflate(6);
      final hole = _dimPainter(tester).hole;
      expect(hole, isNotNull);
      _expectRect(hole!, expectedHole);
      // The frame follows the visible list, not the subscription card or the
      // unbounded height of the scroll content.
      expect(hole.contains(card.center), isFalse);
      expect(hole.height, lessThan(list.height));
      expect(hole.bottom, lessThanOrEqualTo(700));
    },
  );

  testWidgets('hint panel overlaps and occludes the subscription card', (
    tester,
  ) async {
    final anchorKey = GlobalKey();
    await pumpHarness(tester, anchorKey: anchorKey);

    final card = tester.getRect(find.byKey(anchorKey));
    final hintRect = tester.getRect(find.byKey(autoExclusionTutorialHintKey));
    expect(hintRect.overlaps(card), isTrue);
    expect(hintRect.contains(card.center), isTrue);
    expect(
      hintRect.intersect(card).height,
      greaterThanOrEqualTo(card.height * 0.5),
    );
  });

  testWidgets('pins the OK button to the screen bottom-right', (tester) async {
    final anchorKey = GlobalKey();
    await pumpHarness(tester, anchorKey: anchorKey);

    final ok = tester.getRect(find.byKey(autoExclusionTutorialOkKey));
    expect(ok.right, moreOrLessEquals(400 - 16, epsilon: 0.5));
    expect(ok.bottom, moreOrLessEquals(700 - 16, epsilon: 0.5));
  });

  testWidgets('hint and spotlight follow the scroll while OK stays fixed', (
    tester,
  ) async {
    final anchorKey = GlobalKey();
    final serverListKey = GlobalKey();
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpHarness(
      tester,
      anchorKey: anchorKey,
      serverListKey: serverListKey,
      controller: controller,
    );

    const viewport = Rect.fromLTRB(16, 16, 384, 684);
    final cardBefore = tester.getRect(find.byKey(anchorKey));
    final listBefore = tester.getRect(find.byKey(serverListKey));
    final hintBefore = tester.getRect(find.byKey(autoExclusionTutorialHintKey));
    final okBefore = tester.getRect(find.byKey(autoExclusionTutorialOkKey));
    final holeBefore = _dimPainter(tester).hole!;
    _expectRect(holeBefore, listBefore.intersect(viewport).inflate(6));

    // Start the drag on a visible server row, away from the overlaid hint.
    await tester.dragFrom(const Offset(200, 620), const Offset(0, -120));
    await tester.pumpAndSettle();

    final cardAfter = tester.getRect(find.byKey(anchorKey));
    final listAfter = tester.getRect(find.byKey(serverListKey));
    final hintAfter = tester.getRect(find.byKey(autoExclusionTutorialHintKey));
    final okAfter = tester.getRect(find.byKey(autoExclusionTutorialOkKey));
    final holeAfter = _dimPainter(tester).hole!;
    final scrolled = cardBefore.top - cardAfter.top;
    expect(scrolled, greaterThan(20));
    expect(listBefore.top - listAfter.top, moreOrLessEquals(scrolled));
    // The hint moves with the card (its height may not change) and still
    // covers it.
    expect(
      hintBefore.top - hintAfter.top,
      moreOrLessEquals(scrolled, epsilon: 0.1),
    );
    expect(hintAfter.height, moreOrLessEquals(hintBefore.height, epsilon: 0.1));
    expect(hintAfter.overlaps(cardAfter), isTrue);
    expect(hintAfter.contains(cardAfter.center), isTrue);
    // The spotlight follows the visible list, not offscreen content.
    _expectRect(holeAfter, listAfter.intersect(viewport).inflate(6));
    expect(holeAfter.top, lessThan(holeBefore.top));
    // OK does not move with the list.
    _expectRect(okAfter, okBefore);
  });

  testWidgets('measures the card through a LayerLink and overlaps it at top', (
    tester,
  ) async {
    final link = LayerLink();
    await pumpHarness(tester, anchorLink: link, topSpacer: 0);

    final card = tester.getRect(find.byType(CompositedTransformTarget));
    final hintRect = tester.getRect(find.byKey(autoExclusionTutorialHintKey));
    expect(hintRect.top, greaterThanOrEqualTo(16 - 0.5));
    expect(hintRect.top, lessThan(card.center.dy));
    expect(hintRect.overlaps(card), isTrue);
    expect(hintRect.contains(card.center), isTrue);
  });

  testWidgets('server checkboxes stay interactive under the overlay', (
    tester,
  ) async {
    final anchorKey = GlobalKey();
    final serverListKey = GlobalKey();
    final checkbox = ValueNotifier<bool>(true);
    addTearDown(checkbox.dispose);
    await pumpHarness(
      tester,
      anchorKey: anchorKey,
      serverListKey: serverListKey,
      checkbox: checkbox,
    );

    final finder = find.byKey(const ValueKey('harness-server-checkbox'));
    expect(tester.widget<Checkbox>(finder).value, isTrue);
    await tester.tap(finder);
    await tester.pump();
    expect(checkbox.value, isFalse);
    await tester.tap(finder);
    await tester.pump();
    expect(checkbox.value, isTrue);
    expect(find.byKey(autoExclusionTutorialDimKey), findsOneWidget);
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
