import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/hero.dart';
import 'package:fl_clash/views/dashboard/portal_gateway.dart';
import 'package:fl_clash/views/tutorial/portal_tutorial.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

class _RecordingCommonAction extends CommonAction {
  int toggles = 0;

  @override
  void toggleRunning() => toggles++;
}

class _OfflineProbe extends OutboundIpProbe {
  @override
  RoutedProbeState<String, IpInfo> build() => const RoutedProbeState({});

  @override
  void watch(String target) {}

  @override
  void unwatch(String target) {}
}

void main() {
  testWidgets('portal connect is focusable and reacts to TV select', (tester) async {
    tester.view.physicalSize = const Size(1200, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final profile = Profile.normal(url: 'https://example.invalid/tv-control');
    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
        panelLogoPathProvider.overrideWith((_, _) async => null),
        outboundIpProbeProvider.overrideWith(_OfflineProbe.new),
        commonActionProvider.overrideWith(_RecordingCommonAction.new),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: Mode.rule));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(
          locale: Locale('en'),
          child: Scaffold(body: HeroDashboard()),
        ),
      ),
    );
    await tester.pump();
    final gateway = find.byType(PortalGatewayCore);
    expect(gateway, findsOneWidget);
    final focusables = find.ancestor(of: gateway, matching: find.byType(Focus))
        .evaluate()
        .map((element) => element.widget)
        .whereType<Focus>()
        .where((widget) => widget.canRequestFocus)
        .toList();
    expect(focusables, isNotEmpty, reason: 'D-pad cannot reach a gesture alone');

    Focus.of(tester.element(gateway)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(
      (container.read(commonActionProvider.notifier) as _RecordingCommonAction)
          .toggles,
      1,
    );

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    final globe = find.byKey(tutorialKeys[TutorialTarget.modeLabel]!);
    expect(globe, findsOneWidget);
    final globeGlyph = find
        .descendant(of: globe, matching: find.byType(GlyphIcon))
        .first;
    Focus.of(tester.element(globeGlyph)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      navigator.canPop() ||
          container.read(currentPageLabelProvider) == PageLabel.proxies,
      isTrue,
      reason: 'TV select must open the Portals screen from the globe shortcut',
    );
    if (navigator.canPop()) navigator.pop();
    container.read(currentPageLabelProvider.notifier).toPage(PageLabel.dashboard);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
