import 'package:fl_clash/views/dashboard/widgets/simple_mode_intro.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

const introBody =
    'Это молния — проверка задержки серверов вручную, а это Auto Fastest — '
    'автоматический выбор самого быстрого сервера.';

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

void main() {
  const lightningRect = Rect.fromLTWH(20, 60, 140, 44);
  const autoRect = Rect.fromLTWH(240, 60, 140, 44);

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
