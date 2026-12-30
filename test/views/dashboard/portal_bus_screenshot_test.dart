import 'dart:io';
import 'dart:ui' as ui;

import '../../helpers/scratch_temp.dart';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart' show routedOutbound;
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/manager/theme_manager.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/portal_window_visual.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/segmented_control.dart';
import 'package:fl_clash/views/dashboard/dashboard.dart';
import 'package:fl_clash/views/dashboard/portal_visual_focus.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/dashboard/portal_direct_bus.dart';
import 'package:fl_clash/views/dashboard/portal_filter_circuit.dart';
import 'package:fl_clash/views/dashboard/portal_filter_flow.dart';
import 'package:fl_clash/views/dashboard/portal_gateway.dart';
import 'package:fl_clash/views/dashboard/portal_stage.dart';
import 'package:fl_clash/views/dashboard/widgets/auto_exclusion_tutorial.dart';
import 'package:fl_clash/views/dashboard/widgets/auto_fastest_button.dart';
import 'package:fl_clash/views/theme.dart';
import 'package:fl_clash/views/tools.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/app_paths.dart';
import '../../helpers/glyph_finders.dart';
import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';
import '../../helpers/tooltip_finders.dart';

/// Pixel proof on the real hero layout: the ordinary card's wire runs
/// horizontally from its side centre to the viewport edge, the DIRECT
/// aggregate card's wire drops down then runs right to the viewport edge,
/// and nothing rises toward the header row. PNGs land in build/ui-proof/.
class _RecordingSetupAction extends SetupAction {
  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) {
    ref.read(runTimeProvider.notifier).value = running ? 1 : null;
    return Future.value(true);
  }
}

class _Ips extends OutboundIpProbe {
  @override
  void refresh(Iterable<String> targets) {}

  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState({
    routedOutbound: ProbeEntry(
      phase: ProbePhase.fresh,
      value: IpInfo(ip: '203.0.113.9', countryCode: 'GB'),
    ),
  });

  @override
  void watch(String target) {}

  @override
  void unwatch(String target) {}
}

