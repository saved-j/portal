import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/core/xray_subscription.dart';
import 'package:fl_clash/common/system.dart' show system;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart' show HomeBackScopeContainer;
import 'package:fl_clash/plugins/xray.dart' show PortalCoreResult;
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/segmented_control.dart';
import 'package:fl_clash/ui/flag.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/dashboard/portal_stage.dart';
import 'package:fl_clash/views/dashboard/portal_visual_focus.dart';
import 'package:fl_clash/views/dashboard/widgets/auto_exclusion_tutorial.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

const Profile _profile = Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://example.invalid/mode-control',
  label: 'Mode control',
  autoUpdateDuration: Duration.zero,
);

Group _group() => const Group(
  type: GroupType.Selector,
  name: 'PORTAL',
  hidden: false,
  all: [Proxy(name: 'Server', type: 'ss')],
);

const _autoServers = <XrayServerConfig>[
  XrayServerConfig(
    name: '🇷🇺 Moscow',
    protocol: 'vless',
    port: 443,
    config: {},
  ),
  XrayServerConfig(
    name: '🇳🇱 Amsterdam',
    protocol: 'vless',
    port: 443,
    config: {},
  ),
];

/// Answers a mode switch the way the real setup action does, but without a core:
/// the mode is the only thing this test needs to see move.
class _RecordingSetupAction extends SetupAction {
  int picks = 0;
  final autoPingReapplies = <bool>[];

  @override
  Future<bool> reapplyPortalDocument() async {
    autoPingReapplies.add(ref.read(autoPingProvider).enabled);
    return true;
  }

  @override
  Future<PortalCoreResult> pickMode(Mode mode, {bool ask = true}) async {
    picks++;
    ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: mode));
    return const PortalCoreResult.ok();
  }

  @override
  Future<bool> applyProfile({
    bool silence = false,
    bool force = false,
    Future<void> Function()? preloadInvoke,
  }) async => true;

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async =>
      true;
}

