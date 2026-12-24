import 'dart:ui' as ui;

import 'package:fl_clash/views/dashboard/widgets/simple_mode_intro.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

const introBody =
    'Это молния — проверка задержки серверов вручную, а это Auto Fastest — '
    'автоматический выбор самого быстрого сервера.';

/// The two targets mid-screen, where the real dashboard keeps them: the card
/// pinned across the top must never cover them, and both have room for the
/// arrow below.
const lightningRect = Rect.fromLTWH(20, 300, 140, 44);
const autoRect = Rect.fromLTWH(240, 300, 140, 44);

void expectRectNear(Rect actual, Rect expected) {
  expect(actual.left, closeTo(expected.left, 0.5));
  expect(actual.top, closeTo(expected.top, 0.5));
  expect(actual.right, closeTo(expected.right, 0.5));
  expect(actual.bottom, closeTo(expected.bottom, 0.5));
}

/// Two real controls the intro points at, each counting its own taps, and the
/// intro laid over them as the parent would lay its root overlay entry.
class _IntroHarness extends StatelessWidget {
  const _IntroHarness({
    required this.lightningRect,
    required this.autoRect,
    required this.lightningKey,
    required this.autoKey,
    required this.tapCount,
    required this.holdCount,
    required this.onClose,
    this.intro,
  });

  final Rect lightningRect;
  final Rect autoRect;
  final GlobalKey lightningKey;
  final GlobalKey autoKey;
  final List<String> tapCount;
  final List<String> holdCount;
  final VoidCallback onClose;
  final Widget? intro;

  @override
  Widget build(BuildContext context) {
    Widget control({
      required GlobalKey key,
      required Rect rect,
      required VoidCallback onTap,
      required VoidCallback onLongPress,
    }) => Positioned.fromRect(
      rect: rect,
      child: Material(
        color: Colors.blueGrey,
        child: InkWell(
          key: key,
          onTap: onTap,
          onLongPress: onLongPress,
          child: const SizedBox.expand(),
        ),
      ),
    );
    return TestApp(
      child: Stack(
        children: [
          Positioned.fill(
            child: Stack(
              children: [
                control(
                  key: lightningKey,
                  rect: lightningRect,
                  onTap: () => tapCount.add('lightning'),
                  onLongPress: () => holdCount.add('lightning'),
                ),
                control(
                  key: autoKey,
                  rect: autoRect,
                  onTap: () => tapCount.add('auto'),
                  onLongPress: () => holdCount.add('auto'),
                ),
              ],
            ),
          ),
          intro ??
              SimpleModeIntro(
                body: introBody,
                lightningRect: lightningRect,
                autoRect: autoRect,
                onClose: onClose,
              ),
        ],
      ),
    );
  }
}

/// A scrollable page with the two controls in it, laid under the intro as
/// the parent would lay its root overlay entry; every scroll re-measures the
/// controls the way the parent's entry rebuild does.
class _ScrollFollowHarness extends StatefulWidget {
  _ScrollFollowHarness();

  final GlobalKey lightningKey = GlobalKey();
  final GlobalKey autoKey = GlobalKey();

  @override
  State<_ScrollFollowHarness> createState() => _ScrollFollowHarnessState();
}

class _ScrollFollowHarnessState extends State<_ScrollFollowHarness> {
  static const pageKey = Key('scroll-follow-page');

  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    // Like the parent: the controls are measured only after the first
    // layout, so one rebuild after the first frame puts the markers on them.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Rect? _rect(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) {
      return null;
    }
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final lightning = _rect(widget.lightningKey);
    final auto = _rect(widget.autoKey);
    return TestApp(
      child: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              key: pageKey,
              controller: _controller,
              child: SizedBox(
                height: 1000,
                child: Stack(
                  children: [
                    Positioned(
                      left: 20,
                      top: 260,
                      width: 140,
                      height: 44,
                      child: SizedBox(key: widget.lightningKey),
                    ),
                    Positioned(
                      left: 240,
                      top: 260,
                      width: 140,
                      height: 44,
                      child: SizedBox(key: widget.autoKey),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (lightning != null && auto != null)
            SimpleModeIntro(
              body: introBody,
              lightningRect: lightning,
              autoRect: auto,
              onClose: () {},
              scrollListenable: _controller,
              onScrollChanged: () => setState(() {}),
            ),
        ],
      ),
    );
  }
}