Group _group(String name) => Group(
  type: GroupType.Selector,
  name: name,
  hidden: false,
  now: '🇫🇮 Finland',
  all: const [
    Proxy(name: '🇪🇺 Auto-select', type: 'vless'),
    Proxy(name: '🇪🇪 Estonia', type: 'vless'),
    Proxy(name: '🇫🇮 Finland', type: 'vless'),
    Proxy(name: '🇩🇪 Germany', type: 'vless'),
    Proxy(name: '🇳🇱 Netherlands', type: 'vless'),
    Proxy(name: '🇵🇱 Poland', type: 'vless'),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // SpaceTilt is a native event stream; the screenshot host has no platform
  // implementation, so acknowledge subscriptions without inventing motion.
  const tiltChannel = MethodChannel('io.portal.xfc/space_tilt');
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(tiltChannel, (call) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(tiltChannel, null);
  });
  setUpAll(() async {
    // Use real glyphs in the review images. Ahem renders text as blocks.
    final font = Platform.environment['PORTAL_PROOF_FONT'];
    final loader = FontLoader('ProofText')
      ..addFont(
        font == null
            ? rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf')
            : File(
                font,
              ).readAsBytes().then((data) => ByteData.sublistView(data)),
      );
    await loader.load();
    // Widget tests have no system emoji fallback. With ProofText selected,
    // the app's Android fallback is Roboto. Supply the bundled flags there.
    for (final family in ['Twemoji', 'Roboto']) {
      final flags = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/Twemoji.Mozilla.ttf'));
      await flags.load();
    }
    final home = scratchTempDir('bus-proof');
    addTearDown(() => trashDir(home));
    await useAppPaths(home);
  });

  Future<ui.Image> capturePng(
    WidgetTester tester,
    RenderRepaintBoundary boundary,
    double ratio,
    String name,
  ) async {
    final image = (await tester.runAsync(() async {
      final captured = await boundary.toImage(pixelRatio: ratio);
      final bytes = await captured.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/ui-proof')..createSync(recursive: true);
      File(
        '${dir.path}/$name.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      return captured;
    }))!;
    addTearDown(image.dispose);
    return image;
  }

  testWidgets('Space can be selected and left from Russian theme settings', (
    tester,
  ) async {
    const size = Size(432, 910);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(TestProfiles.new),
        viewSizeProvider.overrideWithBuild((_, _) => size),
        themeSettingProvider.overrideWithBuild(
          (_, _) => defaultThemeProps.copyWith(
            themeMode: ThemeMode.dark,
            style: ThemeStyle.enhanced,
            fontFamily: 'ProofText',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    Future<void> settings(Widget screen) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (_, ref, _) => TestApp(
              locale: const Locale('ru'),
              themeMode: ThemeMode.dark,
              darkTheme: watchAppTheme(ref, Brightness.dark),
              child: RepaintBoundary(
                key: const ValueKey('theme-proof'),
                child: screen,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<ui.Image> capture(String name) => capturePng(
      tester,
      tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('theme-proof')),
      ),
      2,
      name,
    );
    await settings(const ThemeView());
    final classic = container.read(themeSettingProvider);
    ColorScheme chrome() =>
        Theme.of(tester.element(find.text('Режим темы'))).colorScheme;
    final originalColors = chrome();
    await Scrollable.ensureVisible(
      tester.element(find.text('Portal Space')),
      alignment: .42,
    );
    await tester.pumpAndSettle();
    await capture('hero-settings-432');
    await tester.tap(find.text('Portal Space'));
    await tester.pumpAndSettle();
    expect(
      container.read(themeSettingProvider),
      classic.copyWith(style: ThemeStyle.space),
    );
    expect(chrome().surface, const Color(0xff160337));
    expect(find.text('FLClashX'), findsOneWidget);
    expect(find.text('Portal Classic'), findsOneWidget);
    await capture('space-settings-432');
    await tester.tap(find.text('Portal Classic'));
    await tester.pumpAndSettle();
    expect(container.read(themeSettingProvider), classic);
    expect(chrome(), originalColors);
    await settings(const ToolsView());
    final language = find.text('Язык').first;
    final position = tester.getRect(language);
    await capture('hero-tools-432');
    container
        .read(themeSettingProvider.notifier)
        .update((props) => props.copyWith(style: ThemeStyle.space));
    await tester.pumpAndSettle();
    expect(tester.getRect(language), position);
    await capture('space-tools-432');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  Future<ProviderContainer> pumpDashboard(
    WidgetTester tester,
    ThemeStyle style,
    Mode mode,
    Size size,
    double ratio,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    const profile = Profile(
      id: 1,
      type: ProfileType.url,
      url: 'https://sub.example.com/abc',
      label: 'Northern Lights',
      autoUpdateDuration: Duration.zero,
      subscriptionInfo: SubscriptionInfo(
        download: 12884901888,
        total: 107374182400,
        expire: 1893456000,
      ),
      providerHeaders: {
        'flclashx-servicename': 'Aurora',
        'profile-web-page-url': 'https://sub.example.com',
        'support-url': 'https://help.example.com',
      },
    );
    final now = DateTime.now();
    final container = ProviderContainer(
      overrides: [
        portalFilterClockProvider.overrideWithValue(() => now),
        if (mode == Mode.global)
          xrayServersProvider.overrideWith(
            (_) async => [
              for (final proxy in _group('Media').all)
                XrayServerConfig(
                  name: proxy.name,
                  protocol: proxy.type,
                  port: 443,
                  config: const {},
                ),
            ],
          ),
        initProvider.overrideWithBuild((_, _) => true),
        panelLogoPathProvider.overrideWith((_, _) async => null),
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        // The screenshot fixture supplies live groups, not a file on disk.
        profilePortalRowsProvider.overrideWith((ref) async => const []),
        profilePortalGroupsProvider.overrideWith(
          (ref) async => [_group('Media'), _group('Chat')],
        ),
        outboundIpProbeProvider.overrideWith(_Ips.new),
        ipQualityProvider.overrideWith(
          (_, ip) async => IpQuality(
            ip: ip,
            source: IpQualitySource.ipInfo,
            type: IpType.residential,
            organization: 'Example',
            asn: 64500,
          ),
        ),
        setupActionProvider.overrideWith(_RecordingSetupAction.new),
        excludeSSIDsProvider.overrideWithValue(const ['Demo Wi-Fi']),
        viewSizeProvider.overrideWithBuild((_, _) => size),
        portalAvailabilityProvider.overrideWith(
          (ref) => (
            engine: (available: true, strikes: const FeedStrikes(), reason: ''),
            xray: (available: true, strikes: const FeedStrikes(), reason: ''),
          ),
        ),
      ],
    );
    globalState.container = container;
    container
        .read(themeSettingProvider.notifier)
        .update(
          (props) => props.copyWith(style: style, fontFamily: 'ProofText'),
        );
    container.listen(currentProfileIdProvider, (_, _) {});
    container.read(currentProfileIdProvider.notifier).value = profile.id;
    container.read(portalProfileSlotsProvider.notifier).restore((
      networkProfileId: 1,
      simpleProfileId: 1,
      simpleProfileFormat: SimplePortalFormat.xray,
      simpleProfileVariantId: null,
    ));
    container
        .read(appSettingProvider.notifier)
        .update(
          (s) => s.copyWith(
            portalPingRulesEnabled: false,
            portalPingXrayEnabled: false,
            portalSimpleIntroSeen: true,
            tutorialSeen: true,
          ),
        );
    if (mode == Mode.global) {
      container.read(portalSelectionProvider.notifier).pickXray('🇫🇮 Finland');
    }
    container.listen(groupsProvider, (_, _) {});
    container.read(groupsProvider.notifier).value = indexGroupMembers([
      _group('Media'),
      _group('Chat'),
    ]);
    container.read(runTimeProvider.notifier).value = 754000;
    container.read(totalTrafficProvider.notifier).value = const Traffic(
      up: 4096,
      down: 20480,
    );
    container
        .read(requestsProvider.notifier)
        .addRequest(
          TrackerInfo(
            id: 'portal-b',
            start: now,
            metadata: const Metadata(),
            chains: const ['🇫🇮 Finland', 'Chat'],
            rule: 'MATCH',
            rulePayload: '',
          ),
        );
    container
        .read(trafficsProvider.notifier)
        .addTraffic(const Traffic(up: 1024, down: 0));
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: mode));
    final sink = container.read(portalFlowProvider.notifier);
    sink.onRequest(
      TrackerInfo(
        id: 'direct-a',
        start: now,
        metadata: const Metadata(),
        chains: const ['DIRECT', 'Media'],
        rule: 'MATCH',
        rulePayload: '',
      ),
      now.subtract(const Duration(seconds: 1)),
    );
    sink.onRequest(
      TrackerInfo(
        id: 'portal-b',
        start: now,
        metadata: const Metadata(),
        chains: const ['🇫🇮 Finland', 'Chat'],
        rule: 'MATCH',
        rulePayload: '',
      ),
      now.subtract(const Duration(seconds: 1)),
    );
    sink.onTraffic({
      'direct-a': (upload: 4096, download: 2048),
      'portal-b': (upload: 1024, download: 0),
    }, now);

    tester.view.physicalSize = size * ratio;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(
          key: const ValueKey('screen-proof'),
          child: Consumer(
            builder: (_, ref, _) => TestApp(
              locale: const Locale('en'),
              themeMode: ThemeMode.dark,
              darkTheme: watchAppTheme(ref, Brightness.dark),
              child: const Scaffold(
                body: RepaintBoundary(
                  key: ValueKey('portal-proof'),
                  child: SizedBox.expand(
                    child: PortalVisualFocusScope(child: DashboardView()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 500));

    return container;
  }

  PortalStagePainter spaceStage(WidgetTester tester) {
    final stage = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is PortalStagePainter,
    );
    return tester.widget<CustomPaint>(stage).painter! as PortalStagePainter;
  }

  testWidgets('Space v3 follows the real run, including tap reversals', (
    tester,
  ) async {
    final container = await pumpDashboard(
      tester,
      ThemeStyle.space,
      Mode.rule,
      const Size(432, 910),
      2,
    );
    double power() => spaceStage(tester).power;
    final gateway = find.byType(PortalGatewayCore);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('portal-proof')),
    );
    Future<void> tap() async {
      await tester.tap(gateway);
      await tester.pump();
      await tester.pump();
    }

    expect(power(), 1, reason: 'initially connected, no startup replay');
    expect(
      spaceStage(tester).shader,
      isNotNull,
      reason: 'the proofs must use the runtime shader',
    );
    await tap();
    expect(container.read(isStartProvider), isFalse);
    expect(find.byType(PortalFilterCircuit), findsNothing);
    expect(power(), 1);
    await tester.pump(const Duration(milliseconds: 825));
    expect(power(), closeTo(.5, .001));
    await capturePng(tester, boundary, 2, 'space-v3-closing-432');
    await tester.pump(const Duration(milliseconds: 825));
    expect(power(), 0);
    expect(find.byGlyph(AppGlyphs.power), findsOneWidget);
    await capturePng(tester, boundary, 2, 'space-v3-off-432');
    await tap();
    expect(container.read(isStartProvider), isTrue);
    expect(find.byType(PortalFilterCircuit), findsOneWidget);
    expect(power(), 0);
    await tester.pump(const Duration(milliseconds: 1125));
    expect(power(), closeTo(.5, .001));
    // A data refresh must not restart the transition.
    container.read(runTimeProvider.notifier).value = 1000;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 540));
    expect(power(), closeTo(.74, .001));
    await capturePng(tester, boundary, 2, 'space-v3-sweep-432');
    await tester.pump(const Duration(milliseconds: 585));
    expect(power(), 1);
    await capturePng(tester, boundary, 2, 'space-v3-on-432');

    // Scene.change uses the remaining distance, with a 12% minimum.
    await tap();
    await tester.pump(const Duration(milliseconds: 660));
    expect(power(), closeTo(.6, .001));
    await tap();
    expect(power(), closeTo(.6, .001));
    await tester.pump(const Duration(milliseconds: 450));
    expect(power(), closeTo(.8, .001));
    await tester.pump(const Duration(milliseconds: 450));
    expect(power(), 1);
    await tap();
    await tester.pump(const Duration(milliseconds: 99));
    expect(power(), closeTo(.94, .001));
    await tap();
    await tester.pump(const Duration(milliseconds: 135));
    expect(power(), closeTo(.97, .001));
    await tester.pump(const Duration(milliseconds: 135));
    expect(power(), 1);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  for (final mode in [Mode.global, Mode.rule]) {
    testWidgets(
      'Space matches Classic controls, labels and positions at 432x910 in $mode',
      (tester) async {
        const size = Size(432, 910);
        Future<List<Object>> snapshot(ThemeStyle style) async {
          final container = await pumpDashboard(tester, style, mode, size, 2);
          // Keep tree order, including full labels before ellipsis, action
          // tooltips and glyphs. Compare the boxes of the actual controls too.
          final items = <Object>[];
          final dashboard = find.descendant(
            of: find.byType(DashboardView),
            matching: find.byWidgetPredicate((_) => true),
          );
          for (final element in dashboard.evaluate()) {
            final widget = element.widget;
            if (widget is Text) {
              items.add(widget.data ?? widget.textSpan!.toPlainText());
            } else if (widget is Tooltip) {
              items.add((Tooltip, widget.message));
            } else if (widget is GlyphIcon) {
              items.add(widget.glyph);
            } else if (widget is Image && widget.image is AssetImage) {
              items.add((widget.image as AssetImage).assetName);
            } else if (widget is PortalGatewayCore ||
                widget is PortalPlanCard ||
                widget is PortalModeSwitch ||
                widget is SegmentedControl<bool> ||
                widget is AutoFastestButton ||
                widget is IconButton ||
                widget is ChoiceChip ||
                widget is ListTile) {
              final box = element.findRenderObject()! as RenderBox;
              items.add((
                widget.runtimeType,
                box.localToGlobal(Offset.zero) & box.size,
              ));
            }
          }
          expect(tester.takeException(), isNull);
          if (mode == Mode.global) {
            if (style == ThemeStyle.space) {
              for (final label in ['Auto', 'Fastest']) {
                final item = find.text(label);
                final scheme = Theme.of(tester.element(item)).colorScheme;
                final ink = tester.widget<Text>(item).style!.color!;
                final bg = scheme.surfaceContainerHigh;
                expect(
                  (Color.alphaBlend(ink, bg).computeLuminance() + .05) /
                      (bg.computeLuminance() + .05),
                  greaterThanOrEqualTo(4.5),
                  reason: label,
                );
              }
            }
            await capturePng(
              tester,
              tester.renderObject<RenderRepaintBoundary>(
                find.byKey(const ValueKey('portal-proof')),
              ),
              2,
              style == ThemeStyle.space
                  ? 'space-simple-432'
                  : 'hero-simple-432',
            );
          }
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
          await tester.pump(const Duration(milliseconds: 1));
          return items;
        }

        final classic = await snapshot(ThemeStyle.enhanced);
        expect(
          classic,
          containsAllInOrder([
            '00:12:34',
            startsWith('Aurora'),
            '12GB / 100GB',
            'Simple\nmode',
            'Portal\nnetwork',
            if (mode == Mode.global) ...[
              'Auto',
              'Fastest',
            ] else ...[
              'Media',
              'Chat',
            ],
            'assets/images/portal_glyph.png',
            '🇫🇮 Finland',
            'VLESS',
          ]),
        );
        final space = await snapshot(ThemeStyle.space);
        // Space may add live scenery readouts, but the shared controls retain
        // their Classic order, labels and geometry.
        expect(space, containsAllInOrder(classic));
        expect(space, contains('1 · 1 KB/s'));
      },
    );
  }

  testWidgets('Space AUTO spotlight paints a changed checkbox before OK', (
    tester,
  ) async {
    const ratio = 2.0;
    // The full-screen capture includes the root Overlay, above the dashboard.
    final banner = WidgetsApp.debugAllowBannerOverride;
    WidgetsApp.debugAllowBannerOverride = false;
    addTearDown(() => WidgetsApp.debugAllowBannerOverride = banner);
    final container = await pumpDashboard(
      tester,
      ThemeStyle.space,
      Mode.global,
      const Size(432, 910),
      ratio,
    );
    addTearDown(container.dispose);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('screen-proof')),
    );
    const name = '🇩🇪 Germany';
    final row = find.widgetWithText(ListTile, name);
    final check = find.byKey(const ValueKey('portal-auto-checkbox-$name'));
    final ok = find.byKey(autoExclusionTutorialOkKey);
    await tester.longPress(find.byType(AutoFastestButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(ok, findsOneWidget);
    expect(tester.widget<Checkbox>(check).value, isTrue);
    final center = tester.getCenter(check);
    // Compare the painted fill inside the box. A stopped check animation
    // can otherwise display a tick even with Checkbox.value already false.
    Future<int> fill(String state) async {
      final image = await capturePng(
        tester,
        boundary,
        ratio,
        'space-auto-$state-432',
      );
      final rgba = (await tester.runAsync(() => image.toByteData()))!;
      final x = ((center.dx + 4) * ratio).round();
      final y = ((center.dy + 4) * ratio).round();
      return rgba.getUint32((y * image.width + x) * 4);
    }

    final checked = await fill('before');
    await tester.tap(row);
    await tester.pump();
    expect(tester.widget<Checkbox>(check).value, isFalse);
    expect(await fill('draft'), isNot(checked));
    expect(container.read(appSettingProvider).portalAutoExcludedNodes, isEmpty);
    await tester.tap(ok);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      container.read(appSettingProvider).portalAutoExcludedNodes['1'],
      contains(name),
    );
    expect(ok, findsNothing);
    await capturePng(tester, boundary, ratio, 'space-auto-saved-432');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  for (final style in [ThemeStyle.enhanced, ThemeStyle.space]) {
    final space = style == ThemeStyle.space;
    testWidgets(
      '$style ordinary wires reach the viewport edge and the DIRECT wire drops down then right',
      (tester) async {
        for (final size in [
          const Size(432, 910),
          const Size(320, 720),
          const Size(450, 900),
          const Size(1280, 800),
        ]) {
          final ratio = size.width == 432 ? 2.0 : 1.0;
          final container = await pumpDashboard(
            tester,
            style,
            Mode.rule,
            size,
            ratio,
          );
          final busPaint = find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter is PortalDirectBusPainter,
          );
          expect(busPaint, findsOneWidget);
          final geometry =
              (tester.widget<CustomPaint>(busPaint).painter!
                      as PortalDirectBusPainter)
                  .geometry;
          // One ordinary card (Chat) on the left and the DIRECT aggregate card
          // on the right: named DIRECT services are rows inside the aggregate
          // and own no wires.
          expect(geometry.leftLanes, hasLength(1));
          expect(geometry.rightLanes, hasLength(1));
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('portal-proof')),
          );

          Future<ui.Image> capture(String state) => capturePng(
            tester,
            boundary,
            ratio,
            "${space ? 'space' : 'hero'}-$state-${size.width.round()}",
          );

          final image = await capture('bus');
          expect(image.width, size.width * ratio);
          expect(image.height, size.height * ratio);
          final raw = (await tester.runAsync(
            () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
          ))!;
          final scale = image.width / size.width;
          final gate = tester.getRect(find.byType(PortalGatewayCore));
          Color pixel(double x, double y) {
            final px = ((gate.left + gate.width * x) * scale).floor();
            final py = ((gate.top + gate.height * y) * scale).floor();
            final i = (py * image.width + px) * 4;
            return Color.fromARGB(
              255,
              raw.getUint8(i),
              raw.getUint8(i + 1),
              raw.getUint8(i + 2),
            );
          }

          expect(geometry.space, space);
          if (space) {
            for (final slot in geometry.visibleSlots) {
              final card = slot.rect.translate(
                geometry.circuitLeft,
                geometry.circuitTop,
              );
              expect(
                gate.overlaps(card),
                isFalse,
                reason: '${size.width}: ${slot.flow.name}',
              );
            }
            final rows = tester.widget<SliverList>(find.descendant(
              of: find.byType(PortalServerList),
              matching: find.byType(SliverList),
            ));
            expect(rows.delegate.estimatedChildCount, 6);
            expect(find.text('VLESS'), findsWidgets);
            final circuit = find.byType(PortalFilterCircuit);
            final footer = find.descendant(
              of: circuit,
              matching: find.text('Direct'),
            );
            final service = find.descendant(
              of: circuit,
              matching: find.text('Media'),
            );
            final total = find.descendant(
              of: circuit,
              matching: find.text('6.0 KB/s'),
            );
            expect(
              tester.getCenter(footer).dy,
              greaterThan(tester.getCenter(service).dy),
            );
            expect(
              tester.getCenter(total).dy,
              closeTo(tester.getCenter(footer).dy, 1),
            );
            final session = tester.widget<Text>(
              find.descendant(
                of: find.byType(PortalGatewayCore),
                matching: find.textContaining('↓'),
              ),
            );
            expect(session.style!.fontWeight, FontWeight.w700);
            // The white lintel and both legs enclose a blue opening, including
            // its bottom corners. A circular mask would cut those pixels out.
            for (final (x, y) in const [
              (0.08, 0.08),
              (0.5, 0.08),
              (0.92, 0.08),
              (0.08, 0.91),
              (0.92, 0.91),
            ]) {
              expect(
                pixel(x, y).computeLuminance(),
                greaterThan(0.82),
                reason: 'П at $x, $y',
              );
            }
            for (final x in [0.26, 0.74]) {
              final sky = pixel(x, 0.94);
              expect(sky.b, greaterThan(sky.r + 0.2));
            }
            final floor = pixel(0.5, 0.995);
            expect(floor.g, greaterThan(0.8));
            expect(floor.b, greaterThan(0.9));
          }

          bool laneInkNear(double x, double y) {
            final xp = (x * scale).round();
            final yp = (y * scale).round();
            for (var xx = xp - 2; xx <= xp + 2; xx++) {
              for (var yy = yp - 2; yy <= yp + 2; yy++) {
                if (xx < 0 ||
                    yy < 0 ||
                    xx >= image.width ||
                    yy >= image.height) {
                  continue;
                }
                final offset = (yy * image.width + xx) * 4;
                final colors = [
                  raw.getUint8(offset),
                  raw.getUint8(offset + 1),
                  raw.getUint8(offset + 2),
                ];
                if (space
                    ? colors[0] > 120 || colors[1] > 120
                    : colors.reduce((a, b) => a > b ? a : b) -
                              colors.reduce((a, b) => a < b ? a : b) >=
                          45) {
                  return true;
                }
              }
            }
            return false;
          }

          // The ordinary Chat wire: one horizontal run from the card's left side
          // centre to the viewport's own left edge.
          final ordinary = geometry.leftLanes.single;
          expect(ordinary.slot.direct, isFalse);
          expect(ordinary.path, hasLength(2));
          expect(ordinary.path.first, ordinary.cardCenter);
          expect(ordinary.path.last.dy, ordinary.cardCenter.dy);
          expect(ordinary.path.last.dx, 0);
          expect(
            laneInkNear(1, ordinary.cardCenter.dy),
            isTrue,
            reason:
                'width ${size.width}: ordinary wire must reach the left edge',
          );
          expect(
            laneInkNear(ordinary.cardCenter.dx, ordinary.cardCenter.dy),
            isTrue,
            reason:
                'width ${size.width}: ordinary wire meets its card side-centre',
          );

          // The DIRECT aggregate wire: down from the card's bottom edge, then
          // right to the viewport's right edge.
          final direct = geometry.rightLanes.single;
          expect(direct.slot.direct, isTrue);
          expect(direct.path, hasLength(3));
          expect(direct.path[1].dx, direct.path.first.dx);
          expect(direct.path[1].dy, greaterThan(direct.path.first.dy));
          expect(direct.path[2].dy, direct.path[1].dy);
          expect(direct.path[2].dx, closeTo(size.width, 0.01));
          expect(
            laneInkNear(direct.path[1].dx, direct.path[1].dy),
            isTrue,
            reason: 'width ${size.width}: DIRECT knee must be inked',
          );
          expect(
            laneInkNear(size.width - 1, direct.path[2].dy),
            isTrue,
            reason:
                'width ${size.width}: DIRECT wire must reach the right edge',
          );

          // No header chains and no upward sprouts: every drawn bus point stays
          // at or below the circuit's top edge.
          for (final lane in [...geometry.leftLanes, ...geometry.rightLanes]) {
            expect(
              lane.path.every((p) => p.dy >= geometry.circuitTop),
              isTrue,
              reason: 'width ${size.width}: ${lane.slot.flow.name} rose upward',
            );
          }

          if (space && ratio == 2) {
            Future<ByteData> frame() async => (await tester.runAsync(() async {
              final snapshot = await boundary.toImage(pixelRatio: ratio);
              try {
                return await snapshot.toByteData(
                  format: ui.ImageByteFormat.rawRgba,
                );
              } finally {
                snapshot.dispose();
              }
            }))!;

            // Both the field and outside motes move. The white housing
            // stays solid in front of the side wires.
            await tester.pump(const Duration(milliseconds: 350));
            final later = await frame();
            int changes(Rect area) {
              var changed = 0;
              final pixels = Rect.fromPoints(
                area.topLeft * ratio,
                area.bottomRight * ratio,
              );
              for (
                var y = pixels.top.ceil();
                y < pixels.bottom.floor();
                y += 4
              ) {
                for (
                  var x = pixels.left.ceil();
                  x < pixels.right.floor();
                  x += 4
                ) {
                  final offset = (y * image.width + x) * 4;
                  if (raw.getUint32(offset) != later.getUint32(offset)) {
                    changed++;
                  }
                }
              }
              return changed;
            }

            final opening = PortalGlyph(gate).opening;
            expect(changes(opening.deflate(18)), greaterThan(40));
            expect(
              changes(
                Rect.fromLTRB(
                  gate.right + 4,
                  gate.top,
                  gate.right + 58,
                  gate.bottom - 20,
                ),
              ),
              greaterThan(40),
              reason: 'motes must escape the right rail',
            );
            for (final stroke in [
              Rect.fromLTRB(gate.left, gate.top, gate.right, opening.top),
              Rect.fromLTRB(gate.left, opening.top, opening.left, gate.bottom),
              Rect.fromLTRB(
                opening.right,
                opening.top,
                gate.right,
                gate.bottom,
              ),
            ]) {
              expect(changes(stroke.deflate(4)), 0);
            }
            // Capture outside the shared gate: even the static glow, floor
            // and subscription card must disappear when the window is hidden.
            final window = container.read(portalWindowVisualProvider.notifier);
            window.setVisible(false);
            await tester.pump();
            await tester.pump();
            final hidden = await frame();
            expect(
              hidden.buffer.asUint8List().any((byte) => byte != 0),
              isFalse,
            );
            window.setVisible(true);
            await tester.pump();
            await tester.pump();

            // Enter and leave an excluded SSID without clearing the run.
            container.read(currentSSIDProvider.notifier).value = 'Demo Wi-Fi';
            await tester.pump();
            await tester.pump();
            expect(find.byGlyph(AppGlyphs.wifiOff), findsOneWidget);
            expect(find.byMaterialUiTooltip('Suspended…'), findsOneWidget);
            expect(find.text('00:12:34'), findsOneWidget);
            expect(
              tester
                  .widget<PortalGatewayCore>(find.byType(PortalGatewayCore))
                  .suspended,
              isTrue,
            );
            expect(container.read(isStartProvider), isTrue);
            await capture('suspended');
            container.read(currentSSIDProvider.notifier).value = 'Home';
            await tester.pump();
            await tester.pump();
            expect(find.byGlyph(AppGlyphs.wifiOff), findsNothing);
            expect(find.byMaterialUiTooltip('Close portal'), findsOneWidget);
            expect(container.read(isStartProvider), isTrue);

            // Simulate the runtime going idle outside the dashboard. No fake
            // traffic should remain on the screen once the portal is off.
            container.read(runTimeProvider.notifier).value = null;
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 825));
            expect(spaceStage(tester).power, closeTo(.5, .001));
            await tester.pump(const Duration(milliseconds: 825));
            await tester.pump();
            expect(find.byMaterialUiTooltip('Open portal'), findsOneWidget);
            expect(find.text('00:00:00'), findsOneWidget);
            expect(find.byType(PortalPlanCard), findsOneWidget);
            expect(busPaint, findsNothing);
            expect(tester.getRect(find.byType(PortalGatewayCore)), gate);
            await capture('off');
          }
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
          await tester.pump(const Duration(milliseconds: 1));
        }
      },
    );
  }
}
