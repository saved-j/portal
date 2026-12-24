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
    this.textScale = 1.0,
    this.paddingTop = 0.0,
  });

  final Rect lightningRect;
  final Rect autoRect;
  final GlobalKey lightningKey;
  final GlobalKey autoKey;
  final List<String> tapCount;
  final List<String> holdCount;
  final VoidCallback onClose;
  final Widget? intro;
  final double textScale;
  final double paddingTop;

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
      homeBuilder: (child) {
        if (textScale == 1.0 && paddingTop == 0.0) {
          return child;
        }
        return Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: EdgeInsets.only(top: paddingTop),
              textScaler: TextScaler.linear(textScale),
            ),
            child: child,
          ),
        );
      },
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
    double textScale = 1.0,
    double paddingTop = 0.0,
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
        textScale: textScale,
        paddingTop: paddingTop,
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

  testWidgets('the card clears the close and stays above the targets', (
    tester,
  ) async {
    const placements = [
      (lightningRect, autoRect),
      (Rect.fromLTWH(20, 560, 140, 44), Rect.fromLTWH(240, 560, 140, 44)),
    ];
    for (final (lightning, auto) in placements) {
      await pumpIntro(tester, lightning: lightning, auto: auto);
      final card = tester.getRect(
        find.ancestor(
          of: find.byKey(simpleModeIntroCardKey),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      final close = tester.getRect(find.byKey(simpleModeIntroCloseKey));
      // 400x700 view: the card starts under the corner cross, not behind it.
      expect(card.top, greaterThanOrEqualTo(close.bottom + 6));
      expect(card.top, closeTo(66, 0.5));
      expect(card.bottom, lessThan(lightning.top));
      expect(card.overlaps(lightning), isFalse);
      expect(card.overlaps(auto), isFalse);
    }
  });

  testWidgets('an enlarged font scrolls inside the card, not past it', (
    tester,
  ) async {
    // The targets sit below the card's capped reach, so the overflowing
    // card may take its own scrolls instead of yielding to them.
    const lowLightning = Rect.fromLTWH(20, 560, 140, 44);
    const lowAuto = Rect.fromLTWH(240, 560, 140, 44);
    await pumpIntro(
      tester,
      lightning: lowLightning,
      auto: lowAuto,
      textScale: 4.0,
      intro: SimpleModeIntro(
        body: introBody * 3,
        lightningRect: lowLightning,
        autoRect: lowAuto,
        onClose: () {},
      ),
    );
    expect(
      MediaQuery.textScalerOf(
        tester.element(find.byKey(simpleModeIntroKey)),
      ).scale(1),
      4.0,
    );

    final card = tester.getRect(
      find.ancestor(
        of: find.byKey(simpleModeIntroCardKey),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    // Two fifths of the 700-pixel screen is the hard cap; the long text at
    // four times its size cannot push the card's viewport past it.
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

  testWidgets('at 400% on a phone the card clears close and targets and '
      'its inner text scrolls by drag', (tester) async {
    const phone = Size(360, 800);
    const topInset = 24.0;
    const phoneLightning = Rect.fromLTWH(16, 320, 140, 44);
    const phoneAuto = Rect.fromLTWH(204, 320, 140, 44);
    final taps = <String>[];
    final holds = <String>[];
    final lightningKey = GlobalKey();
    final autoKey = GlobalKey();
    var closed = 0;
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _IntroHarness(
        lightningRect: phoneLightning,
        autoRect: phoneAuto,
        lightningKey: lightningKey,
        autoKey: autoKey,
        tapCount: taps,
        holdCount: holds,
        onClose: () {},
        textScale: 4.0,
        paddingTop: topInset,
        intro: SimpleModeIntro(
          body: introBody,
          lightningRect: phoneLightning,
          autoRect: phoneAuto,
          onClose: () => closed++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final introContext = tester.element(find.byKey(simpleModeIntroKey));
    expect(MediaQuery.textScalerOf(introContext).scale(1), 4.0);
    expect(MediaQuery.paddingOf(introContext).top, topInset);

    final closeRect = tester.getRect(find.byKey(simpleModeIntroCloseKey));
    final scrollFinder = find.ancestor(
      of: find.byKey(simpleModeIntroCardKey),
      matching: find.byType(SingleChildScrollView),
    );
    final cardRect = tester.getRect(scrollFinder);
    final lightningRectOnScreen = tester.getRect(find.byKey(lightningKey));
    final autoRectOnScreen = tester.getRect(find.byKey(autoKey));

    // Render geometry: the card begins under the X and is capped above the
    // highest target, so none of the three rectangles overlap.
    expect(cardRect.top, greaterThanOrEqualTo(closeRect.bottom + 6));
    expect(cardRect.overlaps(closeRect), isFalse);
    expect(cardRect.bottom, lessThanOrEqualTo(lightningRectOnScreen.top - 8));
    expect(cardRect.bottom, lessThanOrEqualTo(autoRectOnScreen.top - 8));
    expect(cardRect.overlaps(lightningRectOnScreen), isFalse);
    expect(cardRect.overlaps(autoRectOnScreen), isFalse);
    expect(cardRect.top, closeTo(topInset + 10 + 48 + 8, 0.5));
    expect(cardRect.height, lessThanOrEqualTo(phone.height * 0.42));
    expect(cardRect.height, closeTo(320 - 12 - cardRect.top, 0.5));

    final position = Scrollable.of(
      tester.element(find.byKey(simpleModeIntroCardKey)),
    ).position;
    expect(position.pixels, 0);
    expect(position.maxScrollExtent, greaterThan(0));

    // An actual drag on the card, not a synthetic scroll call, moves the
    // body text upward inside the clipped viewport.
    final bodyTopBefore = tester.getTopLeft(find.text(introBody)).dy;
    await tester.drag(scrollFinder, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(50));
    expect(
      tester.getTopLeft(find.text(introBody)).dy,
      lessThan(bodyTopBefore - 40),
    );
    expect(tester.getRect(scrollFinder), cardRect);

    // The close cross still receives a real tap at its centre.
    await tester.tapAt(closeRect.center);
    await tester.pump();
    expect(closed, 1);

    // The highlighted controls still receive taps and long presses.
    await tester.tap(find.byKey(lightningKey));
    await tester.longPress(find.byKey(autoKey));
    await tester.pumpAndSettle();
    expect(taps, ['lightning']);
    expect(holds, ['auto']);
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
        textScale: 4.0,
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