ProviderContainer _container({
  required Mode mode,
  required bool engineAvailable,
  required bool xrayAvailable,
  List<XrayServerConfig>? servers,
  List<Override> overrides = const [],
}) {
  final container = ProviderContainer(
    overrides: [
      ...overrides,
      if (servers != null)
        xrayServersProvider.overrideWith((ref) async => servers),
      profilesProvider.overrideWith(() => TestProfiles(const [_profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => 1),
      setupActionProvider.overrideWith(_RecordingSetupAction.new),
      portalAvailabilityProvider.overrideWith(
        (ref) => (
          engine: (
            available: engineAvailable,
            strikes: const FeedStrikes(),
            reason: engineAvailable ? '' : 'portal-format-invalid',
          ),
          xray: (
            available: xrayAvailable,
            strikes: const FeedStrikes(),
            reason: xrayAvailable ? '' : 'portal-format-invalid',
          ),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  globalState.container = container;
  container
      .read(patchClashConfigProvider.notifier)
      .update((state) => state.copyWith(mode: mode));
  container.read(portalProfileSlotsProvider.notifier).restore((
    networkProfileId: 1,
    simpleProfileId: 1,
    simpleProfileFormat: SimplePortalFormat.xray,
    simpleProfileVariantId: null,
  ));
  container
      .read(appSettingProvider.notifier)
      .update(
        (state) => state.copyWith(
          portalPingRulesEnabled: false,
          portalPingXrayEnabled: false,
          portalSimpleIntroSeen: true,
        ),
      );
  return container;
}

Future<void> _pump(
  WidgetTester tester,
  ProviderContainer container, {
  Size size = const Size(450, 900),
  double textScale = 1,
  EdgeInsets padding = EdgeInsets.zero,
  Locale locale = const Locale('en'),
  bool showServers = false,
  bool space = false,
}) async {
  if (showServers) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: locale,
        child: Scaffold(
          body: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: Padding(
                padding: padding,
                child: showServers
                    ? const PortalVisualFocusScope(
                        child: Column(
                          children: [
                            PortalModeSwitch(),
                            Expanded(
                              child: PortalServerList(showFilterStrip: false),
                            ),
                          ],
                        ),
                      )
                    : space
                    ? const PortalSpaceScope(child: PortalModeSwitch())
                    : const PortalModeSwitch(),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Mark's Motorola: the phone width this control has to hold on.
const Size _motorola = Size(458, 900);

/// A narrow phone at the other end of the range.
const Size _narrow = Size(320, 900);

/// The dashboard's own side inset on those phones.
const EdgeInsets _phoneInset = EdgeInsets.symmetric(horizontal: 16);

/// The width one rendered label asks for, measured from the paragraph itself
/// so the test reads the type size and text scale the label actually drew.
double _labelLineWidth(WidgetTester tester, String label) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.text(label).first,
  );
  return paragraph.getMaxIntrinsicWidth(double.infinity);
}

/// What the selector has to be wide enough to hold: two equal segments, each
/// as wide as the wider label, plus the segmented control's own 4-pixel
/// padding on each side.
double _selectorContentWidth(WidgetTester tester, List<String> labels) {
  var widest = 0.0;
  for (final label in labels) {
    final width = _labelLineWidth(tester, label);
    if (width > widest) widest = width;
  }
  return widest * 2 + 8;
}

void main() {
  testWidgets('TV never opens the Simple intro automatically or by replay', (
    tester,
  ) async {
    system.setTVForTesting(true);
    addTearDown(() => system.setTVForTesting(false));
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    container.read(appSettingProvider.notifier).update(
      (settings) => settings.copyWith(portalSimpleIntroSeen: false),
    );
    await _pump(tester, container);
    await tester.pump();
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsNothing);
    expect(container.read(appSettingProvider).portalSimpleIntroSeen, isFalse);

    simpleIntroRequests.value++;
    await tester.pump();
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('first Simple-mode entry shows its independent intro', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    container
        .read(appSettingProvider.notifier)
        .update((settings) => settings.copyWith(portalSimpleIntroSeen: false));
    await _pump(tester, container, locale: const Locale('ru'));
    await tester.pump();
    expect(
      find.textContaining('🙋🏼‍♂️ Привет! Ты в Простом режиме.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('portal-simple-intro-close')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('closing the Simple intro persists only its own flag', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    container
        .read(appSettingProvider.notifier)
        .update(
          (settings) => settings.copyWith(
            portalSimpleIntroSeen: false,
            tutorialSeen: false,
          ),
        );
    await _pump(tester, container, locale: const Locale('ru'));
    await tester.tap(find.byKey(const ValueKey('portal-simple-intro-close')));
    await tester.pump();
    expect(container.read(appSettingProvider).portalSimpleIntroSeen, isTrue);
    expect(container.read(appSettingProvider).tutorialSeen, isFalse);
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, container, locale: const Locale('ru'));
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('opening lightning settings dismisses only the Simple intro', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    container
        .read(appSettingProvider.notifier)
        .update((settings) => settings.copyWith(portalSimpleIntroSeen: false));
    await _pump(tester, container, locale: const Locale('ru'));
    await tester.longPress(find.byKey(tutorialKeys[TutorialTarget.autoPing]!));
    await tester.pump();
    expect(container.read(appSettingProvider).portalSimpleIntroSeen, isTrue);
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('AUTO hold dismisses the intro and opens the exclusion editor', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    container
        .read(appSettingProvider.notifier)
        .update((settings) => settings.copyWith(portalSimpleIntroSeen: false));
    await _pump(tester, container, locale: const Locale('ru'));
    await tester.longPress(
      find.byKey(const ValueKey('portal-auto-exclusions-hold')),
    );
    await tester.pump();
    expect(container.read(appSettingProvider).portalSimpleIntroSeen, isTrue);
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsNothing);
    expect(find.byKey(const Key('auto-exclusion-tutorial-ok')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the Simple intro holds the shared overlay lease until closed or disposed', (tester) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    container
        .read(appSettingProvider.notifier)
        .update((settings) => settings.copyWith(portalSimpleIntroSeen: false));
    await _pump(tester, container, locale: const Locale('ru'));
    await tester.pump();
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsOneWidget);
    expect(PortalOverlayPause.instance.isPaused, isTrue);
    expect(PortalOverlayPause.instance.activeCount, 1);

    await tester.tap(find.byKey(const ValueKey('portal-simple-intro-close')));
    await tester.pump();
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsNothing);
    expect(PortalOverlayPause.instance.isPaused, isFalse);

    // Reopen by replay and tear the widget down without closing it: dispose
    // must release the lease instead of leaving it stale.
    simpleIntroRequests.value++;
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('portal-simple-intro')), findsOneWidget);
    expect(PortalOverlayPause.instance.isPaused, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    expect(PortalOverlayPause.instance.isPaused, isFalse);
    expect(PortalOverlayPause.instance.activeCount, 0);
  });

  testWidgets('the AUTO exclusion editor holds the shared overlay lease until dismissed or disposed', (tester) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
      servers: _autoServers,
    );
    await _pump(tester, container, showServers: true);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.longPress(
      find.byKey(const ValueKey('portal-auto-exclusions-hold')),
    );
    await tester.pump();
    expect(find.byKey(const Key('auto-exclusion-tutorial-ok')), findsOneWidget);
    expect(PortalOverlayPause.instance.isPaused, isTrue);
    expect(PortalOverlayPause.instance.activeCount, 1);

    await tester.tap(find.byKey(const Key('auto-exclusion-tutorial-ok')));
    await tester.pump();
    expect(find.byKey(const Key('auto-exclusion-tutorial-ok')), findsNothing);
    expect(PortalOverlayPause.instance.isPaused, isFalse);

    await tester.longPress(
      find.byKey(const ValueKey('portal-auto-exclusions-hold')),
    );
    await tester.pump();
    expect(find.byKey(const Key('auto-exclusion-tutorial-ok')), findsOneWidget);
    expect(PortalOverlayPause.instance.isPaused, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    expect(PortalOverlayPause.instance.isPaused, isFalse);
    expect(PortalOverlayPause.instance.activeCount, 0);
  });

  testWidgets(
    'AUTO draft greys and restores a row while the dashboard is paused, then OK saves',
    (tester) async {
      final container = _container(
        mode: Mode.global,
        engineAvailable: true,
        xrayAvailable: true,
        servers: _autoServers,
      );
      await _pump(tester, container, showServers: true);
      await tester.pump(const Duration(milliseconds: 350));
      const name = '🇳🇱 Amsterdam';
      final row = find.widgetWithText(ListTile, name);
      final check = find.byKey(const ValueKey('portal-auto-checkbox-$name'));
      final ok = find.byKey(autoExclusionTutorialOkKey);
      Color ink() => tester
          .renderObject<RenderParagraph>(find.text(name))
          .text
          .style!
          .color!;
      final original = ink();
      final grey = Theme.of(
        tester.element(row),
      ).colorScheme.onSurfaceVariant.withValues(alpha: .48);
      expect(original, isNot(grey));

      await tester.longPress(
        find.byKey(const ValueKey('portal-auto-exclusions-hold')),
      );
      await tester.pump();
      await tester.pump();
      expect(ok, findsOneWidget);
      // A foreground overlay pauses the decorative gate, not the widget's
      // interaction clock: its Riverpod row must repaint on every tap.
      expect(TickerMode.valuesOf(tester.element(row)).enabled, isTrue);
      for (final exclude in [true, false, true]) {
        await tester.tap(row);
        await tester.pump();
        expect(
          container.read(autoExclusionEditorProvider)!.excluded.contains(name),
          exclude,
        );
        expect(ink(), exclude ? grey : original);
        expect(tester.widget<Checkbox>(check).value, !exclude);
        expect(
          container.read(appSettingProvider).portalAutoExcludedNodes,
          isEmpty,
        );
        expect(ok, findsOneWidget);
        expect(PortalOverlayPause.instance.isPaused, isTrue);
      }

      await tester.tap(ok);
      await tester.pump();
      expect(ok, findsNothing);
      expect(check, findsNothing);
      expect(ink(), grey);
      expect(
        container.read(appSettingProvider).portalAutoExcludedNodes['1'],
        contains(name),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'AUTO editor saves unchecked server without blocking manual row',
    (tester) async {
      final container = _container(
        mode: Mode.global,
        engineAvailable: true,
        xrayAvailable: true,
        servers: _autoServers,
      );
      await _pump(tester, container, showServers: true);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.longPress(
        find.byKey(const ValueKey('portal-auto-exclusions-hold')),
      );
      await tester.pump();
      final ru = find.byKey(const ValueKey('portal-auto-checkbox-🇷🇺 Moscow'));
      final nl = find.byKey(
        const ValueKey('portal-auto-checkbox-🇳🇱 Amsterdam'),
      );
      expect(tester.widget<Checkbox>(ru).value, isFalse);
      expect(tester.widget<Checkbox>(nl).value, isTrue);
      await tester.tap(nl);
      await tester.pump();
      expect(tester.widget<Checkbox>(nl).value, isFalse);
      expect(
        container.read(appSettingProvider).portalAutoExcludedNodes,
        isEmpty,
      );
      await tester.tap(find.byKey(const Key('auto-exclusion-tutorial-ok')));
      await tester.pump();
      expect(
        container.read(appSettingProvider).portalAutoExcludedNodes['1'],
        containsAll(['🇷🇺 Moscow', '🇳🇱 Amsterdam']),
      );
      expect(find.text('🇳🇱 Amsterdam'), findsOneWidget);
      final row = tester.widget<ListTile>(
        find.widgetWithText(ListTile, '🇳🇱 Amsterdam'),
      );
      expect(row.onTap, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'AUTO editor row tap toggles checkbox without selecting the server',
    (tester) async {
      final selections = <String>[];
      final container = _container(
        mode: Mode.global,
        engineAvailable: true,
        xrayAvailable: true,
        servers: _autoServers,
        overrides: [
          xrayServerSelectionProvider.overrideWithValue((server) async {
            selections.add(server.name);
          }),
        ],
      );
      await _pump(tester, container, showServers: true);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.longPress(
        find.byKey(const ValueKey('portal-auto-exclusions-hold')),
      );
      await tester.pump();
      final ru = find.byKey(const ValueKey('portal-auto-checkbox-🇷🇺 Moscow'));
      final nl = find.byKey(
        const ValueKey('portal-auto-checkbox-🇳🇱 Amsterdam'),
      );
      expect(tester.widget<Checkbox>(ru).value, isFalse);
      expect(tester.widget<Checkbox>(nl).value, isTrue);
      final selectionBefore = container.read(portalSelectionProvider);
      final savedBefore = container
          .read(appSettingProvider)
          .portalAutoExcludedNodes;

      await tester.tap(find.widgetWithText(ListTile, '🇳🇱 Amsterdam'));
      await tester.pump();
      expect(tester.widget<Checkbox>(nl).value, isFalse);
      expect(
        container.read(autoExclusionEditorProvider)!.excluded,
        containsAll(<String>['🇷🇺 Moscow', '🇳🇱 Amsterdam']),
      );
      expect(selections, isEmpty);
      expect(container.read(portalSelectionProvider), selectionBefore);
      expect(
        container.read(appSettingProvider).portalAutoExcludedNodes,
        savedBefore,
      );

      await tester.tap(find.widgetWithText(ListTile, '🇷🇺 Moscow'));
      await tester.pump();
      expect(tester.widget<Checkbox>(ru).value, isTrue);
      expect(
        container.read(autoExclusionEditorProvider)!.excluded,
        isNot(contains('🇷🇺 Moscow')),
      );

      await tester.tap(nl);
      await tester.pump();
      expect(tester.widget<Checkbox>(nl).value, isTrue);
      expect(container.read(autoExclusionEditorProvider)!.excluded, isEmpty);

      await tester.tap(find.widgetWithText(ListTile, '🇷🇺 Moscow'));
      await tester.pump();
      expect(tester.widget<Checkbox>(ru).value, isFalse);
      expect(selections, isEmpty);
      await tester.tap(find.byKey(const Key('auto-exclusion-tutorial-ok')));
      await tester.pump();
      expect(container.read(appSettingProvider).portalAutoExcludedNodes['1'], [
        '🇷🇺 Moscow',
      ]);
      expect(container.read(autoExclusionEditorProvider), isNull);

      await tester.tap(find.widgetWithText(ListTile, '🇷🇺 Moscow'));
      await tester.pump();
      expect(selections, ['🇷🇺 Moscow']);
      expect(ru, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'Windows server rows render SVG flags and keep original selection',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final container = _container(
        mode: Mode.global,
        engineAvailable: true,
        xrayAvailable: true,
        servers: _autoServers,
      );
      await _pump(tester, container, showServers: true);
      await tester.pump(const Duration(milliseconds: 350));
      final flag = find.byWidgetPredicate(
        (widget) => widget is CountryFlag && widget.countryCode == 'RU',
      );
      expect(flag, findsOneWidget);
      final row = find.ancestor(of: flag, matching: find.byType(ListTile));
      expect(row, findsOneWidget);
      await tester.tap(row);
      await tester.pump();
      expect(container.read(portalSelectionProvider).xray, '🇷🇺 Moscow');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'AUTO-excluded server still selects manually after editor closes',
    (tester) async {
      final container = _container(
        mode: Mode.global,
        engineAvailable: true,
        xrayAvailable: true,
        servers: _autoServers,
      );
      await _pump(tester, container, showServers: true);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.longPress(
        find.byKey(const ValueKey('portal-auto-exclusions-hold')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('auto-exclusion-tutorial-ok')));
      await tester.pump();
      expect(container.read(appSettingProvider).portalAutoExcludedNodes['1'], [
        '🇷🇺 Moscow',
      ]);
      expect(find.byKey(const Key('auto-exclusion-tutorial-ok')), findsNothing);

      await tester.tap(find.widgetWithText(ListTile, '🇷🇺 Moscow'));
      await tester.pump();
      expect(container.read(portalSelectionProvider).xray, '🇷🇺 Moscow');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('Back discards draft only after No in the save question', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
      servers: _autoServers,
    );
    await _pump(tester, container, showServers: true);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.longPress(
      find.byKey(const ValueKey('portal-auto-exclusions-hold')),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('portal-auto-checkbox-🇳🇱 Amsterdam')),
    );
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Save the changes?'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('auto-exclusion-tutorial-back-discard')),
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const Key('auto-exclusion-tutorial-ok')), findsNothing);
    expect(container.read(appSettingProvider).portalAutoExcludedNodes, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'Android dashboard Back asks about AUTO draft before minimizing',
    (tester) async {
      system.setAndroidForTesting(true);
      addTearDown(() => system.setAndroidForTesting(null));
      final container = _container(
        mode: Mode.global,
        engineAvailable: true,
        xrayAvailable: true,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            child: HomeBackScopeContainer(
              isTV: false,
              child: Scaffold(body: PortalModeSwitch()),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.longPress(
        find.byKey(const ValueKey('portal-auto-exclusions-hold')),
      );
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Save the changes?'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('auto-exclusion-tutorial-back-discard')),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('auto-exclusion-tutorial-ok')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Space segments switch in both directions and report the active mode',
    (tester) async {
      final container = _container(
        mode: Mode.rule,
        engineAvailable: true,
        xrayAvailable: true,
      );
      await _pump(tester, container, space: true);
      final toggle = find.byKey(tutorialKeys[TutorialTarget.modeSwitch]!);
      for (final expected in [true, false]) {
        expect(tester.widget<SegmentedControl<bool>>(toggle).value, expected);
        await tester.tap(
          find.text(expected ? 'Simple\nmode' : 'Portal\nnetwork'),
        );
        await tester.pumpAndSettle();
        expect(
          container.read(patchClashConfigProvider).mode,
          expected ? Mode.global : Mode.rule,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final (locale, simple, network) in const [
    (Locale('en'), 'Simple\nmode', 'Portal\nnetwork'),
    (Locale('ru'), 'Простой\nрежим', 'Сеть\nпорталов'),
  ]) {
    for (final size in const [_motorola, _narrow, Size(1280, 800)]) {
      testWidgets(
        'Space segments and actions fit at 1x to 3x in $locale at ${size.width}',
        (tester) async {
          final container = _container(
            mode: Mode.rule,
            engineAvailable: true,
            xrayAvailable: true,
          );
          for (final scale in [1.0, 2.0, 3.0]) {
            await _pump(
              tester,
              container,
              space: true,
              size: size,
              textScale: scale,
              padding: _phoneInset,
              locale: locale,
            );
            // Finish interpolating the previous segment label size.
            await tester.pump(const Duration(milliseconds: 250));
            final toggle = tester.getRect(
              find.byKey(tutorialKeys[TutorialTarget.modeSwitch]!),
            );
            final globe = tester.getRect(
              find.byKey(tutorialKeys[TutorialTarget.globe]!),
            );
            final bolt = tester.getRect(
              find.byKey(tutorialKeys[TutorialTarget.autoPing]!),
            );
            expect(toggle.left, greaterThanOrEqualTo(_phoneInset.left));
            if (size == _narrow) {
              expect(toggle.bottom, lessThanOrEqualTo(globe.top));
            } else {
              expect(toggle.right, lessThanOrEqualTo(globe.left));
            }
            expect(find.descendant(
              of: find.byType(PortalModeSwitch),
              matching: find.byType(IconButton),
            ), findsNWidgets(3));
            expect(globe.right, lessThanOrEqualTo(bolt.left));
            expect(bolt.right, closeTo(size.width - _phoneInset.right, 2));
            expect(find.byType(Switch), findsNothing);
            for (final label in [simple, network]) {
              expect(
                tester
                    .renderObject<RenderParagraph>(find.text(label))
                    .didExceedMaxLines,
                isFalse,
              );
            }
            expect(tester.takeException(), isNull);
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(milliseconds: 1));
        },
      );
    }
  }

  testWidgets('mode control is the access segmented control, not a switch', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    await _pump(tester, container);

    expect(find.byType(SegmentedControl<bool>), findsOneWidget);
    expect(find.text('Simple\nmode'), findsOneWidget);
    expect(find.text('Portal\nnetwork'), findsOneWidget);
    expect(
      find.byType(Switch),
      findsNothing,
      reason: 'The green power switch must be gone from the mode control.',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the same segmented control holds at desktop and mobile widths', (
    tester,
  ) async {
    for (final size in const [Size(450, 900), Size(1280, 800)]) {
      final container = _container(
        mode: Mode.rule,
        engineAvailable: true,
        xrayAvailable: true,
      );
      await _pump(tester, container, size: size);

      expect(find.byType(SegmentedControl<bool>), findsOneWidget);
      expect(find.text('Simple\nmode'), findsOneWidget);
      expect(find.text('Portal\nnetwork'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Width: $size');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('the selector hugs its labels instead of a fixed 360 width', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.rule,
      engineAvailable: true,
      xrayAvailable: true,
    );
    await _pump(tester, container, size: const Size(800, 800));

    final control = find.byType(SegmentedControl<bool>);
    final width = tester.getSize(control).width;
    // The old fixed 360-pixel cap is gone: the control sizes to its two labels.
    expect(
      width,
      isNot(closeTo(360, 1.0)),
      reason: 'the mode selector must not be a fixed 360-pixel expansion',
    );
    // And it does not stretch to fill the ~700 px the row leaves for it.
    expect(width, lessThan(500));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('each label wraps to two lines at 3x text scale', (tester) async {
    final container = _container(
      mode: Mode.rule,
      engineAvailable: true,
      xrayAvailable: true,
    );
    await _pump(tester, container, size: const Size(800, 800), textScale: 3);

    final portal = tester.widget<Text>(find.text('Portal\nnetwork').first);
    final simple = tester.widget<Text>(find.text('Simple\nmode').first);
    expect(portal.maxLines, 2);
    expect(portal.softWrap, isTrue);
    expect(simple.maxLines, 2);

    // Two wrapped lines grow the control instead of cropping the second line.
    final height = tester.getSize(find.byType(SegmentedControl<bool>)).height;
    expect(height, greaterThan(44));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'mode actions remain pinned to the right inside the phone inset',
    (tester) async {
      final container = _container(
        mode: Mode.rule,
        engineAvailable: true,
        xrayAvailable: true,
      );
      const size = Size(458, 900);
      const inset = 16.0;
      await _pump(
        tester,
        container,
        size: size,
        padding: const EdgeInsets.symmetric(horizontal: inset),
      );
      final bolt = tester.getRect(
        find.byKey(tutorialKeys[TutorialTarget.autoPing]!),
      );
      expect(
        bolt.right,
        closeTo(size.width - inset, 2),
        reason: 'Globe stays left; sorting and bolt stay pinned right',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'mode captions keep their words but break into two smaller lines',
    (tester) async {
      final container = _container(
        mode: Mode.rule,
        engineAvailable: true,
        xrayAvailable: true,
      );
      await _pump(
        tester,
        container,
        size: const Size(458, 900),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      );
      for (final label in const ['Simple\nmode', 'Portal\nnetwork']) {
        final caption = find.text(label);
        expect(caption, findsOneWidget);
        final style = tester.widget<AnimatedDefaultTextStyle>(
          find
              .ancestor(
                of: caption,
                matching: find.byType(AnimatedDefaultTextStyle),
              )
              .first,
        );
        expect(style.style.fontSize, lessThan(15));
        final paragraph = tester.renderObject<RenderParagraph>(caption);
        expect(paragraph.didExceedMaxLines, isFalse);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('both mode labels fit at 1x, 2x and 3x on phone widths', (
    tester,
  ) async {
    for (final size in const [_narrow, _motorola]) {
      for (final scale in const [1.0, 2.0, 3.0]) {
        final container = _container(
          mode: Mode.rule,
          engineAvailable: true,
          xrayAvailable: true,
        );
        await _pump(
          tester,
          container,
          size: size,
          padding: _phoneInset,
          textScale: scale,
        );
        for (final label in const ['Simple\nmode', 'Portal\nnetwork']) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(label).first,
          );
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: '$label is clipped at width ${size.width} scale $scale',
          );
        }
        expect(
          tester.takeException(),
          isNull,
          reason: 'width ${size.width} scale $scale',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      }
    }
  });

  testWidgets(
    'the globe sits against the selector and sorting with the bolt stay right',
    (tester) async {
      for (final scale in const [1.0, 3.0]) {
        final container = _container(
          mode: Mode.rule,
          engineAvailable: true,
          xrayAvailable: true,
        );
        await _pump(
          tester,
          container,
          size: _motorola,
          padding: _phoneInset,
          textScale: scale,
        );

        final selector = tester.getRect(find.byType(SegmentedControl<bool>));
        final globe = tester.getRect(
          find.byKey(tutorialKeys[TutorialTarget.globe]!),
        );
        final sort = tester.getRect(
          find.byWidgetPredicate(
            (widget) =>
                widget is IconButton &&
                widget.key == null &&
                widget.tooltip != null,
          ),
        );
        final bolt = tester.getRect(
          find.byKey(tutorialKeys[TutorialTarget.autoPing]!),
        );

        expect(
          selector.left,
          closeTo(_phoneInset.left, 1),
          reason: 'scale $scale: the selector starts at the inset',
        );
        expect(
          globe.left - selector.right,
          inInclusiveRange(0, 12),
          reason: 'scale $scale: the globe belongs against the selector',
        );
        expect(
          sort.left,
          greaterThanOrEqualTo(globe.right),
          reason: 'scale $scale: sorting stays right of the globe',
        );
        expect(
          bolt.right,
          closeTo(_motorola.width - _phoneInset.right, 1),
          reason: 'scale $scale: the bolt keeps the row edge',
        );
        expect(
          sort.right,
          lessThanOrEqualTo(bolt.left + 0.5),
          reason: 'scale $scale: sorting is the control before the bolt',
        );
        expect(tester.takeException(), isNull, reason: 'scale $scale');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      }
    },
  );

  testWidgets('the Russian labels fit at every text scale', (tester) async {
    for (final scale in const [1.0, 2.0, 3.0]) {
      final container = _container(
        mode: Mode.rule,
        engineAvailable: true,
        xrayAvailable: true,
      );
      await _pump(
        tester,
        container,
        size: _motorola,
        padding: _phoneInset,
        textScale: scale,
        locale: const Locale('ru'),
      );
      for (final label in const ['Простой\nрежим', 'Сеть\nпорталов']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label).first,
        );
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: '$label is clipped at scale $scale',
        );
      }
      expect(tester.takeException(), isNull, reason: 'scale $scale');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('the globe shortcut exists only in Portal network', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    await _pump(tester, container);
    expect(find.byKey(tutorialKeys[TutorialTarget.globe]!), findsNothing);
    final auto = find.byKey(const ValueKey('portal-xray-auto'));
    expect(auto, findsOneWidget);
    final autoRect = tester.getRect(auto);

    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));
    await tester.pump();
    expect(find.byKey(tutorialKeys[TutorialTarget.globe]!), findsOneWidget);
    expect(auto, findsNothing);
    final globeRect = tester.getRect(
      find.byKey(tutorialKeys[TutorialTarget.globe]!),
    );
    expect(globeRect, autoRect,
        reason: 'the globe alone occupies the AUTO slot in network mode');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('AUTO toggle leaves an enabled ping schedule running', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    container.read(autoPingProvider.notifier).setEnabled(true);
    await _pump(tester, container);
    container.read(runTimeProvider.notifier).value = 1;
    final setup =
        container.read(setupActionProvider.notifier) as _RecordingSetupAction;
    expect(
      container.read(appSettingProvider).portalXrayAutoSelectEnabled,
      isFalse,
    );
    expect(tester.widget<Text>(find.text('Auto')).style!.shadows, isEmpty);
    await tester.tap(find.byKey(const ValueKey('portal-xray-auto')));
    await tester.pump();
    expect(
      container.read(appSettingProvider).portalXrayAutoSelectEnabled,
      isTrue,
    );
    expect(container.read(autoPingProvider).enabled, isTrue);
    await tester.tap(find.byKey(const ValueKey('portal-xray-auto')));
    await tester.pump();
    expect(
      container.read(appSettingProvider).portalXrayAutoSelectEnabled,
      isFalse,
    );
    expect(container.read(autoPingProvider).enabled, isTrue);
    expect(setup.autoPingReapplies, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('AUTO and the ping period are independent controls', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    await _pump(tester, container);
    container.read(runTimeProvider.notifier).value = 1;
    final setup =
        container.read(setupActionProvider.notifier) as _RecordingSetupAction;
    Text autoLabel() => tester.widget<Text>(find.text('Auto'));
    expect(autoLabel().style!.shadows, isEmpty);
    expect(container.read(portalSortProvider), PortalSort.subscription);
    await tester.tap(find.byKey(const ValueKey('portal-xray-auto')));
    await tester.pump();
    expect(container.read(appSettingProvider).portalPingXrayEnabled, isTrue);
    expect(
      container.read(appSettingProvider).portalXrayAutoSelectEnabled,
      isTrue,
    );
    expect(container.read(autoPingProvider).enabled, isTrue);
    expect(container.read(portalSortProvider), PortalSort.ping);
    expect(
      container.read(appSettingProvider).portalSortXray,
      PortalSort.ping.name,
    );
    expect(autoLabel().style!.color, const Color(0xFF00F5A0));
    expect(find.byKey(const Key('auto-fastest-shimmer')), findsOneWidget);
    expect(container.read(appSettingProvider).portalPingRulesEnabled, isFalse);
    expect(setup.autoPingReapplies, [true]);

    container.read(portalSortProvider.notifier).cycle();
    expect(container.read(portalSortProvider), PortalSort.alphabet);
    await tester.longPress(find.byKey(const ValueKey('portal-test-all')));
    await tester.pump(const Duration(milliseconds: 350));
    tester.widget<Slider>(find.byType(Slider)).onChanged!(0);
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).portalPingXrayEnabled, isFalse);
    expect(
      container.read(appSettingProvider).portalXrayAutoSelectEnabled,
      isFalse,
    );
    expect(container.read(autoPingProvider).enabled, isFalse);
    expect(container.read(portalSortProvider), PortalSort.alphabet);
    expect(autoLabel().style!.shadows, isEmpty);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();
    expect(setup.autoPingReapplies, [true, false]);

    // Moving away from Off resumes measurements without re-enabling AUTO.
    await tester.longPress(find.byKey(const ValueKey('portal-test-all')));
    await tester.pump(const Duration(milliseconds: 350));
    tester.widget<Slider>(find.byType(Slider)).onChanged!(4);
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).portalPingXrayEnabled, isTrue);
    expect(
      container.read(appSettingProvider).portalXrayAutoSelectEnabled,
      isFalse,
    );
    expect(container.read(portalSortProvider), PortalSort.alphabet);
    expect(autoLabel().style!.shadows, isEmpty);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('portal-xray-auto')));
    await tester.pump();
    expect(container.read(appSettingProvider).portalPingXrayEnabled, isTrue);
    expect(
      container.read(appSettingProvider).portalXrayAutoSelectEnabled,
      isTrue,
    );
    expect(container.read(portalSortProvider), PortalSort.ping);
    await tester.tap(find.byKey(const ValueKey('portal-xray-auto')));
    await tester.pump();
    expect(container.read(appSettingProvider).portalPingXrayEnabled, isTrue);
    expect(
      container.read(appSettingProvider).portalXrayAutoSelectEnabled,
      isFalse,
    );
    expect(autoLabel().style!.shadows, isEmpty);
    expect(setup.autoPingReapplies, [true, false, true]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an unavailable Portal network refuses instead of moving', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: false,
      xrayAvailable: true,
    );
    await _pump(tester, container);

    await tester.tap(find.text('Portal\nnetwork'));
    await tester.pump();

    expect(container.read(patchClashConfigProvider).mode, Mode.global);
    expect(
      (container.read(setupActionProvider.notifier) as _RecordingSetupAction)
          .picks,
      0,
    );
    expect(find.byType(SegmentedControl<bool>), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('an available Portal network still switches directly', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    await _pump(tester, container);

    await tester.tap(find.text('Portal\nnetwork'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    expect(
      (container.read(setupActionProvider.notifier) as _RecordingSetupAction)
          .picks,
      1,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('the segmented switch still fires the tutorial mode event', (
    tester,
  ) async {
    final container = _container(
      mode: Mode.global,
      engineAvailable: true,
      xrayAvailable: true,
    );
    TutorialBus.last.value = null;
    addTearDown(() => TutorialBus.last.value = null);
    await _pump(tester, container);

    await tester.tap(find.text('Portal\nnetwork'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(container.read(patchClashConfigProvider).mode, Mode.rule);
    expect(
      TutorialBus.last.value,
      TutorialEvent.modeChanged,
      reason: 'The tour completes its first step on this exact event.',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  test(
    'Portals leaves navigation in Simple and the screen returns to Dashboard',
    () {
      navigationPort = navigation;
      addTearDown(() => navigationPort = null);
      final container = ProviderContainer(
        overrides: [
          initProvider.overrideWithBuild((_, _) => true),
          profilesProvider.overrideWith(() => TestProfiles(const [_profile])),
          currentGroupsStateProvider.overrideWithValue(
            GroupsState(value: [_group()]),
          ),
          viewSizeProvider.overrideWithBuild((_, _) => const Size(450, 900)),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container.listen(currentNavigationItemsStateProvider, (_, _) {});
      container.listen(shownPageLabelProvider, (_, _) {});

      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      List<PageLabel> labels() => container
          .read(currentNavigationItemsStateProvider)
          .value
          .map((item) => item.label)
          .toList();
      expect(labels(), contains(PageLabel.proxies));
      container
          .read(currentPageLabelProvider.notifier)
          .toPage(PageLabel.proxies);
      expect(container.read(shownPageLabelProvider), PageLabel.proxies);

      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.global));
      expect(labels(), isNot(contains(PageLabel.proxies)));
      expect(
        container.read(shownPageLabelProvider),
        PageLabel.dashboard,
        reason:
            'A hidden destination must not leave the owner on a blank page.',
      );

      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      expect(labels(), contains(PageLabel.proxies));
    },
  );

  testWidgets('each rendered mode line clears both rounded cell edges', (
    tester,
  ) async {
    for (final (locale, labels) in [
      (const Locale('en'), const ['Simple\nmode', 'Portal\nnetwork']),
      (const Locale('ru'), const ['Простой\nрежим', 'Сеть\nпорталов']),
    ]) {
      final container = _container(
        mode: Mode.rule,
        engineAvailable: true,
        xrayAvailable: true,
      );
      await _pump(
        tester,
        container,
        size: _motorola,
        padding: _phoneInset,
        locale: locale,
      );
      final selector = tester.getRect(find.byType(SegmentedControl<bool>));
      final cellWidth = (selector.width - 8) / 2;
      for (var index = 0; index < labels.length; index++) {
        final label = labels[index];
        final finder = find.text(label).first;
        final paragraph = tester.renderObject<RenderParagraph>(finder);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: label.length),
        );
        expect(boxes, isNotEmpty);
        final origin = tester.getTopLeft(finder);
        final glyphLeft =
            origin.dx +
            boxes.map((box) => box.left).reduce((a, b) => a < b ? a : b);
        final glyphRight =
            origin.dx +
            boxes.map((box) => box.right).reduce((a, b) => a > b ? a : b);
        final cellLeft = selector.left + 4 + cellWidth * index;
        final cellRight = cellLeft + cellWidth;
        expect(
          glyphLeft - cellLeft,
          greaterThanOrEqualTo(6),
          reason: '$locale / $label: left side of the compact pill crowds the text',
        );
        expect(
          cellRight - glyphRight,
          greaterThanOrEqualTo(6),
          reason: '$locale / $label: right side of the compact pill crowds the text',
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets(
    'RU mode selector keeps whole words legible in the compact row',
    (tester) async {
      final container = _container(
        mode: Mode.rule,
        engineAvailable: true,
        xrayAvailable: true,
      );
      await _pump(
        tester,
        container,
        size: _motorola,
        padding: _phoneInset,
        locale: const Locale('ru'),
      );

      const labels = ['Простой\nрежим', 'Сеть\nпорталов'];

      // Only the globe, sort and lightning reserve space beside the selector.
      const gap = 4.0;
      final available =
          _motorola.width -
          _phoneInset.left -
          _phoneInset.right -
          3 * kMinInteractiveDimension -
          gap;
      final selector = tester.getRect(find.byType(SegmentedControl<bool>));
      expect(
        selector.width,
        closeTo(
          (_selectorContentWidth(tester, labels) + 4 * 11) * 1.25 > available
              ? available
              : (_selectorContentWidth(tester, labels) + 4 * 11) * 1.25,
          1.0,
        ),
        reason:
            'the selector uses the rendered lines plus comfort, capped by the row',
      );
      expect(selector.width, lessThanOrEqualTo(available));
      expect(
        selector.left,
        closeTo(_phoneInset.left, 1.0),
        reason: 'the selector keeps the left inset',
      );

      // Whole words even when the compact row fits the Russian font below 14.
      for (final label in labels) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label).first,
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: '$label clipped');
        final style = tester.widget<AnimatedDefaultTextStyle>(
          find
              .ancestor(
                of: find.text(label).first,
                matching: find.byType(AnimatedDefaultTextStyle),
              )
              .first,
        );
        expect(
          style.style.fontSize,
          greaterThanOrEqualTo(11),
          reason: '$label must remain readable in the compact 1x row',
        );
      }

      // The globe stays glued to the selector; sorting and the bolt stay put.
      final globe = tester.getRect(
        find.byKey(tutorialKeys[TutorialTarget.globe]!),
      );
      final sort = tester.getRect(
        find.byWidgetPredicate(
          (widget) =>
              widget is IconButton &&
              widget.key == null &&
              widget.tooltip != null,
        ),
      );
      final bolt = tester.getRect(
        find.byKey(tutorialKeys[TutorialTarget.autoPing]!),
      );
      expect(
        globe.left - selector.right,
        closeTo(gap, 1.0),
        reason: 'the globe belongs against the selector',
      );
      expect(
        sort.left,
        greaterThanOrEqualTo(globe.right),
        reason: 'sorting stays right of the globe',
      );
      expect(
        bolt.right,
        closeTo(_motorola.width - _phoneInset.right, 1.0),
        reason: 'the bolt keeps the row edge',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'the selector adds one quarter of comfort room after the rounded-cell insets',
    (tester) async {
      for (final scale in const [1.0, 2.0, 3.0]) {
        final container = _container(
          mode: Mode.rule,
          engineAvailable: true,
          xrayAvailable: true,
        );
        // The row is wide enough that measured glyphs plus corner clearance
        // can grow by the owner's additional quarter without hitting its cap.
        await _pump(
          tester,
          container,
          size: const Size(1200, 800),
          textScale: scale,
        );

        final width = tester.getSize(find.byType(SegmentedControl<bool>)).width;
        final content = _selectorContentWidth(tester, const [
          'Simple\nmode',
          'Portal\nnetwork',
        ]);
        expect(
          width,
          greaterThanOrEqualTo(content - 0.5),
          reason: 'scale $scale: narrower than the two labels it holds',
        );
        expect(
          width,
          closeTo((content + 4 * 11) * 1.25, 1.0),
          reason: 'scale $scale: grow the legible selector by another quarter',
        );
        expect(
          width,
          isNot(closeTo(360, 1.0)),
          reason: 'scale $scale: the selector is not a fixed 360-pixel width',
        );
        expect(tester.takeException(), isNull, reason: 'scale $scale');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      }
    },
  );

  testWidgets('the two-line labels center their ink in the pill', (
    tester,
  ) async {
    for (final (locale, labels) in [
      (const Locale('en'), const ['Simple\nmode', 'Portal\nnetwork']),
      (const Locale('ru'), const ['Простой\nрежим', 'Сеть\nпорталов']),
    ]) {
      for (final scale in const [1.0, 2.0, 3.0]) {
        final container = _container(
          mode: Mode.rule,
          engineAvailable: true,
          xrayAvailable: true,
        );
        await _pump(
          tester,
          container,
          size: _motorola,
          padding: _phoneInset,
          textScale: scale,
          locale: locale,
        );
        final selector = tester.getRect(find.byType(SegmentedControl<bool>));
        for (final label in labels) {
          final finder = find.text(label).first;
          // A forced line height adds leading the platform draws below the
          // glyphs, so a two-line label's ink sits toward the top of its pill.
          // The label must keep the natural line height and let the Center
          // above center the ink itself, on every platform.
          final style = tester.widget<AnimatedDefaultTextStyle>(
            find
                .ancestor(
                  of: finder,
                  matching: find.byType(AnimatedDefaultTextStyle),
                )
                .first,
          );
          expect(
            style.style.height,
            isNull,
            reason:
                '$locale / $label @ scale $scale: the label must not force '
                'a line height, or its ink will not center on Android',
          );

          // The label's own box must sit centered in its pill cell; the forced
          // height was what pushed the visible glyphs off that center.
          final labelRect = tester.getRect(finder);
          final cellTop = selector.top + 4;
          final cellBottom = selector.bottom - 4;
          expect(
            labelRect.top - cellTop,
            closeTo(cellBottom - labelRect.bottom, 1.5),
            reason:
                '$locale / $label @ scale $scale: the label box is not '
                'vertically centered in its cell (top gap '
                '${labelRect.top - cellTop}, bottom gap '
                '${cellBottom - labelRect.bottom})',
          );
        }
        expect(tester.takeException(), isNull, reason: '$locale scale $scale');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      }
    }
  });

  testWidgets(
    'Simple X-Ray balancer row shows protocol instead of FASTEST MEMBER',
    (tester) async {
      const balancer = XrayServerConfig(
        name: 'Auto balancer',
        protocol: 'vless',
        port: 443,
        config: {
          'outbounds': [
            {'tag': 'node-a', 'protocol': 'vless', 'settings': {}},
            {'tag': 'node-b', 'protocol': 'vless', 'settings': {}},
            {'tag': 'direct', 'protocol': 'freedom'},
          ],
          'routing': {
            'rules': [
              {'type': 'field', 'balancerTag': 'bal'},
            ],
            'balancers': [
              {
                'tag': 'bal',
                'selector': ['node-'],
              },
            ],
          },
        },
      );
      final container = _container(
        mode: Mode.global,
        engineAvailable: true,
        xrayAvailable: true,
        servers: const [balancer],
        overrides: [
          portalNoteIndexProvider.overrideWith(
            (ref) async => const PortalNoteIndex.empty(),
          ),
        ],
      );
      await _pump(tester, container, showServers: true);
      await tester.pump(const Duration(milliseconds: 350));
      final row = find.widgetWithText(ListTile, 'Auto balancer');
      expect(row, findsOneWidget);
      expect(find.text('FASTEST MEMBER'), findsNothing);
      final badge = find.descendant(of: row, matching: find.text('VLESS'));
      expect(badge, findsOneWidget);
      expect(
        tester.getCenter(badge).dx,
        greaterThan(tester.getCenter(row).dx),
        reason: 'The protocol is the row\'s right-side label.',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('Portal network row keeps its protocol label', (tester) async {
    final container = _container(
      mode: Mode.rule,
      engineAvailable: true,
      xrayAvailable: true,
      overrides: [
        portalNoteIndexProvider.overrideWith(
          (ref) async => const PortalNoteIndex.empty(),
        ),
      ],
    );
    container.listen(groupsProvider, (_, _) {});
    container.read(groupsProvider.notifier).value = [
      const Group(
        type: GroupType.Selector,
        name: 'PORTAL',
        hidden: false,
        all: [Proxy(name: 'Network node', type: 'vless')],
      ),
    ];
    container.read(runTimeProvider.notifier).value = 1;
    await _pump(tester, container, showServers: true);
    await tester.pump(const Duration(milliseconds: 350));
    final row = find.widgetWithText(ListTile, 'Network node');
    expect(row, findsOneWidget);
    expect(find.text('FASTEST MEMBER'), findsNothing);
    final badge = find.descendant(of: row, matching: find.text('VLESS'));
    expect(badge, findsOneWidget);
    expect(
      tester.getCenter(badge).dx,
      greaterThan(tester.getCenter(row).dx),
      reason: 'The protocol is the row\'s right-side label.',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'PortalModeSwitch rehydrates availability when visual gate resumes on the same profile',
    (tester) async {
      final available = ValueNotifier<bool>(false);
      addTearDown(available.dispose);
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(() => TestProfiles(const [_profile])),
          currentProfileIdProvider.overrideWithBuild((_, _) => 1),
          setupActionProvider.overrideWith(_RecordingSetupAction.new),
          portalAvailabilityProvider.overrideWith((ref) {
            final ok = available.value;
            return (
              engine: (
                available: ok,
                strikes: const FeedStrikes(),
                reason: ok ? '' : 'portal-format-pending',
              ),
              xray: (
                available: ok,
                strikes: const FeedStrikes(),
                reason: ok ? '' : 'portal-format-pending',
              ),
            );
          }),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      container
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith(mode: Mode.rule));
      container.read(portalProfileSlotsProvider.notifier).restore((
        networkProfileId: 1,
        simpleProfileId: 1,
        simpleProfileFormat: SimplePortalFormat.xray,
        simpleProfileVariantId: null,
      ));
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) => state.copyWith(
              portalPingRulesEnabled: false,
              portalPingXrayEnabled: false,
              portalSimpleIntroSeen: true,
            ),
          );

      await _pump(tester, container, locale: const Locale('en'));
      await tester.pump(const Duration(milliseconds: 50));
      final tooltipBefore = tester
          .widgetList<Tooltip>(find.byType(Tooltip))
          .map((t) => t.message ?? '')
          .join('\n');
      expect(tooltipBefore, contains('portal-format-pending'));

      // Pause the visual gate (TickerMode(false)) and flip availability while paused.
      final pause = PortalOverlayPause.instance.acquire();
      await tester.pump();
      available.value = true;
      container.invalidate(portalAvailabilityProvider);
      await tester.pump();

      // Resume the visual gate without changing currentProfileIdProvider.
      pause.release();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final tooltipAfter = tester
          .widgetList<Tooltip>(find.byType(Tooltip))
          .map((t) => t.message ?? '')
          .join('\n');
      expect(tooltipAfter, isNot(contains('portal-format-pending')));
      await tester.tap(find.text('Simple\nmode'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(container.read(patchClashConfigProvider).mode, Mode.global);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );
}
