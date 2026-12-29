import 'dart:ui' as ui;

import 'package:fl_clash/providers/portal_window_visual.dart';
import 'package:fl_clash/ui/inherited.dart' show PageActivityScope;
import 'package:fl_clash/views/dashboard/portal_gateway.dart';
import 'package:fl_clash/views/dashboard/portal_stage.dart';
import 'package:fl_clash/views/dashboard/portal_visual_focus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride, TargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  for (final fallback in [false, true]) {
    final renderer = fallback ? 'fallback' : 'shader';
    test('Space v3 $renderer paints standby, rail front and sweep', () async {
      ui.FragmentShader? shader;
      if (!fallback) {
        final program = await ui.FragmentProgram.fromAsset(
          'shaders/portal_space.frag',
        );
        shader = program.fragmentShader();
        addTearDown(shader.dispose);
      }
      Future<Color Function(int, int)> render(double power, {int ms = 0}) =>
          _render(
            power,
            shader: shader,
            time: Duration(milliseconds: ms),
          );

      final off = await render(0);
      expect(off(300, 330).r, greaterThan(off(300, 330).b));
      expect(off(168, 471).r, greaterThan(.9), reason: 'amber strip');
      expect(off(168, 471).b, lessThan(.45));
      if (!fallback) {
        expect(off(203, 330).r, greaterThan(.8), reason: 'protective rim');
        final breath = await render(0, ms: 950);
        expect(breath(207, 330).r, greaterThan(off(207, 330).r));
      }
      final rails = await render(.4);
      expect(rails(160, 445).r, greaterThan(.95));
      expect(rails(160, 150).r, lessThan(.7));
      final sweep = await render(.75);
      expect(sweep(300, 323).g, greaterThan(.8), reason: 'front at y=322.5');
      expect(sweep(300, 240).b, lessThan(.2));
      expect(sweep(300, 440).b, greaterThan(.65));
      final on = await render(1);
      expect(on(300, 140).computeLuminance(), 1);
      expect(on(300, 240).b, greaterThan(.5));
      expect(on(300, 494).g, greaterThan(.9));
    });
  }

  late ProviderContainer container;
  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  Widget host({bool on = false, bool reduced = false, bool active = true}) =>
      UncontrolledProviderScope(
        container: container,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: PageActivityScope(
              isActive: active,
              child: PortalVisualFocusScope(
                child: Center(
                  child: PortalGatewayCore(
                    isStart: on,
                    suspended: false,
                    runTime: on ? 1000 : null,
                    spaceHeight: 168,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  final stage = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is PortalStagePainter,
  );
  PortalStagePainter frame(WidgetTester tester) =>
      tester.widget<CustomPaint>(stage).painter! as PortalStagePainter;

  test('Country lookup uses explicit labels, not arbitrary notes', () {
    expect(portalDisplayCountry('Dubai'), 'AE');
    expect(portalDisplayCountry('Албания'), 'AL');
    expect(portalDisplayCountry('Test', flag: 'lv'), 'LV');
    expect(portalDisplayCountry('Youtube France service'), isNull);
  });
  testWidgets(
    'Interactive input follows system preference and page visibility',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel('io.portal.xfc/space_tilt');
      final calls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
      try {
        await setPortalParallax(true);
        await tester.pumpWidget(host(on: true, reduced: true));
        await tester.pump();
        expect(calls, isEmpty);
        await tester.pumpWidget(host(on: true));
        await tester.pump();
        expect(calls, ['listen']);
        await setPortalSpaceSaver(true);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump();
        expect(tester.binding.transientCallbackCount, 0);
        await setPortalSpaceSaver(false);
        await tester.pump();
        final resumed = frame(tester).time;
        await tester.pump(const Duration(milliseconds: 40));
        expect(frame(tester).time, greaterThan(resumed));
        await tester.pumpWidget(host(on: true, reduced: true));
        await tester.pump();
        expect(calls, ['listen', 'cancel']);
        await tester.pumpWidget(host(on: true));
        await tester.pump();
        await tester.pumpWidget(host(on: true, active: false));
        await tester.pump();
        expect(calls, ['listen', 'cancel', 'listen', 'cancel']);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(channel, null);
      }
    },
  );
  test('Space atlas contains two scenes per route', () {
    expect(portalAtlas.length, 101);
    expect(
      portalAtlas.keys,
      containsAll(['AL', 'AE', 'EU', 'KG', 'MK', 'RU', 'FR', 'US']),
    );
    for (final entry in portalAtlas.entries) {
      expect(entry.value.length, 2);
      expect(entry.value.first.$1, isNot(entry.value.last.$1));
      for (final t in [1, 31, 45]) {
        final recorder = ui.PictureRecorder();
        final clock = ValueNotifier(Duration(seconds: t));
        PortalStagePainter(
          shader: null,
          country: entry.key,
          clock: clock,
          power: 1,
        ).paint(Canvas(recorder), const Size.square(600));
        recorder.endRecording().dispose();
        clock.dispose();
      }
    }
  });
  test('Saturn rings share the body visibility at the viewport edge', () {
    const viewport = Rect.fromLTWH(0, 0, 200, 300);
    expect(portalPlanetBodyVisibility(const Offset(100, 150), 16, viewport), 1);
    expect(
      portalPlanetBodyVisibility(const Offset(395.8, 64.4), 175.8, viewport),
      0,
      reason: 'an off-screen body cannot leave its oversized rings behind',
    );
    final fading = portalPlanetBodyVisibility(
      const Offset(196, 150),
      16,
      viewport,
    );
    expect(fading, inExclusiveRange(0, 1));
  });
  test('Saturn ring plane has visible elliptical depth', () {
    final plane = portalSaturnRingPlane(16);
    expect(plane.center, Offset.zero);
    expect(plane.width, greaterThan(4 * 16));
    expect(plane.height / plane.width, inExclusiveRange(.35, .5));
    expect(plane.height, greaterThan(16));
  });
  test(
    'Off-screen Saturn leaves no rings in the middle of the window',
    () async {
      Future<Color> pixel(double distance) async {
        final travel = PortalTravel()..distance = distance;
        final recorder = ui.PictureRecorder();
        travel.paint(Canvas(recorder));
        final picture = recorder.endRecording();
        final image = await picture.toImage(200, 300);
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        const i = 4 * (199 * 200 + 150);
        final result = Color.fromARGB(
          rgba.getUint8(i + 3),
          rgba.getUint8(i),
          rgba.getUint8(i + 1),
          rgba.getUint8(i + 2),
        );
        image.dispose();
        picture.dispose();
        return result;
      }

      // z=.999: body entirely right of x=200, although its old 4r ring
      // spans the centre. The next frame wraps its depth without a mid-screen
      // ring flash; the backdrop here barely changes over the transition.
      final gone = await pixel(34.19);
      final wrapped = await pixel(34.20);
      expect((gone.r - wrapped.r).abs(), lessThan(.03));
      expect((gone.g - wrapped.g).abs(), lessThan(.03));
      expect((gone.b - wrapped.b).abs(), lessThan(.03));
    },
  );
  test('Distant planets are cooler, dimmer, and more haloed', () {
    final distant = portalPlanetDepthHaze(.2);
    final middle = portalPlanetDepthHaze(.5);
    final nearby = portalPlanetDepthHaze(.8);
    expect(distant.opacity, lessThan(middle.opacity));
    expect(middle.opacity, lessThan(nearby.opacity));
    expect(distant.tint, greaterThan(middle.tint));
    expect(middle.tint, greaterThan(nearby.tint));
    expect(distant.glow, greaterThan(middle.glow));
    expect(middle.glow, greaterThan(nearby.glow));
    expect(distant.opacity, greaterThan(.75), reason: 'worlds remain visible');
    expect(portalPlanetDepthHaze(1).glow, 0);
    expect(portalPlanetDepthHaze(-1), portalPlanetDepthHaze(0));
    expect(portalPlanetDepthHaze(2), portalPlanetDepthHaze(1));
  });
  test('Nebula and galaxy parallax is nonzero and depth ordered', () {
    const look = Offset(.75, -.5);
    final farNebula = portalDeepSpaceParallax(look, .1);
    final nearNebula = portalDeepSpaceParallax(look, .7);
    final galaxy = portalDeepSpaceParallax(look, .5);
    expect(farNebula.dx, greaterThan(0));
    expect(farNebula.dy, lessThan(0));
    expect(nearNebula.dx, greaterThan(galaxy.dx));
    expect(galaxy.dx, greaterThan(farNebula.dx));
    expect(nearNebula.dx, lessThan(look.dx * 22));
    expect(portalDeepSpaceParallax(Offset.zero, .5), Offset.zero);
  });
  test('Nebula centre follows its depth-scaled camera offset', () {
    final still = portalNebulaCenter(0, 3, Offset.zero);
    final aimed = portalNebulaCenter(0, 3, const Offset(1, -.5));
    expect(aimed - still, portalDeepSpaceParallax(const Offset(1, -.5), .5));
    expect(aimed, isNot(still));
  });
  test(
    'Galaxy highlight shifts across the painted scene with parallax',
    () async {
      Future<double> highlightX(Offset look) async {
        final recorder = ui.PictureRecorder();
        (PortalTravel()..look = look).paint(Canvas(recorder));
        final picture = recorder.endRecording();
        final image = await picture.toImage(200, 300);
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        var weightedX = 0.0;
        var total = 0.0;
        for (var y = 35; y < 115; y++) {
          for (var x = 125; x < 199; x++) {
            final i = 4 * (y * 200 + x);
            final red = rgba.getUint8(i);
            final green = rgba.getUint8(i + 1);
            if (red > 180 && green > 170) {
              final weight = (red - 180).toDouble();
              weightedX += x * weight;
              total += weight;
            }
          }
        }
        image.dispose();
        picture.dispose();
        expect(total, greaterThan(0));
        return weightedX / total;
      }

      expect(
        await highlightX(Offset.zero) - await highlightX(const Offset(-1, 0)),
        greaterThan(4),
      );
    },
  );
  test('Traffic changes velocity without moving backwards', () {
    final travel = PortalTravel();
    for (var n = 0; n < 60; n++) {
      travel.advance(.05, 24000000);
    }
    final peak = travel.speed;
    final atPeak = travel.distance;
    for (var n = 0; n < 100; n++) {
      travel.advance(.05, 0);
    }
    expect(peak, greaterThan(3));
    expect(travel.speed, lessThan(.4));
    expect(travel.distance, greaterThan(atPeak));
  });
  testWidgets('Space keeps scripted animation under reduced motion', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(host());
    await tester.pump();
    expect(frame(tester).power, 0);
    await tester.pumpWidget(host(on: true));
    await tester.pump(const Duration(milliseconds: 450));
    expect(frame(tester).power, closeTo(.2, .001));
    await tester.pumpWidget(host(on: true, reduced: true));
    expect(frame(tester).power, closeTo(.2, .001));
    final before = frame(tester).time;
    await tester.pump(const Duration(seconds: 3));
    expect(frame(tester).time, greaterThan(before));
    expect(frame(tester).power, 1);
    await tester.pumpWidget(host(reduced: true));
    await tester.pump(const Duration(milliseconds: 750));
    expect(frame(tester).power, inExclusiveRange(0, 1));
    await tester.pump(const Duration(seconds: 2));
    expect(frame(tester).power, 0);
    final standby = frame(tester).time;
    await tester.pump(const Duration(milliseconds: 300));
    expect(frame(tester).time, greaterThan(standby));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Space v3 holds its last frame when the app is inactive', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(host(on: true));
    await tester.pump();
    await tester.pumpWidget(host());
    await tester.pump(const Duration(milliseconds: 660));
    final level = frame(tester).power;
    final time = frame(tester).time;
    expect(level, closeTo(.6, .001));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 3));
    expect(frame(tester).time, time);
    expect(frame(tester).power, level);
    expect(find.byType(ImageFiltered), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(frame(tester).power, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Space caps painting at 30 fps and at 15 fps in power saver', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() => setPortalPowerSaver(false));
    setPortalPowerSaver(false);
    await tester.pumpWidget(host(on: true));
    await tester.pump();
    // Let the switch-on transition finish; steady power runs from the timer.
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0, reason: 'timer, not vsync');
    final t0 = frame(tester).time;
    await tester.pump(const Duration(milliseconds: 16));
    expect(frame(tester).time, t0, reason: 'no frame before the 33 ms tick');
    await tester.pump(const Duration(milliseconds: 20));
    expect(frame(tester).time, greaterThan(t0));
    final t1 = frame(tester).time;
    setPortalPowerSaver(true);
    await tester.pump(const Duration(milliseconds: 1));
    final saved = frame(tester).time;
    await tester.pump(const Duration(milliseconds: 40));
    expect(frame(tester).time, saved, reason: '15 fps skips a 40 ms pause');
    await tester.pump(const Duration(milliseconds: 30));
    expect(frame(tester).time, greaterThan(t1));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Space pauses while the dashboard scrolls it off screen', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(),
            child: PageActivityScope(
              isActive: true,
              child: PortalVisualFocusScope(
                child: SingleChildScrollView(
                  controller: controller,
                  child: const Column(
                    children: [
                      SizedBox(
                        height: 200,
                        child: PortalStage(
                          gateSize: Size(168, 168),
                          powered: true,
                          suspended: false,
                          child: SizedBox.expand(),
                        ),
                      ),
                      SizedBox(height: 2000),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 40));
    final before = frame(tester).time;
    controller.jumpTo(600);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(frame(tester).time, before, reason: 'no frames off screen');
    controller.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(frame(tester).time, greaterThan(before));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Space v3 gates standby, transitions and powered frames', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final window = container.read(portalWindowVisualProvider.notifier);
    await tester.pumpWidget(host());
    await tester.pump();
    final initial = frame(tester).time;
    await tester.pump(const Duration(milliseconds: 200));
    expect(frame(tester).time, greaterThan(initial));
    expect(
      tester.binding.transientCallbackCount,
      0,
      reason: 'slow standby breath',
    );
    window.setFocused(false);
    await tester.pump();
    final blurred = frame(tester).time;
    await tester.pump(const Duration(seconds: 2));
    expect(frame(tester).time, greaterThan(blurred));
    window.setFocused(true);
    await tester.pump();
    await tester.pumpWidget(host(on: true));
    await tester.pump(const Duration(milliseconds: 900));
    expect(frame(tester).power, closeTo(.4, .001));
    window.setVisible(false);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump();
    expect(stage, findsNothing);
    await tester.pump(const Duration(seconds: 5));
    window.setVisible(true);
    await tester.pump();
    await tester.pump();
    expect(frame(tester).power, 1);
    final shown = frame(tester).time;
    await tester.pump(const Duration(milliseconds: 40));
    expect(frame(tester).time, greaterThan(shown));
    await tester.pumpWidget(host(on: true, active: false));
    final paused = frame(tester).time;
    await tester.pump(const Duration(seconds: 5));
    expect(frame(tester).time, paused);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<Color Function(int, int)> _render(
  double power, {
  required ui.FragmentShader? shader,
  required Duration time,
}) async {
  final recorder = ui.PictureRecorder();
  final clock = ValueNotifier(time);
  addTearDown(clock.dispose);
  PortalStagePainter(
    shader: shader,
    clock: clock,
    power: power,
  ).paint(Canvas(recorder), const Size.square(600));
  final picture = recorder.endRecording();
  final image = await picture.toImage(600, 600);
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  image.dispose();
  picture.dispose();
  return (int x, int y) {
    final i = 4 * (y * 600 + x);
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  };
}
