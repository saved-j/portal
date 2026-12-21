import 'dart:async';
import 'dart:io';

import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/xray.dart' show PortalCoreResult;
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

const Profile _profile = Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://example.invalid/mode-switch-race',
  label: 'Switch race',
  autoUpdateDuration: Duration.zero,
);

class _DelayedApplySetupAction extends SetupAction {
  final List<bool> setRunningCalls = [];
  final Completer<void> applyEntered = Completer<void>();
  Completer<bool>? applyGate;
  Object? _intent;

  @override
  Object? get runIntent => _intent;

  @override
  Future<PortalCoreResult> pickMode(Mode mode, {bool ask = true}) async {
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
  }) async {
    if (!applyEntered.isCompleted) {
      applyEntered.complete();
    }
    final gate = applyGate;
    if (gate != null) {
      return gate.future;
    }
    return true;
  }

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    setRunningCalls.add(running);
    _intent = Object();
    ref.read(runTimeProvider.notifier).value = running ? 1000 : null;
    return true;
  }
}

ProviderContainer _makeContainer(_DelayedApplySetupAction setup) {
  final container = ProviderContainer(
    overrides: [
      profilesProvider.overrideWith(() => TestProfiles(const [_profile])),
      currentProfileIdProvider.overrideWithBuild((_, _) => 1),
      setupActionProvider.overrideWith(() => setup),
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
  addTearDown(container.dispose);
  globalState.container = container;
  container
      .read(patchClashConfigProvider.notifier)
      .update((state) => state.copyWith(mode: Mode.global));
  container
      .read(portalProfileSlotsProvider.notifier)
      .restore((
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
        ),
      );
  container.read(runTimeProvider.notifier).value = 5000;
  return container;
}

Future<void> _pumpSwitch(
  WidgetTester tester,
  ProviderContainer container,
) async {
  tester.view.physicalSize = const Size(500, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const TestApp(
        locale: Locale('en'),
        child: Scaffold(body: Center(child: PortalModeSwitch())),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets(
    'desktop Simple -> Network switch does not cancel a Start issued while applyProfile is in flight',
    (tester) async {
      final setup = _DelayedApplySetupAction()..applyGate = Completer<bool>();
      final container = _makeContainer(setup);
      await _pumpSwitch(tester, container);

      final networkLabel = find.text('Portal\nnetwork');
      expect(networkLabel, findsOneWidget);
      await tester.tap(networkLabel);
      await tester.pump();
      await setup.applyEntered.future.timeout(const Duration(seconds: 5));

      expect(setup.setRunningCalls, [false]);
      expect(container.read(patchClashConfigProvider).mode, Mode.rule);
      expect(container.read(runTimeProvider), isNull);

      // User immediately clicks Start while applyProfile is still running.
      await setup.setRunning(true);
      expect(container.read(runTimeProvider), isNotNull);

      // Finish applyProfile; the completed switch must NOT cancel the new Start.
      setup.applyGate!.complete(true);
      await tester.pumpAndSettle();

      expect(
        setup.setRunningCalls,
        [false, true],
        reason:
            'desktop already stopped the pre-switch run before applyProfile; a trailing setRunning(false) cancels a new Start',
      );
      expect(container.read(runTimeProvider), isNotNull);
    },
    skip: !(Platform.isWindows || Platform.isLinux || Platform.isMacOS),
  );

  testWidgets(
    'desktop Simple -> Network switch stops once and stays stopped when user does not restart',
    (tester) async {
      final setup = _DelayedApplySetupAction();
      final container = _makeContainer(setup);
      await _pumpSwitch(tester, container);

      final networkLabel = find.text('Portal\nnetwork');
      expect(networkLabel, findsOneWidget);
      await tester.tap(networkLabel);
      await tester.pumpAndSettle();

      expect(setup.setRunningCalls, [false]);
      expect(container.read(patchClashConfigProvider).mode, Mode.rule);
      expect(container.read(runTimeProvider), isNull);
    },
    skip: !(Platform.isWindows || Platform.isLinux || Platform.isMacOS),
  );
}
