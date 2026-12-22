import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/core/portal_feed.dart' show FeedStrikes;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/plugins/xray.dart' show PortalCoreResult;
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/dashboard/portal_controls.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/tutorial/tutorial_bus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

const _profileA = Profile(
  id: 1,
  type: ProfileType.url,
  url: 'https://example.invalid/missing-profile-a',
  label: 'Profile A',
  autoUpdateDuration: Duration.zero,
);

const _profileB = Profile(
  id: 2,
  type: ProfileType.url,
  url: 'https://example.invalid/missing-profile-b',
  label: 'Profile B',
  autoUpdateDuration: Duration.zero,
);

const _missingBodyRu =
    'Для этого режима не назначен профиль. Перейти к списку подписок?';

class _RecordingSetupAction extends SetupAction {
  int picks = 0;
  int applies = 0;
  final setRunningCalls = <bool>[];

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
  }) async {
    applies++;
    return true;
  }

  @override
  Future<bool> setRunning(bool running, {bool initialize = false}) async {
    setRunningCalls.add(running);
    ref.read(runTimeProvider.notifier).value = running ? 1000 : null;
    return true;
  }
}

ProviderContainer _container({
  required _RecordingSetupAction setup,
  required Mode mode,
  required int? networkProfileId,
  required int? simpleProfileId,
  SimplePortalFormat? simpleProfileFormat,
  required bool engineAvailable,
  required bool xrayAvailable,
  String engineReason = '',
  String xrayReason = '',
}) {
  final container = ProviderContainer(
    overrides: [
      initProvider.overrideWithBuild((_, _) => true),
      profilesProvider.overrideWith(
        () => TestProfiles(const [_profileA, _profileB]),
      ),
      currentProfileIdProvider.overrideWithBuild((_, _) => 1),
      // Auto-ping defaults are off now; this test is about navigation, not timers.
      autoPingProvider.overrideWith(() => AutoPingNotifier()),
      setupActionProvider.overrideWith(() => setup),
      portalAvailabilityProvider.overrideWith(
        (ref) => (
          engine: (
            available: engineAvailable,
            strikes: const FeedStrikes(),
            reason: engineAvailable ? '' : engineReason,
          ),
          xray: (
            available: xrayAvailable,
            strikes: const FeedStrikes(),
            reason: xrayAvailable ? '' : xrayReason,
          ),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  globalState.container = container;
  container.listen(currentProfileIdProvider, (_, _) {});
  container.listen(patchClashConfigProvider, (_, _) {});
  container.listen(runTimeProvider, (_, _) {});
  container.listen(currentPageLabelProvider, (_, _) {});
  container.listen(currentNavigationItemsStateProvider, (_, _) {});
  container.listen(shownPageLabelProvider, (_, _) {});
  navigationPort = navigation;
  addTearDown(() => navigationPort = null);
  container.read(patchClashConfigProvider.notifier).update(
    (state) => state.copyWith(mode: mode),
  );
  container.read(portalProfileSlotsProvider.notifier).restore((
    networkProfileId: networkProfileId,
    simpleProfileId: simpleProfileId,
    simpleProfileFormat: simpleProfileFormat,
    simpleProfileVariantId: null,
  ));
  container.read(appSettingProvider.notifier).update(
    (state) => state.copyWith(
      portalPingRulesEnabled: false,
      portalPingXrayEnabled: false,
    ),
  );
  container.read(runTimeProvider.notifier).value = 5000;
  return container;
}

Future<void> _pump(
  WidgetTester tester,
  ProviderContainer container, {
  Locale locale = const Locale('ru'),
  bool withStatusManager = false,
}) async {
  tester.view.physicalSize = const Size(500, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(
        locale: locale,
        withStatusManager: withStatusManager,
        child: const Scaffold(body: PortalModeSwitch()),
      ),
    ),
  );
  await tester.pump();
}

void _expectPreserved(
  ProviderContainer container,
  _RecordingSetupAction setup, {
  required Mode mode,
  required int? networkProfileId,
  required int? simpleProfileId,
  SimplePortalFormat? simpleProfileFormat,
  PageLabel page = PageLabel.dashboard,
}) {
  expect(container.read(patchClashConfigProvider).mode, mode);
  expect(container.read(currentProfileIdProvider), 1);
  expect(
    container.read(portalProfileSlotsProvider),
    (
      networkProfileId: networkProfileId,
      simpleProfileId: simpleProfileId,
      simpleProfileFormat: simpleProfileFormat,
      simpleProfileVariantId: null,
    ),
  );
  expect(container.read(runTimeProvider), 5000);
  expect(container.read(currentPageLabelProvider), page);
  expect(setup.picks, 0);
  expect(setup.applies, 0);
  expect(setup.setRunningCalls, isEmpty);
}

void main() {
  testWidgets(
    'missing profile slot prompts in either direction and cancel changes nothing',
    (tester) async {
      addTearDown(() {
        TutorialBus.last.value = null;
        tourSimulatesSimple.value = false;
      });
      final scenarios = [
        (
          mode: Mode.global,
          label: 'Сеть\nпорталов',
          networkProfileId: null,
          simpleProfileId: 2,
          simpleProfileFormat: SimplePortalFormat.xray,
          engineAvailable: false,
          xrayAvailable: true,
          engineReason: 'portal-network-subscription-required',
          xrayReason: '',
        ),
        (
          mode: Mode.rule,
          label: 'Простой\nрежим',
          networkProfileId: 2,
          simpleProfileId: null,
          simpleProfileFormat: null,
          engineAvailable: true,
          xrayAvailable: false,
          engineReason: '',
          xrayReason: 'portal-format-pending',
        ),
      ];

      for (final scenario in scenarios) {
        final setup = _RecordingSetupAction();
        final container = _container(
          setup: setup,
          mode: scenario.mode,
          networkProfileId: scenario.networkProfileId,
          simpleProfileId: scenario.simpleProfileId,
          simpleProfileFormat: scenario.simpleProfileFormat,
          engineAvailable: scenario.engineAvailable,
          xrayAvailable: scenario.xrayAvailable,
          engineReason: scenario.engineReason,
          xrayReason: scenario.xrayReason,
        );
        await _pump(tester, container);
        TutorialBus.last.value = null;

        await tester.tap(find.text(scenario.label));
        await tester.pumpAndSettle();

        expect(find.byType(CommonDialog), findsOneWidget);
        expect(find.text(_missingBodyRu), findsOneWidget);
        expect(find.text('отмена'), findsOneWidget);
        expect(find.text('назначить'), findsOneWidget);
        _expectPreserved(
          container,
          setup,
          mode: scenario.mode,
          networkProfileId: scenario.networkProfileId,
          simpleProfileId: scenario.simpleProfileId,
          simpleProfileFormat: scenario.simpleProfileFormat,
        );
        expect(TutorialBus.last.value, isNot(TutorialEvent.modeChanged));

        await tester.tap(find.text('отмена'));
        await tester.pumpAndSettle();

        expect(find.byType(CommonDialog), findsNothing);
        expect(find.text(_missingBodyRu), findsNothing);
        _expectPreserved(
          container,
          setup,
          mode: scenario.mode,
          networkProfileId: scenario.networkProfileId,
          simpleProfileId: scenario.simpleProfileId,
          simpleProfileFormat: scenario.simpleProfileFormat,
        );
        expect(TutorialBus.last.value, isNot(TutorialEvent.modeChanged));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      }
    },
  );

  testWidgets(
    'assigning a missing profile opens the subscriptions root destination without changing mode, profile or tunnel',
    (tester) async {
      addTearDown(() {
        TutorialBus.last.value = null;
        tourSimulatesSimple.value = false;
      });
      final scenarios = [
        (
          mode: Mode.global,
          label: 'Сеть\nпорталов',
          networkProfileId: null,
          simpleProfileId: 2,
          simpleProfileFormat: SimplePortalFormat.xray,
          engineAvailable: false,
          xrayAvailable: true,
          engineReason: 'portal-network-subscription-required',
          xrayReason: '',
        ),
        (
          mode: Mode.rule,
          label: 'Простой\nрежим',
          networkProfileId: 2,
          simpleProfileId: null,
          simpleProfileFormat: null,
          engineAvailable: true,
          xrayAvailable: false,
          engineReason: '',
          xrayReason: 'portal-format-pending',
        ),
      ];

      for (final scenario in scenarios) {
        final setup = _RecordingSetupAction();
        final container = _container(
          setup: setup,
          mode: scenario.mode,
          networkProfileId: scenario.networkProfileId,
          simpleProfileId: scenario.simpleProfileId,
          simpleProfileFormat: scenario.simpleProfileFormat,
          engineAvailable: scenario.engineAvailable,
          xrayAvailable: scenario.xrayAvailable,
          engineReason: scenario.engineReason,
          xrayReason: scenario.xrayReason,
        );
        expect(
          container
              .read(currentNavigationItemsStateProvider)
              .value
              .map((item) => item.label),
          contains(PageLabel.profiles),
        );
        await _pump(tester, container);
        TutorialBus.last.value = null;

        await tester.tap(find.text(scenario.label));
        await tester.pumpAndSettle();

        expect(find.byType(CommonDialog), findsOneWidget);
        _expectPreserved(
          container,
          setup,
          mode: scenario.mode,
          networkProfileId: scenario.networkProfileId,
          simpleProfileId: scenario.simpleProfileId,
          simpleProfileFormat: scenario.simpleProfileFormat,
        );

        await tester.tap(find.text('назначить'));
        await tester.pumpAndSettle();

        expect(find.byType(CommonDialog), findsNothing);
        expect(find.text(_missingBodyRu), findsNothing);
        _expectPreserved(
          container,
          setup,
          mode: scenario.mode,
          networkProfileId: scenario.networkProfileId,
          simpleProfileId: scenario.simpleProfileId,
          simpleProfileFormat: scenario.simpleProfileFormat,
          page: PageLabel.profiles,
        );
        expect(container.read(shownPageLabelProvider), PageLabel.profiles);
        expect(TutorialBus.last.value, isNot(TutorialEvent.modeChanged));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      }
    },
  );

  testWidgets(
    'assigned but unavailable modes keep their existing reason instead of the missing-profile prompt',
    (tester) async {
      addTearDown(() {
        TutorialBus.last.value = null;
        tourSimulatesSimple.value = false;
      });
      final scenarios = [
        (
          mode: Mode.global,
          label: 'Portal\nnetwork',
          networkProfileId: 2,
          simpleProfileId: 1,
          simpleProfileFormat: SimplePortalFormat.xray,
          engineAvailable: false,
          xrayAvailable: true,
          engineReason: 'portal-format-invalid',
          xrayReason: '',
          expected: (AppLocalizations l10n) =>
              l10n.engineFormatUnusable(l10n.subscriptionFormatInvalid),
        ),
        (
          mode: Mode.rule,
          label: 'Simple\nmode',
          networkProfileId: 1,
          simpleProfileId: 2,
          simpleProfileFormat: SimplePortalFormat.xray,
          engineAvailable: true,
          xrayAvailable: false,
          engineReason: '',
          xrayReason: 'portal-format-invalid',
          expected: (AppLocalizations l10n) =>
              l10n.portalModeUnavailable(l10n.subscriptionFormatInvalid),
        ),
        (
          mode: Mode.global,
          label: 'Portal\nnetwork',
          networkProfileId: 2,
          simpleProfileId: 1,
          simpleProfileFormat: SimplePortalFormat.xray,
          engineAvailable: false,
          xrayAvailable: true,
          engineReason: 'portal-format-pending',
          xrayReason: '',
          expected: (AppLocalizations l10n) =>
              l10n.engineFormatUnusable(l10n.loading),
        ),
      ];

      for (final scenario in scenarios) {
        final setup = _RecordingSetupAction();
        final container = _container(
          setup: setup,
          mode: scenario.mode,
          networkProfileId: scenario.networkProfileId,
          simpleProfileId: scenario.simpleProfileId,
          simpleProfileFormat: scenario.simpleProfileFormat,
          engineAvailable: scenario.engineAvailable,
          xrayAvailable: scenario.xrayAvailable,
          engineReason: scenario.engineReason,
          xrayReason: scenario.xrayReason,
        );
        await _pump(
          tester,
          container,
          locale: const Locale('en'),
          withStatusManager: true,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(PortalModeSwitch)),
        );
        TutorialBus.last.value = null;

        await tester.tap(find.text(scenario.label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(CommonDialog), findsNothing);
        expect(find.text(l10n.portalModeProfileMissing), findsNothing);
        expect(find.text(scenario.expected(l10n)), findsOneWidget);
        _expectPreserved(
          container,
          setup,
          mode: scenario.mode,
          networkProfileId: scenario.networkProfileId,
          simpleProfileId: scenario.simpleProfileId,
          simpleProfileFormat: scenario.simpleProfileFormat,
        );
        expect(TutorialBus.last.value, isNot(TutorialEvent.modeChanged));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      }
    },
  );

  testWidgets(
    'tutorial simulated simple selection still switches without a missing-profile prompt',
    (tester) async {
      addTearDown(() {
        TutorialBus.last.value = null;
        tourSimulatesSimple.value = false;
      });
      final setup = _RecordingSetupAction();
      final container = _container(
        setup: setup,
        mode: Mode.rule,
        networkProfileId: 2,
        simpleProfileId: null,
        engineAvailable: true,
        xrayAvailable: false,
        xrayReason: 'portal-format-pending',
      );
      await _pump(tester, container);
      tourSimulatesSimple.value = true;
      TutorialBus.last.value = null;

      await tester.tap(find.text('Простой\nрежим'));
      await tester.pumpAndSettle();

      expect(find.byType(CommonDialog), findsNothing);
      expect(container.read(patchClashConfigProvider).mode, Mode.global);
      expect(container.read(currentProfileIdProvider), 1);
      expect(
        container.read(portalProfileSlotsProvider),
        (
          networkProfileId: 2,
          simpleProfileId: null,
          simpleProfileFormat: null,
          simpleProfileVariantId: null,
        ),
      );
      expect(container.read(runTimeProvider), 5000);
      expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
      expect(setup.picks, 0);
      expect(setup.applies, 0);
      expect(setup.setRunningCalls, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets('missing profile prompt is localized in English and Chinese', (
    tester,
  ) async {
    final scenarios = [
      (
        locale: const Locale('en'),
        body: 'No profile is assigned to this mode. Go to the subscriptions list?',
        cancel: 'cancel',
        assign: 'assign',
      ),
      (
        locale: const Locale('zh', 'CN'),
        body: '此模式未分配配置。要前往订阅列表吗？',
        cancel: '取消',
        assign: '分配',
      ),
    ];
    for (final scenario in scenarios) {
      final setup = _RecordingSetupAction();
      final container = _container(
        setup: setup,
        mode: Mode.global,
        networkProfileId: null,
        simpleProfileId: 2,
        simpleProfileFormat: SimplePortalFormat.xray,
        engineAvailable: false,
        xrayAvailable: true,
        engineReason: 'portal-network-subscription-required',
      );
      await _pump(tester, container, locale: scenario.locale);
      final label = AppLocalizations.of(
        tester.element(find.byType(PortalModeSwitch)),
      ).modeNetwork.replaceFirst(RegExp(r'\s+'), '\n');

      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(find.byType(CommonDialog), findsOneWidget);
      expect(find.text(scenario.body), findsOneWidget);
      expect(find.text(scenario.cancel), findsOneWidget);
      expect(find.text(scenario.assign), findsOneWidget);
      _expectPreserved(
        container,
        setup,
        mode: Mode.global,
        networkProfileId: null,
        simpleProfileId: 2,
        simpleProfileFormat: SimplePortalFormat.xray,
      );

      await tester.tap(find.text(scenario.cancel));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    }
  });
}