void main() {
  Future<void> pumpIntro(
    WidgetTester tester, {
    Rect lightning = lightningRect,
    Rect auto = autoRect,
    Widget? intro,
  }) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _IntroHarness(
        lightningRect: lightning,
        autoRect: auto,
        lightningKey: GlobalKey(),
        autoKey: GlobalKey(),
        tapCount: <String>[],
        holdCount: <String>[],
        onClose: () {},
        intro: intro,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('paints one arrow marker per target and the corner close', (
    tester,
  ) async {
    await pumpIntro(tester);

    expect(find.byKey(simpleModeIntroArrowsKey), findsOneWidget);
    expect(find.byKey(simpleModeIntroKey), findsOneWidget);
    expect(find.byKey(simpleModeIntroCloseKey), findsOneWidget);
    expect(find.text(introBody), findsOneWidget);

    final paint = tester.widget<CustomPaint>(
      find.byKey(simpleModeIntroArrowsKey),
    );
    final painter = paint.painter! as SimpleModeIntroPainter;
    expect(painter.paintedArrows, 2);
    expect(painter.lightning, lightningRect);
    expect(painter.auto, autoRect);
    expect(painter.dimColor, const Color(0xB8000000));
  });

  testWidgets('the card stays at the top no matter where the targets sit', (
    tester,
  ) async {
    const placements = [
      (lightningRect, autoRect),
      (Rect.fromLTWH(20, 560, 140, 44), Rect.fromLTWH(240, 560, 140, 44)),
    ];
    for (final (lightning, auto) in placements) {
      await pumpIntro(tester, lightning: lightning, auto: auto);
      final card = tester.getRect(find.byKey(simpleModeIntroCardKey));
      // 400x700 view: the card hugs the top edge in both placements.
      expect(card.top, lessThan(40));
      expect(card.bottom, lessThan(300));
    }
  });

  testWidgets('an enlarged font scrolls inside the card, not past it', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.0;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    // The targets sit below the card's capped reach, so the overflowing
    // card may take its own scrolls instead of yielding to them.
    const lowLightning = Rect.fromLTWH(20, 560, 140, 44);
    const lowAuto = Rect.fromLTWH(240, 560, 140, 44);
    await pumpIntro(
      tester,
      lightning: lowLightning,
      auto: lowAuto,
      intro: SimpleModeIntro(
        body: introBody * 3,
        lightningRect: lowLightning,
        autoRect: lowAuto,
        onClose: () {},
      ),
    );

    final card = tester.getRect(
      find.ancestor(
        of: find.byKey(simpleModeIntroCardKey),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    // Two fifths of the 700-pixel screen is the hard cap; the long text at
    // three times its size cannot push the card's viewport past it.
    expect(card.height, closeTo(700 * 0.42, 0.5));
    final position = Scrollable.of(
      tester.element(find.byKey(simpleModeIntroCardKey)),
    ).position;
    expect(position.pixels, 0);
    expect(position.maxScrollExtent, greaterThan(0));

    // The card answers its own scrolls: dragging it scrolls the text
    // inside, still within the cap.
    await tester.drag(
      find.ancestor(
        of: find.byKey(simpleModeIntroCardKey),
        matching: find.byType(SingleChildScrollView),
      ),
      const Offset(0, -100),
    );
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(50));
    expect(position.pixels, lessThanOrEqualTo(position.maxScrollExtent));
  });

  testWidgets('the dim darkens everything but the targets, arrows vertical', (
    tester,
  ) async {
    await pumpIntro(tester);
    final paint = tester.widget<CustomPaint>(
      find.byKey(simpleModeIntroArrowsKey),
    );
    final painter = paint.painter! as SimpleModeIntroPainter;

    final pixels = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      painter.paint(canvas, const Size(400, 700));
      final image = await recorder.endRecording().toImage(400, 700);
      final data = (await image.toByteData())!;
      final bytes = data.buffer.asUint8List();
      Color at(int x, int y) {
        final i = (y * 400 + x) * 4;
        return Color.fromARGB(
          bytes[i + 3],
          bytes[i],
          bytes[i + 1],
          bytes[i + 2],
        );
      }

      return <String, Color>{
        'corner': at(5, 690),
        'lightningHole': at(90, 322),
        'autoHole': at(310, 322),
        'lightningShaft': at(90, 420),
        'autoShaft': at(310, 420),
        'besideLightning': at(200, 322),
      };
    }))!;

    // A far corner is dimmed.
    expect(pixels['corner'], const Color(0xB8000000));
    // The holes leave the real controls undimmed.
    expect(pixels['lightningHole'], const Color(0x00000000));
    expect(pixels['autoHole'], const Color(0x00000000));
    // The yellow pointers stand below the targets, not beside them: their
    // shafts are solid yellow, and the gap between the two holes is dim.
    expect(pixels['lightningShaft'], const Color(0xFFFFD400));
    expect(pixels['autoShaft'], const Color(0xFFFFD400));
    expect(pixels['besideLightning'], const Color(0xB8000000));
    expect(painter.paintedArrows, 2);
  });

  testWidgets('markers follow the controls while the dashboard scrolls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final harness = _ScrollFollowHarness();
    await tester.pumpWidget(harness);
    await tester.pumpAndSettle();

    SimpleModeIntroPainter painterOf() =>
        tester
                .widget<CustomPaint>(find.byKey(simpleModeIntroArrowsKey))
                .painter!
            as SimpleModeIntroPainter;

    final lightningBefore = tester.getRect(find.byKey(harness.lightningKey));
    expectRectNear(painterOf().lightning, lightningBefore);

    await tester.drag(
      find.byKey(_ScrollFollowHarnessState.pageKey),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();

    final lightningAfter = tester.getRect(find.byKey(harness.lightningKey));
    final autoAfter = tester.getRect(find.byKey(harness.autoKey));
    expect(lightningBefore.top - lightningAfter.top, closeTo(120, 24));
    expectRectNear(painterOf().lightning, lightningAfter);
    expectRectNear(painterOf().auto, autoAfter);
  });

  testWidgets('a card covering the targets still lets presses through', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.0;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    // Targets at the very top: the overflowing card would cover them, so
    // it must stay transparent to presses instead of taking its scrolls.
    const topLightning = Rect.fromLTWH(20, 60, 140, 44);
    const topAuto = Rect.fromLTWH(240, 60, 140, 44);
    final taps = <String>[];
    final holds = <String>[];
    final lightningKey = GlobalKey();
    final autoKey = GlobalKey();
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _IntroHarness(
        lightningRect: topLightning,
        autoRect: topAuto,
        lightningKey: lightningKey,
        autoKey: autoKey,
        tapCount: taps,
        holdCount: holds,
        onClose: () {},
        intro: SimpleModeIntro(
          body: introBody * 3,
          lightningRect: topLightning,
          autoRect: topAuto,
          onClose: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(lightningKey));
    await tester.longPress(find.byKey(autoKey));
    await tester.pumpAndSettle();

    expect(taps, ['lightning']);
    expect(holds, ['auto']);
  });

  testWidgets('only the close button intercepts; it calls onClose', (
    tester,
  ) async {
    var closed = 0;
    await pumpIntro(
      tester,
      intro: SimpleModeIntro(
        body: introBody,
        lightningRect: lightningRect,
        autoRect: autoRect,
        onClose: () => closed++,
      ),
    );

    await tester.tap(find.byKey(simpleModeIntroCloseKey));
    await tester.pump();
    expect(closed, 1);
  });

  testWidgets('taps and long presses pass through to the controls beneath', (
    tester,
  ) async {
    final taps = <String>[];
    final holds = <String>[];
    final lightningKey = GlobalKey();
    final autoKey = GlobalKey();
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _IntroHarness(
        lightningRect: lightningRect,
        autoRect: autoRect,
        lightningKey: lightningKey,
        autoKey: autoKey,
        tapCount: taps,
        holdCount: holds,
        onClose: () {},
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(lightningKey));
    await tester.longPress(find.byKey(autoKey));
    await tester.pumpAndSettle();

    expect(taps, ['lightning']);
    expect(holds, ['auto']);
    expect(find.byKey(simpleModeIntroArrowsKey), findsOneWidget);
  });

  testWidgets('lives in the root overlay and leaves on an explicit removal', (
    tester,
  ) async {
    await pumpIntro(tester, intro: const SizedBox.shrink());
    final context = tester.element(find.byType(Stack).first);
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => SimpleModeIntro(
        body: introBody,
        lightningRect: lightningRect,
        autoRect: autoRect,
        onClose: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
    await tester.pumpAndSettle();
    expect(find.byKey(simpleModeIntroArrowsKey), findsOneWidget);

    // The parent's explicit call when any menu opens.
    entry.remove();
    await tester.pumpAndSettle();
    expect(find.byKey(simpleModeIntroArrowsKey), findsNothing);
  });

  testWidgets('the corner close removes its own overlay entry', (tester) async {
    await pumpIntro(tester, intro: const SizedBox.shrink());
    final context = tester.element(find.byType(Stack).first);
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => SimpleModeIntro(
        body: introBody,
        lightningRect: lightningRect,
        autoRect: autoRect,
        onClose: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(simpleModeIntroCloseKey));
    await tester.pumpAndSettle();
    expect(find.byKey(simpleModeIntroArrowsKey), findsNothing);
  });
}
